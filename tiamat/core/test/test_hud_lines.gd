extends GutTest

## The HUD's lines (`HudLine`): told again once at the end of a frame in which
## what they watch changed, an empty part left out and the line hidden while
## empty when it says so; the core's `ControlsLine` names each control the
## game has on the device in use, its `CountLine` tells a tally of the
## world, and its `PlaceLine` the time played, each second.

signal fixture_changed(value: int)

## A line of the parts the test sets, which counts how often it is told.
class _FixtureLine:
	extends HudLine

	var parts := PackedStringArray()
	var told := 0
	var changed: Signal

	func _watch() -> void:
		watch(changed)

	func _get_parts() -> PackedStringArray:
		told += 1
		return parts

var _using_gamepad := false
var _world: Dictionary

func before_each() -> void:
	_using_gamepad = InputPrompts.using_gamepad
	_world = WorldState.to_save_data()

func after_each() -> void:
	InputPrompts.using_gamepad = _using_gamepad
	WorldState.load_save_data(_world)

func test_the_count_line_tells_a_tally_of_the_world_out_of_its_total() -> void:
	WorldState.erase(&"test_hud:found")
	var line := CountLine.new()
	line.title = "Found"
	line.count_flag = &"test_hud:found"
	line.total = 6
	line.hides_when_empty = true
	add_child_autofree(line)
	await get_tree().process_frame
	assert_false(line.visible, "it hides until the first one is found")
	WorldState.add_int(&"test_hud:found", 2)
	await get_tree().process_frame
	assert_true(line.visible)
	assert_eq(line.text, "Found 2/6", "then tells the count of its total")
	line.total = 0
	line.title = ""
	line.hides_when_empty = false
	WorldState.erase(&"test_hud:found")
	await get_tree().process_frame
	assert_eq(line.text, "0", "or the count alone")

func test_the_place_line_tells_the_time_played_each_second() -> void:
	var played := float(GameSession.get("_play_seconds"))
	GameSession.set("_play_seconds", 75.0)
	var line := PlaceLine.new()
	line.shows_place = false
	line.shows_time = false
	line.shows_play_time = true
	add_child_autofree(line)
	await get_tree().process_frame
	assert_eq(line.text, "1:15")
	GameSession.set("_play_seconds", 76.2)
	line._process(0.0)
	assert_eq(line.text, "1:16", "told again as the second turns")
	GameSession.set("_play_seconds", played)
	var still := PlaceLine.new()
	still.shows_place = false
	add_child_autofree(still)
	assert_false(still.is_processing(), "a line that tells no time played waits on what it watches")

func test_a_line_is_told_once_at_the_end_of_a_frame_in_which_what_it_watches_changed() -> void:
	var line := _FixtureLine.new()
	line.changed = fixture_changed
	line.separator = " | "
	line.parts = PackedStringArray(["a", "", "b"])
	add_child_autofree(line)
	await get_tree().process_frame
	assert_eq(line.text, "a | b", "an empty part is left out")
	var told := line.told
	line.parts = PackedStringArray(["c"])
	fixture_changed.emit(1)
	fixture_changed.emit(2)
	assert_eq(line.text, "a | b", "it waits for the end of the frame")
	await get_tree().process_frame
	assert_eq(line.text, "c")
	assert_eq(line.told, told + 1, "once for the frame")

func test_a_line_that_says_so_hides_while_it_has_nothing_to_tell() -> void:
	var line := _FixtureLine.new()
	line.changed = fixture_changed
	add_child_autofree(line)
	line.refresh()
	assert_true(line.visible, "a line shows though empty unless it says so")
	line.hides_when_empty = true
	line.parts = PackedStringArray([""])
	line.refresh()
	assert_false(line.visible)
	line.parts = PackedStringArray(["d"])
	line.refresh()
	assert_true(line.visible)

func test_a_line_that_shrinks_to_fit_keeps_to_its_width() -> void:
	var line := _FixtureLine.new()
	line.changed = fixture_changed
	line.shrinks_to_fit = true
	line.add_theme_font_size_override(&"font_size", 12)
	line.size = Vector2(80, 20)
	add_child_autofree(line)
	line.parts = PackedStringArray(["Day 1"])
	fixture_changed.emit(1)
	await get_tree().process_frame
	assert_eq(line.get_theme_font_size(&"font_size"), 12, "a short text keeps its size")
	line.parts = PackedStringArray(["Floor 100", "Winter 28 23:50", "Thunderstorm"])
	fixture_changed.emit(2)
	await get_tree().process_frame
	assert_lt(line.get_theme_font_size(&"font_size"), 12, "a long one shrinks")
	assert_true(line.clip_text)

