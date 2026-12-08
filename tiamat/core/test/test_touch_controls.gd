extends GutTest

## The controls of a touchscreen (`TouchControlsService`): a finger picks
## touch and names the controls by their buttons; in play the stick walks, the
## game's buttons press their actions and the corner button pauses; under a
## menu only the corner button shows, and it cancels; on the title nothing
## shows; going back, as Android's back button does, closes what is open or
## pauses play, and on the title has the scene go back a step before the game
## quits; a button shown only in reach of something to use waits hidden
## until the player stands at one; a HUD line with a `TouchClearance` draws back from the controls that
## show; and the player's size and side of them, which the settings offer on a
## device played by touch, place them.

# A scene with a page to go back from, as a title's other page.
class PagedScene extends Node:
	var page := 1

	func go_back() -> bool:
		if page == 0:
			return false
		page = 0
		return true

var _menu: PauseMenu
var _touch_size: GameSettingsService.TouchSize
var _touch_stick_right := false
var _touch_opacity := 1.0
# The game's controls whose buttons show only in reach of something to use:
# here every button shows, as the tests ask of the core's interact.
var _in_reach: Array[ControlAction] = []

func before_each() -> void:
	_touch_size = GameSettings.touch_size
	_touch_stick_right = GameSettings.touch_stick_right
	_touch_opacity = GameSettings.touch_opacity
	_in_reach.clear()
	for control: ControlAction in GameSettings.bindings.get_controls():
		if control.touch_button_in_reach:
			_in_reach.append(control)
			control.touch_button_in_reach = false
	TouchControls._game_actions_known = false
	InputPrompts.call("_set_using_touch", false)
	TouchControls._process(0.0)

func after_each() -> void:
	GameSettings.touch_size = _touch_size
	GameSettings.touch_stick_right = _touch_stick_right
	GameSettings.touch_opacity = _touch_opacity
	for control: ControlAction in GameSettings.bindings.get_controls():
		control.touch_button_in_reach = _in_reach.has(control)
	TouchControls._game_actions_known = false
	InputPrompts.call("_set_using_touch", false)
	InputPrompts.call("_set_using_gamepad", false)
	InputLock.clear()
	TouchControls._process(0.0)
	for action: StringName in TouchStick.MOVE_ACTIONS + [&"interact"]:
		Input.action_release(action)
	Input.flush_buffered_events()

func test_a_finger_picks_touch_and_a_key_takes_it_back() -> void:
	watch_signals(InputPrompts)
	InputPrompts._input(_touch(0, Vector2(10, 10), true))
	assert_true(InputPrompts.using_touch)
	assert_signal_emitted(InputPrompts, "input_method_changed", "prompts on screen name the buttons")
	assert_eq(InputPrompts.get_action_prompt(&"interact"), GameSettings.bindings.get_label(&"interact"), "a control is named as its button names it")
	assert_eq(InputPrompts.get_move_prompt(), tr("Stick"))
	var tap := InputEventMouseButton.new()
	tap.device = InputEvent.DEVICE_ID_EMULATION
	tap.button_index = MOUSE_BUTTON_LEFT
	tap.pressed = true
	InputPrompts._input(tap)
	assert_true(InputPrompts.using_touch, "the click the engine makes of a finger keeps touch")
	var key := InputEventKey.new()
	key.physical_keycode = KEY_E
	key.pressed = true
	InputPrompts._input(key)
	assert_false(InputPrompts.using_touch, "a key goes back to the keyboard")
	assert_ne(InputPrompts.get_move_prompt(), tr("Stick"))

func test_nothing_shows_without_touch_or_out_of_play() -> void:
	_play()
	TouchControls._process(0.0)
	assert_false(TouchControls.is_showing(), "a keyboard player sees no touch controls")
	remove_child(_menu)
	InputPrompts.call("_set_using_touch", true)
	TouchControls._process(0.0)
	assert_false(TouchControls.is_showing(), "the title is tapped, so nothing shows there")
	assert_eq(TouchControls.back_action(), &"", "and going back from it quits")

