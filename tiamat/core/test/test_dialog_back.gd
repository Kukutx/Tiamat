extends GutTest

## A dialog window closes at Back from any device (`DialogBack`): the corner
## button of the touch controls and a pad's back button cancel a question as
## Escape does, once, even after a finger touched the screen beside it; a
## dialog that tells closes, and one that keeps open at Escape stays.

var _using_touch := false

func before_each() -> void:
	_using_touch = InputPrompts.using_touch
	InputPrompts.call("_set_using_touch", false)

func after_each() -> void:
	InputPrompts.call("_set_using_touch", _using_touch)

func test_the_corner_button_cancels_a_question() -> void:
	var dialog := await _open(ConfirmationDialog.new())
	var told := _told(dialog)
	assert_true(TouchControls.back_step(), "Back has something to close")
	await wait_process_frames(2)
	assert_false(dialog.visible, "the question closes")
	assert_eq(told, ["canceled"], "cancelled, as its Cancel button does")

func test_a_pad_s_back_button_cancels_a_question() -> void:
	var dialog := await _open(ConfirmationDialog.new())
	var told := _told(dialog)
	var button := _pad_back()
	assert_not_null(button, "the game binds a pad button to Back")
	if button == null:
		return
	_tap(button)
	await wait_process_frames(2)
	assert_false(dialog.visible)
	assert_eq(told, ["canceled"])

func test_a_finger_beside_a_question_leaves_it_to_back() -> void:
	var dialog := await _open(ConfirmationDialog.new())
	var told := _told(dialog)
	var beside := Vector2(get_viewport().get_visible_rect().size.x - 4, 4)
	# A finger on a touch control, then the one the engine makes a mouse of.
	for finger: int in [1, 0]:
		for down: bool in [true, false]:
			var touch := InputEventScreenTouch.new()
			touch.index = finger
			touch.position = get_tree().root.get_final_transform() * beside
			touch.pressed = down
			Input.parse_input_event(touch)
			await wait_process_frames(2)
	assert_true(dialog.visible, "a finger beside it answers nothing")
	assert_true(dialog.has_focus(), "it takes the focus back")
	assert_true(TouchControls.back_step())
	await wait_process_frames(2)
	assert_false(dialog.visible, "Back still cancels it")
	assert_eq(told, ["canceled"])

func test_escape_still_cancels_once() -> void:
	var dialog := await _open(ConfirmationDialog.new())
	var told := _told(dialog)
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.physical_keycode = KEY_ESCAPE
	_tap(escape)
	await wait_process_frames(2)
	assert_false(dialog.visible)
	assert_eq(told, ["canceled"], "the engine's own close, not a second one")

func test_a_dialog_that_tells_closes_and_one_that_keeps_open_stays() -> void:
	var told := await _open(AcceptDialog.new())
	TouchControls.back_step()
	await wait_process_frames(2)
	assert_false(told.visible, "a dialog that tells closes at Back")
	var kept := await _open(ConfirmationDialog.new())
	kept.dialog_close_on_escape = false
	TouchControls.back_step()
	await wait_process_frames(2)
	assert_true(kept.visible, "one that keeps open at Escape keeps open at Back")
	kept.hide()

# `dialog` added to the tree and shown, as a menu pops one up.
func _open(dialog: AcceptDialog) -> AcceptDialog:
	dialog.dialog_text = "Fixture question"
	add_child_autofree(dialog)
	dialog.popup_centered()
	await wait_process_frames(1)
	return dialog

# What `dialog` tells as it closes, in order: "confirmed", "canceled".
func _told(dialog: AcceptDialog) -> Array[String]:
	var told: Array[String] = []
	dialog.confirmed.connect(func() -> void: told.append("confirmed"))
	dialog.canceled.connect(func() -> void: told.append("canceled"))
	return told

# The pad button the game binds to Back, pressed, or null.
static func _pad_back() -> InputEventJoypadButton:
	for event: InputEvent in InputMap.action_get_events(DialogBack.BACK_ACTION):
		var button := event as InputEventJoypadButton
		if button != null:
			var pressed := button.duplicate() as InputEventJoypadButton
			pressed.device = 0
			return pressed
	return null

# Presses and lets go of `event` as a device does.
static func _tap(event: InputEvent) -> void:
	var press := event.duplicate() as InputEvent
	press.set(&"pressed", true)
	Input.parse_input_event(press)
	var release := event.duplicate() as InputEvent
	release.set(&"pressed", false)
	Input.parse_input_event(release)
