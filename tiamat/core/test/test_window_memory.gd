extends GutTest

## The window opens where the player left it (`WindowMemory`), a phone
## keeps its full screen (`GameSettingsService.window_mode_for()`), the
## settings offer the full screen and vsync only where the game can have
## them, the full screen follows the window (`FullscreenWatch`), and a web
## game filling a phone's screen turns it the way the game is held
## (`WebScreenTurn`).

const TEST_PATH := "user://window_memory_test.json"
const SETTINGS_PATH := "user://window_memory_settings_test.json"

const SCREEN := Rect2i(0, 0, 1920, 1040)
const SECOND_SCREEN := Rect2i(1920, 0, 2560, 1400)

func after_each() -> void:
	JsonFile.remove(TEST_PATH)
	JsonFile.remove(SETTINGS_PATH)

func test_a_window_on_a_screen_opens_where_it_was() -> void:
	var screens: Array[Rect2i] = [SCREEN, SECOND_SCREEN]
	assert_eq(WindowMemory.place(Rect2i(200, 120, 1280, 720), screens), Rect2i(200, 120, 1280, 720))
	assert_eq(WindowMemory.place(Rect2i(2400, 300, 1280, 720), screens), Rect2i(2400, 300, 1280, 720), "on the second screen")
	assert_eq(WindowMemory.place(Rect2i(-500, 100, 1280, 720), screens), Rect2i(-500, 100, 1280, 720), "half off the left edge, its top still to grab")

func test_a_window_on_a_screen_now_gone_opens_in_the_middle_of_the_first() -> void:
	var screens: Array[Rect2i] = [SCREEN]
	assert_eq(WindowMemory.place(Rect2i(2400, 300, 1280, 720), screens), Rect2i(320, 160, 1280, 720))
	assert_eq(WindowMemory.place(Rect2i(200, -400, 1280, 720), screens), Rect2i(320, 160, 1280, 720), "its top above every screen")

func test_no_window_opens_larger_than_its_screen() -> void:
	var screens: Array[Rect2i] = [SCREEN]
	assert_eq(WindowMemory.place(Rect2i(0, 0, 3840, 2160), screens), Rect2i(0, 0, 1920, 1040))
	assert_eq(WindowMemory.place(Rect2i(5000, 0, 3840, 2160), screens), Rect2i(0, 0, 1920, 1040))

func test_nothing_saved_leaves_the_window_as_the_game_opens_it() -> void:
	var screens: Array[Rect2i] = [SCREEN]
	assert_eq(WindowMemory.place(Rect2i(), screens), Rect2i())
	assert_eq(WindowMemory.place(Rect2i(0, 0, 640, 360), [] as Array[Rect2i]), Rect2i())

func test_the_file_holds_only_values_and_a_wrong_one_is_nothing() -> void:
	JsonFile.write(TEST_PATH, {"rect": [10, 20, 640, 360], "maximized": true})
	var data := WindowMemory.read(TEST_PATH)
	assert_eq(WindowMemory.rect_of(data), Rect2i(10, 20, 640, 360))
	assert_true(bool(data.get("maximized")))
	for wrong: Variant in [[10, 20, 640], ["10", 20, 640, 360], [10, 20, 0, 360], "10,20,640,360"]:
		assert_eq(WindowMemory.rect_of({"rect": wrong}), Rect2i(), "%s is no rect" % [wrong])
	JsonFile.write(TEST_PATH, [1, 2, 3])
	assert_eq(WindowMemory.read(TEST_PATH), {}, "a file of no object reads as nothing")

func test_a_test_run_keeps_no_window() -> void:
	assert_false(WindowMemory.is_kept(), "headless or from the editor")
	WindowMemory.remember(TEST_PATH)
	assert_false(FileAccess.file_exists(TEST_PATH))

func test_a_phone_keeps_its_full_screen_and_a_computer_follows_the_setting() -> void:
	var windowed := DisplayServer.WINDOW_MODE_WINDOWED
	var maximized := DisplayServer.WINDOW_MODE_MAXIMIZED
	var full := DisplayServer.WINDOW_MODE_FULLSCREEN
	assert_eq(GameSettingsService.window_mode_for(false, full, true), -1, "a phone in full screen stays so")
	assert_eq(GameSettingsService.window_mode_for(true, maximized, true), -1, "a phone takes no mode")
	assert_eq(GameSettingsService.window_mode_for(true, windowed, false), full)
	assert_eq(GameSettingsService.window_mode_for(false, full, false), windowed)
	assert_eq(GameSettingsService.window_mode_for(false, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN, false), windowed)
	assert_eq(GameSettingsService.window_mode_for(false, maximized, false), -1, "a maximized window stays maximized")
	assert_eq(GameSettingsService.window_mode_for(true, full, false), -1)