func test_in_play_the_stick_walks_and_the_game_s_buttons_show() -> void:
	_play()
	_use_touch()
	assert_true(TouchControls.is_showing())
	var actions := TouchControls.get_shown_actions()
	assert_true(actions.has(&"interact"), "the core's interact has a button")
	assert_false(actions.has(&"move_up"), "the moves are the stick's")
	assert_false(actions.has(&"pause"), "the pause is the corner's")
	assert_eq(actions, TouchControlsService.game_touch_actions())
	var view := get_viewport().get_visible_rect()
	assert_true(view.encloses(TouchControls.safe_rect()), "the clear part of the screen lies in the view")
	for control: Control in [TouchControls.get_stick(), TouchControls.get_node("Back"), TouchControls.get_node("Button_interact")]:
		assert_true(view.encloses(control.get_rect()), "%s lies in the view" % control.name)
	assert_eq(TouchControls.get_button(&"interact"), TouchControls.get_node("Button_interact"), "a game's button, by its action")
	assert_eq(TouchControls.get_button(&"pause"), TouchControls.get_node("Back"), "the corner's, by the action it sends")
	assert_null(TouchControls.get_button(&"move_up"), "the stick's moves have none")
	var stick := TouchControls.get_stick()
	assert_true(stick.visible, "something walks, so the stick shows")
	var center := stick.get_center()
	TouchControls._input(_touch(1, center, true))
	TouchControls._input(_drag(1, center + Vector2(stick.radius, 0)))
	var walk := Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
	assert_almost_eq(walk.x, 1.0, 0.01, "a finger at the ring's edge walks at full speed")
	assert_almost_eq(walk.y, 0.0, 0.01)
	TouchControls._input(_drag(1, center + Vector2(0, -stick.radius * 0.1)))
	assert_eq(Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down"), Vector2.ZERO, "inside the dead zone the player stands")
	TouchControls._input(_drag(1, center + Vector2(0, -stick.radius * 0.6)))
	assert_lt(Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down").y, 0.0)
	TouchControls._input(_touch(1, center, false))
	assert_eq(Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down"), Vector2.ZERO, "lifting the finger stops the walk")

func test_the_player_looking_away_lets_go_of_every_control() -> void:
	_play()
	_use_touch()
	var stick := TouchControls.get_stick()
	var button := TouchControls.get_node("Button_interact") as TouchButton
	# What a phone says, what a desktop says, and all a browser says.
	for away: int in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT, Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		TouchControls._input(_touch(1, stick.get_center(), true))
		TouchControls._input(_drag(1, stick.get_center() + Vector2(stick.radius, 0)))
		TouchControls._input(_touch(2, button.get_center(), true))
		Input.flush_buffered_events()
		assert_true(Input.is_action_pressed(&"interact"))
		TouchControls.notification(away)
		Input.flush_buffered_events()
		assert_eq(Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down"), Vector2.ZERO, "the walk stops (%d)" % away)
		assert_false(Input.is_action_pressed(&"interact"), "the button lets go (%d)" % away)
		TouchControls._input(_touch(1, stick.get_center(), false))
		TouchControls._input(_touch(2, button.get_center(), false))

func test_the_stick_hides_where_nothing_walks() -> void:
	_play(false)
	_use_touch()
	assert_true(TouchControls.is_showing())
	assert_false(TouchControls.get_stick().visible)

func test_a_button_holds_its_action_while_the_finger_is_on_it() -> void:
	_play()
	_use_touch()
	var button := TouchControls.get_node("Button_interact") as TouchButton
	assert_not_null(button)
	assert_eq(button.label, GameSettings.bindings.get_label(&"interact"))
	TouchControls._input(_touch(2, button.get_center(), true))
	Input.flush_buffered_events()
	assert_true(Input.is_action_pressed(&"interact"))
	TouchControls._input(_touch(2, button.get_center(), false))
	Input.flush_buffered_events()
	assert_false(Input.is_action_pressed(&"interact"))

func test_a_button_s_name_never_draws_smaller_than_a_phone_reads() -> void:
	var button := TouchButton.new()
	button.radius = 30.0
	add_child_autofree(button)
	var font := button.get_theme_default_font()
	var smallest := ReadableText.min_font_size(button.get_viewport_rect().size)
	var room := button.radius * TouchButton.LABEL_ROOM
	var width := func(text: String, font_size: int) -> float: return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	button.label = "Use"
	var short := button.get_label_lines(font)
	assert_eq(short["lines"], PackedStringArray(["Use"]))
	assert_gt(short["font_size"], smallest, "a short name draws large")
	button.label = "Pick up them all"
	assert_gt(width.call(button.label, smallest), room, "too wide for one line a phone reads")
	var two := button.get_label_lines(font)
	assert_eq(two["lines"], PackedStringArray(["Pick up", "them all"]), "split at the space nearest its middle")
	assert_gte(two["font_size"], smallest)
	for line: String in two["lines"]:
		assert_lte(width.call(line, two["font_size"]), room, "each line keeps inside the button")
	button.label = "Interagierenden"
	var word := button.get_label_lines(font)
	var cut: String = (word["lines"] as PackedStringArray)[0]
	assert_eq(word["font_size"], smallest, "a word too wide draws at what a phone reads")
	assert_true(cut.ends_with("…") and width.call(cut, smallest) <= room, "and is cut to the button with an ellipsis")

func test_a_finger_on_a_button_that_goes_lets_go_and_lifts_on_nothing() -> void:
	_play()
	_use_touch()
	var button := TouchControls.get_node("Button_interact") as TouchButton
	var at := button.get_center()
	TouchControls._input(_touch(4, at, true))
	Input.flush_buffered_events()
	assert_true(Input.is_action_pressed(&"interact"))
	TouchControls.go_back()
	Input.flush_buffered_events()
	TouchControls._process(0.0)
	Input.flush_buffered_events()
	assert_false(Input.is_action_pressed(&"interact"), "the button lets go as the menu takes it away")
	assert_false(is_instance_valid(button), "and is gone at once")
	await get_tree().process_frame
	var drag := InputEventScreenDrag.new()
	drag.index = 4
	drag.position = at + Vector2(2, 0)
	TouchControls._input(drag)
	TouchControls._input(_touch(4, at, false))
	Input.flush_buffered_events()
	assert_false(Input.is_action_pressed(&"interact"), "the finger still down moves and lifts on nothing")
	assert_true(_menu.visible, "and touches nothing")

func test_a_button_shown_in_reach_waits_hidden_in_its_place_until_something_is() -> void:
	var interact: ControlAction = null
	for control: ControlAction in GameSettings.bindings.get_controls():
		if control.action == &"interact":
			interact = control
	interact.touch_button_in_reach = true
	TouchControls._game_actions_known = false
	_play()
	_use_touch()
	var button := TouchControls.get_node("Button_interact") as TouchButton
	var place := button.get_rect()
	assert_false(button.visible, "with nothing to use, the button waits hidden")
	assert_false(TouchControls.get_shown_actions().has(&"interact"))
	assert_false(TouchControls.get_covered_rects().any(func(rect: Rect2) -> bool: return rect.is_equal_approx(place)), "and covers nothing")
	var controller := InteractionController.new()
	add_child_autofree(controller)
	var item := Interactable.new()
	add_child_autofree(item)
	controller._on_area_entered(item)
	TouchControls._process(0.0)
	assert_true(button.visible, "the player stands at something, so it shows")
	assert_true(button.get_rect().is_equal_approx(place), "in its own place")
	assert_true(TouchControls.get_shown_actions().has(&"interact"))
	TouchControls._input(_touch(3, button.get_center(), true))
	Input.flush_buffered_events()
	assert_true(Input.is_action_pressed(&"interact"))
	item.enabled = false
	TouchControls._process(0.0)
	Input.flush_buffered_events()
	assert_false(button.visible, "and hides once nothing is left to use")
	assert_false(Input.is_action_pressed(&"interact"), "letting go of a finger still on it")

func test_a_finger_on_the_stick_as_it_hides_lets_go_and_moves_nothing() -> void:
	_play()
	_use_touch()
	var stick := TouchControls.get_stick()
	var center := stick.get_center()
	TouchControls._input(_touch(0, center, true))
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = center + Vector2(stick.radius, 0)
	TouchControls._input(drag)
	Input.flush_buffered_events()
	assert_true(Input.is_action_pressed(&"move_right"))
	TouchControls.go_back()
	Input.flush_buffered_events()
	TouchControls._process(0.0)
	assert_false(stick.visible)
	assert_false(Input.is_action_pressed(&"move_right"), "the stick lets go as the menu takes it away")
	assert_false((TouchControls.get("_fingers") as Dictionary).has(0), "the finger is the menu's now")
	TouchControls._input(drag)
	Input.flush_buffered_events()
	assert_false(Input.is_action_pressed(&"move_right"), "and moving it walks nothing")

func test_a_second_finger_taps_beside_the_controls_while_the_first_walks() -> void:
	_play()
	_use_touch()
	var view := get_viewport().get_visible_rect()
	# The mouse events that reach the game, where they land in the view.
	var clicks: Array[bool] = []
	var landed: Array[Vector2] = []
	var watch := func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			clicks.append(event.pressed)
			landed.append(get_tree().root.get_final_transform().affine_inverse() * (event as InputEventMouseButton).position)
	get_tree().root.window_input.connect(watch)
	var stick := TouchControls.get_stick()
	TouchControls._input(_touch(0, stick.get_center(), true))
	var at := view.get_center()
	TouchControls._input(_touch(1, at, true))
	await wait_process_frames(2)
	assert_eq(clicks, [true] as Array[bool], "the second finger presses where it taps")
	assert_true(landed.size() == 1 and landed[0].distance_to(at) < 1.0, "at %s" % [landed])
	assert_true(get_viewport().get_mouse_position().distance_to(at) < 1.0, "the pointer is there")
	assert_true(InputPrompts.using_touch, "and is read as a finger")
	TouchControls._input(_touch(1, at, false))
	await wait_process_frames(2)
	assert_eq(clicks, [true, false] as Array[bool], "and lets go where it lifts")
	TouchControls._input(_touch(0, stick.get_center(), false))
	TouchControls._input(_touch(0, at, true))
	TouchControls._input(_touch(0, at, false))
	await wait_process_frames(2)
	assert_eq(clicks, [true, false] as Array[bool], "the first finger is the engine's to make a mouse of")
	get_tree().root.window_input.disconnect(watch)

func test_going_back_pauses_play_and_closes_what_is_open() -> void:
	_play()
	_use_touch()
	assert_eq(TouchControls.back_action(), &"pause")
	var corner := TouchControls.get_node("Back") as TouchButton
	assert_true(corner.visible)
	assert_eq(corner.sign_shown, TouchButton.Sign.PAUSE)
	TouchControls.go_back()
	Input.flush_buffered_events()
	assert_true(_menu.visible, "back in play opens the pause menu")
	TouchControls._process(0.0)
	assert_eq(TouchControls.back_action(), &"ui_cancel")
	assert_eq(TouchControls.get_shown_actions(), [] as Array[StringName], "the menu is tapped, so the game's buttons go")
	assert_false(TouchControls.get_stick().visible)
	assert_true(corner.visible, "the corner button closes the menu")
	assert_eq(corner.sign_shown, TouchButton.Sign.BACK)
	TouchControls._input(_touch(3, corner.get_center(), true))
	TouchControls._input(_touch(3, corner.get_center(), false))
	Input.flush_buffered_events()
	assert_false(_menu.visible, "and so does back")

func test_on_the_title_going_back_takes_the_scene_s_step_before_quitting() -> void:
	assert_eq(TouchControls.back_action(), &"", "nothing to close or pause")
	var title := GameTitleBase.new()
	assert_false(title.go_back(), "a title of one page has no step to go back")
	title.free()
	var scene := PagedScene.new()
	get_tree().root.add_child(scene)
	var before := get_tree().current_scene
	get_tree().current_scene = scene
	var stepped := TouchControls.back_step()
	var again := TouchControls.back_step()
	# A test run asks to quit without quitting (`GameSession.quits`).
	GameSession.quits = false
	watch_signals(GameSession)
	TouchControls.go_back()
	GameSession.quits = true
	get_tree().current_scene = before
	assert_true(stepped, "the scene goes back a step")
	assert_eq(scene.page, 0)
	assert_false(again, "and then going back quits")
	assert_signal_emit_count(GameSession, "quitting", 1, "through the session")
	scene.free()

func test_a_hud_line_draws_back_from_the_controls_that_show() -> void:
	_play()
	var view := get_viewport().get_visible_rect()
	var hud := CanvasLayer.new()
	add_child_autofree(hud)
	var line := Label.new()
	line.clip_text = true
	hud.add_child(line)
	var clearance := TouchClearance.new()
	line.add_child(clearance)
	_use_touch()
	var stick := TouchControls.get_stick().get_rect()
	line.position = Vector2(0.0, stick.get_center().y - 8.0)
	line.size = Vector2(view.size.x, 16.0)
	TouchControls._layout()
	assert_true(TouchControls.get_covered_rects().any(func(covered: Rect2) -> bool: return covered.position.is_equal_approx(stick.position) and covered.size.distance_to(stick.size) < 0.01), "the stick covers its square")
	var rect := line.get_global_rect()
	assert_almost_eq(rect.position.x, stick.end.x, 0.5, "the line's left side draws back from the stick")
	assert_lt(rect.end.x, view.end.x, "and its right side from the buttons")
	for covered: Rect2 in TouchControls.get_covered_rects():
		assert_false(covered.intersects(rect.grow(-0.5)), "no control sits on the line")
	assert_almost_eq(clearance.get_drawn_back().x, stick.end.x, 0.5)
	InputPrompts.call("_set_using_touch", false)
	TouchControls._process(0.0)
	assert_eq(TouchControls.get_covered_rects(), [] as Array[Rect2])
	assert_eq([line.position.x, line.size.x], [0.0, view.size.x], "the line goes back when they hide")
	assert_eq(clearance.get_drawn_back(), Vector2.ZERO)

func test_a_line_kept_clear_of_a_phone_s_camera_draws_back_from_the_controls_too() -> void:
	_play()
	var view := get_viewport().get_visible_rect()
	var hud := CanvasLayer.new()
	add_child_autofree(hud)
	var line := Label.new()
	line.clip_text = true
	hud.add_child(line)
	var clearance := TouchClearance.new()
	line.add_child(clearance)
	var safe_area := HudSafeArea.new()
	hud.add_child(safe_area)
	_use_touch()
	var stick := TouchControls.get_stick().get_rect()
	line.anchor_right = 1.0
	line.offset_left = 0.0
	line.offset_right = 0.0
	line.offset_top = stick.get_center().y - 8.0
	line.offset_bottom = stick.get_center().y + 8.0
	clearance.refresh()
	assert_almost_eq(line.get_global_rect().position.x, stick.end.x, 0.5, "the line starts right of the stick")
	# The camera at the left, narrower than the stick's reach.
	safe_area.fit_to(Rect2(20, 0, view.size.x - 20, view.size.y))
	assert_almost_eq(line.get_global_rect().position.x, stick.end.x, 0.5, "still right of the stick, the camera's strip behind it")
	InputPrompts.call("_set_using_touch", false)
	TouchControls._process(0.0)
	assert_almost_eq(line.offset_left, 20.0, 0.01, "the controls gone, the line keeps clear of the camera")
	safe_area.fit_to(view)
	assert_eq([line.offset_left, line.offset_right], [0.0, 0.0], "and goes back where it was laid out")

func test_a_line_with_no_room_left_between_the_controls_rises_above_them() -> void:
	_play()
	var hud := CanvasLayer.new()
	add_child_autofree(hud)
	var line := Label.new()
	hud.add_child(line)
	var clearance := TouchClearance.new()
	line.add_child(clearance)
	_use_touch()
	var button := _rightmost_control()
	line.position = Vector2(button.position.x - 2.0, button.get_center().y - 8.0)
	line.size = Vector2(button.size.x + 4.0, 16.0)
	clearance.refresh()
	assert_eq(clearance.get_risen(), 0.0, "with no text it needs no room, and keeps its place")
	# Settled first: the text that comes later is all that measures it again.
	await get_tree().process_frame
	line.text = "Autosaved, and a good deal more besides"
	await get_tree().process_frame
	var rect := line.get_global_rect()
	assert_gt(clearance.get_risen(), 0.0, "its text needs more room than the controls leave: it rises")
	assert_eq(clearance.get_drawn_back(), Vector2.ZERO, "rather than draw back")
	assert_lt(rect.end.y, button.position.y + 0.5, "above the control it sat on")
	for covered: Rect2 in TouchControls.get_covered_rects():
		assert_false(covered.intersects(rect.grow(-0.5)), "and every other one")
	InputPrompts.call("_set_using_touch", false)
	TouchControls._process(0.0)
	assert_almost_eq(line.position.y, button.get_center().y - 8.0, 0.01, "the controls gone, it goes back down")
	assert_eq(clearance.get_risen(), 0.0)

func test_a_rising_line_stops_once_above_each_control_whatever_the_rounding() -> void:
	var button := Rect2(390.0, 201.4199981689453125, 55.0, 55.0)
	var line := Rect2(400.0, 230.0, 60.0, 24.10002899169921875)
	var above := Rect2(380.0, 160.0, 46.0, 46.0)
	var alone: Array[Rect2] = [button]
	assert_lt(TouchClearance.rise_above(line, alone), button.position.y + 0.01, "set at the button's top, its bottom rounds a hair below it, and the search ends")
	var controls: Array[Rect2] = [button, above]
	assert_lt(TouchClearance.rise_above(line, controls), above.position.y + 0.01, "and above the one over it too")
	assert_eq(TouchClearance.rise_above(Rect2(0, 0, 10, 10), controls), 10.0, "a line on no control stays")

func test_a_line_s_text_rises_above_the_controls_under_it_not_those_beside_it() -> void:
	# A hotbar as wide as a tablet's screen, its text in the middle, rose over
	# the player above the tall column of buttons at the right, which its
	# text never reached.
	var line := Rect2(0.0, 560.0, 960.0, 16.0)
	var text := TouchClearance.text_rect(line, 330.0, HORIZONTAL_ALIGNMENT_CENTER)
	assert_eq(text, Rect2(315.0, 560.0, 330.0, 16.0))
	assert_eq(TouchClearance.text_rect(line, 330.0, HORIZONTAL_ALIGNMENT_LEFT).position.x, 0.0)
	assert_eq(TouchClearance.text_rect(line, 330.0, HORIZONTAL_ALIGNMENT_RIGHT).end.x, 960.0)
	assert_eq(TouchClearance.text_rect(line, 330.0, HORIZONTAL_ALIGNMENT_FILL), line)
	assert_eq(TouchClearance.text_rect(line, 1000.0, HORIZONTAL_ALIGNMENT_CENTER), line, "text wider than its line covers it all")
	var under := Rect2(505.0, 550.0, 125.0, 125.0)
	var beside := Rect2(655.0, 400.0, 125.0, 300.0)
	var controls: Array[Rect2] = [under, beside]
	assert_almost_eq(TouchClearance.rise_above(text, controls), under.position.y, 0.01, "above the button under its text")
	assert_almost_eq(TouchClearance.rise_above(line, controls), beside.position.y, 0.01, "where the whole line would go above both")

func test_the_player_s_size_and_side_place_the_controls() -> void:
	_play()
	_use_touch()
	var view := get_viewport().get_visible_rect()
	var stick := TouchControls.get_stick()
	var button := TouchControls.get_node("Button_interact") as TouchButton
	var corner := TouchControls.get_node("Back") as TouchButton
	var normal := stick.radius
	assert_lt(stick.get_center().x, view.get_center().x, "the stick at the left")
	assert_gt(button.get_center().x, view.get_center().x, "the buttons at the right")
	GameSettings.touch_size = GameSettingsService.TouchSize.LARGE
	GameSettings.touch_stick_right = true
	TouchControls._layout()
	assert_gt(stick.radius, normal, "a larger size draws them larger")
	assert_gt(stick.get_center().x, view.get_center().x, "the stick at the right")
	assert_lt(button.get_center().x, view.get_center().x, "the buttons at the left")
	assert_gt(corner.get_center().x, view.get_center().x, "the pause button above the stick")
	for control: Control in [stick, button, corner]:
		assert_true(view.encloses(control.get_rect()), "%s lies in the view" % control.name)

func test_the_player_s_opacity_draws_every_control_fainter() -> void:
	_play()
	_use_touch()
	var controls: Array[Control] = [TouchControls.get_stick(), TouchControls.get_node("Button_interact"), TouchControls.get_node("Back")]
	for control: Control in controls:
		assert_eq(control.modulate.a, GameSettings.touch_opacity, "%s as the settings say" % control.name)
	GameSettings.touch_opacity = 0.5
	TouchControls._layout()
	for control: Control in controls:
		assert_almost_eq(control.modulate.a, 0.5, 0.001, "%s fainter" % control.name)

func test_the_controls_move_when_the_screen_s_clear_part_moves() -> void:
	_play()
	_use_touch()
	watch_signals(TouchControls)
	TouchControls._process(TouchControlsService.SAFE_AREA_CHECK)
	assert_signal_not_emitted(TouchControls, "layout_changed", "nothing moved")
	# A phone turned over: its notch on the other side, its size the same.
	TouchControls.set("_laid_out_safe", Rect2(40, 0, 200, 100))
	TouchControls._process(TouchControlsService.SAFE_AREA_CHECK)
	assert_signal_emitted(TouchControls, "layout_changed", "placed again in the part now clear")
	assert_eq(TouchControls.get("_laid_out_safe"), TouchControls.safe_rect())

func test_the_settings_offer_the_touch_controls_on_a_device_played_by_touch() -> void:
	var menu := (load("res://tiamat/core/ui/settings_menu.tscn") as PackedScene).instantiate() as SettingsMenu
	add_child_autofree(menu)
	menu.open()
	assert_eq(menu.touch_size_row.visible, TouchControlsService.is_offered())
	InputPrompts.call("_set_using_touch", true)
	GameSettings.touch_size = GameSettingsService.TouchSize.SMALL
	menu.open()
	assert_true(menu.touch_size_row.visible, "a finger on the screen offers them")
	assert_true(menu.touch_stick_right_check.visible)
	assert_true(menu.touch_opacity_row.visible)
	menu.show_page(SettingsMenu.Page.CONTROLS)
	assert_eq(get_viewport().gui_get_focus_owner(), menu.touch_size_select, "the page opens at its top, on the touch controls")
	assert_eq(menu.touch_size_select.selected, GameSettingsService.TouchSize.SMALL)
	GameSettings.touch_opacity = 0.6
	menu.open()
	assert_almost_eq(menu.touch_opacity_slider.value, 60.0, 0.001)
	menu.touch_opacity_slider.value = 40.0
	assert_almost_eq(GameSettings.touch_opacity, 0.4, 0.001, "the slider sets it")

func test_a_minigame_is_tapped_unless_it_asks_for_buttons() -> void:
	var minigame := MiniGame.new()
	assert_eq(minigame.get_touch_actions(), [] as Array[StringName])
	assert_false(minigame.uses_touch_stick())
	minigame.free()

# A scene in play: its pause menu, and a player that walks unless `walks` is
# false.
func _play(walks := true) -> void:
	_menu = (load("res://tiamat/core/ui/pause_menu.tscn") as PackedScene).instantiate() as PauseMenu
	add_child_autofree(_menu)
	if walks:
		var mover := Node.new()
		mover.add_to_group(TouchControlsService.MOVER_GROUP)
		add_child_autofree(mover)

func _use_touch() -> void:
	InputPrompts.call("_set_using_touch", true)
	TouchControls._process(0.0)

static func _touch(index: int, at: Vector2, pressed: bool) -> InputEventScreenTouch:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = at
	event.pressed = pressed
	return event

static func _drag(index: int, at: Vector2) -> InputEventScreenDrag:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = at
	return event

# The control that reaches furthest right: a button, at the lower right.
func _rightmost_control() -> Rect2:
	var rightmost := Rect2()
	for covered: Rect2 in TouchControls.get_covered_rects():
		if covered.end.x > rightmost.end.x:
			rightmost = covered
	return rightmost