func test_the_controls_line_names_each_control_the_game_has_on_the_device_in_use() -> void:
	InputPrompts.using_gamepad = false
	var line := ControlsLine.new()
	var hints: Dictionary[StringName, String] = {&"interact": "use", &"fixture_no_control": "nothing", &"move": "move"}
	line.hints = hints
	add_child_autofree(line)
	await get_tree().process_frame
	assert_eq(line.text, "%s use · %s move" % [InputPrompts.get_prompt(&"interact"), InputPrompts.get_prompt(&"move")], "a control the game has not is left out")
	var keyboard := line.text
	InputPrompts.using_gamepad = true
	InputPrompts.input_method_changed.emit(true)
	await get_tree().process_frame
	assert_eq(line.text, "%s use · %s move" % [InputPrompts.get_prompt(&"interact"), InputPrompts.get_prompt(&"move")])
	assert_ne(line.text, keyboard, "a gamepad names its buttons")
	var locale := TranslationServer.get_locale()
	TranslationServer.set_locale("zh_CN")
	GameSettings.locale_changed.emit("zh_CN")
	await get_tree().process_frame
	assert_eq(line.text, "%s 使用 · 【左摇杆 / 十字键】移动" % InputPrompts.get_prompt(&"interact"), "a stick named in words stands in its marks, a button's letter as it is")
	TranslationServer.set_locale(locale)
	GameSettings.locale_changed.emit(locale)
	InputPrompts.using_gamepad = false

func test_a_controls_line_across_its_place_leaves_out_the_controls_past_its_width() -> void:
	InputPrompts.using_gamepad = false
	var place := Control.new()
	place.size = Vector2(1000, 20)
	add_child_autofree(place)
	var line := ControlsLine.new()
	var hints: Dictionary[StringName, String] = {&"move": "move", &"interact": "use", &"fixture_prompt": "pick"}
	line.hints = hints
	var prompt := func() -> String: return "1-9"
	InputPrompts.register_prompt(&"fixture_prompt", prompt)
	line.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	place.add_child(line)
	await get_tree().process_frame
	await get_tree().process_frame
	var all := line.text
	assert_eq(all, "%s move · %s use · 1-9 pick" % [InputPrompts.get_prompt(&"move"), InputPrompts.get_prompt(&"interact")], "all fit a wide place")
	var font := line.get_theme_font(&"font")
	var two := "%s move · %s use" % [InputPrompts.get_prompt(&"move"), InputPrompts.get_prompt(&"interact")]
	place.size.x = font.get_string_size(two, HORIZONTAL_ALIGNMENT_LEFT, -1.0, line.get_theme_font_size(&"font_size")).x + 4.0
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(line.text, two, "the last that does not fit is left out, never cut")
	assert_lte(line.size.x, place.size.x, "and the line keeps to its place")
	place.size.x = 1000.0
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(line.text, all, "a wider place tells it again")
	InputPrompts.unregister_prompt(&"fixture_prompt", prompt)

func test_the_controls_line_names_a_module_s_control_while_the_module_names_it() -> void:
	InputPrompts.using_gamepad = false
	var line := ControlsLine.new()
	var hints: Dictionary[StringName, String] = {&"fixture_prompt": "pick", &"interact": "use"}
	line.hints = hints
	add_child_autofree(line)
	await get_tree().process_frame
	var interact := "%s use" % InputPrompts.get_prompt(&"interact")
	assert_eq(line.text, interact)
	var prompt := func() -> String: return "1-9"
	InputPrompts.register_prompt(&"fixture_prompt", prompt)
	await get_tree().process_frame
	assert_eq(line.text, "1-9 pick · %s" % interact, "a player added after the HUD brings its control")
	InputPrompts.unregister_prompt(&"fixture_prompt", prompt)
	await get_tree().process_frame
	assert_eq(line.text, interact, "and takes it away when it leaves")
