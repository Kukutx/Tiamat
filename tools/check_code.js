#!/usr/bin/env node
// Guardrails on the GDScript of the foundation and of every game:
//   - a script stays short enough to read and review: at most MAX_LINES lines,
//     a test at most MAX_TEST_LINES;
//   - nothing the game ships loads a resource from user:// or saves one at
//     runtime: a resource file can carry a script, so a save, a profile or a
//     file someone drops into the player's data folder must never run as code.
//     A path held in a constant or variable of the same script counts,
//     wherever the call breaks its lines. Player data is JSON: ConfigFile,
//     str_to_var() and bytes_to_var_with_objects() parse Resource("path") and
//     Object(...) values, and get_var(true), JSON.to_native(..., true) and
//     base64_to_variant(..., true) build objects, so what the text names
//     loads and runs. Tests, which are not exported, may write fixture scenes;
//   - only InputLockService sets SceneTree.paused: a pause is a lock with a
//     reason, so one menu that closes never unpauses what another holds;
//   - a mode that takes a lock for itself (`InputLock.lock(reason, pause,
//     self)`) and reads input of its own asks InputLock.is_top(): it reads
//     its keys only while its lock is on top, so a menu opened over it (the
//     pause menu, as a gamepad goes away) keeps them;
//   - a press a stick can make (ui_left and the other directions, which the
//     left stick drives, or any action read with its key's repeats) is read
//     with ControlAction.is_press(): event.is_action_pressed() takes each
//     sample a flick of the stick sends past the deadzone as a press of its
//     own, so a cursor or an amount would run several steps a flick;
//   - every script has its .uid file beside it, and no .uid file outlives its
//     script: scenes and resources find a script by its uid, and the editor
//     writes a new one, which nobody commits, when it is missing;
//   - a list the player reads is joined with GameText.list(), whose separator
//     each language translates (Chinese reads "、"), not with ", " itself; a
//     prompt only a language model reads (MODEL_TEXT) stays English.
//   - a text written out in a script is filled with as many values as its
//     placeholders take (`"%s x%d" % [name, count]`, `tr("Day %d") % day`,
//     `GameEvents.toastf("Sold %s", [name])`, `set_prompt()` alike;
//     lib/format_text.js): Godot's % fails on another count, and only at
//     runtime, on the path that fills it.

const fs = require("node:fs");
const path = require("node:path");
const { stripComments } = require("./check_layers");
const { formatProblems } = require("./lib/format_text");

