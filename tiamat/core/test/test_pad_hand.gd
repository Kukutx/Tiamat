extends GutTest

## The gamepad the random-play soak plays with (`pad_hand.gd`): it presses an
## action with a pad's button or stick way the input map gives it, lets go of
## that same press, and knows an action it presses with the accepting button.

const PadHand := preload("res://tiamat/core/test/pad_hand.gd")
const KEYS_ONLY := &"test_pad_hand_keys"
const ON_A := &"test_pad_hand_a"

func before_each() -> void:
	InputMap.add_action(KEYS_ONLY)
	var key := InputEventKey.new()
	key.keycode = KEY_F9
	InputMap.action_add_event(KEYS_ONLY, key)
	InputMap.add_action(ON_A)
	var button := InputEventJoypadButton.new()
	button.button_index = JOY_BUTTON_A
	InputMap.action_add_event(ON_A, button)

func after_each() -> void:
	InputMap.erase_action(KEYS_ONLY)
	InputMap.erase_action(ON_A)

func test_it_presses_and_lets_go_of_an_action_with_the_pad() -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 3
	var pad := PadHand.new(random)
	var pressed := pad.event(ON_A, true) as InputEventJoypadButton
	assert_not_null(pressed, "the pad's A, which the input map gives it")
	assert_eq(pressed.button_index, JOY_BUTTON_A)
	assert_true(pressed.pressed)
	assert_eq(pressed.device, PadHand.DEVICE)
	var released := pad.event(ON_A, false) as InputEventJoypadButton
	assert_eq(released.button_index, JOY_BUTTON_A, "the same button lets go")
	assert_false(released.pressed)
	assert_null(pad.event(ON_A, false), "nothing more to let go")
	assert_null(pad.event(KEYS_ONLY, true), "an action no pad presses")
	assert_eq(PadHand.events_of(KEYS_ONLY).size(), 0)

func test_it_knows_an_action_it_presses_with_the_accepting_button() -> void:
	assert_true(PadHand.accepts(&"ui_accept"))
	assert_true(PadHand.accepts(ON_A), "the A accepts what is open too")
	assert_false(PadHand.accepts(KEYS_ONLY))
