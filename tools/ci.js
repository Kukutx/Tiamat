// Steps used by the GitHub Actions workflows. Each subcommand replaces an
// inline shell block so the workflows contain no logic of their own.
const { spawn } = require("node:child_process");
const fs = require("node:fs");
const path = require("node:path");
const { ENGINE_VERSION_RE, engineSemVer, fail, git, main, parseToolArgs, readTrimmed, rootPath, run } = require("./lib/common");
const { distPath, gameName, gameVersion, listGameIds, loadGame, parseReleaseTag, releaseTag, resolveGame } = require("./lib/games");

const ADDON_ISSUE_TITLE = "Addon updates available";

function setOutput(name, value) {
  if (process.env.GITHUB_OUTPUT) {
    fs.appendFileSync(process.env.GITHUB_OUTPUT, `${name}=${value}\n`, "utf8");
  }
}

function appendSummary(text) {
  if (process.env.GITHUB_STEP_SUMMARY) {
    fs.appendFileSync(process.env.GITHUB_STEP_SUMMARY, text, "utf8");
  } else {
    process.stdout.write(text);
  }
}

async function latestStableGodot() {
  const headers = { Accept: "application/vnd.github+json", "X-GitHub-Api-Version": "2022-11-28" };
  if (process.env.GH_TOKEN) {
    headers.Authorization = `Bearer ${process.env.GH_TOKEN}`;
  }
  const response = await fetch("https://api.github.com/repos/godotengine/godot/releases/latest", { headers });
  if (!response.ok) {
    fail(`Could not query the latest Godot release (${response.status}).`);
  }
  const tag = String((await response.json()).tag_name || "");
  const match = /^(4\.\d+(?:\.\d+)?)-stable$/.exec(tag);
  if (!match) {
    fail(`Latest Godot release is not a stable 4.x tag: ${tag}`);
  }
  return engineSemVer(match[1]);
}

// Resolves the engine version for a run: the manual override, else the newest
// stable release when --latest is given, else the shared baseline.
async function engineVersion({ latest }) {
  const baseline = readTrimmed(".godot-version");
  let version = (process.env.INPUT_ENGINE_VERSION || "").trim();
  if (!version) {
    version = latest ? await latestStableGodot() : baseline;
  }
  if (!ENGINE_VERSION_RE.test(version)) {
    fail(`Expected a stable Godot 4.x semantic version; got: ${version}`);
  }
  setOutput("version", version);
  setOutput("baseline", baseline);
  console.log(`Using Godot ${version} (shared baseline ${baseline})`);
}

// Documentation, which no game reads: the repository checks, which hold the
// documentation's own rules, cover a change to it.
function isDocumentation(file) {
  return file.endsWith(".md") || file.startsWith("docs/");
}

// The games a CI run covers. A push or a manual run covers every game; a pull
// request covers only the games whose own directory it changes, unless it also
// changes anything shared (the foundation, addons, tools, workflows), which
// can affect every game, and none when it changes documentation alone.
function selectGames(all, changed) {
  const code = changed.filter((file) => !isDocumentation(file));
  if (changed.length > 0 && code.length === 0) return [];
  const owners = code.map((file) => {
    const match = /^games\/([^/]+)\//.exec(file);
    return match && all.includes(match[1]) ? match[1] : null;
  });
  return code.length > 0 && owners.every(Boolean) ? all.filter((id) => owners.includes(id)) : all;
}

// The files a pull request changes since `changedFrom`, none without it: a
// file moved counts at both its paths, so a move out of shared code into a
// game's own directory still counts as a shared change.
function changedFiles(changedFrom) {
  return changedFrom ? git(["diff", "--name-only", "--no-renames", changedFrom, "HEAD"]).split(/\r?\n/).filter(Boolean) : [];
}

function games({ changedFrom }) {
  const selected = selectGames(listGameIds(), changedFiles(changedFrom));
  setOutput("games", JSON.stringify(selected));
  console.log(`Games: ${selected.join(", ") || "none (documentation only)"}`);
}

