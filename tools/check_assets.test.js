const assert = require("node:assert/strict");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const test = require("node:test");
const { checkGameAssets, excludeEntries, filterMatcher, fixedExportPresets } = require("./check_assets");

const EXCLUDES = "test/*,tiamat/core/test/*,addons/gut/*,game.json";

function presets(entries) {
  return entries
    .map(([name, filter, excludes, includes = ""], index) => [
      `[preset.${index}]`,
      "",
      `name="${name}"`,
      `export_filter="${filter}"`,
      `include_filter="${includes}"`,
      `exclude_filter="${excludes}"`,
      "",
      `[preset.${index}.options]`,
      "",
      "custom_template/debug=\"\"",
      "",
    ].join("\n"))
    .join("\n");
}

function imported(uid, importer = "texture") {
  return `[remap]\n\nimporter="${importer}"\ntype="CompressedTexture2D"\nuid="${uid}"\n`;
}

// A game of its own files, linked to the core alone, with these files and
// export presets ([name, export_filter, exclude_filter, include_filter]).
function fixture(files, entries = [["Web", "all_resources", EXCLUDES], ["Linux", "all_resources", EXCLUDES]]) {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), "assets-"));
  const all = { "project.godot": "[application]\n\nconfig/name=\"Probe\"\n", "export_presets.cfg": presets(entries), ...files };
  for (const [file, content] of Object.entries(all)) {
    fs.mkdirSync(path.dirname(path.join(root, file)), { recursive: true });
    fs.writeFileSync(path.join(root, file), content);
  }
  // A template-like game: its presets are written as they are, with no target
  // the new-game template would add.
  return { id: "probe", root, modules: [], addons: [], manifest: { id: "probe", modules: [] }, template: true };
}

function cleanup(game) {
  fs.rmSync(game.root, { recursive: true, force: true });
}

test("export filters match as the editor's: any case, a star across folders", () => {
  assert.ok(filterMatcher("test/*")("test/unit/test_a.gd"));
  assert.ok(filterMatcher("game/Unity/*")("game/unity/art/a.png"));
  assert.ok(filterMatcher("res://game/a?.png")("game/ab.png"));
  assert.ok(!filterMatcher("game/a.png")("game/b/a.png"));
  assert.ok(!filterMatcher("game/a.png")("game/a.png.import"));
});

test("an imported file nothing exported names ships for nothing", (t) => {
  const game = fixture({
    "game/main.tscn": '[gd_scene format=3]\n\n[ext_resource type="Texture2D" path="res://game/art/used.png" id="1"]\n',
    "game/data.json": '{"icon": "by_uid", "sprite": "uid://bbbbbbbb"}',
    "game/loader.gd": 'const SOUND := "named.ogg"\n',
    "game/art/used.png": "png",
    "game/art/used.png.import": imported("uid://aaaaaaaa"),
    "game/art/by_uid.png": "png",
    "game/art/by_uid.png.import": imported("uid://bbbbbbbb"),
    "game/audio/named.ogg": "ogg",
    "game/audio/named.ogg.import": imported("uid://cccccccc", "oggvorbisstr"),
    "game/art/leftover.png": "png".repeat(1000),
    "game/art/leftover.png.import": imported("uid://dddddddd"),
    "game/art/skipped.png": "png",
    "game/art/skipped.png.import": imported("uid://eeeeeeee", "skip"),
    // Named only by a test, which no export ships.
    "game/art/tested.png": "png",
    "game/art/tested.png.import": imported("uid://ffffffff"),
    "test/unit/test_art.gd": 'const ART := "res://game/art/tested.png"\n',
    // Godot leaves a folder with a .gdignore alone, an old .import and all.
    "game/source/.gdignore": "",
    "game/source/unused.png": "png",
    "game/source/unused.png.import": imported("uid://gggggggg"),
  });
  t.after(() => cleanup(game));
  const report = checkGameAssets(game);
  assert.deepEqual(report.unused.map((entry) => entry.path), ["game/art/leftover.png", "game/art/tested.png"]);
  assert.deepEqual(report.unused[0].presets, ["Web", "Linux"]);
  assert.equal(report.unused[0].size, 3000);
  assert.deepEqual(report.missing, []);
});

