#!/usr/bin/env node
// Creates a new game in this repository on the Tiamat foundation:
//
//   node tools/new_game.js --id <id> --name "<Game Name>" [--description "<One line>"]
//     [--modules <module>[,<module>...]] [--starter <starter>]
//   node tools/new_game.js --starters
//
// It copies tiamat/templates/new_game into games/<id>/: a project.godot with
// the core autoloads and the core and game translation catalogs, an export
// preset for every target (tools/lib/targets.js), a game definition, the
// game's own empty GameSetup module (game/game_setup.gd), a player and HUD,
// two locations joined by portals, a first hint and achievement with the
// triggers that show and unlock them, a unit test, a new-game smoke script
// and a random-play soak (a third of a minute of play at random).
// It names the project, its log, its catalog and its description (the title
// screen's line under the name, with its catalog entry, which keeps the
// English text until it is translated), writes games/<id>/game.json with the
// modules of --modules and every module they require (none without it), and
// links the foundation in, which also writes where each preset exports to and
// the game's application id.
// A starter (tiamat/templates/starters/<starter>/) begins the game in another
// genre: its files take the place of the template's (a side view's player and
// rooms for `platformer`; a player who fights and a slime for `action`; a war
// table that plays a grid battle for `tactics`, and one that plays a command
// battle for `rts`; a field to till, sow, water and harvest for `farm`; runs
// into a cave for `roguelite`; a villager and a chain of quests for
// `village`), and the modules its starter.json lists join the game's. A starter keeps the
// template's names (locations, spawn points, portals, the bed), so the
// template's tests and smoke play it as they are. A starter can begin from
// another (`"extends": "<starter>"` in its starter.json): that one's files
// and modules come first, then its own over them, so `roguelite` keeps the
// player and the slime of `action` and adds a run into a cave. Every content
// file of the template and the starters that the game's content packs do not
// list yet joins the pack whose folder holds it (as `node tools/add_content.js
// --missing` does), so a starter adds content to the one it begins from
// without a content pack of its own: `roguelite` leaves `action`'s as it is.
// --starters lists each starter with what it begins and the modules it adds.
// Enable a module later by listing it (and the modules it requires) in
// game.json, then run node tools/link.js: it links the module and registers
// its autoloads and catalogs in project.godot, and the module installs itself
// (its GameModule class).
const fs = require("node:fs");
const path = require("node:path");
const { fail, main, parseToolArgs, rootPath } = require("./lib/common");
const { GAME_ID_RE, GAMES_ROOT, readFoundation } = require("./lib/games");
const { addContent } = require("./add_content");
const { linkGame } = require("./link");

const TEMPLATE = rootPath("tiamat", "templates", "new_game");
const STARTERS = rootPath("tiamat", "templates", "starters");
// The file of a starter that describes it, which the game does not get.
const STARTER_MANIFEST = "starter.json";
// The template's description, in its project.godot and its catalog.
const TEMPLATE_DESCRIPTION = "New game on Tiamat";

function copyTree(from, to, skip = new Set()) {
  fs.mkdirSync(to, { recursive: true });
  for (const entry of fs.readdirSync(from, { withFileTypes: true })) {
    if (skip.has(entry.name)) continue;
    const source = path.join(from, entry.name);
    const target = path.join(to, entry.name);
    if (entry.isDirectory()) copyTree(source, target);
    else fs.copyFileSync(source, target);
  }
}

// The starters a new game can begin from: the directories of
// tiamat/templates/starters/ (or of `directory`), in the order of their names.
function listStarters(directory = STARTERS) {
  if (!fs.existsSync(directory)) return [];
  return fs
    .readdirSync(directory, { withFileTypes: true })
    .filter((entry) => entry.isDirectory())
    .map((entry) => entry.name)
    .sort();
}

// Each starter as --starters lists it: its name, then what it begins and the
// modules it adds with those they require.
function describeStarters() {
  const foundation = readFoundation();
  return listStarters().map((name) => {
    const starter = readStarter(name);
    const modules = withRequirements(starter.modules, foundation);
    const base = starter.bases.length > 0 ? `, on ${[...starter.bases].reverse().join(" on ")}` : "";
    return `${name.padEnd(12)} ${starter.description} (modules: ${modules.join(", ") || "none"}${base})`;
  });
}

// The starter `name` of tiamat/templates/starters/ (or of `directory`): its
// directory, the modules it needs with those of the starters it begins from,
// and that chain of starters' directories, the first one first (`chain`,
// ending with its own), which a game copies in order.
function readStarter(name, directory = STARTERS, by = []) {
  const starters = listStarters(directory);
  if (!starters.includes(name)) {
    const from = by.length > 0 ? `Starter '${by[by.length - 1]}' extends unknown starter '${name}'` : `Unknown starter '${name}'`;
    fail(`${from}. The starters: ${starters.join(", ") || "none"} (--starters says what each begins).`);
  }
  if (by.includes(name)) fail(`Starters extend each other in a circle: ${[...by, name].join(" -> ")}.`);
  const root = path.join(directory, name);
  const manifest = JSON.parse(fs.readFileSync(path.join(root, STARTER_MANIFEST), "utf8"));
  const base = manifest.extends ? readStarter(manifest.extends, directory, [...by, name]) : null;
  return {
    name,
    root,
    modules: [...(base ? base.modules : []), ...(manifest.modules || [])],
    description: manifest.description || "",
    bases: base ? [...base.bases, base.name] : [],
    chain: [...(base ? base.chain : []), root],
  };
}

