extends GutTest

# Farm1's dishes, its buffs, the one that cures and how its player eats. How buffs change stats,
# expire and are saved is tested on fixture content in
# tiamat/modules/items/test/ and tiamat/modules/lifesim/test/
# (test_cooking_buffs.gd).

var _clock_snapshot: Dictionary
var _inventory_snapshot: Dictionary
var _vitals_snapshot: Dictionary
var _hotbar_snapshot: Dictionary
var _buff_snapshot: Dictionary
var _skills_snapshot: Dictionary

func before_each() -> void:
	_clock_snapshot = WorldClock.to_save_data()
	_inventory_snapshot = InventoryState.to_save_data()
	_vitals_snapshot = Vitals.to_save_data()
	_hotbar_snapshot = Hotbar.to_save_data()
	_buff_snapshot = BuffState.to_save_data()
	_skills_snapshot = Skills.to_save_data()
	InventoryState.clear()
	Vitals.reset_new_game()
	BuffState.clear()
	Skills.reset_new_game()
	WorldClock.set_time(1, 8 * 60)

func after_each() -> void:
	WorldClock.load_save_data(_clock_snapshot)
	InventoryState.load_save_data(_inventory_snapshot)
	Vitals.load_save_data(_vitals_snapshot)
	Hotbar.load_save_data(_hotbar_snapshot)
	Skills.load_save_data(_skills_snapshot)
	BuffState.load_save_data(_buff_snapshot)

func test_cooking_recipes_are_separate_from_workbench_recipes() -> void:
	var stew := CraftingState.get_recipe(&"vegetable_stew")
	var soup := CraftingState.get_recipe(&"fish_soup")
	var sprinkler := CraftingState.get_recipe(&"basic_sprinkler")

	assert_not_null(stew)
	assert_not_null(soup)
	assert_not_null(sprinkler)
	assert_eq(stew.category, RecipeData.Category.COOKING)
	assert_eq(soup.category, RecipeData.Category.COOKING)
	assert_eq(sprinkler.category, RecipeData.Category.CRAFTING)

func test_vegetable_stew_crafts_restores_stats_and_applies_work_buff() -> void:
	InventoryState.add_item_by_id(&"turnip", 1)
	InventoryState.add_item_by_id(&"carrot", 1)
	InventoryState.add_item_by_id(&"potato", 1)
	assert_true(CraftingState.craft(&"vegetable_stew"))
	assert_eq(InventoryState.get_quantity(&"vegetable_stew"), 1)
	assert_eq(InventoryState.get_quantity(&"turnip"), 0)
	assert_eq(InventoryState.get_quantity(&"carrot"), 0)
	assert_eq(InventoryState.get_quantity(&"potato"), 0)

	Vitals.set_value(&"energy", 40)
	Vitals.set_value(&"hp", 50)
	watch_signals(GameEvents)
	assert_true(InventoryState.consume(ItemData.find(&"vegetable_stew")))
	assert_signal_emitted_with_parameters(GameEvents, "toast_requested", ["Ate Vegetable Stew (+45 Energy, +20 Health)"])

	assert_eq(InventoryState.get_quantity(&"vegetable_stew"), 0)
	assert_eq(Vitals.get_value(&"energy"), 105, "40, the stew's 45 and the 20 more Hearty Worker holds")
	assert_eq(Vitals.get_maximum(&"energy"), 120)
	assert_eq(Vitals.get_value(&"hp"), 70)
	assert_true(BuffState.has_buff(&"hearty_worker"))
	assert_almost_eq(BuffState.get_stat_multiplier(&"move_speed"), 1.1, 0.001)
	assert_almost_eq(BuffState.get_stat_multiplier(&"tool_energy"), 0.8, 0.001)

func test_fire_roasted_tomatoes_set_foes_burning_by_chance_for_four_hours() -> void:
	var recipe := CraftingState.get_recipe(&"fire_roasted_tomatoes")
	assert_eq(recipe.category, RecipeData.Category.COOKING)
	assert_eq(AfflictionData.find(&"burning").chance_stat, GameSetup.BURN_CHANCE_STAT)
	InventoryState.add_item_by_id(&"fire_roasted_tomatoes", 1)
	Vitals.set_value(&"hp", 50)
	assert_true(InventoryState.consume(ItemData.find(&"fire_roasted_tomatoes")))
	assert_true(BuffState.has_buff(&"fiery_belly"))
	assert_eq(BuffState.get_minutes_remaining(&"fiery_belly"), 240)
	assert_eq(GameStats.get_bonus(GameSetup.BURN_CHANCE_STAT), 20.0, "one blow or shot in five")
	assert_eq(FoodBuffData.find(&"fiery_belly").describe_changes(), "Burn chance +20%")
	assert_eq(ItemData.find(&"fire_roasted_tomatoes").describe_effects(), PackedStringArray(["Restores 20 Energy, 25 Health", "Gives Fiery Belly (Burn chance +20%)"]), "what a shop or the bag tells of it")

