extends GutTest

var _skill_snapshot: Dictionary
var _inventory_snapshot: Dictionary
var _vitals_snapshot: Dictionary
var _hotbar_snapshot: Dictionary
var _world_snapshot: Dictionary
var _buff_snapshot: Dictionary
var _clock_snapshot: Dictionary

func before_each() -> void:
	_skill_snapshot = Skills.to_save_data()
	_inventory_snapshot = InventoryState.to_save_data()
	_vitals_snapshot = Vitals.to_save_data()
	_hotbar_snapshot = Hotbar.to_save_data()
	_world_snapshot = WorldState.to_save_data()
	_buff_snapshot = BuffState.to_save_data()
	_clock_snapshot = WorldClock.to_save_data()
	Skills.reset_new_game()
	InventoryState.clear()
	Vitals.reset_new_game()
	WorldState.clear()
	BuffState.clear()
	WorldClock.set_time(1, 8 * 60)

func after_each() -> void:
	Skills.load_save_data(_skill_snapshot)
	InventoryState.load_save_data(_inventory_snapshot)
	Vitals.load_save_data(_vitals_snapshot)
	Hotbar.load_save_data(_hotbar_snapshot)
	WorldState.load_save_data(_world_snapshot)
	BuffState.load_save_data(_buff_snapshot)
	WorldClock.load_save_data(_clock_snapshot)

func test_skill_perks_unlock_at_levels_five_and_ten() -> void:
	var farming := SkillData.find(&"farming")
	assert_null(Skills.get_active_perk(&"farming"))
	assert_eq(GameStats.get_multiplier(&"farming_energy"), 1.0)
	assert_eq(Skills.get_perk_summary(&"farming"), "Next at Lv5: Field Efficiency I · Farming energy cost -10% · Max energy +15")
	Skills.add_xp(&"farming", 700)
	assert_eq(Skills.get_level(&"farming"), 5)
	assert_eq(Skills.get_active_perk(&"farming"), farming.perks[0])
	assert_eq(Skills.get_perk_summary(&"farming"), "Field Efficiency I · Farming energy cost -10% · Max energy +15")
	assert_almost_eq(GameStats.get_multiplier(&"farming_energy"), 0.9, 0.001)
	Skills.add_xp(&"farming", 2500)
	assert_eq(Skills.get_level(&"farming"), 10)
	assert_eq(Skills.get_active_perk(&"farming"), farming.perks[1])
	assert_almost_eq(GameStats.get_multiplier(&"farming_energy"), 0.8, 0.001)
	assert_true(Skills.get_perk_summary(&"farming").contains("II"))

func test_combat_and_farming_perks_raise_health_and_energy() -> void:
	Vitals.set_value(&"hp", 50)
	Skills.add_xp(&"combat", 700)
	assert_eq(Vitals.get_maximum(&"hp"), 115)
	assert_eq(Vitals.get_value(&"hp"), 65, "the 15 more come filled")
	Skills.add_xp(&"combat", 2500)
	assert_eq(Vitals.get_maximum(&"hp"), 140)
	Skills.add_xp(&"farming", 700)
	assert_eq(Vitals.get_maximum(&"energy"), 115)
	assert_true(Vitals.is_full(&"energy"))
	Skills.add_xp(&"farming", 2500)
	assert_eq(Vitals.get_maximum(&"energy"), 140)
	var saved := Vitals.to_save_data()
	Vitals.set_value(&"energy", 130)
	Vitals.load_save_data(saved)
	await wait_physics_frames(1)
	assert_eq(Vitals.get_value(&"energy"), 140, "a save keeps energy past the vital's own maximum")
	Skills.reset_new_game()
	assert_eq(Vitals.get_maximum(&"hp"), 100)
	assert_eq(Vitals.get_value(&"energy"), 100)