// The new-game checks a CI run covers (`all`, by name): every one, except on
// a pull request that changes nothing but documentation and the own
// directories of `games`, which no new game reads, and covers none.
function selectScaffolds(all, changed, games) {
  const shared = changed.filter((file) => {
    const match = /^games\/([^/]+)\//.exec(file);
    return !isDocumentation(file) && !(match && games.includes(match[1]));
  });
  return changed.length > 0 && shared.length === 0 ? [] : all;
}

// The games a new game begins as (tools/validate.js --scaffold) that the run
// covers, which CI creates and validates one job each, beside the repository
// checks.
function scaffolds({ changedFrom }) {
  const { listScaffolds } = require("./validate");
  const all = listScaffolds().map((scaffold) => scaffold.key);
  const selected = selectScaffolds(all, changedFiles(changedFrom), listGameIds());
  setOutput("scaffolds", JSON.stringify(selected));
  console.log(`New-game checks: ${selected.join(", ") || "none (no shared change)"}`);
}

// How many seeds each weekly soak sweep plays in each game.
const SWEEP_SEEDS = 8;
// The first seed of the first sweep: the seeds a pull request's soak plays,
// and those a person picks by hand, are small numbers.
const SWEEP_FIRST_SEED = 1000;
// The minutes a sweep job may plan to play: the limit of each job of
// soak-sweep.yml (90) less its setup, imports and the upload of the logs.
const SWEEP_MINUTES = 70;

// The seeds a soak sweep plays: those a manual run gives (`given`), else a
// block of SWEEP_SEEDS seeds for each run number, so each sweep plays seeds
// no sweep before it played.
function sweepSeeds(given, runNumber) {
  if (String(given || "").trim()) return String(given).trim();
  const number = Number(runNumber);
  if (!Number.isInteger(number) || number < 1) fail(`GITHUB_RUN_NUMBER is not a run number: '${runNumber}'.`);
  const first = SWEEP_FIRST_SEED + (number - 1) * SWEEP_SEEDS;
  return `${first}-${first + SWEEP_SEEDS - 1}`;
}

// The fewest frames a soak plays, however few it is asked for: its
// CHECK_EVERY (tiamat/core/test/random_play_soak.gd).
const SOAK_LEAST_FRAMES = 600;

// About how many minutes `seeds` runs of `frames` take, `jobs` side by
// side: a run plays its frames (never under SOAK_LEAST_FRAMES) in real time,
// 60 a second, and its loads, checks and saves on top, which the plan counts
// as half its frames again and a minute more.
function sweepMinutes(seeds, frames, jobs) {
  const played = Math.max(frames, SOAK_LEAST_FRAMES);
  return Math.ceil(Math.ceil(seeds / jobs) * ((played / 60 / 60) * 1.5 + 1));
}

// The frames each run of a sweep plays: INPUT_FRAMES (`given`), else the
// soak's own length, and for a new game (`scaffold`) the minute a game's
// soak plays (SOAK_FRAMES), since a new game plays twenty seconds to keep
// each pull request's check short. Null leaves the length to the soak.
function sweepFrames(given, scaffold) {
  const { SOAK_FRAMES, parseCount } = require("./validate");
  const text = String(given || "").trim();
  if (text) return parseCount("INPUT_FRAMES", text);
  return scaffold ? SOAK_FRAMES : null;
}

