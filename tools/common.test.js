const assert = require("node:assert/strict");
const test = require("node:test");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const { spawnSync } = require("node:child_process");
const { ToolError, ToolHelp, engineErrorLines, engineWarningLines, godotUserDataDir, parseToolArgs, quietAddonUpdateChecks, run, runGodotStep, tempFile, toolDescription } = require("./lib/common");

test("engine errors fail a step, GUT's online version check does not", () => {
  const output = [
    "ERROR: Failed loading resource: res://game/missing.tscn.",
    "SCRIPT ERROR: Parse Error: Could not find base class \"Missing\".",
    "ERROR: [GUT] Could not get version info, response code:  403 (API rate limit exceeded)",
    "ERROR: [GUT] An error occurred requesting version data:  31.",
    "WARNING: only a warning",
  ].join("\n");
  assert.deepEqual(engineErrorLines(output), [
    "ERROR: Failed loading resource: res://game/missing.tscn.",
    "SCRIPT ERROR: Parse Error: Could not find base class \"Missing\".",
  ]);
});

test("a step that plays the game fails on a warning, the engine's or the game's, and a unit test run does not", { skip: process.platform === "win32" }, async () => {
  const output = [
    "WARNING: Vector2 cannot be normalized, the elements must be finite. Making (0, 0) as a fallback.",
    "     at: normalize (core/math/vector2.cpp:55)",
    "[GUT WARNING]: Test script has 2 unfreed children.",
    "WARNING: GameProfile: could not write 'user://profile.json.tmp' (31)",
  ].join("\n");
  assert.deepEqual(engineWarningLines(output), [
    "WARNING: Vector2 cannot be normalized, the elements must be finite. Making (0, 0) as a fallback.",
    "WARNING: GameProfile: could not write 'user://profile.json.tmp' (31)",
  ]);
  const scratch = fs.mkdtempSync(path.join(os.tmpdir(), "tiamat-warning-"));
  const log = console.log;
  console.log = () => {};
  try {
    // A stand-in for Godot whose run warns once.
    const godot = path.join(scratch, "godot.sh");
    fs.writeFileSync(godot, "#!/bin/sh\necho 'WARNING: something played wrong'\nexit 0\n");
    fs.chmodSync(godot, 0o755);
    await assert.rejects(runGodotStep(godot, "probe: runtime", ["-s"], { quiet: true, failOnWarnings: true }), /probe: runtime emitted 1 Godot warning line\(s\), the first: WARNING: something played wrong/);
    const result = await runGodotStep(godot, "probe: GUT", ["-s"], { quiet: true });
    assert.equal(result.code, 0, "a run that expects warnings keeps them");
    // Godot warns and errs on stderr while a line of stdout is not ended.
    const torn = (name, steps) => {
      const script = path.join(scratch, name);
      fs.writeFileSync(script, `#!/bin/sh\n${steps.join("\nsleep 0.2\n")}\nexit 0\n`);
      fs.chmodSync(script, 0o755);
      return script;
    };
    const warns = torn("warns.sh", ["printf 'loading'", "echo 'WARNING: told mid-line' >&2", "echo ' done'"]);
    await assert.rejects(runGodotStep(warns, "probe: torn", ["-s"], { quiet: true, failOnWarnings: true }), /probe: torn emitted 1 Godot warning line\(s\), the first: WARNING: told mid-line/);
    const errs = torn("errs.sh", ["printf 'saving'", "echo 'ERROR: failed mid-line' >&2", "printf ' unended'"]);
    const output = (await run(errs, [], { quiet: true })).output;
    assert.deepEqual(engineErrorLines(output), ["ERROR: failed mid-line"], "an error on stderr starts its line however stdout stands");
    assert.ok(output.endsWith("saving unended\n"), "each stream's lines stay whole, the last one ended");
  } finally {
    console.log = log;
    fs.rmSync(scratch, { recursive: true, force: true });
  }
});

