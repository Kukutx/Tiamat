extends GutTest

## Picking the hotbar's slot from the player's input (`HotbarInput`).

const ContentFixture := preload("res://tiamat/core/test/content_fixture.gd")

var _hotbar_snapshot: Dictionary

func before_each() -> void:
	_hotbar_snapshot = Hotbar.to_save_data()
	# The default hotbar of nine slots, whatever the game running the tests sets.
	ContentFixture.use_settings(self, [ItemsSettings.new()])
	Hotbar.load_save_data({})
	Hotbar.select_slot(0)

func after_each() -> void:
	ContentFixture.restore_definition()
	Hotbar.load_save_data(_hotbar_snapshot)

func test_number_keys_and_the_wheel_pick_slots() -> void:
	var input := _hotbar_input()
	input._unhandled_input(_key(KEY_3))
	assert_eq(Hotbar.selected_slot, 2)
	input._unhandled_input(_wheel(MOUSE_BUTTON_WHEEL_DOWN))
	assert_eq(Hotbar.selected_slot, 3)
	input._unhandled_input(_wheel(MOUSE_BUTTON_WHEEL_UP))
	assert_eq(Hotbar.selected_slot, 2)
	input.number_keys = false
	input._unhandled_input(_key(KEY_1))
	assert_eq(Hotbar.selected_slot, 2, "number keys can be left to the game")

func test_an_action_the_game_has_not_is_no_error_and_nothing_moves_while_locked() -> void:
	var input := _hotbar_input()
	input.next_action = &"fixture_action_no_game_has"
	input._unhandled_input(_key(KEY_A))
	assert_eq(Hotbar.selected_slot, 0)
	InputLock.lock(&"test_hotbar_input")
	input._unhandled_input(_key(KEY_2))
	InputLock.unlock(&"test_hotbar_input")
	assert_eq(Hotbar.selected_slot, 0, "nothing moves while the controls are held")

func test_the_next_and_previous_actions_step_through_the_slots() -> void:
	_add_action(&"fixture_hotbar_next", KEY_PERIOD)
	_add_action(&"fixture_hotbar_previous", KEY_COMMA)
	var input := _hotbar_input()
	input.next_action = &"fixture_hotbar_next"
	input.previous_action = &"fixture_hotbar_previous"
	input._unhandled_input(_key(KEY_PERIOD))
	input._unhandled_input(_key(KEY_PERIOD))
	assert_eq(Hotbar.selected_slot, 2)
	input._unhandled_input(_key(KEY_COMMA))
	assert_eq(Hotbar.selected_slot, 1)

func test_a_trigger_squeezed_steps_once_whatever_it_sends_while_held() -> void:
	var trigger := InputEventJoypadMotion.new()
	trigger.device = ControlAction.ALL_DEVICES
	trigger.axis = JOY_AXIS_TRIGGER_RIGHT
	trigger.axis_value = 1.0
	_add_action_event(&"fixture_hotbar_next", trigger)
	var input := _hotbar_input()
	input.next_action = &"fixture_hotbar_next"
	var using_gamepad := InputPrompts.using_gamepad
	for value: float in [0.6, 0.9, 0.7, 0.0, 0.8, 0.0]:
		var motion := InputEventJoypadMotion.new()
		motion.axis = JOY_AXIS_TRIGGER_RIGHT
		motion.axis_value = value
		Input.parse_input_event(motion)
		Input.flush_buffered_events()
	InputPrompts.using_gamepad = using_gamepad
	assert_eq(Hotbar.selected_slot, 2, "two squeezes, two steps, however far each goes")

func test_a_number_key_bound_to_a_control_stays_with_it() -> void:
	_add_action(&"fixture_drink", KEY_2)
	_add_action(&"fixture_hotbar_next", KEY_3)
	var input := _hotbar_input()
	input.next_action = &"fixture_hotbar_next"
	input._unhandled_input(_key(KEY_2))
	assert_eq(Hotbar.selected_slot, 0, "the key drinks rather than picking slot 2")
	input._unhandled_input(_key(KEY_3))
	assert_eq(Hotbar.selected_slot, 1, "a number key bound to the next action steps")
	input._unhandled_input(_key(KEY_5))
	assert_eq(Hotbar.selected_slot, 4, "the other number keys still pick their slot")

