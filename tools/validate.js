// The single local validation entry point:
//
//   node tools/validate.js [--game <id>]... [--no-repository] [--no-games] [--no-scaffolds]
//                          [--godot-bin <godot>] [--clean-import] [--skip-import] [--skip-soak]
//   node tools/validate.js --scaffold <name>... [--skip-soak] [--godot-bin <godot>]
//   node tools/validate.js --test <script> [--unit <name>] [--game <id>]... [--skip-import]
//   node tools/validate.js --seeds <seeds> [--frames <n>] [--jobs <n>] [--game <id>]...
//                          [--scaffold <name>]... [--skip-import] [--godot-bin <godot>]
//
// Repository steps run once: agent rules, layer dependencies, code guardrails
// (tools/check_code.js), what each game's exports ship (tools/check_assets.js),
// each game's project settings against the manifests,
// the reference pages (tools/generate_reference.js), tool tests, the engine
// baseline and its legal bundle, the release packaging self-test, and the
// games a new game begins as, freshly created from the new-game template (the
// scaffolds, which --no-scaffolds leaves out): one on the core alone, one with
// every module, which gives the modules nothing of its own, and one from each
// starter. Game steps run for each selected game, all registered games by
// default: links, version, import, localization, GUT, every runtime script
// under test/runtime/ (the *_soak.gd ones are skipped by --skip-soak) and a
// boot of the main scene.
//
// --scaffold creates the scaffolds it names (core, modules or a starter's
// name) and runs their game steps and nothing else, which lets CI run each in
// a job of its own beside the rest.
//
// --test runs one GUT script (test_save_slots, or a res:// path where a
// module and the game both have a script of that name) and nothing else,
// after the links and the import of each selected game that runs it; --unit
// keeps only its tests whose names contain <name>.
//
// --seeds sweeps: it plays the random-play soak (test/runtime/
// random_play_soak.gd) of each selected game, all registered games by
// default, once for each seed it names (101-120, or 7,9,13), and nothing
// else, after the links and the import; --frames plays each run that long
// (60 a second), and --scaffold adds the new-game checks it names, or plays
// only those when no --game is given. On Linux up to --jobs runs play side
// by side (by default one fewer than the cores, at most four), each with a
// user:// of its own; elsewhere one plays after another. A run fails as a
// Godot step does: the log of each failed run goes to artifacts/<id>/soak/,
// and the sweep ends with the command that plays each failed seed again.
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const { checkLocalization } = require("./check_localization");
const { runSelfTest } = require("./package_release");
const { runCli: runRulesCheck } = require("./validate_rules");
const { runCli: runLayerCheck } = require("./check_layers");
const { runCli: runCodeCheck } = require("./check_code");
const { runCli: runAssetCheck } = require("./check_assets");
const { stalePages } = require("./generate_reference");
const { linkGame } = require("./link");
const {
  ENGINE_VERSION_RE,
  engineErrorLines,
  engineWarningLines,
  fail,
  godotVersion,
  engineSemVer,
  importProject,
  main,
  parseToolArgs,
  readTrimmed,
  removeRecursive,
  resolveGodotBin,
  rootPath,
  run,
  runGodotStep,
  tempFile,
  writeText,
} = require("./lib/common");
const { GAME_ID_RE, gameName, gamePath, gameVersion, listGameIds, loadGame, readFoundation, resolveGames, templateGame } = require("./lib/games");
const { projectInSync } = require("./lib/project");

function step(title) {
  console.log("");
  console.log(`==> ${title}`);
}