test("the runner keeps a long line whole however many chunks it comes in, ended or not", { skip: process.platform === "win32" }, async () => {
  const scratch = fs.mkdtempSync(path.join(os.tmpdir(), "tiamat-long-line-"));
  try {
    // A line of a million characters in many chunks, an error on stderr
    // before it ends, then half a million more that never end.
    const godot = path.join(scratch, "long.sh");
    fs.writeFileSync(godot, "#!/bin/sh\nhead -c 1000000 /dev/zero | tr '\\0' a\nsleep 0.2\necho 'ERROR: told mid-line' >&2\nsleep 0.2\necho\nhead -c 500000 /dev/zero | tr '\\0' b\nexit 0\n");
    fs.chmodSync(godot, 0o755);
    const { output } = await run(godot, [], { quiet: true });
    assert.deepEqual(engineErrorLines(output), ["ERROR: told mid-line"], "the error starts its own line");
    const lines = output.split("\n");
    assert.ok(lines.includes("a".repeat(1000000)), "the long line that ended comes whole");
    assert.ok(lines.includes("b".repeat(500000)), "and the one that never ended");
    assert.ok(output.endsWith("\n"), "ended at the close");
    assert.equal(output.length, 1000000 + 500000 + "ERROR: told mid-line".length + 3, "nothing lost or repeated");
  } finally {
    fs.rmSync(scratch, { recursive: true, force: true });
  }
});

test("a Godot step tells the project's addons not to ask the network for updates", { skip: process.platform !== "linux" }, () => {
  const scratch = fs.mkdtempSync(path.join(os.tmpdir(), "tiamat-gut-check-"));
  const before = process.env.XDG_DATA_HOME;
  process.env.XDG_DATA_HOME = path.join(scratch, "data");
  try {
    const project = path.join(scratch, "probe");
    fs.mkdirSync(path.join(project, "addons", "gut"), { recursive: true });
    fs.writeFileSync(path.join(project, "addons", "gut", "versions.json"), JSON.stringify({ releases: { "9.7.1": { godot_min: "4.7.0", godot_max: "4.7.99" } } }));
    fs.writeFileSync(path.join(project, "project.godot"), '[application]\n\nconfig/name="Probe: Game"\n');
    const cache = path.join(godotUserDataDir("Probe: Game"), "gut_temp_directory", "versions.json");
    assert.equal(cache, path.join(scratch, "data", "godot", "app_userdata", "Probe_ Game", "gut_temp_directory", "versions.json"));
    quietAddonUpdateChecks(project);
    const marked = JSON.parse(fs.readFileSync(cache, "utf8"));
    assert.ok(marked.releases["9.7.1"], "the versions GUT ships");
    assert.ok(Math.abs(marked.fetch_timestamp - Date.now() / 1000) < 60, "checked now");
    fs.writeFileSync(cache, JSON.stringify({ fetch_timestamp: marked.fetch_timestamp, releases: {} }));
    quietAddonUpdateChecks(project);
    assert.deepEqual(JSON.parse(fs.readFileSync(cache, "utf8")).releases, {}, "a fresh mark stays, a real fetch's included");
    fs.mkdirSync(path.join(project, "addons", "dialogue_manager"), { recursive: true });
    fs.writeFileSync(path.join(project, "addons", "dialogue_manager", "plugin.cfg"), "[plugin]\n");
    const dialogue = path.join(godotUserDataDir("Probe: Game"), "dialogue_manager_user_config.json");
    fs.writeFileSync(dialogue, JSON.stringify({ recent_files: ["res://a.dialogue"] }));
    quietAddonUpdateChecks(project);
    assert.deepEqual(JSON.parse(fs.readFileSync(dialogue, "utf8")), { recent_files: ["res://a.dialogue"], check_for_updates: false }, "Dialogue Manager's check is off, its other settings stay");
    fs.rmSync(path.join(project, "addons"), { recursive: true });
    fs.rmSync(cache);
    fs.rmSync(dialogue);
    quietAddonUpdateChecks(project);
    assert.equal(fs.existsSync(cache), false, "a project without GUT is left alone");
    assert.equal(fs.existsSync(dialogue), false, "and one without Dialogue Manager");
  } finally {
    if (before === undefined) delete process.env.XDG_DATA_HOME;
    else process.env.XDG_DATA_HOME = before;
    fs.rmSync(scratch, { recursive: true, force: true });
  }
});

test("a Godot step a signal stops says so, and a step safe to repeat runs once more", { skip: process.platform === "win32" }, async () => {
  const scratch = fs.mkdtempSync(path.join(os.tmpdir(), "tiamat-signal-"));
  const log = console.log;
  console.log = () => {};
  try {
    // A stand-in for Godot that crashes on its first run and works after.
    const marker = path.join(scratch, "ran-once");
    const godot = path.join(scratch, "godot.sh");
    fs.writeFileSync(godot, `#!/bin/sh\nif [ -e "${marker}" ]; then echo imported; exit 0; fi\ntouch "${marker}"\nkill -SEGV $$\n`);
    fs.chmodSync(godot, 0o755);
    await assert.rejects(runGodotStep(godot, "probe: import", ["--import"], { quiet: true }), /probe: import was stopped by SIGSEGV/);
    fs.rmSync(marker);
    const result = await runGodotStep(godot, "probe: import", ["--import"], { quiet: true, retryAfterSignal: true });
    assert.equal(result.code, 0);
    assert.match(result.output, /imported/);
  } finally {
    console.log = log;
    fs.rmSync(scratch, { recursive: true, force: true });
  }
});

