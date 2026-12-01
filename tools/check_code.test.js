const assert = require("node:assert/strict");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const test = require("node:test");
const { checkCode, checkScene, checkScript, MAX_LINES, MAX_TEST_LINES } = require("./check_code");

test("the repository's scripts pass the guardrails", () => {
  assert.deepEqual(checkCode(), []);
});

test("a script longer than the limit is reported, a test has more room", () => {
  const long = "var x := 1\n".repeat(MAX_LINES + 1);
  assert.match(checkScript("tiamat/core/a.gd", long).join("\n"), /has 501 lines, more than 500/);
  assert.deepEqual(checkScript("tiamat/core/test/test_a.gd", long), []);
  assert.match(checkScript("games/farm1/test/unit/test_a.gd", "pass\n".repeat(MAX_TEST_LINES + 1)).join("\n"), /more than 1000/);
});

test("resources never come from user:// nor are saved at runtime", () => {
  const problems = checkScript("tiamat/core/a.gd", [
    'var mod := load("user://mods/mod.tres")',
    'var data := ResourceLoader.load("user://save.res")',
    "ResourceSaver.save(resource, path)",
    'var text := FileAccess.get_file_as_string("user://saves/slot_1.json") # load("user://x.tres") in a comment is fine',
    'var preview := ResourceLoader.load_threaded_request(',
    '\tOS.get_user_data_dir().path_join("shot.res"))',
  ].join("\n"));
  assert.equal(problems.length, 4);
  assert.match(problems[0], /a\.gd:1 loads a resource from user:\/\//);
  assert.match(problems[1], /a\.gd:2 loads a resource from user:\/\//);
  assert.match(problems[2], /a\.gd:5 loads a resource from user:\/\//, "a call broken across lines");
  assert.match(problems[3], /a\.gd:3 saves a resource at runtime/);
  assert.deepEqual(checkScript("tiamat/core/test/test_a.gd", "ResourceSaver.save(scene, path)\n"), [], "a test may write a fixture scene");
});

test("a list the player reads is joined in their language", () => {
  const problems = checkScript("tiamat/modules/items/a.gd", [
    'var text := tr("Needs: %s") % ", ".join(needs)',
    "return ', '.join(parts)",
    'return GameText.list(parts) # not ", ".join(parts)',
    'var path := "/".join(parts)',
    'lines.append(tr("Where to get: %s") % "; ".join(ways))',
    'push_warning("Cannot wait: %s" % "; ".join(problems))',
    "push_error(",
    '\t"Cannot wait (%s): %s" % [name,',
    '\t\t"; ".join(problems)])',
    'var after := "; ".join(ways)',
    'var named := "push_warning(" + ", ".join(names)',
    'var long := ", "',
    '\t.join(names)',
  ].join("\n"));
  assert.equal(problems.length, 6, "a warning broken over lines is the developer's to its closing bracket");
  assert.match(problems[0], /a\.gd:1 joins a list with ", "; join what the player reads with GameText\.list/);
  assert.match(problems[1], /a\.gd:2 joins a list/);
  assert.match(problems[2], /a\.gd:5 joins a list with "; "; join what the player reads with GameText\.clauses/, "a list of phrases");
  assert.match(problems[3], /a\.gd:10 joins a list with "; "/, "the line after the warning is the player's again");
  assert.match(problems[4], /a\.gd:11 joins a list with ", "/, "a string naming a warning is no warning");
  assert.match(problems[5], /a\.gd:12 joins a list with ", "/, "a join broken over lines");
  const asides = checkScript("tiamat/modules/items/a.gd", [
    'var gave := " (%s)" % GameText.list(effects)',
    "line += ' (%d)' % count",
    'line += GameText.aside(progress)',
    'push_warning("could not write (%s)" % path)',
    "var text := (",
    '\t" (%s)"',
    "\t% note",
    ")",
  ].join("\n"));
  assert.equal(asides.length, 3);
  assert.match(asides[0], /a\.gd:1 puts a note in brackets of its own; follow the text with GameText\.aside/);
  assert.match(asides[1], /a\.gd:2 puts a note in brackets/);
  assert.match(asides[2], /a\.gd:6 puts a note in brackets/, "the template and its % broken over lines");
  assert.deepEqual(checkScript("tiamat/modules/npc_ai/ai/npc_ai_prompt.gd", 'lines.append("On today: %s." % ", ".join(events))\n'), [], "a prompt a model reads stays English");
  assert.deepEqual(checkScript("tiamat/core/test/test_a.gd", 'assert_eq(", ".join(parts), "a, b")\n'), [], "a test may join as it likes");
});

test("a text written out is filled with as many values as its placeholders take", () => {
  const source = [
    'var a := tr("Bought %s x%d for %dg") % [name, count]',
    'var b := String(TranslationServer.translate("Attack %d (%+d vs. your %s)")) % [',
    "\tdamage,",
    "\tgap,",
    "]",
    'GameEvents.toastf("Sold %s for %dg", [name])',
    'var c := "Day" % day # "Day %d" % [day, 2] in a comment is no call',
    'var d := "%.*f %d%%" % [2, value, count]',
    'var e := tr("%s, %s") % [first, second,]',
    'var f := tr("Restores %s") % parts',
    'var g := tr("%s of %s") % pair',
    'var h := &"%s" % [1, 2]',
    'var i := """Line %d',
    'and %s""" % [1]',
    "count %= 3",
    'interactable.set_prompt("Talk to %s", [])',
  ].join("\n");
  const problems = checkScript("tiamat/core/a.gd", source);
  assert.deepEqual(problems.map((problem) => problem.match(/a\.gd:(\d+)/)[1]), ["1", "2", "6", "7", "13", "16"]);
  assert.match(problems[0], /a\.gd:1 fills "Bought %s x%d for %dg", whose placeholders take 3 value\(s\), with 2; Godot's % fails on another count/);
  assert.match(problems[2], /fills "Sold %s for %dg", whose placeholders take 2 value\(s\), with 1/);
  assert.match(problems[3], /fills "Day", whose placeholders take 0 value\(s\), with 1/);
});

test("a user:// path held in a name is still a user:// path", () => {
  const source = [
    'const MODS_DIR := "user://mods"',
    "var _cache: String = OS.get_user_data_dir()",
    "func read(id: String) -> Resource:",
    "\treturn load(MODS_DIR.path_join(id))",
    "func read_cached() -> Resource:",
    "\treturn ResourceLoader.load(_cache + \"/a.tres\")",
    "func shipped() -> Resource:",
    '\treturn load("res://content/a.tres")',
    "func reload(scene: Node) -> void:",
    "\tscene.load_state(MODS_DIR)",
  ].join("\n");
  const problems = checkScript("tiamat/core/a.gd", source);
  assert.deepEqual(problems.map((problem) => problem.match(/a\.gd:(\d+)/)[1]), ["4", "6"]);
});

test("player data is never parsed by what can build resources and objects", () => {
  const source = [
    "var file := ConfigFile.new()",
    "var value = str_to_var(text)",
    "var more = bytes_to_var_with_objects(bytes)",
    "var stored = save_file.get_var(true)",
    "var native = JSON.to_native(json.data, true)",
    "var decoded = Marshalls.base64_to_variant(text, true)",
    "var safe = bytes_to_var(bytes)",
    "var plain = save_file.get_var()",
    "var typed = JSON.to_native(json.data)",
    "",
  ].join("\n");
  const problems = checkScript("tiamat/core/a.gd", source);
  assert.deepEqual(problems.map((problem) => problem.match(/a\.gd:(\d+)/)[1]), ["1", "2", "3", "4", "5", "6"]);
  assert.match(problems[0], /a\.gd:1 parses text that can name resources and objects/);
  assert.deepEqual(checkScript("tiamat/core/test/test_a.gd", source), [], "a test may read a fixture");
});

test("only the input lock pauses the world", () => {
  const source = [
    "get_tree().paused = true",
    "if get_tree().paused == false:",
    "\tclock.paused = true",
    "tree.paused = true",
    "scene_tree.paused = false",
    "Engine.get_main_loop().paused = true",
    "(Engine.get_main_loop() as SceneTree).paused = true",
    "get_tree().set_pause(true)",
    'get_tree().set("paused", true)',
    "get_tree().set_deferred(&\"paused\", true)",
    "var st := get_tree()",
    "st.paused = true",
    "var loop := Engine.get_main_loop() as SceneTree",
    "loop.paused = false",
    "var world_clock := get_tree().root.get_node(\"WorldClock\")",
    "world_clock.paused = true",
  ].join("\n");
  assert.deepEqual(checkScript("tiamat/core/input/input_lock.gd", source), []);
  const problems = checkScript("tiamat/modules/items/shop/shop_menu.gd", source);
  assert.deepEqual(problems.map((problem) => problem.match(/shop_menu\.gd:(\d+)/)[1]), ["1", "4", "5", "6", "7", "8", "9", "10", "12", "14"]);
  assert.match(problems[0], /sets SceneTree\.paused; take a lock with InputLock/);
});

test("a mode that locks for itself reads its keys only while its lock is on top", () => {
  const reads = [
    "func open() -> void:",
    "\tInputLock.lock(LOCK, false,",
    "\t\tself)",
    "",
    "func _unhandled_input(event: InputEvent) -> void:",
    "\tif event.is_action_pressed(&\"ui_cancel\"):",
    "\t\tclose()",
  ];
  const problems = checkScript("games/farm1/game/ui/board.gd", reads.join("\n"));
  assert.equal(problems.length, 1);
  assert.match(problems[0], /board\.gd:2 takes a lock for itself and reads input, but never asks InputLock\.is_top\(self\)/);
  const asks = [...reads.slice(0, 5), "\tif not InputLock.is_top(self):", "\t\treturn", ...reads.slice(5)];
  assert.deepEqual(checkScript("games/farm1/game/ui/board.gd", asks.join("\n")), []);
  const others = ["InputLock.lock(&\"travel\")", "InputLock.lock(LOCK, true, balloon)", "func _input(event: InputEvent) -> void:", "\tpass"];
  assert.deepEqual(checkScript("tiamat/core/a.gd", others.join("\n")), [], "a lock another node owns, or none");
  assert.deepEqual(checkScript("tiamat/core/a.gd", reads.slice(0, 3).join("\n")), [], "a lock without input of its own");
  assert.deepEqual(checkScript("tiamat/core/test/test_a.gd", reads.join("\n")), [], "a test's stand-in");
  const trailing = ["InputLock.lock(LOCK, false, self,)", ...reads.slice(3)];
  assert.match(checkScript("games/farm1/game/ui/board.gd", trailing.join("\n")).join("\n"), /board\.gd:1 takes a lock for itself/, "a trailing comma after self");
});

test("a press a stick can make is read once a flick", () => {
  const reads = [
    "func _unhandled_input(event: InputEvent) -> void:",
    "\tif event.is_action_pressed(&\"ui_left\"):",
    "\t\tstep(-1)",
    "\tif event.is_action_pressed(action, true):",
    "\t\tstep(1)",
    "\tif event.is_action_pressed( \"ui_down\" , false):",
    "\t\tstep(2)",
    "\tif event.is_action_pressed(",
    "\t\t&\"ui_right\"",
    "\t):",
    "\t\tstep(3)",
  ];
  const problems = checkScript("tiamat/modules/tactics/view/board.gd", reads.join("\n"));
  assert.deepEqual(problems.map((problem) => problem.split(" ")[0]), ["tiamat/modules/tactics/view/board.gd:2", "tiamat/modules/tactics/view/board.gd:4", "tiamat/modules/tactics/view/board.gd:6", "tiamat/modules/tactics/view/board.gd:8"], "a call broken over lines too");
  assert.match(problems[0], /reads a press a stick can make with is_action_pressed\(\).*ControlAction\.is_press\(event, action, allow_echo\)/);
  const fine = [
    "func _unhandled_input(event: InputEvent) -> void:",
    "\tif ControlAction.is_press(event, &\"ui_left\", true):",
    "\t\tstep(-1)",
    "\tif event.is_action_pressed(&\"ui_accept\") or event.is_action_pressed(\"interact\", false):",
    "\t\tpick()",
    "\tif Input.is_action_pressed(&\"ui_up\"):",
    "\t\thold()",
    "\t# event.is_action_pressed(&\"ui_right\", true) steps too often",
  ];
  assert.deepEqual(checkScript("tiamat/modules/tactics/view/board.gd", fine.join("\n")), [], "a button, a held state, a comment");
  assert.deepEqual(checkScript("tiamat/modules/tactics/test/test_board.gd", reads.join("\n")), [], "a test reads as it likes");
});

test("a text cut at its edge ends with an ellipsis there", () => {
  const cut = [
    "func _line() -> Label:",
    "\tvar line := Label.new()",
    "\tline.clip_text = true",
    "\tvar button := Button.new()",
    "\tbutton.clip_text = true",
    "\tbutton.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS",
    "\tself.clip_text  =  true",
    "\tclip_text = true",
    "\t_rows.title.clip_text = true",
    "\tline.clip_text = false",
    "\t# line.clip_text = true",
    "\treturn line",
  ];
  const problems = checkScript("tiamat/core/ui/a.gd", cut.join("\n"));
  assert.deepEqual(problems.map((problem) => problem.split(" ")[0]), ["tiamat/core/ui/a.gd:3", "tiamat/core/ui/a.gd:7", "tiamat/core/ui/a.gd:8", "tiamat/core/ui/a.gd:9"]);
  assert.match(problems[0], /cuts the text of line at the edge with no ellipsis; set line\.text_overrun_behavior = TextServer\.OVERRUN_TRIM_ELLIPSIS too/);
  assert.match(problems[2], /cuts its own text .* set text_overrun_behavior = /);
  assert.deepEqual(checkScript("tiamat/core/ui/a.gd", "func _ready() -> void:\n\tclip_text = true\n\ttext_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS\n"), [], "its own, with its own ellipsis");
  assert.deepEqual(checkScript("tiamat/core/ui/a.gd", "func _ready() -> void:\n\tself.clip_text = true\n\ttext_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS\n"), [], "self. and no receiver name the same object");
  assert.deepEqual(checkScript("tiamat/core/ui/a.gd", "func _ready() -> void:\n\tclip_text = true\n\tself.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS\n"), [], "the other way round too");
  assert.equal(checkScript("tiamat/core/ui/a.gd", "func _ready() -> void:\n\tclip_text = true\n\tlabel.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS\n").length, 1, "another object's ellipsis is not its own");
  assert.deepEqual(checkScript("tiamat/core/test/test_a.gd", cut.join("\n")), [], "a test's fixture cuts as it likes");
  const scene = [
    '[gd_scene format=3]',
    '',
    '[node name="Hud" type="Control"]',
    '',
    '[node name="Hotbar" type="Label" parent="."]',
    'text = ""',
    'clip_text = true',
    '',
    '[node name="Money" type="Label" parent="."]',
    'clip_text = true',
    'text_overrun_behavior = 3',
    '',
    '[node name="Clock" type="Label" parent="."]',
    'clip_text = false',
    '',
    '[node name="Stats" type="Label" parent="."]',
    'clip_text = true',
  ];
  assert.deepEqual(checkScene("games/probe/test/unit/fixture_hud.tscn", scene.join("\n")), [], "a test's fixture scene cuts as it likes");
  assert.deepEqual(checkScene("games/probe/game/hud.tscn", scene.join("\r\n")), [
    "games/probe/game/hud.tscn:5 cuts the text of node Hotbar (clip_text) with no ellipsis; set its Text Overrun Behavior to Trim Ellipsis too, so the player sees it goes on",
    "games/probe/game/hud.tscn:16 cuts the text of node Stats (clip_text) with no ellipsis; set its Text Overrun Behavior to Trim Ellipsis too, so the player sees it goes on",
  ]);
});

test("a scene's text that names a control in braces is a ControlsLabel's", () => {
  const scene = [
    '[gd_scene format=3]',
    '',
    '[ext_resource type="Script" uid="uid://c1" path="res://tiamat/core/ui/controls_label.gd" id="1_controls"]',
    '[ext_resource type="Script" path="res://game/world/sign.gd" id="2_sign"]',
    '[ext_resource type="PackedScene" path="res://game/world/signpost.tscn" id="3_post"]',
    '',
    '[node name="World" type="Node2D"]',
    '',
    '[node name="Told" type="Label" parent="."]',
    'script = ExtResource("1_controls")',
    'text = "Hold {jump} to leap higher."',
    '',
    '[node name="Plain" type="Label" parent="."]',
    'text = "Press {interact} to read."',
    '',
    '[node name="Scripted" type="Label" parent="."]',
    'script = ExtResource("2_sign")',
    'text = "Climb with {move_up}."',
    '',
    '[node name="Lines" type="Label" parent="."]',
    'text = "Two lines,',
    'the second names {jump}."',
    '',
    '[node name="Quoted" type="Label" parent="."]',
    'text = "A quote it escapes ends no string: \\"',
    'and {interact} is still in it',
    '"',
    '',
    '[node name="Braceless" type="Label" parent="."]',
    'text = "No control here."',
    'tooltip_text = "Only its text is read: {not_a_control}"',
    '',
    '[node name="Post" parent="." instance=ExtResource("3_post")]',
    'text = "Its scene gives it a script: {interact}"',
  ];
  assert.deepEqual(checkScene("games/probe/test/unit/fixture_world.tscn", scene.join("\n")), [], "a test's fixture scene does as it likes");
  const problems = checkScene("games/probe/game/world.tscn", scene.join("\r\n"));
  assert.deepEqual(problems.map((problem) => problem.split(" which ")[0]), [
    "games/probe/game/world.tscn:13 names {interact} in braces in the text of node Plain,",
    "games/probe/game/world.tscn:16 names {move_up} in braces in the text of node Scripted,",
    "games/probe/game/world.tscn:20 names {jump} in braces in the text of node Lines,",
    "games/probe/game/world.tscn:24 names {interact} in braces in the text of node Quoted,",
  ]);
  assert.match(problems[0], /only a ControlsLabel \(res:\/\/tiamat\/core\/ui\/controls_label\.gd\) fills/);
});

test("an instance that names a control in braces runs the script of its scene's root", () => {
  const base = fs.mkdtempSync(path.join(os.tmpdir(), "check-code-"));
  const root = path.join(base, "repo");
  try {
    const write = (file, text) => {
      fs.mkdirSync(path.dirname(path.join(root, file)), { recursive: true });
      fs.writeFileSync(path.join(root, file), text, "utf8");
    };
    write("tiamat/core/ui/sign.tscn", [
      '[gd_scene format=3]',
      '[ext_resource type="Script" path="res://tiamat/core/ui/controls_label.gd" id="1_controls"]',
      '[node name="Sign" type="Label"]',
      'script = ExtResource("1_controls")',
      'text = "Plain words"',
      '[node name="Shadow" type="Label" parent="."]',
    ].join("\n"));
    write("games/probe/game/ui/plain.tscn", '[gd_scene format=3]\n[node name="Plain" type="Label"]\ntext = "Hello"\n');
    write("games/probe/game/ui/big_sign.tscn", [
      '[gd_scene format=3]',
      '[ext_resource type="PackedScene" path="res://tiamat/core/ui/sign.tscn" id="1_sign"]',
      '[node name="BigSign" instance=ExtResource("1_sign")]',
      'theme_override_font_sizes/font_size = 16',
    ].join("\n"));
    write("games/probe/game/ui/bare_sign.tscn", [
      '[gd_scene format=3]',
      '[ext_resource type="PackedScene" path="res://tiamat/core/ui/sign.tscn" id="1_sign"]',
      '[node name="BareSign" instance=ExtResource("1_sign")]',
      'script = null',
    ].join("\n"));
    fs.writeFileSync(path.join(base, "outside.tscn"), '[gd_scene format=3]\n[node name="Outside" type="Label"]\n', "utf8");
    write("games/probe/game/world.tscn", [
      '[gd_scene format=3]',
      '[ext_resource type="PackedScene" path="res://tiamat/core/ui/sign.tscn" id="1_sign"]',
      '[ext_resource type="PackedScene" uid="uid://p" path="res://game/ui/plain.tscn" id="2_plain"]',
      '[ext_resource type="PackedScene" path="res://game/ui/big_sign.tscn" id="3_big"]',
      '[ext_resource type="PackedScene" path="res://game/ui/gone.tscn" id="4_gone"]',
      '[ext_resource type="Script" path="res://tiamat/core/ui/controls_label.gd" id="5_controls"]',
      '[ext_resource type="PackedScene" path="res://game/ui/bare_sign.tscn" id="6_bare"]',
      '[ext_resource type="PackedScene" path="res://../../../outside.tscn" id="7_outside"]',
      '[node name="World" type="Node2D"]',
      '[node name="Told" parent="." instance=ExtResource("1_sign")]',
      'text = "Hold {jump} to leap higher."',
      '[node name="Plain" parent="." instance=ExtResource("2_plain")]',
      'text = "Press {interact} to read."',
      '[node name="Big" parent="." instance=ExtResource("3_big")]',
      'text = "Climb with {move_up}."',
      '[node name="Scripted" parent="." instance=ExtResource("2_plain")]',
      'script = ExtResource("5_controls")',
      'text = "Run with {move}."',
      '[node name="Shadow" parent="Told"]',
      'text = "An edited child keeps a script this scene cannot see: {jump}"',
      '[node name="Gone" parent="." instance=ExtResource("4_gone")]',
      'text = "A scene that cannot be read: {jump}"',
      '[node name="Bare" parent="." instance=ExtResource("6_bare")]',
      'text = "Its scene takes the script away: {jump}"',
      '[node name="Cleared" parent="." instance=ExtResource("1_sign")]',
      'script = null',
      'text = "It takes the script away itself: {jump}"',
      '[node name="Outside" parent="." instance=ExtResource("7_outside")]',
      'text = "A path out of the repository is never read: {jump}"',
    ].join("\n"));
    assert.deepEqual(checkCode(root).map((problem) => problem.split(" which ")[0]), [
      "games/probe/game/world.tscn:12 names {interact} in braces in the text of node Plain,",
      "games/probe/game/world.tscn:23 names {jump} in braces in the text of node Bare,",
      "games/probe/game/world.tscn:25 names {jump} in braces in the text of node Cleared,",
    ], "an instance of a plain label is not filled, nor one whose script is taken away; one of a ControlsLabel, through an instance of it too, or that sets the script itself, is");
  } finally {
    fs.rmSync(base, { recursive: true, force: true });
  }
});

test("a link in the repository to a scene outside it is outside, and one to a scene in it is read", { skip: process.platform === "win32" }, () => {
  const base = fs.mkdtempSync(path.join(os.tmpdir(), "check-code-"));
  const root = path.join(base, "repo");
  try {
    const ui = path.join(root, "games/probe/game/ui");
    fs.mkdirSync(ui, { recursive: true });
    fs.writeFileSync(path.join(base, "outside.tscn"), '[gd_scene format=3]\n[node name="Outside" type="Label"]\n', "utf8");
    fs.writeFileSync(path.join(ui, "plain.tscn"), '[gd_scene format=3]\n[node name="Plain" type="Label"]\n', "utf8");
    fs.symlinkSync(path.join(base, "outside.tscn"), path.join(ui, "link_out.tscn"));
    fs.symlinkSync("plain.tscn", path.join(ui, "link_in.tscn"));
    fs.writeFileSync(path.join(root, "games/probe/game/world.tscn"), [
      '[gd_scene format=3]',
      '[ext_resource type="PackedScene" path="res://game/ui/link_out.tscn" id="1_out"]',
      '[ext_resource type="PackedScene" path="res://game/ui/link_in.tscn" id="2_in"]',
      '[node name="World" type="Node2D"]',
      '[node name="LinkedOut" parent="." instance=ExtResource("1_out")]',
      'text = "A scene out of the repository is never read: {jump}"',
      '[node name="LinkedIn" parent="." instance=ExtResource("2_in")]',
      'text = "A scene in it is: {jump}"',
    ].join("\n"), "utf8");
    assert.deepEqual(checkCode(root).map((problem) => problem.split(" which ")[0]), [
      "games/probe/game/world.tscn:7 names {jump} in braces in the text of node LinkedIn,",
    ], "a link is read as the scene it leads to, only where that lies in the repository");
  } finally {
    fs.rmSync(base, { recursive: true, force: true });
  }
});

test("every script keeps its .uid file, and no .uid file outlives its script", () => {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), "check-code-"));
  try {
    const write = (file, text) => {
      fs.mkdirSync(path.dirname(path.join(root, file)), { recursive: true });
      fs.writeFileSync(path.join(root, file), text, "utf8");
    };
    write("tiamat/core/a.gd", "extends Node\n");
    write("tiamat/core/b.gd", "extends Node\n");
    write("tiamat/core/b.gd.uid", "uid://b\n");
    write("tiamat/core/moved.gd.uid", "uid://moved\n");
    write("games/probe/game/c.gd", "extends Node\n");
    write("games/probe/game/c.gd.uid", "uid://c\n");
    assert.deepEqual(checkCode(root), [
      "tiamat/core/a.gd has no a.gd.uid; import the project in Godot and commit the file it writes",
      "tiamat/core/moved.gd.uid belongs to no script; delete it, or move it with its script",
    ]);
  } finally {
    fs.rmSync(root, { recursive: true, force: true });
  }
});