function checkEngine(version) {
  if (!version.startsWith("4.")) {
    fail(`Tiamat requires Godot 4.x; detected '${version}'.`);
  }
  const baseline = readTrimmed(".godot-version");
  if (!ENGINE_VERSION_RE.test(baseline)) {
    fail("Missing or invalid .godot-version stable 4.x baseline.");
  }
  const legalVersion = readTrimmed("licenses/GODOT_VERSION.txt");
  if (legalVersion !== baseline) {
    fail(`Godot legal bundle version '${legalVersion}' does not match .godot-version '${baseline}'. Run tools/update_engine_baseline.js.`);
  }
  const license = fs.readFileSync(rootPath("licenses", "GODOT_LICENSE.txt"), "utf8");
  if (license.length < 500 || !license.includes("Godot Engine contributors")) {
    fail("licenses/GODOT_LICENSE.txt does not look like the official Godot license.");
  }
  const copyright = fs.readFileSync(rootPath("licenses", "GODOT_COPYRIGHT.txt"), "utf8");
  if (copyright.length < 10000 || !copyright.includes("Exhaustive licensing information")) {
    fail("licenses/GODOT_COPYRIGHT.txt does not look like the official Godot copyright bundle.");
  }
  if (engineSemVer(version) !== baseline) {
    console.warn(
      `WARNING: Local Godot differs from CI baseline ${baseline}. Newer stable Godot 4.x is allowed, but run the full validation before updating the shared baseline.`,
    );
  }
}

// The Godot steps of one game project, a registered game or the scaffold check.
async function validateProject(godot, game, { label, skipImport = false, skipSoak = false, cleanImport = false }) {
  const project = game.root;
  if (cleanImport) {
    removeRecursive(path.join(project, ".godot"));
  }
  if (!skipImport) {
    await importProject(godot, project, `${label}: headless import`);
  }
  if (fs.existsSync(path.join(project, ".gutconfig.json"))) {
    await runGodotStep(godot, `${label}: GUT unit tests`, [
      "--headless",
      "--path",
      project,
      "-s",
      "addons/gut/gut_cmdln.gd",
      "-gconfig=.gutconfig.json",
    ]);
  }
  const runtime = path.join(project, "test", "runtime");
  const scripts = fs.existsSync(runtime) ? fs.readdirSync(runtime).filter((name) => name.endsWith(".gd")).sort() : [];
  for (const script of scripts) {
    if (skipSoak && script.endsWith("_soak.gd")) continue;
    await runGodotStep(godot, `${label}: runtime ${script}`, ["--headless", "--path", project, "-s", `test/runtime/${script}`], { failOnWarnings: true });
  }
  await runGodotStep(godot, `${label}: main scene boot`, ["--headless", "--path", project, "--quit-after", "120"], { failOnWarnings: true });
}

// The games a new game begins as, each by the name --scaffold takes: one on
// the core and no module, one with every module of tiamat.json and no
// content, weather or settings of its own, and one from each starter
// (tiamat/templates/starters/).
function listScaffolds() {
  const { listStarters } = require("./new_game");
  const scaffolds = [
    { key: "core", name: "Tiamat New Game Check", modules: [] },
    { key: "modules", name: "Tiamat Modules Check", modules: Object.keys(readFoundation().modules).sort() },
    ...listStarters().map((starter) => ({ key: starter, name: `Tiamat ${starter} Starter Check`, starter })),
  ];
  const keys = scaffolds.map((scaffold) => scaffold.key);
  const odd = keys.find((key) => !GAME_ID_RE.test(key));
  if (odd !== undefined) fail(`A starter's name '${odd}' is not lowercase letters, digits and hyphens.`);
  const clash = keys.find((key, index) => keys.indexOf(key) !== index);
  if (clash) fail(`A starter may not be named ${clash}: that name is taken by another new-game check.`);
  return scaffolds.map((scaffold) => ({ ...scaffold, id: `scaffold-${scaffold.key}` }));
}

// Creates `scaffolds` from the new-game template outside games/ and runs
// every game check on each. The core must work on its own, every module in
// any game that links it (its tests assume nothing of a game), and a new game
// must pass validation as it is created, from any starter.
async function validateScaffolds(godot, scaffolds, options = {}) {
  const { createGame } = require("./new_game");
  for (const scaffold of scaffolds) {
    const out = tempFile(`tiamat-${scaffold.id}`);
    try {
      const game = createGame({ ...scaffold, out });
      await validateGame(godot, game, options);
    } finally {
      removeRecursive(out);
    }
  }
}