func test_farming_and_mining_perks_reduce_real_energy_costs() -> void:
	InventoryState.add_item_by_id(&"hoe", 1)
	var plot := load("res://tiamat/modules/lifesim/farming/farm_plot.tscn").instantiate() as FarmPlot
	plot.persistent_id = &""
	plot.hoe_energy_cost = 10
	add_child_autofree(plot)
	var hoe := ItemData.find(&"hoe")
	assert_eq(plot.get_tool_energy_cost(hoe), 10)
	Skills.add_xp(&"farming", 700)
	assert_eq(plot.get_tool_energy_cost(hoe), 9)
	Skills.add_xp(&"farming", 2500)
	assert_eq(plot.get_tool_energy_cost(hoe), 8)

	Skills.reset_new_game()
	InventoryState.add_item_by_id(&"gold_pickaxe", 1)
	Vitals.set_value(&"energy", 100)
	var scene := load("res://tiamat/modules/lifesim/mining/mining_node.tscn") as PackedScene
	var rock1 := scene.instantiate() as MiningNode
	rock1.data = MiningNodeData.find(&"iridium_rock")
	rock1.persistent_id = &""
	add_child_autofree(rock1)
	assert_true(rock1.use_item(&"gold_pickaxe"))
	assert_eq(Vitals.get_value(&"energy"), 92)

	Skills.add_xp(&"mining", 700)
	Vitals.set_value(&"energy", 100)
	var rock5 := scene.instantiate() as MiningNode
	rock5.data = MiningNodeData.find(&"iridium_rock")
	rock5.persistent_id = &""
	add_child_autofree(rock5)
	assert_true(rock5.use_item(&"gold_pickaxe"))
	assert_eq(Vitals.get_value(&"energy"), 93)

	Skills.add_xp(&"mining", 2500)
	Vitals.set_value(&"energy", 100)
	var rock10 := scene.instantiate() as MiningNode
	rock10.data = MiningNodeData.find(&"iridium_rock")
	rock10.persistent_id = &""
	add_child_autofree(rock10)
	assert_true(rock10.use_item(&"gold_pickaxe"))
	assert_eq(Vitals.get_value(&"energy"), 94)

func test_combat_and_fishing_perks_change_real_action_values() -> void:
	var melee := MeleeAttack.new()
	add_child_autofree(melee)
	var sword := ItemData.find(&"copper_sword")
	assert_eq(melee.get_attack_damage(sword), 24)
	assert_eq(GameStats.apply(WeaponUse.CRITICAL_CHANCE_STAT, 0.0), 0.0, "no blow lands critical untrained")
	Skills.add_xp(&"combat", 700)
	assert_eq(melee.get_attack_damage(sword), 26)
	assert_eq(GameStats.apply(WeaponUse.CRITICAL_CHANCE_STAT, 0.0), 5.0)
	assert_eq(Skills.get_perk_summary(&"combat"), "Fighter I · Attack +10% · Attack energy cost -10% · Critical chance +5% · Max health +15")
	Skills.add_xp(&"combat", 2500)
	assert_eq(melee.get_attack_damage(sword), 30)
	assert_eq(GameStats.apply(WeaponUse.CRITICAL_CHANCE_STAT, 0.0), 10.0, "one blow in ten lands critical")

	Skills.reset_new_game()
	var fishing := FishingService.new()
	add_child_autofree(fishing)
	# The game's bite window, which the perks widen.
	var window := LifesimSettings.current().bite_window
	assert_almost_eq(fishing.get_effective_wait_multiplier(), 1.0, 0.001)
	assert_almost_eq(fishing.get_effective_bite_window(), window, 0.001)
	Skills.add_xp(&"fishing", 700)
	assert_almost_eq(fishing.get_effective_wait_multiplier(), 0.9, 0.001)
	assert_almost_eq(fishing.get_effective_bite_window(), window * 1.15, 0.001)
	Skills.add_xp(&"fishing", 2500)
	assert_almost_eq(fishing.get_effective_wait_multiplier(), 0.8, 0.001)
	assert_almost_eq(fishing.get_effective_bite_window(), window * 1.3, 0.001)

func test_social_and_foraging_perks_improve_rewards_without_changing_rng_plan() -> void:
	var profile := NpcProfileData.find(&"mira")
	assert_not_null(profile)
	var state := RelationshipManager.new()
	add_child_autofree(state)
	InventoryState.add_item_by_id(&"berry", 3)
	assert_eq(state.give_gift(profile, &"berry"), 80)
	WorldClock.set_time(2, 8 * 60)
	Skills.add_xp(&"social", 700)
	assert_eq(state.give_gift(profile, &"berry"), 88)
	WorldClock.set_time(3, 8 * 60)
	Skills.add_xp(&"social", 2500)
	assert_eq(state.give_gift(profile, &"berry"), 96)

	Skills.reset_new_game()
	var spawner := ForageSpawner.new()
	spawner.spawner_id = &"perk_forage"
	spawner.location_id = &"starter_town"
	spawner.spawn_count = 4
	add_child_autofree(spawner)
	var base_plan := spawner.generate_plan(1)
	Skills.add_xp(&"foraging", 700)
	var level_five_plan := spawner.generate_plan(1)
	Skills.add_xp(&"foraging", 2500)
	var level_ten_plan := spawner.generate_plan(1)
	assert_eq(base_plan.size(), level_five_plan.size())
	assert_eq(base_plan.size(), level_ten_plan.size())
	for index in range(base_plan.size()):
		assert_eq(base_plan[index]["item_id"], level_five_plan[index]["item_id"])
		assert_eq(base_plan[index]["position"], level_five_plan[index]["position"])
		assert_eq(int(level_five_plan[index]["quantity"]), int(base_plan[index]["quantity"]) + 1)
		assert_eq(int(level_ten_plan[index]["quantity"]), int(base_plan[index]["quantity"]) + 2)
