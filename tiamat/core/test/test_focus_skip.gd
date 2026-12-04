extends GutTest

## A step of the focus from a button goes past the disabled buttons on its way
## (`FocusSkip`), as the arrows, the d-pad, the stick and Tab take it.

var _layer: CanvasLayer
# The device `InputPrompts` took the player to use before the test: a flick
# of the stick takes the gamepad.
var _device := {}

func before_each() -> void:
	# Over whatever else the test run shows, so the steps go between these
	# buttons only.
	_layer = CanvasLayer.new()
	_layer.layer = 100
	add_child_autofree(_layer)
	_device = {"using_gamepad": InputPrompts.using_gamepad, "using_touch": InputPrompts.using_touch,
		"gamepad_style": InputPrompts.gamepad_style, "_gamepad_device": InputPrompts.get(&"_gamepad_device")}

func after_each() -> void:
	for key: String in _device:
		InputPrompts.set(key, _device[key])

# A list of buttons named `names`, each disabled where `shut` says, laid out
# down the view, or across it when `across`.
func _list(names: Array[String], shut: Array[bool], across := false) -> Array[Button]:
	var box: BoxContainer = HBoxContainer.new() if across else VBoxContainer.new()
	_layer.add_child(box)
	var buttons: Array[Button] = []
	for index: int in names.size():
		var button := Button.new()
		button.name = names[index]
		button.text = names[index]
		button.disabled = shut[index]
		button.focus_mode = Control.FOCUS_ALL
		box.add_child(button)
		buttons.append(button)
	return buttons

func test_the_arrows_go_past_the_disabled_buttons_both_ways() -> void:
	# A battle's commands: Undo Move, two with no target, End Turn.
	var buttons := _list(["Undo", "Strike", "Bash", "End"], [false, true, true, false])
	await get_tree().process_frame
	buttons[3].grab_focus()
	_press(&"ui_up")
	assert_true(buttons[0].has_focus(), "up from End Turn reaches Undo Move: %s" % _focus())
	_press(&"ui_down")
	assert_true(buttons[3].has_focus(), "and down back: %s" % _focus())
	_press(&"ui_focus_prev")
	assert_true(buttons[0].has_focus(), "Tab back too: %s" % _focus())
	_press(&"ui_focus_next")
	assert_true(buttons[3].has_focus(), "and Tab on: %s" % _focus())
	# A flick of the stick: several samples past its deadzone, one step.
	_flick(-1.0)
	assert_true(buttons[0].has_focus(), "a flick up: %s" % _focus())
	_flick(1.0)
	assert_true(buttons[3].has_focus(), "and down: %s" % _focus())

func test_with_nothing_open_that_way_the_focus_stays() -> void:
	var buttons := _list(["Locked", "Back"], [true, false])
	await get_tree().process_frame
	buttons[1].grab_focus()
	_press(&"ui_up")
	assert_true(buttons[1].has_focus(), "not on the locked one: %s" % _focus())

func test_a_step_to_an_open_button_is_the_engine_s_own() -> void:
	var buttons := _list(["First", "Second", "Third"], [false, false, false], true)
	await get_tree().process_frame
	buttons[0].grab_focus()
	_press(&"ui_right")
	assert_true(buttons[1].has_focus(), _focus())
	_press(&"ui_left")
	assert_true(buttons[0].has_focus(), _focus())

func test_a_control_that_takes_a_direction_keeps_it() -> void:
	var row := HBoxContainer.new()
	_layer.add_child(row)
	var locked := Button.new()
	locked.text = "Locked"
	locked.disabled = true
	row.add_child(locked)
	var slider := HSlider.new()
	slider.custom_minimum_size = Vector2(80, 16)
	slider.focus_mode = Control.FOCUS_ALL
	slider.max_value = 10.0
	slider.value = 5.0
	row.add_child(slider)
	await get_tree().process_frame
	slider.grab_focus()
	_press(&"ui_left")
	assert_true(slider.has_focus(), _focus())
	assert_eq(slider.value, 4.0, "the slider slides")

func test_a_click_is_no_step_of_the_focus() -> void:
	# A control bound to a mouse button lends it to a direction.
	var binding := InputEventMouseButton.new()
	binding.button_index = MOUSE_BUTTON_LEFT
	InputMap.action_add_event(&"ui_up", binding)
	var buttons := _list(["Undo", "Bash", "End"], [false, true, false])
	await get_tree().process_frame
	buttons[2].grab_focus()
	for pressed: bool in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		click.position = Vector2(-40, -40)
		Input.parse_input_event(click)
		Input.flush_buffered_events()
	InputMap.action_erase_event(&"ui_up", binding)
	assert_true(buttons[2].has_focus(), _focus())

func test_the_way_past_is_found_from_any_control() -> void:
	var buttons := _list(["Open", "Shut", "Shut too", "Last"], [false, true, true, false])
	await get_tree().process_frame
	assert_eq(FocusSkip.past(buttons[3], SIDE_TOP), buttons[0])
	assert_eq(FocusSkip.past(buttons[0], SIDE_BOTTOM), buttons[3])
	assert_null(FocusSkip.past(buttons[0], SIDE_TOP), "nothing open above the first")

func _focus() -> String:
	var owner := get_viewport().gui_get_focus_owner()
	return "the focus on %s" % (owner.name if owner != null else "nothing")

# Tilts the left stick up (`way` -1) or down (1) and lets it go, as a flick
# sends it: several samples past its deadzone.
static func _flick(way: float) -> void:
	for value: float in [0.3, 0.6, 0.8, 1.0, 0.7, 0.2, 0.0]:
		var motion := InputEventJoypadMotion.new()
		motion.axis = JOY_AXIS_LEFT_Y
		motion.axis_value = value * way
		Input.parse_input_event(motion)
		Input.flush_buffered_events()

# Presses `action` and lets it go, through the engine as a key's press goes.
static func _press(action: StringName) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()

