extends GutTest

## A processing station's job on a recipe the test builds: it takes the
## inputs when it starts, finishes by game time, whether or not its scene is
## loaded, and hands over the output when collected. A press starts the
## recipe for the item in hand, or tells what that recipe needs.

const ContentFixture := preload("res://tiamat/core/test/content_fixture.gd")
const STATION_SCENE := preload("res://tiamat/modules/lifesim/processing/processing_station.tscn")

var _clock_day: int
var _clock_minute: int
var _inventory_snapshot: Dictionary
var _world_snapshot: Dictionary
var _hotbar_snapshot: Dictionary
var _toasts: PackedStringArray = []

func before_each() -> void:
	_clock_day = WorldClock.day
	_clock_minute = WorldClock.minute_of_day
	_inventory_snapshot = InventoryState.to_save_data()
	_world_snapshot = WorldState.to_save_data()
	_hotbar_snapshot = Hotbar.to_save_data()
	_toasts.clear()
	GameEvents.toast_requested.connect(_on_toast)
	var recipe := ProcessingRecipeData.new()
	recipe.id = &"fixture_smelt_bar"
	recipe.display_name = "Fixture Bar"
	recipe.inputs = {"fixture_ore": 2, "fixture_fuel": 1}
	recipe.output_item_id = &"fixture_bar"
	recipe.output_quantity = 1
	recipe.process_minutes = 60
	var gold := ProcessingRecipeData.new()
	gold.id = &"fixture_smelt_gold"
	gold.display_name = "Fixture Gold"
	gold.inputs = {"fixture_gold_ore": 3}
	gold.output_item_id = &"fixture_bar"
	gold.process_minutes = 90
	ContentFixture.use(self, [_item(&"fixture_ore"), _item(&"fixture_fuel"), _item(&"fixture_gold_ore"), _item(&"fixture_bar"), recipe, gold])
	InventoryState.clear()
	WorldState.clear()
	WorldClock.set_time(1, 8 * 60)

func after_each() -> void:
	GameEvents.toast_requested.disconnect(_on_toast)
	Hotbar.load_save_data(_hotbar_snapshot)
	# GUT frees the fixture after this; restore against the game's content.
	ContentRegistry.active = ContentDB
	InventoryState.load_save_data(_inventory_snapshot)
	WorldState.load_save_data(_world_snapshot)
	WorldClock.set_time(_clock_day, _clock_minute)

func test_a_station_consumes_inputs_finishes_by_game_time_and_collects_output() -> void:
	InventoryState.add_item_by_id(&"fixture_ore", 2)
	InventoryState.add_item_by_id(&"fixture_fuel", 1)
	var furnace := _station(&"fixture_furnace")
	add_child_autofree(furnace)
	await get_tree().process_frame

	assert_true(furnace.start_recipe(&"fixture_smelt_bar"))
	assert_eq(InventoryState.get_quantity(&"fixture_ore"), 0)
	assert_eq(InventoryState.get_quantity(&"fixture_fuel"), 0)
	assert_false(furnace.output_ready)
	assert_eq(furnace.get_minutes_remaining(), 60)
	assert_string_ends_with(furnace.state_label.text, " · 1 h left")
	WorldClock.set_time(1, 8 * 60 + 15)
	assert_string_ends_with(furnace.state_label.text, " · 45 min left")

	WorldClock.set_time(1, 9 * 60)
	await get_tree().process_frame
	assert_true(furnace.output_ready)
	assert_true(furnace.collect_output())
	assert_eq(InventoryState.get_quantity(&"fixture_bar"), 1)
	assert_eq(furnace.active_recipe_id, &"")

func test_a_game_tints_its_station_while_it_works_and_once_it_is_ready() -> void:
	InventoryState.add_item_by_id(&"fixture_ore", 2)
	InventoryState.add_item_by_id(&"fixture_fuel", 1)
	var furnace := _station(&"fixture_furnace")
	furnace.working_tint = Color.ORANGE_RED
	furnace.ready_tint = Color.GOLD
	add_child_autofree(furnace)
	await get_tree().process_frame
	assert_eq(furnace.body_visual.modulate, Color.WHITE)
	assert_true(furnace.start_recipe(&"fixture_smelt_bar"))
	assert_eq(furnace.body_visual.modulate, Color.ORANGE_RED)
	WorldClock.set_time(1, 9 * 60)
	await get_tree().process_frame
	assert_eq(furnace.body_visual.modulate, Color.GOLD)
	assert_true(furnace.collect_output())
	assert_eq(furnace.body_visual.modulate, Color.WHITE)

