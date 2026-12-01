extends GutTest

## MFarm plays on a gamepad as well as with a mouse: every control it plays
## with answers a pad, the farmer uses the item in hand on the cell they face,
## the triggers step through the action bar, the d-pad walks the slots of the
## bags open, the accept button lifts a stack and puts it down, and a trade's
## amount steps with left and right.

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
	var next := InputEventJoypadMotion.new()
	next.axis = JOY_AXIS_TRIGGER_RIGHT
	next.axis_value = 1.0
	var steps: Array[int] = []
	for press: int in 4:
		player._unhandled_input(next)
		steps.append(Bags.selected)
	assert_eq(steps, [0, 4, 9, 0] as Array[int], "the hoe, the potatoes, the axe and round again")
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
	var menu := MFarmBagMenu.new()
	add_child_autofree(menu)
	await get_tree().process_frame
	menu.toggle_bag()
	await wait_process_frames(2)
	var focus := get_viewport().gui_get_focus_owner() as MFarmSlot
	assert_not_null(focus, "a slot takes the focus")
	assert_eq([focus.bag_key, focus.index], [Bags.PLAYER, Bags.ACTION_BAR_SIZE], "the bag's first, with nothing in hand")
	assert_true(InputLock.is_held(MFarmBagMenu.LOCK), "the farmer stands still while the d-pad walks the bag")
	assert_eq(MenuFit.find_unreachable(menu), PackedStringArray(), "every slot of the bag and the action bar")
	var accept := InputEventAction.new()
	accept.action = &"ui_accept"
	accept.pressed = true
	var hoe := _slot(menu, Bags.PLAYER, 0)
	hoe._gui_input(accept)
	assert_eq(menu.get_lifted(), hoe)
	assert_true(hoe.is_lifted())
	_slot(menu, Bags.PLAYER, 12)._gui_input(accept)
	assert_null(menu.get_lifted())
	assert_eq(Bags.get_slot(Bags.PLAYER, 12).item, &"hoe", "put down where the focus went")
	var moved := _slot(menu, Bags.PLAYER, 12)
	menu.press_slot(moved)
	menu.press_slot(moved)
	assert_eq(Bags.selected, 12, "put back where it was lifted, it goes in the hands")
	menu.press_slot(moved)
	var back := InputEventAction.new()
	back.action = &"ui_cancel"
	back.pressed = true
	menu._input(back)
	assert_null(menu.get_lifted(), "back puts the stack down")
	assert_false(moved.is_lifted())
	assert_true(menu.is_open(), "and leaves the bag open")
	menu._input(back)
	assert_false(menu.is_open())
	assert_false(InputLock.is_held(MFarmBagMenu.LOCK))
	assert_eq(moved.focus_mode, Control.FOCUS_NONE, "a closed bag takes no focus")

func test_a_shop_trades_with_the_pad() -> void:
	Bags.set_money(25)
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
	var right := InputEventJoypadButton.new()
	right.button_index = JOY_BUTTON_DPAD_RIGHT
	right.pressed = true
	var amount := get_viewport().gui_get_focus_owner()
	assert_true(amount is LineEdit, "the amount has the focus")
	assert_lte(amount.size.y, (amount.get_parent() as Control).size.y + 1.0, "the amount stands in its frame, not below it")
	for press: int in 3:
		amount.gui_input.emit(right)
	assert_eq(trade.get_amount(), 2, "no more than 25 coins pay for")
	var accept := InputEventJoypadButton.new()
	accept.button_index = JOY_BUTTON_A
	accept.pressed = true
	amount.gui_input.emit(accept)
	assert_false(trade.visible)
	assert_eq(Bags.count(Bags.PLAYER, &"grape_seed"), 2)
	assert_eq(Bags.money, 5)
	await get_tree().process_frame
	assert_eq(get_viewport().gui_get_focus_owner(), seeds, "back on the stack bought from")
	menu.close()

func _slot(menu: MFarmBagMenu, bag_key: StringName, index: int) -> MFarmSlot:
	for node: Node in menu.find_children("*", "Control", true, false):
		var slot := node as MFarmSlot
		if slot != null and slot.bag_key == bag_key and slot.index == index:
			return slot
	return null
