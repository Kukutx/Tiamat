extends GutTest

## MFarm's bags on screen (`MFarmBagMenu`) fit each view the game is laid out
## in, a phone's smaller one among them: the action bar along the bottom, the
## player's bag, a shop's stock beside it and the trade panel over them; and
## the close tag of a shop's bag names the device's own way to close it; and
## bags open on a gamepad give their lock back as a scene change takes them.

const MenuFit := preload("res://tiamat/core/test/menu_fit.gd")
const SHOP := &"shop:fit_test"

var _state: Dictionary

func before_each() -> void:
	_state = WorldState.to_save_data()
	WorldState.clear()

func after_each() -> void:
	InputPrompts.call("_set_using_touch", false)
	InputPrompts.call("_set_using_gamepad", false)
	InputLock.clear()
	WorldState.load_save_data(_state)

func test_the_bags_and_the_trade_fit_each_view() -> void:
	var menu := MFarmBagMenu.new()
	add_child_autofree(menu)
	await get_tree().process_frame
	assert_eq(await MenuFit.find_overflow_in_views(menu), PackedStringArray(), "the action bar")
	menu.toggle_bag()
	await get_tree().process_frame
	assert_eq(await MenuFit.find_overflow_in_views(menu), PackedStringArray(), "the player's bag")
	menu.open_shop(SHOP, &"koyo_shop")
	await get_tree().process_frame
	assert_eq(menu.get_open_bag(), SHOP)
	assert_eq(await MenuFit.find_overflow_in_views(menu), PackedStringArray(), "beside a shop's stock")
	var trade := menu.get("_trade") as MFarmTradePanel
	trade.open_trade(SHOP, 0, false)
	await get_tree().process_frame
	assert_true(trade.visible, "the trade asks how many")
	assert_eq(MenuFit.find_unreachable(menu), PackedStringArray(), "and the trade over them")
	assert_eq(await MenuFit.find_overflow_in_views(menu), PackedStringArray(), "and the trade over them")
	menu.close()

func test_the_close_tag_names_the_device_s_way_to_close() -> void:
	var menu := MFarmBagMenu.new()
	add_child_autofree(menu)
	await get_tree().process_frame
	menu.open_shop(SHOP, &"koyo_shop")
	var tag := menu.get("_escape_label") as Label
	assert_eq(tag.text, "ESC", "the old game's on a keyboard")
	InputPrompts.call("_set_using_touch", true)
	assert_eq(tag.text, "×", "the close button's on touch")
	InputPrompts.call("_set_using_gamepad", true)
	assert_eq(tag.text, InputPrompts.get_action_prompt(&"ui_cancel"), "the pad's back button")
	assert_ne(tag.text, "ESC")
	menu.close()

func test_a_screen_reader_is_told_the_item_taken_in_hand() -> void:
	var menu := MFarmBagMenu.new()
	add_child_autofree(menu)
	await get_tree().process_frame
	var spoken := menu.find_children("*", "SpokenLine", true, false)[0] as SpokenLine
	var item: MFarmItemData = ContentRegistry.active.get_entries(MFarmItemData.KIND)[0]
	for index: int in Bags.get_slots(Bags.PLAYER).size():
		Bags.take_from_slot(Bags.PLAYER, index, int(Bags.get_slot(Bags.PLAYER, index).amount))
	Bags.add_item(Bags.PLAYER, item.id, 1)
	Bags.select(0)
	assert_eq(Bags.get_selected_item(), item)
	assert_eq(spoken.text, tr(item.display_name))
	Bags.take_from_slot(Bags.PLAYER, 0, 1)

func test_bags_open_on_a_gamepad_give_their_lock_back_as_a_scene_change_takes_them() -> void:
	InputPrompts.call("_set_using_gamepad", true)
	var menu := MFarmBagMenu.new()
	add_child(menu)
	await get_tree().process_frame
	menu.toggle_bag()
	assert_true(InputLock.is_held(MFarmBagMenu.LOCK), "the bag holds the player on a pad")
	# A scene change takes the scene out of the tree, its slots first, before
	# it frees it.
	remove_child(menu)
	assert_false(InputLock.is_locked(), "the bags give the lock back and take it no more")
	menu.free()
