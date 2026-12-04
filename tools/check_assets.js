#!/usr/bin/env node
// Checks what each game's exports carry against what the game uses. For every
// export preset that exports all resources it fails on
//   an imported file (art, audio, a font) the preset exports and nothing the
//     preset exports names, by its res:// path, its uid or its file name: a
//     project brought in whole (tools/import_unity.js) holds the old game's
//     leftovers, which only make every download bigger. --fix adds them to
//     the exclude_filter of each preset that ships them, a whole folder as
//     one entry when the folder holds nothing else; the files stay in the
//     repository for whoever wants them later;
//   a file the preset leaves out although a file it exports names it by its
//     res:// path or its uid: the exported game would miss it.
// A file the game only loads by a path it puts together at run time is named
// nowhere: name it in the data or the script that loads it.

const fs = require("node:fs");
const path = require("node:path");
const { main, parseToolArgs } = require("./lib/common");
const { listGameIds, loadGame, readFoundation, templateGame } = require("./lib/games");
const { formatSections, parseSections, syncedExportPresets } = require("./lib/project");
const { desiredLinks } = require("./link");

// The files a project's other files name resources in.
const TEXT_EXTENSIONS = [".gd", ".gdshader", ".gdshaderinc", ".tscn", ".tres", ".json", ".cfg", ".godot", ".dialogue", ".csv"];

// A Godot export filter as a test of a res:// path without "res://": case
// does not count, `*` stands for any run of characters (slashes too) and `?`
// for one, as String.matchn does in the editor's export.
function filterMatcher(filter) {
  const pattern = filter.trim().replace(/^res:\/\//, "");
  const source = pattern.replace(/[.+^${}()|[\]\\]/g, "\\$&").replace(/\*/g, ".*").replace(/\?/g, ".");
  const regex = new RegExp(`^${source}$`, "is");
  return (file) => regex.test(file) || regex.test(`res://${file}`);
}

function splitFilters(raw) {
  return String(raw || "").split(",").map((filter) => filter.trim()).filter((filter) => filter !== "");
}

// The files of a project as res:// paths without "res://", each with where it
// is on disk: the game's own files, and those of the core, modules and addons
// tools/link.js links into it, read from the shared copy so the links need not
// exist yet, in the order of their paths. Godot's own state (.godot), other
// dot-directories and a folder with a .gdignore, which Godot leaves alone,
// stay out.
function projectFiles(game) {
  const files = new Map();
  const visit = (dir, rel) => {
    if (!fs.existsSync(dir) || fs.existsSync(path.join(dir, ".gdignore"))) return;
    for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
      if (entry.isSymbolicLink()) continue;
      const full = path.join(dir, entry.name);
      const relative = rel ? `${rel}/${entry.name}` : entry.name;
      if (entry.isDirectory()) {
        if (!entry.name.startsWith(".")) visit(full, relative);
      } else {
        files.set(relative, full);
      }
    }
  };
  visit(game.root, "");
  for (const [link, target] of desiredLinks(game)) {
    const prefix = path.relative(game.root, link).split(path.sep).join("/");
    for (const key of [...files.keys()]) {
      if (key.startsWith(`${prefix}/`)) files.delete(key);
    }
    visit(target, prefix);
  }
  return new Map([...files].sort(([a], [b]) => (a < b ? -1 : a > b ? 1 : 0)));
}

// The imported files of a project: { path, uid, size } for each file with an
// .import beside it that the import does not skip.
function importedFiles(files) {
  const imported = [];
  for (const [file, full] of files) {
    if (!file.endsWith(".import")) continue;
    const source = file.slice(0, -".import".length);
    if (!files.has(source)) continue;
    const text = fs.readFileSync(full, "utf8");
    if (/^importer="skip"$/m.test(text)) continue;
    const uid = /^uid="(uid:\/\/[a-z0-9]+)"$/m.exec(text);
    imported.push({ path: source, uid: uid ? uid[1] : null, size: fs.statSync(files.get(source)).size });
  }
  return imported.sort((a, b) => a.path.localeCompare(b.path));
}

// The uid a file is known by: its .import's, its .uid file's, or the one in
// the header of a text scene or resource.
function uidOf(file, files) {
  for (const sidecar of [`${file}.import`, `${file}.uid`]) {
    if (!files.has(sidecar)) continue;
    const match = /uid:\/\/[a-z0-9]+/.exec(fs.readFileSync(files.get(sidecar), "utf8"));
    if (match) return match[0];
  }
  if (file.endsWith(".tscn") || file.endsWith(".tres")) {
    const head = fs.readFileSync(files.get(file), "utf8").slice(0, 400);
    const match = /^\[gd_(?:scene|resource)[^\]]*uid="(uid:\/\/[a-z0-9]+)"/.exec(head);
    if (match) return match[1];
  }
  return null;
}