func test_processing_finishes_while_station_scene_is_unloaded() -> void:
	InventoryState.add_item_by_id(&"fixture_ore", 2)
	InventoryState.add_item_by_id(&"fixture_fuel", 1)
	var furnace := _station(&"fixture_offline_furnace")
	add_child(furnace)
	await get_tree().process_frame
	assert_true(furnace.start_recipe(&"fixture_smelt_bar"))
	assert_eq(furnace.get_minutes_remaining(), 60)

	remove_child(furnace)
	furnace.free()
	WorldClock.set_time(1, 10 * 60)

	var restored := _station(&"fixture_offline_furnace")
	add_child_autofree(restored)
	await get_tree().process_frame
	assert_true(restored.output_ready)
	assert_eq(restored.get_minutes_remaining(), 0)
	assert_true(restored.collect_output())
	assert_eq(InventoryState.get_quantity(&"fixture_bar"), 1)

func test_a_press_starts_the_recipe_for_the_item_in_hand_or_tells_what_it_needs() -> void:
	InventoryState.add_item_by_id(&"fixture_ore", 2)
	InventoryState.add_item_by_id(&"fixture_fuel", 1)
	InventoryState.add_item_by_id(&"fixture_gold_ore", 3)
	_hold(&"")
	var furnace := _station(&"fixture_hand_furnace")
	furnace.recipe_ids = [&"fixture_smelt_bar", &"fixture_smelt_gold"]
	add_child_autofree(furnace)
	await get_tree().process_frame
	# Nothing the furnace takes in hand: the first recipe that can start.
	assert_eq(furnace.pick_recipe(&"").id, &"fixture_smelt_bar")
	assert_eq(furnace.interactable.get_prompt_text(), "Make Fixture Bar")

	_hold(&"fixture_gold_ore")
	assert_eq(furnace.interactable.get_prompt_text(), "Make Fixture Gold", "the prompt follows the item in hand")
	furnace.interact()
	assert_eq(furnace.active_recipe_id, &"fixture_smelt_gold", "gold ore in hand smelts gold, though the ore for the first recipe is carried")
	assert_eq(InventoryState.get_quantity(&"fixture_gold_ore"), 0)
	assert_eq(InventoryState.get_quantity(&"fixture_ore"), 2)

	# Too little of the ore in hand: no other recipe starts in its place, and
	# the press tells what the one for it needs.
	InventoryState.add_item_by_id(&"fixture_gold_ore", 1)
	var second := _station(&"fixture_hand_furnace_two")
	second.recipe_ids = [&"fixture_smelt_bar", &"fixture_smelt_gold"]
	add_child_autofree(second)
	await get_tree().process_frame
	assert_null(second.pick_recipe(&"fixture_gold_ore"))
	assert_eq(second.interactable.get_prompt_text(), "Use Fixture Furnace")
	second.interact()
	assert_eq(second.active_recipe_id, &"")
	assert_eq(InventoryState.get_quantity(&"fixture_ore"), 2)
	assert_has(_toasts, "Fixture Gold — needs fixture_gold_ore x3")

func _hold(item_id: StringName) -> void:
	Hotbar.set_slot_item(Hotbar.selected_slot, item_id)

func _on_toast(message: String) -> void:
	_toasts.append(message)

func _station(station_id: StringName) -> ProcessingStation:
	var station := STATION_SCENE.instantiate() as ProcessingStation
	station.station_id = station_id
	station.display_name = "Fixture Furnace"
	station.recipe_ids = [&"fixture_smelt_bar"]
	return station

func _item(id: StringName) -> ItemData:
	var item := ItemData.new()
	item.id = id
	item.display_name = String(id)
	return item