// Plays the random-play soak of one game (--game) or one new-game check
// (--scaffold) under the sweep's seeds (INPUT_SEEDS, else sweepSeeds) and for
// as many frames as sweepFrames gives. A game without a soak plays nothing,
// and a manual run that asks for more than the job has time for plays
// nothing either: the job would end before it kept any log.
async function soakSweep({ game, scaffold }) {
  const { SOAK_FRAMES, defaultJobs, hasSoak, parseSeeds, validate } = require("./validate");
  if (Boolean(game) === Boolean(scaffold)) fail("soak-sweep takes one --game or one --scaffold.");
  if (game && !hasSoak(loadGame(game))) {
    console.log(`::notice::${game} has no random-play soak; it plays no seed.`);
    return;
  }
  const seeds = sweepSeeds(process.env.INPUT_SEEDS, process.env.GITHUB_RUN_NUMBER);
  const frames = sweepFrames(process.env.INPUT_FRAMES, scaffold);
  const playing = parseSeeds(seeds);
  const minutes = sweepMinutes(playing.length, frames || SOAK_FRAMES, defaultJobs());
  if (minutes > SWEEP_MINUTES) {
    fail(`${playing.length} seeds of ${frames || SOAK_FRAMES} frames take about ${minutes} minutes here, past the ${SWEEP_MINUTES} a sweep job plays: ask for fewer seeds or frames.`);
  }
  appendSummary(`## Soak sweep of ${game || `the new game ${scaffold}`}\n\nSeeds ${seeds}${frames ? `, ${frames} frames each` : ""}.\n`);
  await validate({ games: game ? [game] : [], scaffold: scaffold ? [scaffold] : [], seeds: playing, frames });
}

// The verdict of a CI run, from the results of the jobs it needs (NEEDS, the
// workflow's `needs` context as JSON): a job that failed or was cancelled
// fails it; one skipped because the run covers no game does not. Branch
// protection requires this one check rather than every job of the matrix.
function result() {
  const needs = JSON.parse(process.env.NEEDS || "{}");
  const lines = ["## CI result", "", "| Job | Result |", "| --- | --- |"];
  const failed = [];
  for (const [job, { result: outcome }] of Object.entries(needs)) {
    lines.push(`| ${job} | ${outcome} |`);
    if (outcome !== "success" && outcome !== "skipped") failed.push(`${job} (${outcome})`);
  }
  appendSummary(`${lines.join("\n")}\n`);
  if (Object.keys(needs).length === 0) fail("NEEDS holds no job results.");
  if (failed.length > 0) fail(`CI failed: ${failed.join(", ")}.`);
  console.log("Every job the run needs passed or had nothing to do.");
}

// The game and version a release builds: from a game/<id>/v<version> tag, or
// from --game on a manual run. A tag must equal the version in the game's
// project.godot.
function release({ game: requested }) {
  let game;
  if (process.env.GITHUB_REF_TYPE === "tag") {
    const tag = parseReleaseTag(process.env.GITHUB_REF_NAME);
    if (!tag) {
      fail(`Release tag ${process.env.GITHUB_REF_NAME} must look like game/<id>/v<version>.`);
    }
    game = loadGame(tag.id);
    if (tag.version !== gameVersion(game)) {
      fail(`Release tag ${process.env.GITHUB_REF_NAME} must exactly match ${releaseTag(game, gameVersion(game))}.`);
    }
  } else {
    game = resolveGame(requested);
  }
  const version = gameVersion(game);
  setOutput("game", game.id);
  setOutput("version", version);
  setOutput("tag", releaseTag(game, version));
  console.log(`Releasing ${gameName(game)} ${version} (games/${game.id})`);
}

async function gh(args) {
  const result = await run("gh", args, { quiet: true });
  if (result.code !== 0) {
    fail(`gh ${args.join(" ")} failed: ${result.output.trim()}`);
  }
  return result.output;
}

// Keeps a single open maintenance issue in step with the addon report: it is
// created or refreshed while an update exists and closed once nothing is pending.
async function addonIssue({ updatesAvailable }) {
  const issues = JSON.parse(await gh(["issue", "list", "--state", "open", "--limit", "100", "--json", "number,title"]));
  const existing = issues.find((issue) => issue.title === ADDON_ISSUE_TITLE);
  const report = rootPath("artifacts", "addon-updates.md");
  if (updatesAvailable) {
    if (existing) {
      await gh(["issue", "edit", String(existing.number), "--body-file", report]);
    } else {
      await gh(["issue", "create", "--title", ADDON_ISSUE_TITLE, "--body-file", report]);
    }
  } else if (existing) {
    await gh([
      "issue",
      "comment",
      String(existing.number),
      "--body",
      "Installed Dialogue Manager and GUT versions now match the newest stable upstream tags. Closing this maintenance reminder.",
    ]);
    await gh(["issue", "close", String(existing.number), "--reason", "completed"]);
  }
}

