extends RefCounted

## Fingers on a game's screen, for a test that plays it by touch
## (`random_play_soak.gd`): each goes down, drags and lifts as a phone's
## screen sends it (`InputEventScreenTouch`, `InputEventScreenDrag`, in the
## window's coordinates), on the touch controls (`TouchControls`: the stick,
## the button of an action) or on a button of what is open. The engine makes
## a mouse of the first finger alone, so that one taps what is open; the
## stick's finger is that one too, and a touch button's is the second.
##
##     const TouchFingers := preload("res://tiamat/core/test/touch_fingers.gd")
##     var fingers := TouchFingers.new(root)
##     fingers.hold_stick(Vector2.RIGHT)

## The finger on the stick, which also taps what is open.
const STICK := 0
## The finger on a touch button.
const BUTTON := 1

## Called with what each finger put down touches ("the stick", a button's
## name and text), for a test that tells its latest presses.
var told := Callable()

var _root: Window
# The fingers down: where each is, in the view.
var _down: Dictionary[int, Vector2] = {}

func _init(root: Window) -> void:
	_root = root

## Whether the finger `index` is down.
func is_down(index: int) -> bool:
	return _down.has(index)

## Puts the stick's finger on the stick, pushed toward `direction`, while the
## stick shows.
func hold_stick(direction: Vector2) -> void:
	var stick := _controls().call("get_stick") as Control
	if not stick.is_visible_in_tree():
		return
	var center: Vector2 = stick.call("get_center")
	if not is_down(STICK):
		press(STICK, center, "the stick")
	drag(STICK, center + direction * float(stick.get("radius")))

## Puts the button's finger on the touch button of `action`, while one shows
## and that finger is free.
func hold_button(action: StringName) -> void:
	var button := _controls().call("get_button", action) as Control
	if button == null or is_down(BUTTON):
		return
	press(BUTTON, button.call("get_center"), "the %s button" % action)

## Puts the first finger on the middle of `control`; it lifts with the others.
func tap(control: Control) -> void:
	press(STICK, control.get_global_transform_with_canvas() * (control.size * 0.5), "%s '%s'" % [control.name, (control as Button).text if control is Button else ""])

## Puts the finger `index` down at `at`, a point of the view.
func press(index: int, at: Vector2, what := "") -> void:
	_send(index, at, true)
	_down[index] = at
	if told.is_valid():
		told.call("touch %s" % what)

## Drags the finger `index` to `at`, a point of the view.
func drag(index: int, at: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = _root.get_final_transform() * at
	Input.parse_input_event(event)
	_down[index] = at

## Lifts the finger `index` where it is, if it is down.
func lift(index: int) -> void:
	if is_down(index):
		_send(index, _down[index], false)
		_down.erase(index)

## Lifts every finger.
func lift_all() -> void:
	for index: int in _down.keys():
		lift(index)

## The buttons a finger may tap (a menu's, a talk's answers, the HUD's, those
## of a game nobody walks): those that show and are open, with their middle in
## the view, none of a dialog window's (only Back closes one) nor of the touch
## controls.
func tappable() -> Array[Control]:
	var controls := _controls()
	var view := _root.get_visible_rect()
	var found: Array[Control] = []
	for node: Node in _root.find_children("*", "BaseButton", true, false):
		var button := node as BaseButton
		if button.disabled or not button.is_visible_in_tree() or button.get_window() != _root or controls.is_ancestor_of(button):
			continue
		if view.has_point(button.get_global_transform_with_canvas() * (button.size * 0.5)):
			found.append(button)
	return found

func _send(index: int, at: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = _root.get_final_transform() * at
	event.pressed = pressed
	Input.parse_input_event(event)

# A main loop's scripts name no class, so the touch controls are reached by
# their autoload's name.
func _controls() -> Node:
	return _root.get_node("TouchControls")
