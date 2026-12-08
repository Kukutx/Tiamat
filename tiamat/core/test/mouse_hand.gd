extends RefCounted

## A hand on a game's mouse, for a test that plays it as a desktop player does
## (`random_play_soak.gd`): it moves the pointer, presses and lets go of its
## buttons, turns its wheel and drags, as a mouse sends it
## (`InputEventMouseMotion`, `InputEventMouseButton`, in the window's
## coordinates), so what reads the pointer reads it there: what the player
## aims at, a slot dragged to another, a cell of a battle's board, a wheel
## that steps through the hotbar.
##
##     const MouseHand := preload("res://tiamat/core/test/mouse_hand.gd")
##     var hand := MouseHand.new(root)
##     hand.move_to(Vector2(120, 80))
##     hand.press(MOUSE_BUTTON_LEFT)

## Called with what each press is on ("left at (120, 80)"), for a test that
## tells its latest presses.
var told := Callable()

# The controls the engine reads the pointer for with no script of theirs.
const NATIVE: Array[StringName] = [&"ItemList", &"Tree", &"TabBar", &"Slider", &"ScrollBar", &"SpinBox", &"LineEdit", &"TextEdit"]

var _root: Window
# Where the pointer is, in the view.
var _at := Vector2.ZERO
# The buttons held down, as a mouse event's mask.
var _held := 0

func _init(root: Window) -> void:
	_root = root

## Where the pointer is, in the view.
func get_position() -> Vector2:
	return _at

## Moves the pointer to `at`, a point of the view, in `steps` moves, as a hand
## does: what lies on the way sees it pass, and a held button drags.
func move_to(at: Vector2, steps := 1) -> void:
	var from := _at
	for step: int in range(1, maxi(steps, 1) + 1):
		var event := InputEventMouseMotion.new()
		var to := from.lerp(at, float(step) / float(maxi(steps, 1)))
		event.relative = _root.get_final_transform().basis_xform(to - _at)
		event.button_mask = _held
		_place(event, to)
		Input.parse_input_event(event)
		# Sent now: the engine would fold the motions of a frame into one.
		Input.flush_buffered_events()
		_at = to

## Presses the mouse button `button` where the pointer is.
func press(button: MouseButton) -> void:
	_held |= _mask_of(button)
	_send(button, true)
	if told.is_valid():
		told.call("mouse %s at %s" % [_name_of(button), _at.round()])

## Lets go of the mouse button `button` where the pointer is, if it is down.
func release(button: MouseButton) -> void:
	if _held & _mask_of(button):
		_held &= ~_mask_of(button)
		_send(button, false)

## Turns the wheel `notches` times where the pointer is: up for fewer than 0.
func turn_wheel(notches: int) -> void:
	var button := MOUSE_BUTTON_WHEEL_UP if notches < 0 else MOUSE_BUTTON_WHEEL_DOWN
	for _notch: int in absi(notches):
		_send(button, true)
		_send(button, false)
	if told.is_valid() and notches != 0:
		told.call("mouse wheel %d at %s" % [notches, _at.round()])

## Lets go of every button held.
func release_all() -> void:
	for button: MouseButton in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
		release(button)

## The controls a click may land on where something holds the player (a
## menu, a talk's answers, a board): the buttons that show and are open, and
## the controls that read the pointer (a list, a slider, a scroll bar, a
## field, or a control of a script of its own that reads it), with their
## middle in the view; none of a dialog window's (only Back closes one) nor
## of the touch controls.
func clickable() -> Array[Control]:
	var controls := _root.get_node("TouchControls")
	var view := _root.get_visible_rect()
	var found: Array[Control] = []
	for node: Node in _root.find_children("*", "Control", true, false):
		var control := node as Control
		if not control.is_visible_in_tree() or control.get_window() != _root or controls.is_ancestor_of(control):
			continue
		var button := control as BaseButton
		var reads := button != null and not button.disabled
		if button == null and control.mouse_filter != Control.MOUSE_FILTER_IGNORE:
			# Asked of the control: its script's own methods are its instance's.
			reads = control.has_method(&"_gui_input") or control.has_method(&"_get_drag_data") or _is_native(control)
		if reads and view.has_point(control.get_global_transform_with_canvas() * (control.size * 0.5)):
			found.append(control)
	return found

func _send(button: MouseButton, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	event.button_mask = _held
	_place(event, _at)
	Input.parse_input_event(event)

func _place(event: InputEventMouse, at: Vector2) -> void:
	event.position = _root.get_final_transform() * at
	event.global_position = event.position

static func _is_native(control: Control) -> bool:
	for kind: StringName in NATIVE:
		if control.is_class(kind):
			return true
	return false

static func _mask_of(button: MouseButton) -> int:
	return 1 << (button - 1)

static func _name_of(button: MouseButton) -> String:
	match button:
		MOUSE_BUTTON_LEFT:
			return "left"
		MOUSE_BUTTON_RIGHT:
			return "right"
	return "middle"