test("--fix leaves out a wholly unused folder as one entry, a file as itself, from the presets that ship them", (t) => {
  const game = fixture(
    {
      "game/main.tscn": '[gd_scene format=3]\n\n[ext_resource type="Texture2D" path="res://game/art/houses/used.png" id="1"]\n',
      "game/art/houses/used.png": "png",
      "game/art/houses/used.png.import": imported("uid://aaaaaaaa"),
      "game/art/houses/old.png": "png",
      "game/art/houses/old.png.import": imported("uid://bbbbbbbb"),
      "game/art/hotel/front.png": "png",
      "game/art/hotel/front.png.import": imported("uid://cccccccc"),
      "game/art/hotel/door/door.png": "png",
      "game/art/hotel/door/door.png.import": imported("uid://dddddddd"),
      "game/art/hotel/door/door.png.uid": "uid://dddddddd",
    },
    [["Web", "all_resources", EXCLUDES], ["Linux", "all_resources", `${EXCLUDES},game/art/houses/old.png`], ["Server", "scenes", EXCLUDES]],
  );
  t.after(() => cleanup(game));
  const before = checkGameAssets(game);
  assert.deepEqual(before.presets, ["Web", "Linux"]);
  assert.deepEqual(before.unused.map((entry) => [entry.path, entry.presets]), [
    ["game/art/hotel/door/door.png", ["Web", "Linux"]],
    ["game/art/hotel/front.png", ["Web", "Linux"]],
    ["game/art/houses/old.png", ["Web"]],
  ]);
  assert.deepEqual(excludeEntries(before.unused.map((entry) => entry.path), before.files), ["game/art/hotel/*", "game/art/houses/old.png"]);

  const text = fixedExportPresets(game, before);
  assert.match(text, new RegExp(`name="Web"\\nexport_filter="all_resources"\\ninclude_filter=""\\nexclude_filter="${EXCLUDES.replace(/\*/g, "\\*")},game/art/hotel/\\*,game/art/houses/old.png"`));
  assert.match(text, /name="Linux"\n[^[]*exclude_filter="[^"]*,game\/art\/houses\/old.png,game\/art\/hotel\/\*"/);
  assert.match(text, /name="Server"\nexport_filter="scenes"\ninclude_filter=""\nexclude_filter="test\/\*,tiamat\/core\/test\/\*,addons\/gut\/\*,game.json"/);
  fs.writeFileSync(path.join(game.root, "export_presets.cfg"), text);
  const after = checkGameAssets(game);
  assert.deepEqual(after.unused, []);
  assert.deepEqual(after.missing, []);
});

test("a file an exported file names, by its path (spaces and all) or its uid, may not be left out", (t) => {
  const game = fixture(
    {
      "project.godot": '[application]\n\nconfig/icon="res://icon.png"\n\n[editor_plugins]\n\nenabled=PackedStringArray("res://addons/gut/plugin.cfg")\n',
      "addons/gut/plugin.cfg": "[plugin]\n",
      "icon.png": "png",
      "icon.png.import": imported("uid://aaaaaaaa"),
      "game/main.tscn": '[gd_scene format=3]\n\n[ext_resource type="Texture2D" uid="uid://bbbbbbbb" path="res://game/old/tile.png" id="1"]\n',
      "game/menu.tres": '[gd_resource type="Theme" format=3]\n\n[ext_resource type="FontFile" uid="uid://cccccccc" id="1"]\n',
      "game/old/tile.png": "png",
      "game/old/tile.png.import": imported("uid://bbbbbbbb"),
      "game/old/font.ttf": "ttf",
      "game/old/font.ttf.import": imported("uid://cccccccc", "font_data_dynamic"),
      "game/loader.gd": 'const IMAGE := preload("res://game/hidden/My Image.png")\nconst CHILD := preload("uid://dddddddd")\n',
      "game/hidden/My Image.png": "png",
      "game/hidden/My Image.png.import": imported("uid://eeeeeeee"),
      "game/hidden/child.gd": "extends Node\n",
      "game/hidden/child.gd.uid": "uid://dddddddd\n",
    },
    [["Web", "all_resources", `${EXCLUDES},game/old/*,game/hidden/*`]],
  );
  t.after(() => cleanup(game));
  const report = checkGameAssets(game);
  assert.deepEqual(report.unused, []);
  assert.deepEqual(report.missing, [
    { path: "game/hidden/My Image.png", by: "game/loader.gd", presets: ["Web"], filter: "game/hidden/*" },
    { path: "game/hidden/child.gd", by: "game/loader.gd", presets: ["Web"], filter: "game/hidden/*" },
    { path: "game/old/tile.png", by: "game/main.tscn", presets: ["Web"], filter: "game/old/*" },
    { path: "game/old/font.ttf", by: "game/menu.tres", presets: ["Web"], filter: "game/old/*" },
  ]);
});

test("a file a preset's include_filter ships names what it needs too", (t) => {
  const game = fixture(
    {
      "credits.txt": "Cover art: res://game/art/cover.png\n",
      "game/art/cover.png": "png",
      "game/art/cover.png.import": imported("uid://aaaaaaaa"),
    },
    [["Web", "all_resources", EXCLUDES, "*.txt"], ["Linux", "all_resources", EXCLUDES]],
  );
  t.after(() => cleanup(game));
  const report = checkGameAssets(game);
  assert.deepEqual(report.unused.map((entry) => [entry.path, entry.presets]), [["game/art/cover.png", ["Linux"]]]);
  assert.deepEqual(report.missing, []);
});

test("a path a shipped table names without quotes is a need too", (t) => {
  const game = fixture(
    {
      "game/covers.csv": "id,art\ncover,res://game/art/cover.png\n",
      "game/art/cover.png": "png",
      "game/art/cover.png.import": imported("uid://aaaaaaaa"),
    },
    [["Web", "all_resources", `${EXCLUDES},game/art/*`]],
  );
  t.after(() => cleanup(game));
  const report = checkGameAssets(game);
  assert.deepEqual(report.missing, [{ path: "game/art/cover.png", by: "game/covers.csv", presets: ["Web"], filter: "game/art/*" }]);
});

test("a quoted path is read whole, and not also as far as its first space", (t) => {
  const game = fixture(
    {
      "game/main.tscn": '[gd_scene format=3]\n\n[ext_resource type="Texture2D" path="res://game/art/icon.png (copy).png" id="1"]\n',
      "game/art/icon.png": "png",
      "game/art/icon.png.import": imported("uid://aaaaaaaa"),
      "game/art/icon.png (copy).png": "png",
      "game/art/icon.png (copy).png.import": imported("uid://bbbbbbbb"),
    },
    [["Web", "all_resources", `${EXCLUDES},game/art/icon.png`]],
  );
  t.after(() => cleanup(game));
  assert.deepEqual(checkGameAssets(game).missing, []);
});

test("quoted text that names no one file is read for the paths in it", (t) => {
  const game = fixture(
    {
      "game/loader.gd": 'const ART := "res://game/art/a.png, res://game/art/b.png"\n',
      "game/art/a.png": "png",
      "game/art/a.png.import": imported("uid://aaaaaaaa"),
      "game/art/b.png": "png",
      "game/art/b.png.import": imported("uid://bbbbbbbb"),
    },
    [["Web", "all_resources", `${EXCLUDES},game/art/b.png`]],
  );
  t.after(() => cleanup(game));
  assert.deepEqual(checkGameAssets(game).missing, [{ path: "game/art/b.png", by: "game/loader.gd", presets: ["Web"], filter: "game/art/b.png" }]);
});