const ROOT = path.resolve(__dirname, "..");
const MAX_LINES = 500;
const MAX_TEST_LINES = 1000;
const PAUSE_OWNER = "tiamat/core/input/input_lock.gd";
// Scripts whose text only a language model reads, never the player.
const MODEL_TEXT = ["tiamat/modules/npc_ai/ai/npc_ai_prompt.gd"];
// A list joined with a comma or a semicolon of its own ('", ".join(parts)'),
// and a warning only the developer reads, whose call may break over lines.
const LIST_JOIN = /(["'])([,;])\s?\1\.join\s*\(/;
const DEVELOPER_TEXT = /\bpush_(?:warning|error)\s*\(/g;
// A note put in brackets of its own (" (%s)" % note).
const ASIDE = /(["']) ?\(%[sd]\)\1\s*%/;
// A lock taken, and a handler of input a node reads whatever has the focus.
const LOCK_CALL = /\bInputLock\.lock\s*\(/g;
const READS_INPUT = /^func\s+_(?:input|unhandled_input|unhandled_key_input|shortcut_input)\s*\(/m;
const ASKS_TOP = /\bis_top\s*\(/;
// A press read from an event where a stick can make it: a direction, or any
// action with its key's repeats (`event.is_action_pressed(action, true)`);
// not whether one is held (`Input.is_action_pressed()`). Matched across the
// lines a call breaks over.
const STICK_PRESS = /(?<!\bInput)\.is_action_pressed\s*\(\s*(?:&?(["'])ui_(?:left|right|up|down)\1|[^,()]+,\s*true\b)/g;

// A call that loads a resource from the path it is given.
const RESOURCE_LOAD = /(?:(?<![\w.])(?:preload|load)|\bResourceLoader\.(?:load|load_threaded_request|load_threaded_get))\s*\(/g;
// A name given a user:// path (const SAVES := "user://saves").
const USER_PATH_NAME = /\b(?:const|var)\s+(\w+)\b[^=\n]*:?=[^\n]*(?:["']user:\/\/|OS\.get_user_data_dir\(\))/g;
const USER_PATH = /["']user:\/\/|OS\.get_user_data_dir\(\)/;
const RESOURCE_SAVE = /\bResourceSaver\.save\s*\(/;
const OBJECT_PARSER = /\b(?:ConfigFile|str_to_var|bytes_to_var_with_objects)\b|\.get_var\s*\(\s*true\b|\b(?:to_native|base64_to_variant)\s*\([^)]*,\s*true\b/;
// A name given a scene tree (var tree := get_tree()).
const TREE_NAME = /\b(?:const|var)\s+(\w+)\b[^=\n]*:?=\s*(?:\w+\.)*(?:get_tree|get_main_loop)\(\)(?:\s+as\s+SceneTree)?\s*$/gm;
// SceneTree.paused set on any tree: get_tree(), a variable naming one, the
// main loop, set_pause() or set("paused", ...). A clock's own `paused` is not.
const PAUSE_WRITE = [
  /(?:\b\w*tree\w*(?:\(\))?|get_main_loop\(\)|SceneTree\))\.paused\s*=(?!=)/i,
  /\.set_pause\s*\(/,
  /\.set(?:_deferred)?\s*\(\s*&?["']paused["']/,
];

function walk(dir, extension, out = []) {
  if (!fs.existsSync(dir)) return out;
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    const full = path.join(dir, entry.name);
    // The links tools/link.js creates inside a game point back at the shared copy.
    if (entry.isSymbolicLink()) continue;
    if (entry.isDirectory()) walk(full, extension, out);
    else if (entry.name.endsWith(extension)) out.push(full);
  }
  return out;
}

// The files with `extension` the guardrails cover: the foundation's and each
// game's own.
function filesOf(root, extension) {
  const files = walk(path.join(root, "tiamat"), extension);
  const games = path.join(root, "games");
  if (fs.existsSync(games)) {
    for (const id of fs.readdirSync(games)) {
      files.push(...walk(path.join(games, id, "game"), extension), ...walk(path.join(games, id, "test"), extension));
    }
  }
  return files.map((file) => path.relative(root, file).split(path.sep).join("/")).sort();
}

// The scripts without a .uid file and the .uid files without a script.
function uidProblems(root, scripts) {
  const problems = [];
  for (const file of scripts) {
    if (!fs.existsSync(path.join(root, `${file}.uid`))) problems.push(`${file} has no ${path.basename(file)}.uid; import the project in Godot and commit the file it writes`);
  }
  for (const uid of filesOf(root, ".gd.uid")) {
    if (!fs.existsSync(path.join(root, uid.slice(0, -".uid".length)))) problems.push(`${uid} belongs to no script; delete it, or move it with its script`);
  }
  return problems;
}

function checkScript(file, source) {
  const problems = [];
  const lines = source.split("\n").length - (source.endsWith("\n") ? 1 : 0);
  const isTest = file.includes("/test/");
  const limit = isTest ? MAX_TEST_LINES : MAX_LINES;
  if (lines > limit) {
    problems.push(`${file} has ${lines} lines, more than ${limit}; split it by responsibility`);
  }
  for (const problem of formatProblems(source)) {
    problems.push(`${file}:${problem.line} fills "${problem.text}", whose placeholders take ${problem.takes} value(s), with ${problem.given}; Godot's % fails on another count`);
  }
  const code = stripComments(source);
  const treeNames = [...code.matchAll(TREE_NAME)].map((match) => match[1]);
  const pauseWrites = treeNames.length > 0 ? [...PAUSE_WRITE, new RegExp(`\\b(?:${treeNames.join("|")})\\.paused\\s*=(?!=)`)] : PAUSE_WRITE;
  if (!isTest) {
    for (const line of userResourceLoads(code)) problems.push(`${file}:${line} loads a resource from user://; read player data as JSON`);
    const lockLine = ownLockLine(code);
    if (lockLine > 0 && READS_INPUT.test(code) && !ASKS_TOP.test(code)) {
      problems.push(`${file}:${lockLine} takes a lock for itself and reads input, but never asks InputLock.is_top(self); read the keys only while the lock is on top, so a menu opened over it keeps them`);
    }
    for (const match of code.matchAll(STICK_PRESS)) {
      const line = code.slice(0, match.index).split("\n").length;
      problems.push(`${file}:${line} reads a press a stick can make with is_action_pressed(), which takes each sample of a flick past the deadzone as a press; read it with ControlAction.is_press(event, action, allow_echo)`);
    }
  }
  const developerLines = isTest || MODEL_TEXT.includes(file) ? new Set() : developerTextLines(code);
  code.split("\n").forEach((line, index) => {
    const at = `${file}:${index + 1}`;
    const playerText = !isTest && !MODEL_TEXT.includes(file) && !developerLines.has(index + 1);
    if (!isTest && RESOURCE_SAVE.test(line)) problems.push(`${at} saves a resource at runtime; write player data as JSON`);
    if (!isTest && OBJECT_PARSER.test(line)) problems.push(`${at} parses text that can name resources and objects; read player data as JSON`);
    if (pauseWrites.some((pattern) => pattern.test(line)) && file !== PAUSE_OWNER) problems.push(`${at} sets SceneTree.paused; take a lock with InputLock.lock(reason, true) instead`);
    const join = playerText ? LIST_JOIN.exec(line) : null;
    if (join) {
      const [separator, helper] = join[2] === "," ? [", ", "list"] : ["; ", "clauses"];
      problems.push(`${at} joins a list with "${separator}"; join what the player reads with GameText.${helper}(parts), whose separator each language translates`);
    }
    if (playerText && ASIDE.test(line)) {
      problems.push(`${at} puts a note in brackets of its own; follow the text with GameText.aside(note), whose brackets each language translates`);
    }
  });
  return problems;
}

// The lines (from 1) of `code` that a warning only the developer reads takes
// up, from its push_warning() or push_error() through its closing bracket.
function developerTextLines(code) {
  const lines = new Set();
  for (const match of code.matchAll(DEVELOPER_TEXT)) {
    let depth = 0;
    let quote = "";
    let end = code.length;
    for (let i = match.index + match[0].length - 1; i < code.length; i++) {
      const char = code[i];
      if (quote) {
        if (char === "\\") i++;
        else if (char === quote) quote = "";
      } else if (char === '"' || char === "'") {
        quote = char;
      } else if (char === "(") {
        depth++;
      } else if (char === ")" && --depth === 0) {
        end = i;
        break;
      }
    }
    const first = code.slice(0, match.index).split("\n").length;
    const last = code.slice(0, end).split("\n").length;
    for (let line = first; line <= last; line++) lines.add(line);
  }
  return lines;
}

// The lines of `code` where a resource load is given a user:// path: written
// out, or through a name the script gave one.
function userResourceLoads(code) {
  const names = [...code.matchAll(USER_PATH_NAME)].map((match) => match[1]);
  const named = names.length > 0 ? new RegExp(`\\b(?:${names.join("|")})\\b`) : null;
  const lines = [];
  for (const match of code.matchAll(RESOURCE_LOAD)) {
    const argument = balancedArgument(code, match.index + match[0].length);
    if (USER_PATH.test(argument) || (named && named.test(argument))) {
      lines.push(code.slice(0, match.index).split("\n").length);
    }
  }
  return lines;
}

// The line of the first lock the script takes with itself as the owner
// (`InputLock.lock(reason, pause, self)`), or 0.
function ownLockLine(code) {
  for (const match of code.matchAll(LOCK_CALL)) {
    if (/,\s*self\s*,?\s*$/.test(balancedArgument(code, match.index + match[0].length))) {
      return code.slice(0, match.index).split("\n").length;
    }
  }
  return 0;
}

// The text between the parenthesis just before `start` and the one that
// closes it, across lines.
function balancedArgument(code, start) {
  let depth = 1;
  for (let index = start; index < code.length; index += 1) {
    const char = code[index];
    if (char === "(") depth += 1;
    else if (char === ")" && --depth === 0) return code.slice(start, index);
  }
  return code.slice(start);
}

function checkCode(root = ROOT) {
  const scripts = filesOf(root, ".gd");
  const problems = [];
  for (const file of scripts) {
    problems.push(...checkScript(file, fs.readFileSync(path.join(root, file), "utf8")));
  }
  problems.push(...uidProblems(root, scripts));
  return problems;
}

function runCli() {
  const problems = checkCode();
  if (problems.length > 0) {
    for (const problem of problems) console.error(`ERROR: ${problem}`);
    console.error(`Code guardrails failed with ${problems.length} problem(s). See tools/check_code.js.`);
    return 1;
  }
  console.log("Code guardrails OK.");
  return 0;
}

module.exports = { checkCode, checkScript, MAX_LINES, MAX_TEST_LINES, runCli };

if (require.main === module) {
  process.exitCode = runCli();
}
