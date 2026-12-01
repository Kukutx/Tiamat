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
//     runtime, on the path that fills it;
//   - a label or a button that cuts its text at its edge (clip_text) ends
//     it with an ellipsis there (text_overrun_behavior), in a script as in a
//     scene (checkScene()), so the player sees the text goes on rather than
//     read half a word as the whole;
//   - a scene's label whose text names a control by its action in braces
//     ("Hold {jump} to leap higher.") is a ControlsLabel, which fills the
//     braces with the control the player uses (an instance of another scene,
//     through the script of that scene's root); any other node shows them as
//     they are.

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
// Matched across the lines an expression breaks over.
const LIST_JOIN = /(["'])([,;])\s?\1\s*\.join\s*\(/g;
const DEVELOPER_TEXT = /\bpush_(?:warning|error)\s*\(/g;
// A note put in brackets of its own (" (%s)" % note).
const ASIDE = /(["']) ?\(%[sd]\)\1\s*%/g;
// A control named by its action in braces, as InputPrompts.name_controls()
// reads it, and the label that names it so in a scene.
const CONTROL_NAME = /\{([a-z0-9_]+)\}/;
const CONTROLS_LABEL_PATH = "res://tiamat/core/ui/controls_label.gd";
const CONTROLS_LABEL = /\/controls_label\.gd$/;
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
// A label or button set to cut its text: `label.clip_text = true`, or its own.
const CLIP_TEXT = /(?<![\w.])(?:([A-Za-z_]\w*(?:\.\w+)*)\.)?clip_text\s*=\s*true\b/g;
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
  if (!isTest && !MODEL_TEXT.includes(file)) {
    const developerLines = developerTextLines(code);
    const playerMatches = (pattern) => [...code.matchAll(pattern)]
      .map((match) => ({ match, line: code.slice(0, match.index).split("\n").length }))
      .filter(({ line }) => !developerLines.has(line));
    for (const { match, line } of playerMatches(LIST_JOIN)) {
      const [separator, helper] = match[2] === "," ? [", ", "list"] : ["; ", "clauses"];
      problems.push(`${file}:${line} joins a list with "${separator}"; join what the player reads with GameText.${helper}(parts), whose separator each language translates`);
    }
    for (const { line } of playerMatches(ASIDE)) {
      problems.push(`${file}:${line} puts a note in brackets of its own; follow the text with GameText.aside(note), whose brackets each language translates`);
    }
    for (const match of code.matchAll(CLIP_TEXT)) {
      // `self.` names the script's own object, as no receiver does.
      const owner = match[1] && match[1] !== "self" ? `${escapeRegExp(match[1])}\\.` : "(?:self\\.)?";
      if (new RegExp(`(?<![\\w.])${owner}text_overrun_behavior\\s*=`).test(code)) continue;
      const line = code.slice(0, match.index).split("\n").length;
      const target = match[1] ? `${match[1]}.` : "";
      problems.push(`${file}:${line} cuts ${match[1] ? `the text of ${match[1]}` : "its own text"} at the edge with no ellipsis; set ${target}text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS too, so the player sees it goes on`);
    }
  }
  code.split("\n").forEach((line, index) => {
    const at = `${file}:${index + 1}`;
    if (!isTest && RESOURCE_SAVE.test(line)) problems.push(`${at} saves a resource at runtime; write player data as JSON`);
    if (!isTest && OBJECT_PARSER.test(line)) problems.push(`${at} parses text that can name resources and objects; read player data as JSON`);
    if (pauseWrites.some((pattern) => pattern.test(line)) && file !== PAUSE_OWNER) problems.push(`${at} sets SceneTree.paused; take a lock with InputLock.lock(reason, true) instead`);
  });
  return problems;
}

// The nodes of the scene `text` (the file `file`) that cut their text
// (clip_text) with no ellipsis at the cut (text_overrun_behavior), and those
// whose text names a control in braces that no ControlsLabel fills; a test's
// fixture scene does as it likes. An instance of another scene runs the
// script of that scene's root unless it sets its own: `rootScriptOf(path)`
// names it for the scene at res:// `path` (null for none, undefined when the
// scene cannot be read, which leaves the node unchecked). A node of an
// instance it edits (no type of its own) keeps a script this scene cannot see.
function checkScene(file, text, rootScriptOf = () => undefined) {
  const problems = [];
  if (file.includes("/test/")) return problems;
  const scripts = new Map();
  let node = null;
  let inText = false;
  const close = () => {
    if (!node) return;
    if (node.clips && !node.trims) {
      problems.push(`${file}:${node.line} cuts the text of node ${node.name} (clip_text) with no ellipsis; set its Text Overrun Behavior to Trim Ellipsis too, so the player sees it goes on`);
    }
    const script = node.script !== undefined ? node.script && scripts.get(node.script) : node.instance !== undefined ? rootScriptOf(scripts.get(node.instance)) : node.typed ? null : undefined;
    if (node.control && script !== undefined && !CONTROLS_LABEL.test(script ?? "")) {
      problems.push(`${file}:${node.line} names {${node.control}} in braces in the text of node ${node.name}, which only a ControlsLabel (${CONTROLS_LABEL_PATH}) fills with the player's control; give the node that script, or the player reads the braces`);
    }
  };
  text.replace(/\r\n/g, "\n").split("\n").forEach((line, index) => {
    if (inText) {
      node.control ??= CONTROL_NAME.exec(line)?.[1];
      inText = !closesString(line);
      return;
    }
    if (line.startsWith("[")) {
      close();
      const resource = /^\[ext_resource\b/.test(line) ? { path: /\bpath="([^"]*)"/.exec(line), id: /\bid="([^"]*)"/.exec(line) } : null;
      if (resource?.path && resource.id) scripts.set(resource.id[1], resource.path[1]);
      const name = /^\[node name="([^"]*)"/.exec(line);
      node = name ? { name: name[1], line: index + 1, clips: false, trims: false, instance: /\binstance=ExtResource\("([^"]*)"\)/.exec(line)?.[1], typed: /\btype="/.test(line) } : null;
    } else if (node) {
      if (line === "clip_text = true") node.clips = true;
      if (line.startsWith("text_overrun_behavior = ")) node.trims = true;
      // A script of its own, or none (`script = null` takes away an instance's).
      const script = /^script = (?:ExtResource\("([^"]*)"\)|null$)/.exec(line);
      if (script) node.script = script[1] ?? null;
      if (line.startsWith('text = "')) {
        node.control = CONTROL_NAME.exec(line)?.[1];
        inText = !closesString(line.slice('text = "'.length));
      }
    }
  });
  close();
  return problems;
}

// The root of the scene `text`, as res:// paths: the script it sets
// (`script`: undefined when it sets none, null when it takes its instance's
// away with `script = null`) and the scene it instances (`instance`), whose
// root's script it runs unless it sets one.
function sceneRoot(text) {
  const resources = new Map();
  let root = null;
  for (const line of text.replace(/\r\n/g, "\n").split("\n")) {
    if (root !== null && line.startsWith("[")) break;
    const resource = /^\[ext_resource\b/.test(line) ? [/\bpath="([^"]*)"/.exec(line), /\bid="([^"]*)"/.exec(line)] : null;
    if (resource?.[0] && resource[1]) resources.set(resource[1][1], resource[0][1]);
    if (/^\[node\b/.test(line) && !/\bparent="/.test(line)) {
      const instance = /\binstance=ExtResource\("([^"]*)"\)/.exec(line)?.[1];
      root = { script: undefined, instance: instance === undefined ? null : resources.get(instance) ?? null };
    }
    const script = root !== null ? /^script = (?:ExtResource\("([^"]*)"\)|null$)/.exec(line) : null;
    if (script) root.script = script[1] === undefined ? null : resources.get(script[1]) ?? null;
  }
  return root;
}

// `rootScriptOf` for the scenes of the project the scene `file` is in, read
// under `root`: a res:// path in tiamat/ is the foundation's, any other the
// project's (a game's folder, or a template's, above its game/ folder). An
// instance of an instance runs the innermost script set. Only a .tscn file
// inside `root`, its links followed, is read (a link in the repository to a
// scene outside it is outside); any other, or one that cannot be read, is
// unknown.
function rootScriptsFor(root, file) {
  const project = file.includes("/game/") ? file.slice(0, file.indexOf("/game/")) : null;
  const local = (resPath) => {
    if (!resPath?.startsWith("res://")) return null;
    const rest = resPath.slice("res://".length);
    return rest.startsWith("tiamat/") ? rest : project === null ? null : `${project}/${rest}`;
  };
  const top = realPath(root);
  return function rootScriptOf(resPath, depth = 0) {
    const scene = local(resPath);
    const full = scene === null || top === null ? null : realPath(path.resolve(top, scene));
    if (full === null || depth > 8 || !full.startsWith(top + path.sep) || path.extname(full) !== ".tscn") return undefined;
    let text;
    try {
      text = fs.readFileSync(full, "utf8");
    } catch {
      return undefined;
    }
    const found = sceneRoot(text);
    if (found === null) return undefined;
    if (found.script !== undefined) return found.script;
    return found.instance === null ? null : rootScriptOf(found.instance, depth + 1);
  };
}

// The path `file` names, its links followed, or null where none is.
function realPath(file) {
  try {
    return fs.realpathSync(file);
  } catch {
    return null;
  }
}

// Whether a line of a scene's string, after its opening quote, ends the
// string: it ends in a quote no backslash escapes (a string that runs over
// lines keeps its newlines).
function closesString(line) {
  const quote = /(\\*)"$/.exec(line);
  return quote !== null && quote[1].length % 2 === 0;
}

function escapeRegExp(text) {
  return text.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
}

// The lines (from 1) of `code` that a warning only the developer reads takes
// up, from its push_warning() or push_error() through its closing bracket.
// Both are found in the code with its strings blanked, so a string that names
// a call or holds a bracket neither opens nor closes one.
function developerTextLines(code) {
  const lines = new Set();
  const blank = blankStrings(code);
  for (const match of blank.matchAll(DEVELOPER_TEXT)) {
    let depth = 0;
    let end = blank.length;
    for (let i = match.index + match[0].length - 1; i < blank.length; i++) {
      if (blank[i] === "(") depth++;
      else if (blank[i] === ")" && --depth === 0) {
        end = i;
        break;
      }
    }
    const first = blank.slice(0, match.index).split("\n").length;
    const last = blank.slice(0, end).split("\n").length;
    for (let line = first; line <= last; line++) lines.add(line);
  }
  return lines;
}

// `code` with what its strings hold blanked to spaces, their quotes, its line
// breaks and its offsets kept.
function blankStrings(code) {
  let out = "";
  let i = 0;
  while (i < code.length) {
    const char = code[i];
    if (char !== '"' && char !== "'") {
      out += char;
      i++;
      continue;
    }
    const quote = code.startsWith(char.repeat(3), i) ? char.repeat(3) : char;
    out += quote;
    i += quote.length;
    while (i < code.length && !code.startsWith(quote, i)) {
      const step = code[i] === "\\" ? 2 : 1;
      for (const held of code.slice(i, i + step)) out += held === "\n" ? "\n" : " ";
      i += step;
    }
    out += code.slice(i, i + quote.length);
    i += quote.length;
  }
  return out;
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
  for (const file of filesOf(root, ".tscn")) {
    problems.push(...checkScene(file, fs.readFileSync(path.join(root, file), "utf8"), rootScriptsFor(root, file)));
  }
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

module.exports = { checkCode, checkScene, checkScript, MAX_LINES, MAX_TEST_LINES, runCli };

if (require.main === module) {
  process.exitCode = runCli();
}
