extends GutTest

## The hints a player reads once (`HintData`): `SHOW_HINT` shows one unless it
## showed before in any save or the player turned hints off, and its text
## names each control as the device in use performs it, anew on a line that
## shows it when the player picks up another device, and in Chinese a name
## that is a Chinese word in its marks, without spaces around them. A hint
## of play waits while a menu or a talk holds the controls, and goes when the
## player turns hints off there, to show another time.

const ContentFixture := preload("res://tiamat/core/test/content_fixture.gd")
const TEST_PATH := "user://test_hints/profile.json"
const LOCK := &"test_hints"

var _saved_path: String
var _saved: Dictionary
var _hints_setting: bool
var _shown: Array[String] = []

func before_each() -> void:
	_saved_path = GameProfile.profile_path
	_saved = GameProfile.to_save_data()
	_hints_setting = GameSettings.hints
	GameProfile.profile_path = TEST_PATH
	GameProfile.load_save_data({})
	GameSettings.hints = true
	_shown.clear()
	GameEvents.hint_requested.connect(_on_hint)
	ContentFixture.use(self, [_hint(&"fixture_walk", "Walk with {move}, talk with {interact}.")])

func after_each() -> void:
	InputLock.unlock(LOCK)
	InputPrompts.call("_set_using_touch", false)
	GameEvents.hint_requested.disconnect(_on_hint)
	ContentRegistry.active = ContentDB
	GameSettings.hints = _hints_setting
	GameProfile.load_save_data(_saved)
	GameProfile.write_now()
	GameProfile.profile_path = _saved_path
	for path: String in [TEST_PATH, TEST_PATH + ".tmp"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

func test_a_hint_names_each_control_as_the_device_in_use_performs_it() -> void:
	var expected := "Walk with %s, talk with %s." % [InputPrompts.get_move_prompt(), InputPrompts.get_action_prompt(&"interact")]
	assert_eq(HintData.find(&"fixture_walk").get_message(), expected)
	assert_eq(HintData.get_controls("{interact} {move} {interact}"), PackedStringArray(["interact", "move"]))

func test_a_chinese_hint_joins_a_control_s_chinese_name_to_its_words() -> void:
	var locale := TranslationServer.get_locale()
	TranslationServer.set_locale("zh_CN")
	var hint := HintData.new()
	hint.text = "用 {move} 移动，按 {interact} 使用身旁的东西。"
	var using_gamepad := InputPrompts.using_gamepad
	var style := InputPrompts.gamepad_style
	InputPrompts.using_gamepad = true
	InputPrompts.gamepad_style = InputPromptService.GamepadStyle.XBOX
	var button := InputPrompts.get_action_prompt(&"interact")
	assert_eq(hint.get_message(), "用【左摇杆 / 十字键】移动，按 %s 使用身旁的东西。" % button, "the sticks' words in their marks join, the button's letter stands apart")
	InputPrompts.using_gamepad = using_gamepad
	InputPrompts.gamepad_style = style
	InputPrompts.call("_set_using_touch", true)
	assert_true(hint.get_message().begins_with("用【摇杆】移动，按【"), "on touch, the stick's and the button's names in their marks join their words: %s" % hint.get_message())
	TranslationServer.set_locale(locale)

func test_a_hint_on_a_line_names_its_controls_anew_on_another_device() -> void:
	var line := StatusLine.new()
	line.shows_hints = true
	line.shows_toasts = false
	add_child_autofree(line)
	line.set_process(false)
	line.show_message("Fixture first")
	GameRules.run_actions(PackedStringArray(["SHOW_HINT fixture_walk"]))
	assert_eq(line.get_waiting(), PackedStringArray([HintData.find(&"fixture_walk").get_message()]))
	var on_touch := "Walk with %s, talk with %s." % [tr("Stick"), GameSettings.bindings.get_label(&"interact")]
	InputPrompts.call("_set_using_touch", true)
	assert_eq(line.text, "Fixture first", "a message that is no hint stays as it is")
	line._process(line.seconds_per_message)
	assert_eq(line.text, on_touch, "a waiting hint names the controls of the device in use when it shows")
	InputPrompts.call("_set_using_touch", false)
	assert_eq(line.text, HintData.find(&"fixture_walk").get_message(), "and the one on show, when the player picks up the keyboard")
	assert_ne(line.text, on_touch)

func test_a_waiting_hint_stays_as_long_as_its_text_takes_to_read_when_it_shows() -> void:
	var on_keyboard := HintData.find(&"fixture_walk").get_message()
	InputPrompts.call("_set_using_touch", true)
	var on_touch := HintData.find(&"fixture_walk").get_message()
	var shorter_on_touch := on_touch.length() < on_keyboard.length()
	InputPrompts.call("_set_using_touch", shorter_on_touch)
	var line := StatusLine.new()
	line.shows_hints = true
	line.shows_toasts = false
	line.seconds_per_hint = 0.1
	add_child_autofree(line)
	line.set_process(false)
	line.show_message("Fixture first")
	GameRules.run_actions(PackedStringArray(["SHOW_HINT fixture_walk"]))
	var queued := line.get_waiting()[0]
	InputPrompts.call("_set_using_touch", not shorter_on_touch)
	line._process(line.seconds_per_message)
	var shown := line.text
	assert_gt(shown.length(), queued.length(), "the device picked up names the controls at more length")
	line._process(GameText.reading_seconds(queued) + 0.01)
	assert_eq(line.text, shown, "the time to read the text it shows, not the one it waited with")
	line._process(GameText.reading_seconds(shown) - GameText.reading_seconds(queued))
	assert_eq(line.text, "")

func test_a_hint_of_play_waits_while_a_menu_or_a_talk_holds_the_controls() -> void:
	var line := StatusLine.new()
	line.shows_hints = true
	add_child_autofree(line)
	line.set_process(false)
	var hint := HintData.find(&"fixture_walk").get_message()
	InputLock.lock(LOCK)
	GameRules.run_actions(PackedStringArray(["SHOW_HINT fixture_walk"]))
	assert_eq(line.text, "", "a talk holds the controls: the hint of how to walk waits")
	line.show_message("Fixture toast")
	assert_eq(line.text, "Fixture toast", "a message that is no hint shows meanwhile")
	line._process(60.0)
	assert_eq(line.text, "", "and the hint waits on after it")
	InputLock.unlock(LOCK)
	assert_eq(line.text, hint, "play goes on: the hint shows")
	line._process(1.0)
	InputLock.lock(LOCK)
	assert_eq(line.text, "", "a talk that opens over it sends it back to wait")
	assert_eq(line.get_waiting(), PackedStringArray([hint]))
	InputLock.unlock(LOCK)
	assert_eq(line.text, hint, "and once it ends the hint shows again")
	line._process(maxf(line.seconds_per_hint, GameText.reading_seconds(hint)) - 0.5)
	assert_eq(line.text, hint, "for as long as it shows at first")

func test_hints_turned_off_go_and_one_never_read_shows_another_time() -> void:
	var line := StatusLine.new()
	line.shows_hints = true
	add_child_autofree(line)
	line.set_process(false)
	var hint := HintData.find(&"fixture_walk").get_message()
	InputLock.lock(LOCK)
	GameRules.run_actions(PackedStringArray(["SHOW_HINT fixture_walk"]))
	line.show_message("Fixture toast")
	assert_eq(line.get_waiting(), PackedStringArray([hint]), "the hint of play waits under the menu")
	# Turned off in that menu.
	GameSettings.hints = false
	GameSettings.changed.emit()
	assert_eq(line.get_waiting(), PackedStringArray(), "the hint no longer waits")
	assert_eq(line.text, "Fixture toast", "what is no hint stays")
	InputLock.unlock(LOCK)
	line._process(60.0)
	assert_eq(line.text, "", "no hint shows once play goes on")
	assert_false(GameRules.check("HINT_SHOWN fixture_walk"), "never read, it counts as not shown")
	GameSettings.hints = true
	GameRules.run_actions(PackedStringArray(["SHOW_HINT fixture_walk"]))
	assert_eq(line.text, hint, "and shows the next time it is asked for")

func test_a_hint_on_show_goes_when_hints_are_turned_off() -> void:
	HintData.find(&"fixture_walk").waits_for_play = false
	var line := StatusLine.new()
	line.shows_hints = true
	add_child_autofree(line)
	line.set_process(false)
	GameRules.run_actions(PackedStringArray(["SHOW_HINT fixture_walk"]))
	line.show_message("Fixture toast")
	assert_eq(line.text, HintData.find(&"fixture_walk").get_message())
	GameSettings.hints = false
	GameSettings.changed.emit()
	assert_eq(line.text, "Fixture toast", "the message after it shows in its place")
	assert_true(GameRules.check("HINT_SHOWN fixture_walk"), "read, it stays shown")

func test_a_hint_about_what_holds_the_controls_shows_there() -> void:
	HintData.find(&"fixture_walk").waits_for_play = false
	var line := StatusLine.new()
	line.shows_hints = true
	add_child_autofree(line)
	line.set_process(false)
	InputLock.lock(LOCK)
	GameRules.run_actions(PackedStringArray(["SHOW_HINT fixture_walk"]))
	assert_eq(line.text, HintData.find(&"fixture_walk").get_message())
	InputLock.unlock(LOCK)
	assert_eq(line.text, HintData.find(&"fixture_walk").get_message(), "and stays when play goes on")

func test_a_hint_shows_once_across_every_save() -> void:
	assert_false(GameRules.check("HINT_SHOWN fixture_walk"))
	assert_true(GameRules.run_actions(PackedStringArray(["SHOW_HINT fixture_walk"])))
	assert_eq(_shown.size(), 1)
	assert_true(GameRules.check("HINT_SHOWN fixture_walk"))
	assert_true(GameRules.run_actions(PackedStringArray(["SHOW_HINT fixture_walk"])), "a hint that showed still succeeds")
	assert_eq(_shown.size(), 1, "and stays quiet")
	assert_true(GameProfile.get_bool(HintData.get_shown_flag(&"fixture_walk")), "the profile keeps it, not a save's world")

func test_no_hint_shows_while_hints_are_off_and_one_passed_over_shows_once_they_are_on() -> void:
	GameSettings.hints = false
	assert_true(GameRules.run_actions(PackedStringArray(["SHOW_HINT fixture_walk"])))
	assert_eq(_shown.size(), 0)
	assert_false(GameRules.check("HINT_SHOWN fixture_walk"))
	GameSettings.hints = true
	GameRules.run_actions(PackedStringArray(["SHOW_HINT fixture_walk"]))
	assert_eq(_shown.size(), 1)

func test_content_names_hints_that_exist_and_controls_the_game_has() -> void:
	assert_eq(GameRules.validate_actions(PackedStringArray(["SHOW_HINT fixture_walk"])), PackedStringArray())
	assert_string_contains("\n".join(GameRules.validate_actions(PackedStringArray(["SHOW_HINT fixture_swim"]))), "unknown hint 'fixture_swim'")
	assert_eq(HintData.find(&"fixture_walk").find_problems(ContentRegistry.active), PackedStringArray())
	assert_eq(_hint(&"fixture_empty", " ").find_problems(ContentRegistry.active), PackedStringArray(["has no text"]))
	assert_eq(_hint(&"fixture_fly", "Fly with {fixture_fly}.").find_problems(ContentRegistry.active), PackedStringArray(["names unknown control 'fixture_fly'"]))

func _hint(id: StringName, text: String) -> HintData:
	var hint := HintData.new()
	hint.id = id
	hint.text = text
	return hint

func _on_hint(message: String, _hint_id: StringName) -> void:
	_shown.append(message)