func test_seaweed_tonic_lifts_a_spitting_slime_s_poison() -> void:
	var recipe := CraftingState.get_recipe(&"seaweed_tonic")
	assert_eq(recipe.category, RecipeData.Category.COOKING)
	assert_eq(recipe.ingredients, {"seaweed": 2, "berry": 1})
	var player := CharacterBody2D.new()
	player.add_to_group(&"player")
	var hurtbox := PlayerHurtbox.new()
	player.add_child(hurtbox)
	add_child_autofree(player)
	var poison := AfflictionData.find(EnemyData.find(&"spitting_slime").affliction_id)
	assert_eq(poison.cure_tag, "antidote")
	assert_true(hurtbox.afflict(poison, FactionData.MONSTERS))
	InventoryState.add_item_by_id(&"seaweed_tonic", 1)
	watch_signals(GameEvents)
	assert_true(InventoryState.consume(ItemData.find(&"seaweed_tonic")), "eaten at full health, for the poison")
	assert_false(hurtbox.is_afflicted(poison.id))
	assert_signal_emitted_with_parameters(GameEvents, "toast_requested", ["Cured: Poisoned"])

func test_food_use_blocks_item_removed_reentrancy() -> void:
	InventoryState.add_item_by_id(&"vegetable_stew", 2)
	Vitals.set_value(&"energy", 40)
	Vitals.set_value(&"hp", 50)
	var observed := {"entered": false, "inner_result": true}
	var listener := func(item_id: StringName, _quantity: int) -> void:
		if item_id != &"vegetable_stew" or bool(observed["entered"]):
			return
		observed["entered"] = true
		observed["inner_result"] = InventoryState.consume(ItemData.find(&"vegetable_stew"))
	InventoryState.item_removed.connect(listener)
	assert_true(InventoryState.consume(ItemData.find(&"vegetable_stew")))
	if InventoryState.item_removed.is_connected(listener):
		InventoryState.item_removed.disconnect(listener)
	assert_true(bool(observed["entered"]))
	assert_false(bool(observed["inner_result"]))
	assert_eq(InventoryState.get_quantity(&"vegetable_stew"), 1)
	assert_eq(Vitals.get_value(&"energy"), 105)
	assert_eq(Vitals.get_value(&"hp"), 70)
	assert_true(BuffState.has_buff(&"hearty_worker"))

func test_angler_focus_changes_fishing_timing_for_three_hours() -> void:
	assert_true(BuffState.apply_buff(&"angler_focus"))
	assert_almost_eq(BuffState.get_stat_multiplier(&"fishing_wait"), 0.7, 0.001)
	assert_almost_eq(BuffState.get_stat_multiplier(&"fishing_window"), 1.35, 0.001)
	assert_eq(BuffState.get_minutes_remaining(&"angler_focus"), 180)

func test_hearty_worker_lasts_four_hours() -> void:
	assert_true(BuffState.apply_buff(&"hearty_worker"))
	assert_eq(BuffState.get_minutes_remaining(&"hearty_worker"), 240)
	assert_eq(FoodBuffData.find(&"hearty_worker").describe_changes(), "Move speed +10%, Tool energy cost -20%, Max energy +20")

func test_hearty_worker_holds_more_energy_until_it_ends() -> void:
	Vitals.set_value(&"energy", 90)
	assert_true(BuffState.apply_buff(&"hearty_worker"))
	assert_eq(Vitals.get_maximum(&"energy"), 120)
	assert_eq(Vitals.get_value(&"energy"), 110, "the 20 more come filled")
	assert_true(BuffState.apply_buff(&"hearty_worker"))
	assert_eq(Vitals.get_value(&"energy"), 110, "eating again only starts the four hours again")
	WorldClock.set_time(1, 8 * 60 + 240)
	assert_false(BuffState.has_buff(&"hearty_worker"))
	assert_eq(Vitals.get_maximum(&"energy"), 100)
	assert_eq(Vitals.get_value(&"energy"), 100, "what is past the maximum goes with the buff")
