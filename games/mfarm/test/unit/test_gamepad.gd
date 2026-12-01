extends GutTest

## MFarm plays on a gamepad as well as with a mouse: every control it plays
## with answers a pad, the farmer uses the item in hand on the cell they face,
## the triggers step through the action bar, a slot a squeeze, the d-pad
## walks the slots of the bags open, the accept button lifts a stack and puts
## it down, a menu over the bags keeps the input, and a trade's amount steps
## with left and right, once a flick of the stick and on while the d-pad is
## held.

const PlayerScene := preload("res://game/player/player.tscn")
const MenuFit := preload("res://tiamat/core/test/menu_fit.gd")
const SHOP := &"shop:pad_test"

var _state: Dictionary

func before_each() -> void:
	_state = WorldState.to_save_data()
	WorldState.clear()
	InputPrompts.call("_set_using_gamepad", true)

func after_each() -> void:
	InputPrompts.call("_set_using_gamepad", false)
	InputLock.clear()
	var focus := get_viewport().gui_get_focus_owner()
	if focus != null:
		focus.release_focus()
	WorldState.load_save_data(_state)

func test_every_control_the_farmer_plays_with_answers_a_gamepad() -> void:
	for action: StringName in [&"use_item", &"open_bag", &"interact", &"walk", &"slot_prev", &"slot_next"]:
		var found := false
		for event: InputEvent in InputMap.action_get_events(action):
			found = found or event is InputEventJoypadButton or event is InputEventJoypadMotion
		assert_true(found, "%s has a gamepad button" % action)

