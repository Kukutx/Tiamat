extends GutTest

const MenuFit := preload("res://tiamat/core/test/menu_fit.gd")

func after_each() -> void:
	InputLock.clear()
	var focus := get_viewport().gui_get_focus_owner()
	if focus != null:
		focus.release_focus()

func _instantiate(path: String) -> Node:
	var scene := load(path) as PackedScene
	assert_not_null(scene, "Expected menu scene: %s" % path)
	if scene == null:
		return null
	var node := scene.instantiate()
	add_child_autofree(node)
	await get_tree().process_frame
	return node

func test_game_menu_keeps_selected_tab_focusable() -> void:
	var menu := await _instantiate("res://game/ui/game_menu.tscn") as GameMenu
	assert_not_null(menu)
	if menu == null:
		return
	watch_signals(GameEvents)
	menu.open()
	await get_tree().process_frame
	assert_signal_emitted_with_parameters(GameEvents, "menu_opened", [GameMenu.MENU_ID])
	var inventory := menu.get_node("Panel/Layout/Tabs/Inventory") as Button
	assert_false(inventory.disabled)
	assert_true(inventory.toggle_mode)
	assert_true(inventory.button_pressed)
	assert_eq(get_viewport().gui_get_focus_owner(), inventory)

	menu.call("_show_tab", "quests")
	await get_tree().process_frame
	var quests := menu.get_node("Panel/Layout/Tabs/Quests") as Button
	assert_false(quests.disabled)
	assert_true(quests.button_pressed)
	assert_false(inventory.button_pressed)
	assert_eq(get_viewport().gui_get_focus_owner(), quests)
	await get_tree().process_frame
	assert_eq(await MenuFit.find_overflow_in_views(menu), PackedStringArray())
	for tab: String in ["inventory", "quests", "social", "skills", "calendar", "world", "collections"]:
		menu.call("_show_tab", tab)
		await get_tree().process_frame
		await get_tree().process_frame
		assert_eq(MenuFit.find_unreachable(menu), PackedStringArray(), "the %s tab" % tab)
	menu.close()
	assert_signal_emitted_with_parameters(GameEvents, "menu_closed", [GameMenu.MENU_ID])

func test_game_menu_leaves_the_focus_on_the_hotbar_editor_as_it_tells_the_tab_again() -> void:
	var inventory_snapshot := InventoryState.to_save_data()
	var hotbar_snapshot := Hotbar.to_save_data()
	InventoryState.clear()
	InventoryState.add_item(ItemData.find(&"copper_ore"), 3)
	InventoryState.add_item(ItemData.find(&"rusty_sword"), 1)
	var menu := await _instantiate("res://game/ui/game_menu.tscn") as GameMenu
	menu.open()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(MenuFit.find_unreachable(menu), PackedStringArray(), "the inventory tab with its hotbar editor")
	menu.item_select.grab_focus()
	menu.item_select.select(1)
	menu.item_select.item_selected.emit(1)
	assert_true(menu.item_select.has_focus(), "the player picking an item stays on the list")
	menu.assign_button.grab_focus()
	menu.assign_button.pressed.emit()
	assert_true(menu.assign_button.has_focus(), "a binding made leaves the player on Assign")
	menu.close()
	InventoryState.load_save_data(inventory_snapshot)
	Hotbar.load_save_data(hotbar_snapshot)

func test_the_hotbar_editor_fits_the_view_with_the_longest_item_name() -> void:
	var inventory_snapshot := InventoryState.to_save_data()
	var hotbar_snapshot := Hotbar.to_save_data()
	var longest: ItemData = null
	for item: ItemData in ItemData.find_all():
		if longest == null or tr(item.display_name).length() > tr(longest.display_name).length():
			longest = item
	InventoryState.clear()
	InventoryState.add_item(longest, 1)
	for index: int in Hotbar.slots.size():
		Hotbar.set_slot_item(index, longest.id)
	var menu := await _instantiate("res://game/ui/game_menu.tscn") as GameMenu
	menu.open()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_true(menu.item_select.is_visible_in_tree(), "the inventory tab shows the hotbar editor")
	assert_eq(await MenuFit.find_overflow_in_views(menu), PackedStringArray(), tr(longest.display_name))
	menu.close()
	InventoryState.load_save_data(inventory_snapshot)
	Hotbar.load_save_data(hotbar_snapshot)

func test_overlay_menus_open_with_a_valid_focus_target_and_fit_the_view() -> void:
	var cases: Array[Dictionary] = [
		{"path": "res://tiamat/modules/lifesim/animals/animal_management_menu.tscn", "kind": "animal"},
		{"path": "res://tiamat/modules/lifesim/contracts/daily_contract_menu.tscn", "kind": "contract"},
		{"path": "res://tiamat/modules/items/crafting/crafting_menu.tscn", "kind": "crafting"},
		{"path": "res://tiamat/modules/items/shop/shop_menu.tscn", "kind": "shop"},
		{"path": "res://tiamat/modules/items/storage/storage_menu.tscn", "kind": "storage"},
		{"path": "res://tiamat/modules/lifesim/economy/shipping_menu.tscn", "kind": "shipping"},
		{"path": "res://tiamat/modules/progression/projects/town_project_menu.tscn", "kind": "projects"},
		{"path": "res://tiamat/modules/progression/upgrades/tool_upgrade_menu.tscn", "kind": "upgrade"},
		{"path": "res://tiamat/core/ui/settings_menu.tscn", "kind": "settings"},
		{"path": "res://tiamat/core/ui/pause_menu.tscn", "kind": "pause"},
	]
	for data: Dictionary in cases:
		var menu := await _instantiate(String(data["path"]))
		assert_not_null(menu)
		if menu == null:
			continue
		match String(data["kind"]):
			"animal":
				menu.call("open", &"starter_town")
			"contract":
				menu.call("open")
			"crafting":
				menu.call("open")
			"shop":
				menu.call("open", ShopData.find(&"general_store"))
			"storage":
				menu.call("open", &"focus_test_chest", "Storage Chest", 24)
			"shipping":
				menu.call("open")
			"projects":
				menu.call("open", &"starter_town")
			"upgrade":
				menu.call("open")
			"settings":
				menu.call("open")
			"pause":
				menu.call("open")
		await get_tree().process_frame
		assert_eq(MenuFit.find_focus_problem(menu), "", String(data["path"]))
		# Containers sort their children on the frame after a change.
		await get_tree().process_frame
		assert_eq(MenuFit.find_unreachable(menu), PackedStringArray(), String(data["path"]))
		assert_eq(await MenuFit.find_overflow_in_views(menu), PackedStringArray(), String(data["path"]))
		if menu.has_method("close"):
			menu.call("close")
		await get_tree().process_frame

func test_ui_navigation_actions_include_gamepad_bindings() -> void:
	assert_true(_has_joy_button(&"ui_accept", JOY_BUTTON_A))
	assert_true(_has_joy_button(&"ui_cancel", JOY_BUTTON_B))
	for action: StringName in [&"ui_left", &"ui_right", &"ui_up", &"ui_down"]:
		assert_true(_has_joy_navigation(action), "%s has no joypad navigation binding" % action)

func _has_joy_button(action: StringName, button: JoyButton) -> bool:
	for event: InputEvent in InputMap.action_get_events(action):
		if event is InputEventJoypadButton and (event as InputEventJoypadButton).button_index == button:
			return true
	return false

func _has_joy_navigation(action: StringName) -> bool:
	for event: InputEvent in InputMap.action_get_events(action):
		if event is InputEventJoypadButton or event is InputEventJoypadMotion:
			return true
	return false