test("a tool reads its options, says what it does with --help and names a wrong option in one line", () => {
  const scratch = fs.mkdtempSync(path.join(os.tmpdir(), "tiamat-tool-args-"));
  try {
    const file = path.join(scratch, "tool.js");
    fs.writeFileSync(file, [
      "#!/usr/bin/env node",
      "const fs = require(\"node:fs\");",
      "const {",
      "  fail,",
      "} = require(\"./lib/common\");",
      "",
      "// Does one thing well.",
      "//",
      "//   node tools/tool.js --game <id>",
      "const LATER = 1; // not part of the description",
      "",
    ].join("\n"));
    const options = { game: { type: "string", multiple: true }, check: { type: "boolean", default: false } };

    const { values } = parseToolArgs({ options, file, args: ["--game", "farm1", "--game", "mfarm", "--check"] });
    assert.deepEqual({ ...values }, { game: ["farm1", "mfarm"], check: true });

    for (const args of [["--help"], ["-h"]]) {
      assert.throws(() => parseToolArgs({ options, file, args }), (error) => {
        assert.ok(error instanceof ToolHelp);
        assert.equal(error.message, [
          "Does one thing well.",
          "",
          "  node tools/tool.js --game <id>",
          "",
          "Options:",
          "  --game <game> (repeatable)",
          "  --check",
          "  -h, --help",
        ].join("\n"));
        return true;
      });
    }

    const wrong = [
      [["--bogus"], "Unknown option '--bogus'. Run with --help to list the options."],
      [["--game"], "Option '--game <value>' argument missing. Run with --help to list the options."],
      [["extra"], "Unexpected argument 'extra'. Run with --help to list the options."],
    ];
    for (const [args, message] of wrong) {
      assert.throws(() => parseToolArgs({ options, file, args }), (error) => {
        assert.ok(error instanceof ToolError && !(error instanceof ToolHelp));
        assert.equal(error.message, message);
        return true;
      });
    }
  } finally {
    fs.rmSync(scratch, { recursive: true, force: true });
  }
});

test("every tool says what it does with --help, and does nothing else", () => {
  const tools = fs.readdirSync(__dirname).filter((entry) => entry.endsWith(".js") && !entry.endsWith(".test.js"));
  let checked = 0;
  for (const name of tools) {
    const file = path.join(__dirname, name);
    const source = fs.readFileSync(file, "utf8");
    if (!source.includes("require.main === module")) continue;
    assert.ok(!/\bparseArgs\(/.test(source), `tools/${name} reads its options with util.parseArgs; use parseToolArgs so --help and wrong options work alike.`);
    if (!source.includes("parseToolArgs(")) continue;
    const description = toolDescription(file);
    assert.ok(description.length > 0, `tools/${name} has no opening comment for --help to show.`);
    // A tool that did its work as well would print more than its help, or fail.
    const result = spawnSync(process.execPath, [file, "--help"], { encoding: "utf8", timeout: 30_000 });
    assert.equal(result.status, 0, `node tools/${name} --help: ${result.stderr}`);
    assert.equal(result.stderr, "", `node tools/${name} --help wrote to the error stream`);
    assert.ok(result.stdout.startsWith(`${description}\n\nOptions:\n`), `node tools/${name} --help printed more than its help:\n${result.stdout}`);
    assert.match(result.stdout, /\nOptions:\n(?: {2}.+\n)+$/, `node tools/${name} --help printed more than its help:\n${result.stdout}`);
    checked += 1;
  }
  assert.ok(checked >= 15, `only ${checked} tools were checked`);
});

test("a temporary path is this run's own and lies where nobody else can write", () => {
  const first = tempFile("tiamat-probe");
  const second = tempFile("tiamat-probe");
  assert.notEqual(first, second);
  assert.ok(!fs.existsSync(first), "the caller makes it");
  const root = path.dirname(first);
  assert.equal(path.dirname(second), root);
  if (process.platform !== "win32") assert.equal(fs.statSync(root).mode & 0o077, 0, "closed to others");
});