func test_the_triggers_step_through_the_action_bar_past_its_empty_slots() -> void:
	Bags.add_item(Bags.PLAYER, &"hoe", 1)
	Bags.add_item(Bags.PLAYER, &"potato", 3)
	Bags.add_item(Bags.PLAYER, &"axe", 1)
	Bags.move_slot(Bags.PLAYER, 1, Bags.PLAYER, 4)
	Bags.move_slot(Bags.PLAYER, 2, Bags.PLAYER, 9)
	var player := PlayerScene.instantiate() as MFarmPlayer
	add_child_autofree(player)
	var steps: Array[int] = []
	for press: int in 4:
		# A squeeze sends a sample at each step of the trigger, and steps once.
		for value: float in [0.6, 1.0, 0.8]:
			_squeeze(JOY_AXIS_TRIGGER_RIGHT, value)
		steps.append(Bags.selected)
		_squeeze(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	assert_eq(steps, [0, 4, 9, 0] as Array[int], "the hoe, the potatoes, the axe and round again, a squeeze a step")
	player.step_selection(-1)
	assert_eq(Bags.selected, 9, "the left trigger steps back round the end")
	Bags.add_item(Bags.PLAYER, &"stone", 1)
	Bags.move_slot(Bags.PLAYER, 1, Bags.PLAYER, 15)
	Bags.select(15)
	assert_eq(Bags.selected, 15)
	player.step_selection(1)
	assert_eq(Bags.selected, 0, "from an item of the bag, the action bar's first")

func test_the_pad_uses_the_item_on_the_cell_the_farmer_faces() -> void:
	var player := PlayerScene.instantiate() as MFarmPlayer
	add_child_autofree(player)
	player.global_position = MFarmMapData.cell_center(Vector2i(3, 4))
	player.face(Vector2.RIGHT)
	assert_eq(player.get_pad_target(null), MFarmMapData.cell_center(Vector2i(4, 4)))
	player.face(Vector2(-0.4, -0.9))
	assert_eq(player.get_pad_target(null), MFarmMapData.cell_center(Vector2i(3, 3)), "the way they face most")

func test_on_a_pad_the_pointer_shows_on_that_cell_and_only_with_an_item_in_hand() -> void:
	var player := PlayerScene.instantiate() as MFarmPlayer
	add_child_autofree(player)
	player.global_position = MFarmMapData.cell_center(Vector2i(3, 4))
	player.face(Vector2.DOWN)
	var cursor := player.get_node("Cursor") as MFarmCursor
	var pointer := cursor.get_node("Screen/Pointer") as Sprite2D
	cursor._process(0.0)
	assert_false(pointer.visible, "empty hands point at nothing")
	Bags.add_item(Bags.PLAYER, &"hoe", 1)
	Bags.select(0)
	cursor._process(0.0)
	assert_true(pointer.visible)
	assert_eq(pointer.position, get_viewport().get_canvas_transform() * MFarmMapData.cell_center(Vector2i(3, 5)))

func test_the_d_pad_walks_the_bag_and_the_accept_button_moves_a_stack() -> void:
	Bags.add_item(Bags.PLAYER, &"hoe", 1)
	Bags.move_slot(Bags.PLAYER, 0, Bags.PLAYER, Bags.ACTION_BAR_SIZE)
	var menu := MFarmBagMenu.new()
	add_child_autofree(menu)
	await get_tree().process_frame
	menu.toggle_bag()
	await wait_process_frames(2)
	var hoe := get_viewport().gui_get_focus_owner() as MFarmSlot
	assert_not_null(hoe, "a slot takes the focus")
	assert_eq([hoe.bag_key, hoe.index], [Bags.PLAYER, Bags.ACTION_BAR_SIZE], "the bag's first, with nothing in hand")
	assert_true(InputLock.is_held(MFarmBagMenu.LOCK), "the farmer stands still while the d-pad walks the bag")
	assert_eq(MenuFit.find_unreachable(menu), PackedStringArray(), "every slot of the bag and the action bar")
	_press(JOY_BUTTON_A)
	assert_eq(menu.get_lifted(), hoe)
	assert_true(hoe.is_lifted())
	_press(JOY_BUTTON_DPAD_RIGHT)
	var moved := get_viewport().gui_get_focus_owner() as MFarmSlot
	assert_eq([moved.bag_key, moved.index], [Bags.PLAYER, Bags.ACTION_BAR_SIZE + 1], "right walks to the next slot")
	_press(JOY_BUTTON_A)
	assert_null(menu.get_lifted())
	assert_eq(Bags.get_slot(Bags.PLAYER, moved.index).item, &"hoe", "put down where the focus went")
	_press(JOY_BUTTON_A)
	_press(JOY_BUTTON_A)
	assert_eq(Bags.selected, moved.index, "put back where it was lifted, it goes in the hands")
	_press(JOY_BUTTON_A)
	assert_eq(get_viewport().gui_get_focus_owner(), moved, "the focus stays on the stack lifted")
	_press(JOY_BUTTON_B)
	assert_null(menu.get_lifted(), "back puts the stack down")
	assert_false(moved.is_lifted())
	assert_true(menu.is_open(), "and leaves the bag open")
	_press(JOY_BUTTON_B)
	assert_false(menu.is_open())
	assert_false(InputLock.is_held(MFarmBagMenu.LOCK))
	assert_eq(moved.focus_mode, Control.FOCUS_NONE, "a closed bag takes no focus")

func test_a_menu_over_the_bag_keeps_the_input_and_the_focus() -> void:
	Bags.add_item(Bags.PLAYER, &"hoe", 1)
	var menu := MFarmBagMenu.new()
	add_child_autofree(menu)
	await get_tree().process_frame
	menu.toggle_bag()
	await wait_process_frames(2)
	var over := Button.new()
	add_child_autofree(over)
	InputLock.lock(&"pad_test_menu", false, over)
	over.grab_focus()
	# The pause menu opens as the pad goes away, and the pad comes back.
	InputPrompts.call("_set_using_gamepad", false)
	InputPrompts.call("_set_using_gamepad", true)
	await wait_process_frames(2)
	assert_true(InputLock.is_top(over), "the menu over the bag keeps the input")
	assert_eq(get_viewport().gui_get_focus_owner(), over, "and the focus")
	var back := InputEventAction.new()
	back.action = &"ui_cancel"
	back.pressed = true
	menu._input(back)
	assert_true(menu.is_open(), "back is the menu's, not the bag's")
	InputLock.unlock(&"pad_test_menu")
	assert_true(InputLock.is_top(menu), "the bag takes the input back as the menu closes")
	assert_true(get_viewport().gui_get_focus_owner() is MFarmSlot, "and the focus")
	menu.close()

func test_a_shop_trades_with_the_pad() -> void:
	Bags.set_money(45)
	var menu := MFarmBagMenu.new()
	add_child_autofree(menu)
	await get_tree().process_frame
	menu.open_shop(SHOP, &"koyo_shop")
	await wait_process_frames(2)
	var seeds := _slot(menu, SHOP, 3)
	assert_eq(get_viewport().gui_get_focus_owner(), _slot(menu, SHOP, 0), "the shop's first")
	assert_eq(MenuFit.find_unreachable(menu), PackedStringArray(), "the shop's stock beside the bag")
	menu.press_slot(seeds)
	menu.press_slot(_slot(menu, Bags.PLAYER, Bags.ACTION_BAR_SIZE))
	var trade := menu.get("_trade") as MFarmTradePanel
	assert_true(trade.visible)
	assert_eq(trade.get_amount(), 1, "a pad starts at one")
	assert_eq(seeds.focus_mode, Control.FOCUS_NONE, "the d-pad keeps to the trade")
	var amount := get_viewport().gui_get_focus_owner()
	assert_true(amount is LineEdit, "the amount has the focus")
	assert_lte(amount.size.y, (amount.get_parent() as Control).size.y + 1.0, "the amount stands in its frame, not below it")
	for value: float in [0.3, 0.6, 0.8, 1.0, 0.7, 0.2, 0.0]:
		_squeeze(JOY_AXIS_LEFT_X, value)
	assert_eq(trade.get_amount(), 2, "a step a flick of the stick, however many samples pass its deadzone")
	_hold(JOY_BUTTON_DPAD_RIGHT, true)
	assert_eq(trade.get_amount(), 3, "the d-pad steps it")
	InputPrompts.pad_repeat._advance(PadRepeat.DELAY)
	assert_eq(trade.get_amount(), 4, "and held, steps on as a held key")
	InputPrompts.pad_repeat._advance(PadRepeat.INTERVAL * 3.0)
	_hold(JOY_BUTTON_DPAD_RIGHT, false)
	assert_eq(trade.get_amount(), 4, "no more than 45 coins pay for")
	assert_eq(get_viewport().gui_get_focus_owner(), amount, "the focus stays on the amount")
	var accept := InputEventJoypadButton.new()
	accept.button_index = JOY_BUTTON_A
	accept.pressed = true
	amount.gui_input.emit(accept)
	assert_false(trade.visible)
	assert_eq(Bags.count(Bags.PLAYER, &"grape_seed"), 4)
	assert_eq(Bags.money, 5)
	await get_tree().process_frame
	assert_eq(get_viewport().gui_get_focus_owner(), seeds, "back on the stack bought from")
	menu.close()

# A press and release of the pad's `button`, through the engine as a pad sends
# them: to the control in focus, which the d-pad moves.
func _press(button: JoyButton) -> void:
	for pressed: bool in [true, false]:
		_hold(button, pressed)

# The pad's `button` pressed or let go, through the engine.
func _hold(button: JoyButton, pressed: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

# The trigger or stick on `axis` held at `value`, as the pad sends it through
# the engine.
func _squeeze(axis: JoyAxis, value: float) -> void:
	var motion := InputEventJoypadMotion.new()
	motion.axis = axis
	motion.axis_value = value
	Input.parse_input_event(motion)
	Input.flush_buffered_events()

func _slot(menu: MFarmBagMenu, bag_key: StringName, index: int) -> MFarmSlot:
	for node: Node in menu.find_children("*", "Control", true, false):
		var slot := node as MFarmSlot
		if slot != null and slot.bag_key == bag_key and slot.index == index:
			return slot
	return null