func test_vsync_is_offered_only_where_it_can_be_turned_off() -> void:
	assert_true(GameSettingsService.vsync_offered_on(false, false, false), "a computer, with OpenGL too")
	assert_true(GameSettingsService.vsync_offered_on(false, false, true))
	assert_true(GameSettingsService.vsync_offered_on(false, true, true), "a phone that draws with Vulkan")
	assert_false(GameSettingsService.vsync_offered_on(false, true, false), "a phone that draws with OpenGL keeps vsync on")
	assert_false(GameSettingsService.vsync_offered_on(true, false, false), "a browser draws at the screen's pace")
	assert_false(GameSettingsService.vsync_offered_on(true, true, true))
	assert_eq(GameSettingsService.is_vsync_offered(), not OS.has_feature("web") and not OS.has_feature("mobile"), "here, on a computer")

func test_the_full_screen_is_offered_only_where_the_game_can_fill_the_screen() -> void:
	assert_true(GameSettingsService.fullscreen_offered_on(false, false, false), "a computer")
	assert_true(GameSettingsService.fullscreen_offered_on(true, false, true), "a browser that lets a page fill the screen")
	assert_false(GameSettingsService.fullscreen_offered_on(true, false, false), "an iPhone's browser, or a web app installed full screen")
	assert_false(GameSettingsService.fullscreen_offered_on(false, true, false), "a phone's game always fills its screen")
	assert_eq(GameSettingsService.is_fullscreen_offered(), not OS.has_feature("web") and not OS.has_feature("mobile"), "here, on a computer")
	assert_true(FullscreenWatch.is_full_screen(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN))
	assert_false(FullscreenWatch.is_full_screen(DisplayServer.WINDOW_MODE_MAXIMIZED))

func test_the_setting_follows_a_window_that_left_or_entered_the_full_screen() -> void:
	var settings := GameSettingsService.new()
	settings.settings_path = SETTINGS_PATH
	add_child_autofree(settings)
	settings.set_fullscreen(true)
	watch_signals(settings)
	settings.follow_window(true)
	assert_signal_not_emitted(settings, "changed", "a window as the setting asks changes nothing")
	settings.follow_window(false)
	assert_false(settings.fullscreen, "the player left the full screen the system's way")
	assert_signal_emit_count(settings, "changed", 1)
	await get_tree().process_frame
	var saved: Variant = JsonFile.read(SETTINGS_PATH)
	assert_false(bool((saved as Dictionary)["display"]["fullscreen"]), "and the game opens windowed next time")
	settings.follow_window(true)
	assert_true(settings.fullscreen)

func test_a_watch_skips_the_look_just_after_the_game_asked_the_window() -> void:
	var watch: FullscreenWatch = autofree(FullscreenWatch.new())
	watch_signals(watch)
	watch.asked()
	watch.look()
	assert_signal_not_emitted(watch, "looked", "the window may be on its way")
	watch.look()
	# A test run's window fills no screen.
	assert_signal_emitted_with_parameters(watch, "looked", [false])

func test_a_web_game_filling_the_screen_turns_it_the_way_the_game_is_held() -> void:
	assert_eq(WebScreenTurn.turn_for(DisplayServer.SCREEN_SENSOR_LANDSCAPE), "landscape", "either way wider than tall")
	assert_eq(WebScreenTurn.turn_for(DisplayServer.SCREEN_SENSOR_PORTRAIT), "portrait")
	assert_eq(WebScreenTurn.turn_for(DisplayServer.SCREEN_LANDSCAPE), "landscape-primary")
	assert_eq(WebScreenTurn.turn_for(DisplayServer.SCREEN_REVERSE_PORTRAIT), "portrait-secondary")
	assert_eq(WebScreenTurn.turn_for(DisplayServer.SCREEN_SENSOR), "", "a game held any way up turns no screen")
	assert_eq(WebScreenTurn.turn_for(-1), "")
	assert_false(WebScreenTurn.new().follow(DisplayServer.SCREEN_SENSOR_LANDSCAPE), "off the web, no browser to turn")

func test_the_engine_s_full_screen_shortcut_is_followed_and_reaches_nothing_else() -> void:
	var watch := FullscreenWatch.new()
	add_child_autofree(watch)
	watch.asked()
	watch_signals(watch)
	var key := InputEventKey.new()
	key.keycode = KEY_ENTER
	key.pressed = true
	get_viewport().push_input(key)
	assert_false(get_viewport().is_input_handled(), "Enter alone is the game's")
	key = InputEventKey.new()
	key.keycode = KEY_ENTER
	key.alt_pressed = true
	key.pressed = true
	get_viewport().push_input(key)
	assert_true(get_viewport().is_input_handled(), "Alt+Enter answers no menu and no talk")
	await get_tree().process_frame
	assert_signal_emit_count(watch, "looked", 1, "and the setting follows the window at once")