func test_a_wheel_turn_bound_to_a_control_stays_with_it() -> void:
	InputMap.add_action(&"fixture_zoom")
	InputMap.action_add_event(&"fixture_zoom", _wheel(MOUSE_BUTTON_WHEEL_UP))
	var holder := Node.new()
	add_child_autofree(holder)
	holder.tree_exiting.connect(func() -> void: InputMap.erase_action(&"fixture_zoom"))
	var input := _hotbar_input()
	input._unhandled_input(_wheel(MOUSE_BUTTON_WHEEL_DOWN))
	assert_eq(Hotbar.selected_slot, 1)
	input._unhandled_input(_wheel(MOUSE_BUTTON_WHEEL_UP))
	assert_eq(Hotbar.selected_slot, 1, "the wheel up zooms rather than stepping back")

func test_nothing_moves_while_the_player_acts() -> void:
	var player := TopDownPlayer.new()
	var visual := DirectionalActorVisual.new()
	player.actor_visual = visual
	player.add_child(visual)
	var input := HotbarInput.new()
	player.add_child(input)
	add_child_autofree(player)
	visual._action_playing = true
	input._unhandled_input(_key(KEY_4))
	assert_eq(Hotbar.selected_slot, 0, "the player's own action holds the hotbar")
	visual._action_playing = false
	input._unhandled_input(_key(KEY_4))
	assert_eq(Hotbar.selected_slot, 3)

func test_the_hotbar_names_how_to_pick_a_slot_while_it_is_in_the_tree() -> void:
	var using_gamepad := InputPrompts.using_gamepad
	InputPrompts.using_gamepad = false
	_add_action(&"fixture_hotbar_next", KEY_PERIOD)
	_add_action(&"fixture_hotbar_previous", KEY_COMMA)
	var input := _hotbar_input()
	input.next_action = &"fixture_hotbar_next"
	input.previous_action = &"fixture_hotbar_previous"
	assert_eq(InputPrompts.get_prompt(HotbarInput.PROMPT), "1–%d" % mini(HotbarService.slot_count(), 9), "the number keys on a keyboard")
	var actions: Array[StringName] = [&"fixture_hotbar_previous", &"fixture_hotbar_next"]
	var steps := InputPrompts.get_actions_prompt(actions)
	InputPrompts.using_gamepad = true
	assert_eq(InputPrompts.get_prompt(HotbarInput.PROMPT), steps, "the steps on a gamepad")
	InputPrompts.using_gamepad = false
	input.number_keys = false
	assert_eq(InputPrompts.get_prompt(HotbarInput.PROMPT), steps, "the steps when the number keys are the game's")
	input.next_action = &"fixture_action_no_game_has"
	assert_eq(InputPrompts.get_prompt(HotbarInput.PROMPT), InputPrompts.get_action_prompt(&"fixture_hotbar_previous"))
	remove_child(input)
	assert_eq(InputPrompts.get_prompt(HotbarInput.PROMPT), "", "one out of the tree names nothing")
	add_child(input)
	InputPrompts.using_gamepad = using_gamepad

func _hotbar_input() -> HotbarInput:
	var input := HotbarInput.new()
	add_child_autofree(input)
	return input

# An action of the game with `key`, until the test ends.
func _add_action(action: StringName, key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	_add_action_event(action, event)

# An action of the game with `event`, until the test ends.
func _add_action_event(action: StringName, event: InputEvent) -> void:
	InputMap.add_action(action)
	InputMap.action_add_event(action, event)
	var holder := Node.new()
	add_child_autofree(holder)
	holder.tree_exiting.connect(func() -> void: InputMap.erase_action(action))

func _key(keycode: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.physical_keycode = keycode
	event.pressed = true
	return event

func _wheel(button: MouseButton) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = true
	return event