function setValue(text, key, value) {
  const pattern = new RegExp(`^${key}=.*$`, "m");
  if (!pattern.test(text)) fail(`The template project.godot has no ${key}.`);
  return text.replace(pattern, `${key}=${JSON.stringify(value)}`);
}

function rewrite(file, edit) {
  fs.writeFileSync(file, edit(fs.readFileSync(file, "utf8")), "utf8");
}

// The modules `requested` names with every module they require, directly or
// not, in the order of their ids, as a game.json lists them.
function withRequirements(requested, foundation) {
  const modules = new Set();
  const visit = (name, by) => {
    if (!foundation.modules[name]) {
      if (by) fail(`Module ${by} requires ${name}, which tiamat/tiamat.json does not declare.`);
      fail(`Unknown module '${name}'. The modules: ${Object.keys(foundation.modules).sort().join(", ")}.`);
    }
    if (modules.has(name)) return;
    modules.add(name);
    for (const required of foundation.modules[name].requires || []) visit(required, name);
  };
  for (const name of requested) visit(name);
  return [...modules].sort();
}

// Creates the game in games/<id>/, or in `out` for a throwaway check, with
// `modules` and the modules they require, from `starter` when one is named,
// and returns it in the shape of a loaded game.
function createGame({ id, name, description, modules: requested = [], starter: starterName, out }) {
  if (!GAME_ID_RE.test(String(id || ""))) fail(`Invalid game id '${id}': use lowercase letters, digits and hyphens.`);
  if (!name || !String(name).trim()) fail("A game needs a --name.");
  if (description !== undefined && (!String(description).trim() || /["\\\r\n]/.test(description))) {
    fail("A --description is one line of text without quotes or backslashes.");
  }
  const foundation = readFoundation();
  const starter = starterName ? readStarter(starterName) : null;
  const modules = withRequirements([...requested, ...(starter ? starter.modules : [])], foundation);
  const root = out ? path.resolve(out) : path.join(GAMES_ROOT, id);
  if (fs.existsSync(root) && fs.readdirSync(root).length > 0) fail(`${root} is not empty.`);
  copyTree(TEMPLATE, root);
  for (const directory of starter ? starter.chain : []) copyTree(directory, root, new Set([STARTER_MANIFEST]));

  rewrite(path.join(root, "project.godot"), (text) => {
    text = setValue(text, "config/name", name);
    if (description !== undefined) text = setValue(text, "config/description", description);
    return setValue(text, "file_logging/log_path", `user://logs/${id}.log`);
  });
  rewrite(path.join(root, "game", "i18n", "ui.zh_CN.po"), (text) => {
    text = text.replace(/Project-Id-Version: [^\\]*/, `Project-Id-Version: ${name}`);
    if (description === undefined) return text;
    const entry = new RegExp(`^msgid ${escapeRegExp(JSON.stringify(TEMPLATE_DESCRIPTION))}\\nmsgstr ".*"$`, "m");
    if (!entry.test(text)) fail("The template catalog has no entry for its description.");
    return text.replace(entry, () => `msgid ${JSON.stringify(description)}\nmsgstr ${JSON.stringify(description)}`);
  });
  const manifest = { id, modules };
  fs.writeFileSync(path.join(root, "game.json"), `${JSON.stringify(manifest, null, 2)}\n`, "utf8");

  const addons = new Set([...foundation.addons, ...modules.flatMap((module) => foundation.modules[module].addons || [])]);
  const game = { id, root, modules, addons: [...addons].sort(), manifest };
  linkGame(game);
  addContent({ game, missing: true });
  return game;
}

function escapeRegExp(text) {
  return text.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
}

module.exports = { createGame, describeStarters, listStarters, readStarter, withRequirements };

if (require.main === module) {
  main(() => {
    const { values } = parseToolArgs({
      options: {
        id: { type: "string" },
        name: { type: "string" },
        description: { type: "string" },
        modules: { type: "string" },
        starter: { type: "string" },
        starters: { type: "boolean", default: false },
      },
    });
    if (values.starters) {
      for (const line of describeStarters()) console.log(line);
      return;
    }
    if (!values.id || !values.name) {
      fail('Usage: node tools/new_game.js --id <id> --name "<Game Name>" [--description "<One line>"] [--modules <module>[,<module>...]] [--starter <starter>] | --starters');
    }
    const modules = (values.modules || "").split(",").map((module) => module.trim()).filter(Boolean);
    const game = createGame({ id: values.id, name: values.name, description: values.description, modules, starter: values.starter });
    const linked = game.modules.length > 0 ? ` with ${game.modules.join(", ")}` : "";
    console.log(`Created ${values.name} in games/${game.id}${linked}. Validate it with: node tools/validate.js --game ${game.id}`);
  });
}