function compatSummary({ baseline, version }) {
  const lines = [
    "## Godot compatibility probe",
    "",
    `- Shared baseline: \`${baseline}\``,
    `- Tested stable version: \`${version}\``,
    baseline !== version
      ? "- A newer stable engine is available. Review this run before moving `.godot-version`."
      : "- The shared baseline is already the latest tested stable version.",
    "",
  ];
  appendSummary(lines.join("\n"));
}

async function publishRelease({ game: requested }) {
  const tag = parseReleaseTag(process.env.GITHUB_REF_NAME);
  if (!tag || tag.id !== requested) {
    fail(`publish-release runs on a game/${requested}/v<version> tag; got '${process.env.GITHUB_REF_NAME || ""}'.`);
  }
  const game = loadGame(tag.id);
  const dist = distPath(game);
  const assets = fs.existsSync(dist) ? fs.readdirSync(dist).map((name) => path.join(dist, name)) : [];
  if (assets.length === 0) {
    fail(`dist/${game.id}/ contains no release assets.`);
  }
  const title = `${gameName(game)} ${tag.version}`;
  const notes = rootPath("artifacts", `${game.id}-release-notes.md`);
  fs.mkdirSync(path.dirname(notes), { recursive: true });
  fs.writeFileSync(notes, releaseNotes(game, process.env.GITHUB_REF_NAME), "utf8");
  // A pre-release (0.2.0-beta.1) is marked as one and never as the latest.
  const prerelease = tag.version.includes("-") ? ["--prerelease", "--latest=false"] : [];
  console.log(
    await gh(["release", "create", process.env.GITHUB_REF_NAME, ...assets, "--repo", process.env.GITHUB_REPOSITORY, "--title", title, "--notes-file", notes, ...prerelease, "--verify-tag"]),
  );
}

// The notes of a game's release: the commits since the game's previous
// release that change the game, then those that change what it is built on
// (the core, its modules, its addons and the tools). The repository holds
// several games, so notes generated from every pull request would mix them.
function releaseNotes(game, tag) {
  const previous = git(["describe", "--tags", "--abbrev=0", "--match", `game/${game.id}/v*`, `${tag}^`], { optional: true });
  const range = previous ? `${previous.trim()}..${tag}` : tag;
  const commits = (paths) => git(["log", "--no-merges", "--format=- %s (%h)", range, "--", ...paths]).split(/\r?\n/).filter(Boolean);
  const own = commits([`games/${game.id}`]);
  const foundation = commits([
    "tiamat/core",
    ...game.modules.map((module) => `tiamat/modules/${module}`),
    ...game.addons.map((addon) => `addons/${addon}`),
    "tools",
    ".godot-version",
  ]).filter((line) => !own.includes(line));
  const lines = [`Changes since ${previous ? previous.trim() : "the start of the project"}.`, ""];
  lines.push(`## ${gameName(game)}`, "", ...(own.length > 0 ? own : ["- No change of its own."]), "");
  lines.push("## Tiamat foundation", "", ...(foundation.length > 0 ? foundation : ["- No change."]), "");
  return lines.join("\n");
}

// How often, and how long each time, the Web jobs try each download of the
// browser their smoke test drives: about four times what one takes.
const BROWSER_INSTALL_ATTEMPTS = 3;
const BROWSER_INSTALL_SECONDS = 180;
// Whether the downloaded Chromium starts, run in tools/web_smoke.
const BROWSER_LAUNCH_CHECK = "require('playwright').chromium.launch({ headless: true }).then((browser) => browser.close())";

