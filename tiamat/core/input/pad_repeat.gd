class_name PadRepeat
extends Node

## A direction held on a gamepad repeats, as a key held down does: the
## d-pad or the stick held on `ui_up`, `ui_down`, `ui_left` or `ui_right`
## presses it again after `DELAY` seconds and then every `INTERVAL`, so the
## player runs down a long list, a grid battle's board or an amount without a
## press a step. The engine repeats a held key (an echo) but never a pad's
## button or stick, which press once until let go.
##
## Each repeat is an `InputEventAction` of the direction, sent through the
## viewport as the pad's own press is (`Viewport.push_input()`), so the focus
## of a menu moves on, a slider slides and a handler that reads a press
## (`ControlAction.is_press(event, action, true)`) steps again; a handler
## that asks for no repeats (`allow_echo` false) never sees one, as it never
## sees a key's echo (`is_repeat()`). It leaves the state of the input alone:
## `Input.is_action_pressed()` follows the pad itself.
##
## The direction pressed last repeats, while it is held; it repeats only
## while something reads directions as steps: a menu or a mode that holds the
## controls (`InputLock`), or a control with the focus (a title's buttons), so
## a stick that walks the player sends nothing. A pad that goes away, or the
## game losing the focus of the system, lets go of what it held.
##
## It follows the pads as the window takes their events (`Window.window_input`),
## before any node does, so a menu that takes a press for itself (a long
## choice scrolling) still has it repeat, and a release taken never leaves a
## direction repeating.
##
## `InputPrompts` keeps one (`InputPromptService.pad_repeat`).

## The directions a held pad repeats.
const DIRECTIONS: Array[StringName] = [&"ui_up", &"ui_down", &"ui_left", &"ui_right"]
## How long a direction is held before it repeats, and how long between two
## repeats, in seconds of real time: about a computer's key repeat.
const DELAY := 0.4
const INTERVAL := 0.1
## The meta a repeat carries.
const META := &"pad_repeat"

# What holds each direction: the buttons and axes ("b11:0", "a1:0") held past
# its deadzone, by device.
var _holds: Dictionary[StringName, Dictionary] = {}
# The direction that repeats, the device that holds it, and how long until
# its next repeat.
var _repeating := &""
var _device := 0
var _wait := 0.0
var _last_usec := 0

## Whether `event` is a press a held pad repeats, rather than one of the
## player's own.
static func is_repeat(event: InputEvent) -> bool:
	return event is InputEventAction and event.has_meta(META)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Input.joy_connection_changed.connect(_on_joy_connection_changed)
	get_tree().root.window_input.connect(_follow)
	_last_usec = Time.get_ticks_usec()

## The direction that repeats while held, or empty.
func get_repeating() -> StringName:
	return _repeating

## Lets go of every direction held: nothing repeats until one is pressed
## again.
func release_all() -> void:
	_holds.clear()
	_repeating = &""

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		release_all()

# Follows `event` of a pad, as the window takes it.
func _follow(event: InputEvent) -> void:
	var source := ""
	if event is InputEventJoypadButton:
		source = "b%d:%d" % [event.button_index, event.device]
	elif event is InputEventJoypadMotion:
		source = "a%d:%d" % [event.axis, event.device]
	else:
		return
	for direction: StringName in DIRECTIONS:
		if InputMap.has_action(direction) and event.is_action(direction):
			_hold(direction, source, event.is_action_pressed(direction), event.device)

func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	var seconds := (now - _last_usec) / 1000000.0
	_last_usec = now
	_advance(seconds)

# The time of the pad passing on by `seconds`: the direction held repeats as
# its time comes, at most once a step, so a long frame never sends a burst.
func _advance(seconds: float) -> void:
	if _repeating == &"":
		return
	_wait -= seconds
	if _wait > 0.0:
		return
	_wait = maxf(_wait + INTERVAL, 0.0)
	if _reads_steps():
		_send(_repeating)

func _hold(direction: StringName, source: String, pressed: bool, device: int) -> void:
	var held: Dictionary = _holds.get(direction, {})
	var was_held := not held.is_empty()
	if pressed:
		held[source] = true
	else:
		held.erase(source)
	_holds[direction] = held
	if pressed and not was_held:
		_repeating = direction
		_device = device
		_wait = DELAY
		# The delay runs from the press, not from the frame before it.
		_last_usec = Time.get_ticks_usec()
	elif _repeating == direction and held.is_empty():
		_repeating = &""
	elif _repeating == direction and _source_of(held, _device).is_empty():
		# Another pad still holds it: its repeats are that pad's.
		_device = int(String(held.keys()[0]).get_slice(":", 1))

# The source in `held` of `device`, or empty.
static func _source_of(held: Dictionary, device: int) -> String:
	for source: String in held:
		if source.ends_with(":%d" % device):
			return source
	return ""

func _reads_steps() -> bool:
	var view := get_viewport()
	return InputLock.is_locked() or (view != null and view.gui_get_focus_owner() != null)

func _send(direction: StringName) -> void:
	var event := InputEventAction.new()
	event.action = direction
	event.pressed = true
	event.strength = 1.0
	event.device = _device
	event.set_meta(META, true)
	get_tree().root.push_input(event)

func _on_joy_connection_changed(device: int, connected: bool) -> void:
	if connected:
		return
	var suffix := ":%d" % device
	for direction: StringName in _holds.keys():
		for source: String in _holds[direction].keys():
			if source.ends_with(suffix):
				_hold(direction, source, false, device)