// The scaffolds `names` names, failing on a name no scaffold has.
function selectScaffolds(names) {
  const all = listScaffolds();
  const unknown = names.filter((name) => !all.some((scaffold) => scaffold.key === name));
  if (unknown.length > 0) {
    fail(`No new-game check is named ${unknown.join(", ")}; they are ${all.map((scaffold) => scaffold.key).join(", ")}.`);
  }
  return all.filter((scaffold) => names.includes(scaffold.key));
}

// The GUT scripts in the test directories of `game`'s .gutconfig.json that
// `script` names, as res:// paths: those of that file name (test_mail.gd,
// which a module and a game may both have) or, for a res:// path, that one.
function findTestScripts(game, script) {
  const config = JSON.parse(fs.readFileSync(path.join(game.root, ".gutconfig.json"), "utf8"));
  const roots = (config.dirs || []).map((dir) => (dir.endsWith("/") ? dir : `${dir}/`));
  const onDisk = (res) => path.join(game.root, res.replace(/^res:\/\//, ""));
  if (script.startsWith("res://")) {
    const tested = roots.some((root) => script.startsWith(root) && (config.include_subdirs || !script.slice(root.length).includes("/")));
    return tested && fs.existsSync(onDisk(script)) ? [script] : [];
  }
  const found = [];
  const search = (res) => {
    const directory = onDisk(res);
    if (!fs.existsSync(directory)) return;
    for (const name of fs.readdirSync(directory).sort()) {
      if (name === script) {
        found.push(`${res}${name}`);
      } else if (config.include_subdirs && fs.statSync(path.join(directory, name)).isDirectory()) {
        search(`${res}${name}/`);
      }
    }
  };
  for (const root of roots) search(root);
  return found;
}

// Runs the GUT script `test` (a file name with or without .gd, or a res://
// path) in each of `games` that runs it, `unit` narrowing it to the tests
// whose names contain it. Fails when no game runs the script, when a game
// has more than one of that name, or when a game ran none of its tests.
async function validateTest(godot, games, { test, unit, skipImport }) {
  const script = `${test.replace(/\.gd$/, "")}.gd`;
  const ran = [];
  for (const game of games) {
    step(`${game.id}: links`);
    linkGame(game);
    const found = findTestScripts(game, script);
    if (found.length === 0) {
      console.log(`${game.id} runs no ${script}; skipped.`);
      continue;
    }
    if (found.length > 1) {
      fail(`${game.id} runs ${found.length} scripts named ${script}: ${found.join(", ")}. Name one by its res:// path.`);
    }
    if (!skipImport) {
      await importProject(godot, game.root, `${game.id}: headless import`);
    }
    // An empty -gdir leaves out the directories the config names.
    const args = ["--headless", "--path", game.root, "-s", "addons/gut/gut_cmdln.gd", "-gconfig=.gutconfig.json", "-gdir=", `-gtest=${found[0]}`];
    if (unit) args.push(`-gunit_test_name=${unit}`);
    const result = await runGodotStep(godot, `${game.id}: GUT ${found[0]}${unit ? ` (tests named *${unit}*)` : ""}`, args);
    const count = /^Tests\s+(\d+)\s*$/m.exec(result.output.replace(/\x1b\[[0-9;]*m/g, ""));
    if (!count || Number(count[1]) === 0) {
      fail(`${game.id}: no test of ${found[0]}${unit ? ` named *${unit}*` : ""} ran.`);
    }
    ran.push(game.id);
  }
  if (ran.length === 0) {
    fail(`No selected game runs ${script}.`);
  }
  return ran;
}

// The most seeds one sweep plays.
const MOST_SEEDS = 1000;
// A game's random-play soak, which plays another run for each seed.
const SOAK_SCRIPT = "test/runtime/random_play_soak.gd";
// The environment variables the soak reads its seed and its length from
// (tiamat/core/test/random_play_soak.gd).
const SEED_VARIABLE = "TIAMAT_PLAY_SEED";
const FRAMES_VARIABLE = "TIAMAT_PLAY_FRAMES";
// The soak's own length, in frames, when --frames gives none.
const SOAK_FRAMES = 3600;

// The seeds `text` names, in its order and each once: whole numbers and
// ranges of them, "101-120" or "7,9,13", each one a JavaScript number counts
// exactly (up to Number.MAX_SAFE_INTEGER), which the soak reads whole.
function parseSeeds(text) {
  const seeds = [];
  for (const part of String(text).split(",")) {
    const match = /^\s*(\d+)\s*(?:-\s*(\d+)\s*)?$/.exec(part);
    if (!match) fail(`--seeds takes whole numbers and ranges of them, such as 101-120 or 7,9,13; '${part.trim()}' is neither.`);
    const first = Number(match[1]);
    const last = match[2] === undefined ? first : Number(match[2]);
    // Past the safe integers, adding one leaves a number as it was.
    if (!Number.isSafeInteger(first) || !Number.isSafeInteger(last)) fail(`--seeds: ${part.trim()} is past the largest seed, ${Number.MAX_SAFE_INTEGER}.`);
    if (last < first) fail(`--seeds: the range ${part.trim()} runs backwards.`);
    if (last - first >= MOST_SEEDS) fail(`--seeds: a sweep plays at most ${MOST_SEEDS} seeds.`);
    for (let seed = first; seed <= last; seed += 1) {
      if (!seeds.includes(seed)) seeds.push(seed);
    }
  }
  if (seeds.length > MOST_SEEDS) fail(`--seeds: a sweep plays at most ${MOST_SEEDS} seeds.`);
  return seeds;
}

// A whole number of at least 1 that `option` gives as `text`, a safe integer.
function parseCount(option, text) {
  if (!/^\d+$/.test(String(text)) || Number(text) < 1 || !Number.isSafeInteger(Number(text))) fail(`${option} takes a whole number of at least 1, not '${text}'.`);
  return Number(text);
}

// Whether `game` has a random-play soak to sweep.
function hasSoak(game) {
  return fs.existsSync(path.join(game.root, SOAK_SCRIPT));
}

// How many runs play side by side by default: on Linux, where each takes a
// user:// of its own (XDG_DATA_HOME), one fewer than the cores, at most four,
// since a run plays in real time and the machine draws its frames for all;
// elsewhere one, where runs would share user://.
function defaultJobs() {
  return process.platform === "linux" ? Math.max(1, Math.min(4, os.availableParallelism() - 1)) : 1;
}

// Why the soak run `result` failed, as a Godot step fails, or null: it ran
// past `minutes`, a signal stopped it, it ended with an exit code, or it
// printed an engine error or warning line.
function soakProblem(result, minutes) {
  if (result.timedOut) return `did not end within ${minutes} minutes`;
  if (result.signal) return `was stopped by ${result.signal}`;
  const errors = engineErrorLines(result.output);
  const warnings = engineWarningLines(result.output);
  const first = errors[0] || warnings[0];
  if (result.code !== 0) return `failed with exit code ${result.code}${first ? `, first: ${first}` : ""}`;
  if (errors.length > 0) return `emitted ${errors.length} Godot error line(s), first: ${first}`;
  if (warnings.length > 0) return `emitted ${warnings.length} Godot warning line(s), first: ${first}`;
  return null;
}

// Plays the soak of each of `games` for each of `seeds`, `jobs` runs side by
// side, and returns how many ran and those that failed, in the order taken,
// each with why and where its log is.
async function playSoaks(godot, games, { seeds, frames, jobs }) {
  const runs = games.flatMap((game) => seeds.map((seed) => ({ game, seed })));
  // A run that hangs is stopped: after four times the time its frames take,
  // and ten minutes more for the loads and checks between them.
  const minutes = Math.ceil((Math.max(frames || SOAK_FRAMES, SOAK_FRAMES) / 60 / 60) * 4) + 10;
  const sideBySide = Math.min(jobs, runs.length);
  step(`Soak sweep: ${runs.length} run(s), ${sideBySide} side by side`);
  const failed = [];
  const homes = [];
  let next = 0;
  // A player that throws (a log it cannot write) stops the others taking
  // another run.
  let stopped = false;
  let thrown = null;
  const play = async (home) => {
    while (!stopped && next < runs.length) {
      const order = next;
      next += 1;
      const { game, seed } = runs[order];
      const env = { ...process.env, [SEED_VARIABLE]: String(seed) };
      if (frames) env[FRAMES_VARIABLE] = String(frames);
      else delete env[FRAMES_VARIABLE];
      if (home) env.XDG_DATA_HOME = home;
      const result = await run(godot, ["--headless", "--path", game.root, "-s", SOAK_SCRIPT], { env, quiet: true, timeout: minutes * 60 * 1000 });
      const problem = soakProblem(result, minutes);
      if (!problem) {
        console.log(`${game.id} seed ${seed}: passed`);
        continue;
      }
      const log = rootPath("artifacts", game.id, "soak", `seed-${seed}.log`);
      writeText(log, result.output);
      console.log(`${game.id} seed ${seed}: ${problem}`);
      failed.push({ game, seed, order, problem, log: path.relative(rootPath(), log) });
    }
  };
  const player = async (index) => {
    try {
      // On Linux user:// lives under XDG_DATA_HOME: each player has its own,
      // a new folder made for it, and only a folder it made goes at the end.
      const home = process.platform === "linux" ? fs.mkdtempSync(path.join(os.tmpdir(), `tiamat-soak-home-${index}-`)) : null;
      if (home) homes.push(home);
      await play(home);
    } catch (error) {
      // The first error thrown, in time, is the one the sweep reports.
      if (!stopped) thrown = error;
      stopped = true;
    }
  };
  // Every player ends its run before their homes go, and then the first
  // error a player threw ends the sweep.
  await Promise.all(Array.from({ length: sideBySide }, (_unused, index) => player(index)));
  for (const home of homes) removeRecursive(home);
  if (thrown) throw thrown;
  console.log("");
  console.log(`Soak sweep: ${runs.length - failed.length} of ${runs.length} run(s) passed.`);
  return { runs: runs.length, failed: failed.sort((a, b) => a.order - b.order) };
}

// Sweeps the soaks of `games` and of the new-game checks `scaffolds` (created
// for the sweep and removed after it) over `seeds`, and fails with the
// command that plays each failed run again. Returns how many runs it played.
async function validateSeeds(godot, games, scaffolds, { seeds, frames, jobs, skipImport }) {
  const created = [];
  try {
    const { createGame } = require("./new_game");
    const played = [];
    for (const game of games) {
      if (!hasSoak(game)) {
        console.log(`${game.id} has no ${SOAK_SCRIPT}; it plays no seed.`);
        continue;
      }
      step(`${game.id}: links`);
      linkGame(game);
      if (!skipImport) await importProject(godot, game.root, `${game.id}: headless import`);
      played.push(game);
    }
    for (const scaffold of scaffolds) {
      const out = tempFile(`tiamat-${scaffold.id}`);
      created.push(out);
      const game = { ...createGame({ ...scaffold, out }), scaffold: scaffold.key };
      step(`${game.id}: links`);
      linkGame(game);
      await importProject(godot, game.root, `${game.id}: headless import`);
      played.push(game);
    }
    if (played.length === 0) fail(`No selected game has a random-play soak (${SOAK_SCRIPT}).`);
    const { runs, failed } = await playSoaks(godot, played, { seeds, frames, jobs });
    if (failed.length > 0) {
      const length = frames ? ` --frames ${frames}` : "";
      for (const { game, seed, problem, log } of failed) {
        const which = game.scaffold ? `--scaffold ${game.scaffold}` : `--game ${game.id}`;
        console.error(`${game.id} seed ${seed} ${problem}. Log: ${log}. Again: node tools/validate.js --seeds ${seed}${length} ${which}`);
      }
      fail(`Soak sweep: ${failed.length} of ${runs} run(s) failed.`);
    }
    return runs;
  } finally {
    for (const out of created) removeRecursive(out);
  }
}

async function validateRepository(godot, version, { scaffolds = true } = {}) {
  checkEngine(version);

  step("Agent rules and routing");
  if (runRulesCheck(["--strict"]) !== 0) {
    fail("Agent rules check failed.");
  }

  step("Layer dependencies");
  if (runLayerCheck() !== 0) {
    fail("Layer dependency check failed.");
  }

  step("Code guardrails");
  if (runCodeCheck() !== 0) {
    fail("Code guardrail check failed.");
  }

  step("Exported assets");
  if (runAssetCheck([]) !== 0) {
    fail("Exported asset check failed.");
  }

  step("Game project settings");
  const stale = listGameIds().filter((id) => !projectInSync(loadGame(id))).map((id) => `games/${id}`);
  if (!projectInSync(templateGame())) stale.push("tiamat/templates/new_game");
  if (stale.length > 0) {
    fail(`${stale.join(", ")}: project.godot or .gutconfig.json does not hold the autoloads, translation catalogs, addon plugins and test directories its manifests give. Run node tools/link.js and commit the result.`);
  }
  console.log("Every game's and the template's autoloads, catalogs and plugins follow tiamat.json and game.json.");

  step("Reference pages");
  const staleReference = stalePages();
  if (staleReference.length > 0) {
    fail(`${staleReference.join(", ")} no longer match the code. Run node tools/generate_reference.js and commit the result.`);
  }
  console.log("docs/reference/ matches the autoloads, signals and rule keys of the code.");

  step("Tool tests");
  const toolTests = await run(process.execPath, ["--test", "tools/*.test.js"]);
  if (toolTests.code !== 0) {
    fail(`Tool tests failed with exit code ${toolTests.code}`);
  }

  step("Deterministic release packaging self-test");
  runSelfTest();

  if (scaffolds) {
    await validateScaffolds(godot, listScaffolds());
  }
}

async function validateGame(godot, game, options) {
  step(`${game.id}: links and version`);
  linkGame(game);
  console.log(`${gameName(game)} ${gameVersion(game)} (games/${game.id})`);

  step(`${game.id}: Simplified Chinese localization coverage`);
  if (checkLocalization(game) !== 0) {
    fail(`${game.id}: localization coverage validation failed.`);
  }

  await validateProject(godot, game, { label: game.id, ...options });
}

async function validate({ godotBin, games = [], repository = true, gameSteps = true, scaffolds = true, scaffold = [], skipImport = false, skipSoak = false, cleanImport = false, test = null, unit = null, seeds = null, frames = null, jobs = null } = {}) {
  const named = scaffold.length > 0 ? selectScaffolds(scaffold) : null;
  const godot = resolveGodotBin(godotBin);
  const version = godotVersion(godot);
  console.log(`Godot: ${version}`);
  if (seeds) {
    // Named new-game checks alone play without the games, unless games are named too.
    const playing = named && games.length === 0 ? [] : resolveGames(games);
    const runs = await validateSeeds(godot, playing, named || [], { seeds, frames, jobs: jobs || defaultJobs(), skipImport });
    console.log("");
    console.log(`Soak sweep passed: ${runs} run(s) over ${seeds.length} seed(s).`);
    return;
  }
  if (named) {
    await validateScaffolds(godot, named, { skipSoak });
    console.log("");
    console.log(`Validation passed: ${named.map((entry) => entry.id).join(", ")}.`);
    return;
  }
  if (test) {
    const ran = await validateTest(godot, resolveGames(games), { test, unit, skipImport });
    console.log("");
    console.log(`${test} passed: ${ran.join(", ")}.`);
    return;
  }
  const selected = gameSteps ? resolveGames(games) : [];

  if (repository) {
    await validateRepository(godot, version, { scaffolds });
  }
  for (const game of selected) {
    await validateGame(godot, game, { skipImport, skipSoak, cleanImport });
  }

  console.log("");
  const scope = [repository ? (scaffolds ? "repository" : "repository (no scaffolds)") : null, ...selected.map((game) => game.id)].filter(Boolean);
  console.log(`Validation passed: ${scope.join(", ")}.`);
}

module.exports = { SOAK_FRAMES, defaultJobs, findTestScripts, hasSoak, listScaffolds, parseCount, parseSeeds, soakProblem, validate, validateProject };

if (require.main === module) {
  main(async () => {
    const { values } = parseToolArgs({
      options: {
        game: { type: "string", multiple: true },
        "no-repository": { type: "boolean", default: false },
        "no-games": { type: "boolean", default: false },
        "no-scaffolds": { type: "boolean", default: false },
        scaffold: { type: "string", multiple: true },
        "godot-bin": { type: "string" },
        "skip-import": { type: "boolean", default: false },
        "skip-soak": { type: "boolean", default: false },
        "clean-import": { type: "boolean", default: false },
        test: { type: "string" },
        unit: { type: "string" },
        seeds: { type: "string" },
        frames: { type: "string" },
        jobs: { type: "string" },
      },
    });
    if (values.seeds !== undefined) {
      if (values.test || values.unit || values["no-repository"] || values["no-games"] || values["no-scaffolds"] || values["skip-soak"] || values["clean-import"]) {
        fail("--seeds plays the soaks and nothing else, and takes no other step's switch but --game, --scaffold, --frames, --jobs and --skip-import.");
      }
      const jobs = values.jobs === undefined ? null : parseCount("--jobs", values.jobs);
      if (jobs > 1 && process.platform !== "linux") {
        fail("--jobs plays runs side by side on Linux alone, where each takes a user:// of its own.");
      }
      await validate({
        godotBin: values["godot-bin"],
        games: values.game || [],
        scaffold: values.scaffold || [],
        skipImport: values["skip-import"],
        seeds: parseSeeds(values.seeds),
        frames: values.frames === undefined ? null : parseCount("--frames", values.frames),
        jobs,
      });
      return;
    }
    if (values.frames !== undefined || values.jobs !== undefined) {
      fail("--frames and --jobs go with --seeds.");
    }
    if (values.scaffold && (values.game || values.test || values.unit || values["no-repository"] || values["no-games"] || values["no-scaffolds"] || values["skip-import"] || values["clean-import"])) {
      fail("--scaffold runs those new-game checks and nothing else, and takes no other step's switch but --skip-soak.");
    }
    if (values["no-repository"] && values["no-games"]) {
      fail("--no-repository and --no-games together leave nothing to validate.");
    }
    if (values["no-scaffolds"] && values["no-repository"]) {
      fail("--no-scaffolds leaves the new-game checks out of the repository steps, which --no-repository skips already.");
    }
    if (values.unit && !values.test) {
      fail("--unit names tests of the script --test runs.");
    }
    if (values.test && (values["no-games"] || values["no-repository"] || values["no-scaffolds"] || values["skip-soak"] || values["clean-import"])) {
      fail("--test runs one script of the games' unit tests and takes no other step's switch but --skip-import.");
    }
    await validate({
      godotBin: values["godot-bin"],
      games: values.game || [],
      repository: !values["no-repository"],
      gameSteps: !values["no-games"],
      scaffolds: !values["no-scaffolds"],
      scaffold: values.scaffold || [],
      skipImport: values["skip-import"],
      skipSoak: values["skip-soak"],
      cleanImport: values["clean-import"],
      test: values.test || null,
      unit: values.unit || null,
    });
  });
}