// Runs `command` in `cwd` with the job's output, and stops it and what it
// started once it has run `seconds`: resolves to its exit code (1 once
// stopped) and whether it ran out of time.
function runWithin(command, args, seconds, cwd = rootPath()) {
  return new Promise((resolve) => {
    let timedOut = false;
    // Its own process group, so stopping it stops the processes it started.
    const child = spawn(command, args, { cwd, stdio: "inherit", detached: process.platform !== "win32" });
    const timer = setTimeout(() => {
      timedOut = true;
      try {
        if (process.platform === "win32") child.kill("SIGKILL");
        else process.kill(-child.pid, "SIGKILL");
      } catch {
        // It ended on its own meanwhile.
      }
    }, seconds * 1000);
    child.on("error", () => {
      clearTimeout(timer);
      resolve({ code: 1, timedOut });
    });
    child.on("close", (code) => {
      clearTimeout(timer);
      resolve({ code: timedOut || code === null ? 1 : code, timedOut });
    });
  });
}

// Runs a Playwright download (`args` after `playwright`) until it succeeds,
// stopping one that stalls, at most BROWSER_INSTALL_ATTEMPTS times.
async function playwrightDownload(what, args) {
  for (let attempt = 1; attempt <= BROWSER_INSTALL_ATTEMPTS; attempt += 1) {
    const { code, timedOut } = await runWithin("npm", ["exec", "--prefix", "tools/web_smoke", "--", "playwright", ...args], BROWSER_INSTALL_SECONDS);
    if (code === 0) return;
    console.log(`::warning::${what}, attempt ${attempt} of ${BROWSER_INSTALL_ATTEMPTS}, ${timedOut ? `stalled past ${BROWSER_INSTALL_SECONDS} s` : `failed with exit code ${code}`}.`);
  }
  fail(`Could not download ${what} in ${BROWSER_INSTALL_ATTEMPTS} attempts.`);
}

// Installs Playwright's Chromium for the Web smoke (tools/web_smoke). The
// runner's image already holds the system libraries it needs, so only the
// browser is downloaded; a browser that then does not start gets them too
// (`install-deps`, which also fetches fonts the smoke never draws from a
// package mirror that can crawl for minutes).
async function installBrowser() {
  await playwrightDownload("Chromium", ["install", "chromium"]);
  if ((await runWithin(process.execPath, ["-e", BROWSER_LAUNCH_CHECK], 60, rootPath("tools", "web_smoke"))).code === 0) return;
  console.log("::notice::Chromium does not start with the runner's libraries; installing its own.");
  await playwrightDownload("Chromium's system libraries", ["install-deps", "chromium"]);
}

const COMMANDS = {
  "engine-version": (values) => engineVersion({ latest: values.latest }),
  games: (values) => games({ changedFrom: values["changed-from"] }),
  scaffolds: (values) => scaffolds({ changedFrom: values["changed-from"] }),
  result: () => result(),
  release: (values) => release({ game: values.game }),
  "addon-issue": (values) => addonIssue({ updatesAvailable: values["updates-available"] === "true" }),
  "compat-summary": (values) => compatSummary({ baseline: values.baseline, version: values.version }),
  "append-summary": (values) => appendSummary(fs.readFileSync(path.resolve(values.file), "utf8")),
  "publish-release": (values) => publishRelease({ game: values.game }),
  "install-browser": () => installBrowser(),
  "soak-sweep": (values) => soakSweep({ game: values.game, scaffold: values.scaffold }),
};

module.exports = { releaseNotes, runWithin, selectGames, selectScaffolds, sweepFrames, sweepMinutes, sweepSeeds };

if (require.main === module) {
  main(async () => {
    const { values, positionals } = parseToolArgs({
      allowPositionals: true,
      options: {
        latest: { type: "boolean", default: false },
        game: { type: "string" },
        scaffold: { type: "string" },
        "changed-from": { type: "string" },
        "updates-available": { type: "string" },
        baseline: { type: "string" },
        version: { type: "string" },
        file: { type: "string" },
      },
    });
    const command = COMMANDS[positionals[0]];
    if (!command) {
      fail(`Usage: node tools/ci.js <${Object.keys(COMMANDS).join("|")}> [options]`);
    }
    await command(values);
  });
}