// The presets of an export_presets.cfg text: { name, section, exportFilter,
// includes, excludes }.
function presetsOf(text) {
  const sections = parseSections(text);
  return sections
    .filter((section) => /^preset\.\d+$/.test(section.name))
    .map((section) => {
      const value = (key) => {
        const line = section.lines.find((candidate) => candidate.startsWith(`${key}=`));
        return line ? JSON.parse(line.slice(key.length + 1)) : "";
      };
      return { name: value("name"), section: section.name, exportFilter: value("export_filter"), includes: splitFilters(value("include_filter")), excludes: splitFilters(value("exclude_filter")) };
    });
}

function size(bytes) {
  return bytes >= 1048576 ? `${(bytes / 1048576).toFixed(1)} MB` : `${Math.max(1, Math.round(bytes / 1024))} KB`;
}

// "every export" when the names are all the presets, else "the X, Y exports".
function exportsNamed(names, presets) {
  return names.length === presets.length ? "every export" : `the ${names.join(", ")} export${names.length === 1 ? "" : "s"}`;
}

// What the presets of a game export for nothing and leave out although they
// need it: { presets, unused: [{ path, size, presets }], missing: [{ path, by,
// presets, filter }], files }, the presets by name.
function checkGameAssets(game) {
  const files = projectFiles(game);
  const imported = importedFiles(files);
  const text = new Map();
  const read = (file) => {
    if (!text.has(file)) {
      let content = fs.readFileSync(files.get(file), "utf8");
      // The editor's plugins are no part of the exported game.
      if (file === "project.godot") content = content.replace(/^\[editor_plugins\]\n[^[]*/m, "");
      text.set(file, content);
    }
    return text.get(file);
  };
  const presets = presetsOf(fs.readFileSync(path.join(game.root, "export_presets.cfg"), "utf8")).filter((preset) => preset.exportFilter === "all_resources");
  const unused = new Map();
  const missing = new Map();
  const miss = (target, by, preset, filter) => {
    if (!missing.has(target)) missing.set(target, { path: target, by, presets: [], filter });
    const entry = missing.get(target);
    if (!entry.presets.includes(preset)) entry.presets.push(preset);
  };
  const corpora = new Map();
  // Every file a uid names: an imported file, a script, a scene, a resource.
  const byUid = new Map();
  for (const file of files.keys()) {
    if (file.endsWith(".import") || file.endsWith(".uid")) continue;
    const uid = uidOf(file, files);
    if (uid) byUid.set(uid, file);
  }
  for (const preset of presets) {
    const matchers = preset.excludes.map((filter) => ({ filter, test: filterMatcher(filter) }));
    const excludedBy = (file) => matchers.find((matcher) => matcher.test(file));
    // The files the preset ships that can name others: the text resources,
    // and whatever its include_filter adds (notes, a .txt of credits).
    const includes = preset.includes.map((filter) => filterMatcher(filter));
    const key = `${preset.excludes.join(",")}|${preset.includes.join(",")}`;
    if (!corpora.has(key)) {
      const ships = (file) => TEXT_EXTENSIONS.some((ext) => file.endsWith(ext)) || includes.some((test) => test(file));
      const sources = [...files.keys()].filter((file) => file !== "export_presets.cfg" && ships(file) && !excludedBy(file));
      corpora.set(key, { sources, all: sources.map((file) => read(file)).join("\n") });
    }
    const corpus = corpora.get(key);
    for (const asset of imported) {
      if (excludedBy(asset.path)) continue;
      const named = corpus.all.includes(`res://${asset.path}`) || (asset.uid && corpus.all.includes(asset.uid)) || corpus.all.includes(path.posix.basename(asset.path));
      if (named) continue;
      if (!unused.has(asset.path)) unused.set(asset.path, { path: asset.path, size: asset.size, presets: [] });
      unused.get(asset.path).presets.push(preset.name);
    }
    // What the exported files name, by a res:// path, quoted (spaces and
    // all) or not (a cell of a table, a line of notes: up to a space, a comma,
    // a quote or a closing bracket), or by uid, and the preset leaves out.
    const wanted = new Map();
    const want = (target, file) => {
      if (!wanted.has(target)) wanted.set(target, file);
    };
    for (const file of corpus.sources) {
      const content = read(file);
      const quoted = /(["'])res:\/\/(.+?)\1/g;
      for (const match of content.matchAll(quoted)) {
        if (files.has(match[2])) want(match[2], file);
      }
      // A quoted path of a file is read whole above, not again up to its
      // first space; quoted text that names no one file (a list of paths in
      // one string) is read for the paths in it.
      const unquoted = content.replace(quoted, (whole, _quote, inner) => (files.has(inner) ? " " : whole));
      for (const match of unquoted.matchAll(/res:\/\/([^"'\s,)\]]+)/g)) {
        if (files.has(match[1])) want(match[1], file);
      }
      for (const match of content.matchAll(/uid:\/\/[a-z0-9]+/g)) {
        const target = byUid.get(match[0]);
        if (target && target !== file) want(target, file);
      }
    }
    for (const [target, by] of wanted) {
      const excluded = excludedBy(target);
      if (excluded) miss(target, by, preset.name, excluded.filter);
    }
  }
  return { presets: presets.map((preset) => preset.name), unused: [...unused.values()], missing: [...missing.values()], files };
}

// The exclude_filter entries that leave the unused files out: a folder as
// "<folder>/*" when every file in it is unused (its .import and .uid files
// aside), taking the highest such folder below the game's root; otherwise the
// file itself.
function excludeEntries(unused, files) {
  const unusedSet = new Set(unused);
  const contents = new Map();
  for (const file of files.keys()) {
    if (file.endsWith(".import") || file.endsWith(".uid")) continue;
    const parts = file.split("/");
    for (let depth = 1; depth < parts.length; depth += 1) {
      const folder = parts.slice(0, depth).join("/");
      if (!contents.has(folder)) contents.set(folder, []);
      contents.get(folder).push(file);
    }
  }
  const whollyUnused = (folder) => contents.get(folder).every((file) => unusedSet.has(file));
  const entries = new Set();
  for (const file of unused) {
    const parts = file.split("/");
    let entry = file;
    // Never the game's own top folders (game/, test/): only folders below them.
    for (let depth = 2; depth < parts.length; depth += 1) {
      const folder = parts.slice(0, depth).join("/");
      if (whollyUnused(folder)) {
        entry = `${folder}/*`;
        break;
      }
    }
    entries.add(entry);
  }
  return [...entries].sort();
}

// Adds the entries that leave out what each preset ships for nothing to its
// exclude_filter; returns the new text of the game's export_presets.cfg.
function fixedExportPresets(game, report) {
  const file = path.join(game.root, "export_presets.cfg");
  const sections = parseSections(fs.readFileSync(file, "utf8"));
  const presets = presetsOf(formatSections(sections));
  for (const preset of presets) {
    const unused = report.unused.filter((entry) => entry.presets.includes(preset.name)).map((entry) => entry.path);
    if (unused.length === 0) continue;
    const section = sections.find((candidate) => candidate.name === preset.section);
    const index = section.lines.findIndex((line) => line.startsWith("exclude_filter="));
    const filters = [...preset.excludes, ...excludeEntries(unused, report.files).filter((entry) => !preset.excludes.includes(entry))];
    const line = `exclude_filter=${JSON.stringify(filters.join(","))}`;
    if (index >= 0) section.lines[index] = line;
    else section.lines.push(line);
  }
  return syncedExportPresets(formatSections(sections), game, readFoundation());
}

function total(entries) {
  return entries.reduce((sum, entry) => sum + entry.size, 0);
}

function allGames() {
  return [...listGameIds().map((id) => loadGame(id)), templateGame()];
}

function label(game) {
  return game.template ? "tiamat/templates/new_game" : `games/${game.id}`;
}

function runCli(argv = process.argv.slice(2)) {
  const { values } = parseToolArgs({
    args: argv,
    file: __filename,
    options: { game: { type: "string", multiple: true, default: [] }, fix: { type: "boolean", default: false } },
  });
  const games = values.game.length > 0 ? values.game.map((id) => loadGame(id)) : allGames();
  let problems = 0;
  for (const game of games) {
    let report = checkGameAssets(game);
    if (values.fix && report.unused.length > 0) {
      fs.writeFileSync(path.join(game.root, "export_presets.cfg"), fixedExportPresets(game, report), "utf8");
      console.log(`${label(game)}: left ${report.unused.length} file(s), ${size(total(report.unused))}, out of the exports (export_presets.cfg).`);
      report = checkGameAssets(game);
    }
    for (const entry of report.unused) {
      console.error(`ERROR: ${label(game)}/${entry.path} (${size(entry.size)}): in ${exportsNamed(entry.presets, report.presets)}, yet nothing exported names it.`);
    }
    for (const entry of report.missing) {
      console.error(`ERROR: ${label(game)}/${entry.path}: ${entry.by} names it, yet exclude_filter ${entry.filter} leaves it out of ${exportsNamed(entry.presets, report.presets)}, so the exported game would miss it.`);
    }
    if (report.unused.length > 0) {
      console.error(`${label(game)}: ${report.unused.length} file(s), ${size(total(report.unused))}, ship for nothing. Use them, or run node tools/check_assets.js --game ${game.id} --fix to leave them out of the exports (the files stay).`);
    }
    problems += report.unused.length + report.missing.length;
  }
  if (problems > 0) {
    console.error(`Asset check failed with ${problems} problem(s).`);
    return 1;
  }
  console.log("Every export ships the files its game names, and no other imported file.");
  return 0;
}

module.exports = { checkGameAssets, excludeEntries, filterMatcher, fixedExportPresets, runCli };

if (require.main === module) {
  main(() => runCli());
}
