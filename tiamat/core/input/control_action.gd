class_name ControlAction
extends Resource

## One input action and its default bindings.
##
## `GameSettings` builds the input map from these (`ControlBindings`): the
## controls the game lists in `GameDefinition.controls`, those its modules
## declare (`GameModule.get_controls()`) and the core's own (moving,
## interacting, quick save and load under `core/input/controls/`). A
## rebindable control appears in the settings and keeps the player's key or
## mouse button and gamepad button; its second key and stick direction stay as
## declared. Its events answer every device (`ALL_DEVICES`), so any gamepad
## plays, not only the first. A control that names a `ui_action` lends that
## engine action its key or mouse button and its gamepad button, so the menus
## move with the keys the player walks with.

## The device of an event that matches input from any device.
const ALL_DEVICES := -1

@export var action: StringName = &""
## Name of the action in the controls settings, translated by the catalog of
## the layer that declares the control.
@export var display_name := ""
## A shorter name for its touch button (`TouchControls`), which has room for a
## word or two, translated like `display_name`: the button shows
## `display_name` when this is empty.
@export var short_name := ""
## Where the action is read, which the settings show as a heading: empty for
## the world, or a name such as "Battle" for the controls of one minigame,
## translated like `display_name`. Controls of one group never share a key, a
## mouse button or a gamepad button; controls of two groups may, as a battle's
## command may take a key the world walks with.
@export var group := ""
## Whether the player can change the control's key or mouse button and its
## gamepad button in the settings.
@export var rebindable := true
## Default key, by physical position.
@export var key: Key = KEY_NONE
## Default mouse button, for a control without a default `key`.
@export var mouse_button: MouseButton = MOUSE_BUTTON_NONE
## A fixed second key, such as an arrow next to WASD.
@export var secondary_key: Key = KEY_NONE
@export var gamepad_button: JoyButton = JOY_BUTTON_INVALID
## A gamepad axis that triggers the action when pushed toward `gamepad_axis_value`.
## The engine presses the action again at each sample of an axis held past its
## deadzone, so a handler that acts once a press reads it with `is_press()`.
@export var gamepad_axis: JoyAxis = JOY_AXIS_INVALID
@export_range(-1.0, 1.0, 2.0) var gamepad_axis_value := 1.0
## The controls that do this one's work on a gamepad, for a control with no
## gamepad button or axis of its own: MFarm's number keys, each picking a slot
## of the action bar, name the triggers that step through it. Every control a
## game plays with answers a gamepad, by a button, an axis or these
## (`GameControls.find_problems()`).
@export var gamepad_stand_ins: Array[StringName] = []
## The engine's `ui_*` action that also takes this control's key or mouse
## button and its gamepad button, as the player binds them (the core's moves
## lend theirs to `ui_up` and the other directions); none when empty. The
## project's own events of that action (the arrows, the D-pad, the stick)
## stay.
@export var ui_action: StringName = &""
## Whether a button presses the control on a touchscreen, in play
## (`TouchControls`): the game's main actions, not every one, since a phone has
## room for a few. The moves are the touch stick and the pause is its corner
## button, so they need none.
@export var touch_button := false
## With `touch_button`, whether its button shows only while the player stands
## at something the control uses (an `InteractionController` of the action
## has a focus), for a use few spots of a world have, as a platformer's,
## whose button would otherwise take room on a phone for nothing.
@export var touch_button_in_reach := false

## The declared key or mouse button, as `ControlBindings` holds a binding:
## `{"key": key}`, `{"mouse": button}` or {} for neither.
func get_default_binding() -> Dictionary:
	if key != KEY_NONE:
		return {"key": int(key)}
	if mouse_button != MOUSE_BUTTON_NONE:
		return {"mouse": int(mouse_button)}
	return {}

## Whether a gamepad presses this control by a button or an axis of its own.
func has_gamepad_input() -> bool:
	return gamepad_button != JOY_BUTTON_INVALID or gamepad_axis != JOY_AXIS_INVALID

## The input events of this control with `binding` (a key or mouse button, as
## `get_default_binding()` gives one) and `bound_button` as its gamepad button.
func build_events(binding: Dictionary, bound_button: JoyButton) -> Array[InputEvent]:
	var events := bound_events(binding, bound_button)
	if secondary_key != KEY_NONE and int(secondary_key) != int(binding.get("key", KEY_NONE)):
		events.append(_key_event(secondary_key))
	if gamepad_axis != JOY_AXIS_INVALID:
		var motion := InputEventJoypadMotion.new()
		motion.device = ALL_DEVICES
		motion.axis = gamepad_axis
		motion.axis_value = gamepad_axis_value
		events.append(motion)
	return events

## The events of `binding` (a key or mouse button) and gamepad `button` alone.
static func bound_events(binding: Dictionary, button: JoyButton) -> Array[InputEvent]:
	var events: Array[InputEvent] = []
	if binding.has("key"):
		events.append(_key_event(int(binding["key"]) as Key))
	elif binding.has("mouse"):
		var click := InputEventMouseButton.new()
		click.device = ALL_DEVICES
		click.button_index = int(binding["mouse"]) as MouseButton
		events.append(click)
	if button != JOY_BUTTON_INVALID:
		var press := InputEventJoypadButton.new()
		press.device = ALL_DEVICES
		press.button_index = button
		events.append(press)
	return events

## Whether `event` presses `action` once: a key or a button as it goes down, a
## stick or a trigger only as it first passes its deadzone
## (`Input.is_action_just_pressed_by_event()`), not at each sample after while
## it is held there, as `event.is_action_pressed()` takes it: a flick of the
## stick sends several samples past the deadzone, each of which that takes as
## a press. A handler that steps once a press (a hotbar's next slot, a grid's
## cursor, an amount) reads presses here; with `allow_echo`, a key held down
## repeats as the system repeats it, and a direction held on a pad as
## `PadRepeat` repeats it. False for an action the input map has not.
static func is_press(event: InputEvent, action: StringName, allow_echo := false) -> bool:
	if action == &"" or not InputMap.has_action(action):
		return false
	if PadRepeat.is_repeat(event):
		return allow_echo and event.is_action_pressed(action)
	if event is InputEventJoypadMotion:
		return Input.is_action_just_pressed_by_event(action, event)
	return event.is_action_pressed(action, allow_echo)

static func _key_event(key: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.device = ALL_DEVICES
	event.physical_keycode = key
	return event
