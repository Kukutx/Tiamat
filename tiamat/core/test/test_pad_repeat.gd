extends GutTest

## A direction held on a gamepad repeats as a key held down does
## (`PadRepeat`): after its delay, then at its interval, through the viewport,
## so a menu's focus runs on down its buttons; a handler that asks for no
## repeats sees none (`ControlAction.is_press()`), and the state of the input
## follows the pad alone; letting go or the pad going away stops it, and
## nothing repeats while nothing reads directions as steps.

var _repeat: PadRepeat

# Takes the repeats the viewport sends.
class _Listener extends Node:
	var seen: Array[InputEvent] = []

	func _input(event: InputEvent) -> void:
		if PadRepeat.is_repeat(event):
			seen.append(event)

func before_each() -> void:
	_repeat = InputPrompts.pad_repeat
	_repeat.release_all()
	_release_focus()

func after_each() -> void:
	for button: JoyButton in [JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_RIGHT]:
		_send(_button(button, false))
	_send(_tilt(JOY_AXIS_LEFT_X, 0.0))
	_repeat.release_all()
	InputLock.clear()
	InputPrompts.call("_set_using_gamepad", false)
	_release_focus()

func test_a_held_d_pad_runs_the_focus_down_a_menu() -> void:
	var menu := VBoxContainer.new()
	add_child_autofree(menu)
	var buttons: Array[Button] = []
	for index: int in 6:
		var button := Button.new()
		button.text = "Entry %d" % index
		menu.add_child(button)
		buttons.append(button)
	# The menu lays its buttons out, under each other, before the focus can
	# find the one below.
	await get_tree().process_frame
	buttons[0].grab_focus()
	_send(_button(JOY_BUTTON_DPAD_DOWN, true))
	assert_true(buttons[1].has_focus(), "the press moves it")
	_repeat._advance(PadRepeat.DELAY - 0.05)
	assert_true(buttons[1].has_focus(), "held, it waits a moment as a key does")
	_repeat._advance(0.06)
	assert_true(buttons[2].has_focus(), "then moves on")
	_repeat._advance(PadRepeat.INTERVAL)
	assert_true(buttons[3].has_focus(), "and on")
	_repeat._advance(PadRepeat.INTERVAL * 5.0)
	assert_true(buttons[4].has_focus(), "a step at a time, however long the frame")
	_send(_button(JOY_BUTTON_DPAD_DOWN, false))
	_repeat._advance(1.0)
	assert_true(buttons[4].has_focus(), "let go, it stops")

func test_a_held_stick_repeats_for_a_handler_that_takes_repeats_alone() -> void:
	InputLock.lock(&"test_pad_repeat")
	var listener := _Listener.new()
	add_child_autofree(listener)
	_send(_tilt(JOY_AXIS_LEFT_X, -0.9))
	assert_eq(_repeat.get_repeating(), &"ui_left")
	_repeat._advance(PadRepeat.DELAY)
	assert_eq(listener.seen.size(), 1, "a repeat once the delay passed")
	var repeat := listener.seen[0]
	assert_true(ControlAction.is_press(repeat, &"ui_left", true), "a press to a handler that takes repeats")
	assert_false(ControlAction.is_press(repeat, &"ui_left"), "none to one that takes a press a push")
	assert_false(ControlAction.is_press(repeat, &"ui_right", true))
	_send(_tilt(JOY_AXIS_LEFT_X, -0.6))
	assert_eq(_repeat.get_repeating(), &"ui_left", "still past the deadzone, still held")
	_send(_tilt(JOY_AXIS_LEFT_X, 0.1))
	assert_eq(_repeat.get_repeating(), &"", "back in the deadzone, let go")
	assert_false(Input.is_action_pressed(&"ui_left"), "the repeats left no press behind")
	_repeat._advance(1.0)
	assert_eq(listener.seen.size(), 1)

func test_nothing_repeats_while_nothing_reads_steps_and_a_pad_gone_lets_go() -> void:
	var listener := _Listener.new()
	add_child_autofree(listener)
	_send(_button(JOY_BUTTON_DPAD_RIGHT, true))
	_repeat._advance(1.0)
	assert_eq(listener.seen.size(), 0, "a stick or a pad that walks the player sends nothing")
	InputLock.lock(&"test_pad_repeat")
	_repeat._advance(PadRepeat.INTERVAL)
	assert_eq(listener.seen.size(), 1, "a mode that holds the controls reads them")
	_repeat._on_joy_connection_changed(1, false)
	assert_eq(_repeat.get_repeating(), &"ui_right", "another pad going away changes nothing")
	_repeat._on_joy_connection_changed(0, false)
	assert_eq(_repeat.get_repeating(), &"", "the pad that held it going away lets go")
	_repeat._advance(1.0)
	assert_eq(listener.seen.size(), 1)

func test_the_direction_pressed_last_repeats() -> void:
	InputLock.lock(&"test_pad_repeat")
	_send(_button(JOY_BUTTON_DPAD_DOWN, true))
	_send(_button(JOY_BUTTON_DPAD_RIGHT, true))
	assert_eq(_repeat.get_repeating(), &"ui_right")
	_send(_button(JOY_BUTTON_DPAD_DOWN, false))
	assert_eq(_repeat.get_repeating(), &"ui_right", "letting go of another keeps it")
	_send(_button(JOY_BUTTON_DPAD_RIGHT, false))
	assert_eq(_repeat.get_repeating(), &"")

# `event` as a pad sends it, through the engine.
func _send(event: InputEvent) -> void:
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _button(button: JoyButton, pressed: bool) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = pressed
	return event

func _tilt(axis: JoyAxis, value: float) -> InputEventJoypadMotion:
	var motion := InputEventJoypadMotion.new()
	motion.axis = axis
	motion.axis_value = value
	return motion

func _release_focus() -> void:
	var focus := get_viewport().gui_get_focus_owner()
	if focus != null:
		focus.release_focus()
