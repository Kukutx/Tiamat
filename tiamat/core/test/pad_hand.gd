extends RefCounted

## A gamepad in a test's hands, for a test that plays a game as a pad player
## does (`random_play_soak.gd`): it presses an action with one of the pad's
## buttons, or a way of its sticks and triggers, that the input map gives the
## action, drawn from the test's stream, and lets go of that press again
## (`InputEventJoypadButton`, `InputEventJoypadMotion`).
##
##     const PadHand := preload("res://tiamat/core/test/pad_hand.gd")
##     var pad := PadHand.new(random)
##     Input.parse_input_event(pad.event(&"interact", true))

## The pad it plays with.
const DEVICE := 0

var _random: RandomNumberGenerator
# The pad's press of each action it holds, which its release lets go of.
var _held: Dictionary[StringName, InputEvent] = {}

func _init(random: RandomNumberGenerator) -> void:
	_random = random

## The presses of a gamepad the input map gives `action`: its buttons and the
## ways of its sticks and triggers.
static func events_of(action: StringName) -> Array[InputEvent]:
	var events: Array[InputEvent] = []
	if InputMap.has_action(action):
		for event: InputEvent in InputMap.action_get_events(action):
			if event is InputEventJoypadButton or event is InputEventJoypadMotion:
				events.append(event)
	return events

## Whether the pad presses `action` with a button that accepts what is open
## too (the A of most pads, which a game uses for its own action as well).
static func accepts(action: StringName) -> bool:
	for event: InputEvent in events_of(action):
		for accept: InputEvent in events_of(&"ui_accept"):
			if event.is_match(accept):
				return true
	return false

## The pad's press of `action`, one of its buttons or stick ways at random, or
## the release of the press it holds; null where no pad presses it.
func event(action: StringName, pressed: bool) -> InputEvent:
	var bound: InputEvent = null
	if pressed:
		var events := events_of(action)
		if events.is_empty():
			return null
		bound = events[_random.randi_range(0, events.size() - 1)]
		_held[action] = bound
	elif _held.has(action):
		bound = _held[action]
		_held.erase(action)
	else:
		return null
	if bound is InputEventJoypadButton:
		var button := InputEventJoypadButton.new()
		button.button_index = (bound as InputEventJoypadButton).button_index
		button.pressed = pressed
		button.pressure = 1.0 if pressed else 0.0
		button.device = DEVICE
		return button
	var motion := InputEventJoypadMotion.new()
	motion.axis = (bound as InputEventJoypadMotion).axis
	motion.axis_value = signf((bound as InputEventJoypadMotion).axis_value) if pressed else 0.0
	motion.device = DEVICE
	return motion
