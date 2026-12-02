extends GutTest

## MineState's floors and the layouts it generates from a MineFloorTable, on a
## table and mining content the test builds.

const ContentFixture := preload("res://tiamat/core/test/content_fixture.gd")

var _world_snapshot: Dictionary
var _seed: int
var _floor_table: MineFloorTable
var _registry: ContentRegistry

func before_each() -> void:
	_world_snapshot = WorldState.to_save_data()
	_seed = GameRandom.world_seed
	_floor_table = MineState.floor_table
	# The fixture is the only content even for the tests that build none, so
	# nothing that follows the mine's floors advances the game's own content.
	_registry = ContentFixture.use(self, [
		_rock(&"fixture_stone", 1),
		_rock(&"fixture_iron", 6),
		_rock(&"fixture_gold", 20),
		_enemy(&"fixture_slime"),
		_enemy(&"fixture_deep_slime"),
		_enemy(&"fixture_king"),
	])
	MineState.floor_table = null
	WorldState.clear()
	GameRandom.set_seed(93017)
	MineState.enter_from_surface()

func after_each() -> void:
	# GUT frees the fixture after this; restore against the game's content.
	ContentRegistry.active = ContentDB
	MineState.floor_table = _floor_table
	WorldState.load_save_data(_world_snapshot)
	GameRandom.set_seed(_seed)

func test_floor_layout_is_deterministic_unique_and_scales_with_depth() -> void:
	MineState.floor_table = _table(&"fixture_stone", [], [_enemy_tier(&"fixture_slime", 1)])
	var floor2_a := MineState.generate_floor_layout(2)
	var floor2_b := MineState.generate_floor_layout(2)
	var floor20 := MineState.generate_floor_layout(20)
	assert_eq(floor2_a, floor2_b)
	assert_eq(int(floor2_a["floor"]), 2)
	assert_gt((floor2_a["rocks"] as Array).size(), 0)
	assert_gt((floor2_a["enemies"] as Array).size(), 0)
	assert_gte((floor20["rocks"] as Array).size(), (floor2_a["rocks"] as Array).size())
	assert_gte((floor20["enemies"] as Array).size(), (floor2_a["enemies"] as Array).size())
	var ids: Dictionary = {}
	for entry: Dictionary in floor20["rocks"]:
		var id := String(entry["persistent_id"])
		assert_false(ids.has(id))
		ids[id] = true
	for entry: Dictionary in floor20["enemies"]:
		var id := String(entry["persistent_id"])
		assert_false(ids.has(id))
		ids[id] = true

func test_a_floor_generates_nothing_without_a_table() -> void:
	var layout := MineState.generate_floor_layout(10)
	assert_eq(layout["rocks"], [])
	assert_eq(layout["enemies"], [])

func test_a_floor_table_drives_rocks_and_enemies() -> void:
	var gold := _rock_tier(&"fixture_gold", 1.0, 1.0)
	MineState.floor_table = _table(&"fixture_stone", [gold], [_enemy_tier(&"fixture_slime", 1)])
	var floor30 := MineState.generate_floor_layout(30)
	var floor10 := MineState.generate_floor_layout(10)
	for entry: Dictionary in floor30["rocks"]:
		assert_eq(String(entry["kind"]), "fixture_gold")
	for entry: Dictionary in floor10["rocks"]:
		assert_eq(String(entry["kind"]), "fixture_stone", "gold is locked above its minimum floor")
	for entry: Dictionary in floor30["enemies"]:
		assert_eq(String(entry["kind"]), "fixture_slime")

func test_the_first_unlocked_ore_tier_is_guaranteed_on_each_floor() -> void:
	# Tiers rarest first, at chances too low to roll.
	var gold := _rock_tier(&"fixture_gold", 0.0, 0.0)
	var iron := _rock_tier(&"fixture_iron", 0.0, 0.0)
	MineState.floor_table = _table(&"fixture_stone", [gold, iron], [_enemy_tier(&"fixture_slime", 1)])
	assert_eq(_rock_kinds(MineState.generate_floor_layout(5)).count("fixture_iron"), 0, "iron is locked above floor 6")
	var floor6 := _rock_kinds(MineState.generate_floor_layout(6))
	assert_eq(floor6[0], "fixture_iron")
	assert_eq(floor6.count("fixture_iron"), 1)
	assert_eq(floor6.count("fixture_gold"), 0)
	var floor20 := _rock_kinds(MineState.generate_floor_layout(20))
	assert_eq(floor20[0], "fixture_gold", "the rarest unlocked tier comes first")
	assert_eq(floor20.count("fixture_iron"), 0)
	for kind: String in floor20.slice(1):
		assert_eq(kind, "fixture_stone")

func test_each_floor_spawns_the_enemy_of_the_deepest_tier_it_reached() -> void:
	var table := _table(&"fixture_stone", [], [_enemy_tier(&"fixture_deep_slime", 20), _enemy_tier(&"fixture_slime", 1)])
	MineState.floor_table = table
	assert_eq(table.get_enemy_id(1), &"fixture_slime")
	assert_eq(table.get_enemy_id(19), &"fixture_slime")
	assert_eq(table.get_enemy_id(20), &"fixture_deep_slime")
	assert_eq(table.get_enemy_id(table.floors), &"fixture_deep_slime")
	for entry: Dictionary in MineState.generate_floor_layout(19)["enemies"]:
		assert_eq(String(entry["kind"]), "fixture_slime")
	var floor20: Array = MineState.generate_floor_layout(20)["enemies"]
	assert_gt(floor20.size(), 0)
	for entry: Dictionary in floor20:
		assert_eq(String(entry["kind"]), "fixture_deep_slime")

func test_a_mixed_tier_comes_among_a_floor_s_enemies_and_leaves_the_rest_as_it_was() -> void:
	var plain := _table(&"fixture_stone", [], [_enemy_tier(&"fixture_slime", 1)])
	var spitter := _enemy_tier(&"fixture_deep_slime", 5)
	spitter.share = 0.5
	spitter.maximum_depth = 9
	var mixed := _table(&"fixture_stone", [], [_enemy_tier(&"fixture_slime", 1), spitter])
	assert_eq(mixed.get_enemy_id(6), &"fixture_slime", "the floor's leading kind is still the slime")
	var counts := {"fixture_slime": 0, "fixture_deep_slime": 0}
	for floor: int in range(5, 10):
		MineState.floor_table = plain
		var before := MineState.generate_floor_layout(floor)
		MineState.floor_table = mixed
		var after := MineState.generate_floor_layout(floor)
		assert_eq(after["rocks"], before["rocks"], "floor %d keeps its rocks" % floor)
		assert_eq((after["enemies"] as Array).size(), (before["enemies"] as Array).size())
		for index: int in (after["enemies"] as Array).size():
			var entry: Dictionary = after["enemies"][index]
			assert_eq(entry["position"], before["enemies"][index]["position"], "and where its enemies stand")
			counts[String(entry["kind"])] += 1
	assert_gt(int(counts["fixture_deep_slime"]), 0, "some come as the mixed kind")
	assert_gt(int(counts["fixture_slime"]), 0, "the rest as the leading one")
	MineState.floor_table = mixed
	for floor: int in [4, 10]:
		for entry: Dictionary in MineState.generate_floor_layout(floor)["enemies"]:
			assert_eq(String(entry["kind"]), "fixture_slime", "floor %d lies outside the mixed tier" % floor)

func test_a_guarded_floor_holds_its_guardian_furthest_from_the_way_in() -> void:
	var king := _enemy_tier(&"fixture_king", 10)
	king.guardian_every = 10
	var table := _table(&"fixture_stone", [], [_enemy_tier(&"fixture_slime", 1), king])
	MineState.floor_table = table
	assert_eq(table.get_guardian_ids(20), [&"fixture_king"] as Array[StringName])
	assert_eq(table.get_guardian_ids(21), [] as Array[StringName])
	assert_eq(table.get_enemy_id(20), &"fixture_slime", "a guardian is no ordinary enemy")
	var plain: Array = MineState.generate_floor_layout(19)["enemies"]
	var guarded: Array = MineState.generate_floor_layout(20)["enemies"]
	for entry: Dictionary in plain:
		assert_false(entry.has("guardian"))
	assert_eq(guarded.size(), 1 + plain.size() / 2, "the guardian and half the ordinary enemies")
	var guardian: Dictionary = guarded[0]
	assert_eq(String(guardian["kind"]), "fixture_king")
	assert_true(bool(guardian["guardian"]))
	assert_eq(String(guardian["persistent_id"]), "mine_f020_guardian_01")
	var layout := MineState.generate_floor_layout(20)
	var distance := (guardian["position"] as Vector2).distance_to(MineState.floor_table.way_in)
	for entry: Dictionary in layout["rocks"] + guarded.slice(1):
		assert_lte((entry["position"] as Vector2).distance_to(MineState.floor_table.way_in), distance, "it stands furthest in")
	assert_eq(MineState.generate_floor_layout(20), layout, "the same on every visit")

func test_elite_odds_make_ordinary_enemies_elites_and_leave_the_layout_as_it_was() -> void:
	var giant := EliteData.new()
	giant.id = &"fixture_giant"
	giant.display_name = "Giant %s"
	ContentFixture.use(self, [_rock(&"fixture_stone", 1), _enemy(&"fixture_slime"), _enemy(&"fixture_king"), giant])
	var king := _enemy_tier(&"fixture_king", 10)
	king.guardian_every = 10
	var table := _table(&"fixture_stone", [], [_enemy_tier(&"fixture_slime", 1), king])
	MineState.floor_table = table
	var plain := MineState.generate_floor_layout(30)
	for entry: Dictionary in plain["enemies"]:
		assert_eq(String(entry["elite"]), "", "no odds, no elites")
	table.elite_odds = EliteOdds.new()
	table.elite_odds.from_depth = 5
	table.elite_odds.chance = 1.0
	table.elite_odds.max_chance = 1.0
	for entry: Dictionary in MineState.generate_floor_layout(4)["enemies"]:
		assert_eq(String(entry["elite"]), "", "none above the first floor of the odds")
	var layout := MineState.generate_floor_layout(30)
	assert_eq(layout["rocks"], plain["rocks"], "the rocks stand where they stood")
	for index: int in (layout["enemies"] as Array).size():
		var entry: Dictionary = layout["enemies"][index]
		assert_eq(String(entry["elite"]), "" if entry.has("guardian") else "fixture_giant", "every ordinary enemy at a sure chance, never the guardian")
		assert_eq(entry["position"], plain["enemies"][index]["position"])
		assert_eq(entry["kind"], plain["enemies"][index]["kind"])

func test_hazards_lie_clear_of_the_rocks_enemies_and_ways_and_leave_them_as_they_were() -> void:
	var table := _table(&"fixture_stone", [], [_enemy_tier(&"fixture_slime", 1)])
	MineState.floor_table = table
	var plain := MineState.generate_floor_layout(30)
	assert_eq(plain["hazards"], [], "no spread, no hazards")
	table.hazards = HazardSpread.new()
	table.hazards.from_depth = 20
	table.hazards.every = 10
	table.hazards.most = 3
	table.hazards.spacing = 40.0
	assert_eq(MineState.generate_floor_layout(19)["hazards"], [], "none above the spread's first floor")
	var layout := MineState.generate_floor_layout(30)
	assert_eq(layout["rocks"], plain["rocks"], "the rocks stand where they stood")
	assert_eq(layout["enemies"], plain["enemies"], "and the enemies")
	var hazards: Array = layout["hazards"]
	assert_eq(hazards.size(), 2, "two on the floor ten below the first")
	for hazard: Dictionary in hazards:
		var place: Vector2 = hazard["position"]
		assert_between(float(hazard["phase"]), 0.0, 1.0)
		assert_true(MineState.floor_table.area.has_point(place))
		assert_gte(place.distance_to(MineState.floor_table.way_in), MineState.floor_table.way_in_clearance, "clear of the way in")
		assert_gte(place.distance_to(MineState.floor_table.way_down), MineState.floor_table.way_down_clearance, "and the way down")
		for entry: Dictionary in layout["rocks"] + layout["enemies"]:
			assert_gte(place.distance_to(entry["position"]), 40.0, "and what stands on the floor")
	assert_eq(MineState.generate_floor_layout(30)["hazards"], hazards, "the same floor of the same world, the same hazards")
	table.hazards.scene = PackedScene.new()
	var stranger := Node2D.new()
	table.hazards.scene.pack(stranger)
	stranger.free()
	assert_eq(table.find_problems(_registry).size(), 1, "a hazard scene that is no hazard is a problem")

func test_a_chest_stands_clear_of_what_stands_on_the_floor_and_a_guarded_floor_holds_the_hoard() -> void:
	var king := _enemy_tier(&"fixture_king", 10)
	king.guardian_every = 10
	var table := _table(&"fixture_stone", [], [_enemy_tier(&"fixture_slime", 1), king])
	MineState.floor_table = table
	var plain := MineState.generate_floor_layout(12)
	assert_eq(plain["chests"], [], "no spread, no chests")
	table.chests = ChestSpread.new()
	table.chests.loot = LootTable.new()
	table.chests.chance = 1.0
	table.chests.from_level = 5
	assert_eq(MineState.generate_floor_layout(4)["chests"], [], "none above its first floor")
	var layout := MineState.generate_floor_layout(12)
	assert_eq(layout["rocks"], plain["rocks"], "the rocks stand where they stood")
	assert_eq(layout["enemies"], plain["enemies"], "and the enemies")
	var chests: Array = layout["chests"]
	assert_eq(chests.size(), 1)
	var place: Vector2 = chests[0]["position"]
	assert_true(MineState.floor_table.area.has_point(place))
	assert_gte(place.distance_to(MineState.floor_table.way_in), MineState.floor_table.way_in_clearance, "clear of the way in")
	assert_gte(place.distance_to(MineState.floor_table.way_down), MineState.floor_table.way_down_clearance, "and the way down")
	for entry: Dictionary in layout["rocks"] + layout["enemies"]:
		assert_gte(place.distance_to(entry["position"]), MineState.floor_table.spacing, "and what stands on the floor")
	assert_eq(String(chests[0]["persistent_id"]), "mine_f012_chest", "found once in a world")
	assert_false(chests[0]["hoard"])
	assert_eq(MineState.generate_floor_layout(12)["chests"], chests, "the same floor of the same world, the same chest")
	assert_false(MineState.generate_floor_layout(10)["chests"][0]["hoard"], "without a hoard, a guarded floor holds an ordinary chest")
	table.chests.hoard = LootTable.new()
	table.chests.chance = 0.0
	assert_eq(MineState.generate_floor_layout(12)["chests"], [], "a floor holds one as often as its chance")
	assert_true(MineState.generate_floor_layout(10)["chests"][0]["hoard"], "a guarded floor always holds the hoard")

func test_the_guardians_standing_on_a_floor_are_named_until_they_fall() -> void:
	var king := _enemy_tier(&"fixture_king", 10)
	king.guardian_every = 10
	MineState.floor_table = _table(&"fixture_stone", [], [_enemy_tier(&"fixture_slime", 1), king])
	(_registry.get_entry(EnemyData.KIND, &"fixture_king") as EnemyData).display_name = "Fixture King"
	assert_eq(MineState.get_standing_guardian_names(10), PackedStringArray(["Fixture King"]))
	assert_eq(MineState.get_standing_guardian_names(11), PackedStringArray())
	assert_eq(String(MineState.generate_floor_layout(10)["enemies"][0]["persistent_id"]), String(MineRunState.guardian_persistent_id(10, 0)))
	var key := CreatureSave.key_of(MineRunState.guardian_persistent_id(10, 0))
	WorldState.set_value(key, {"health": 0, "defeated": true, "defeated_day": WorldClock.day})
	assert_eq(MineState.get_standing_guardian_names(10), PackedStringArray(), "a fallen guardian holds the floor no more")
	WorldState.set_value(key, {"health": 0, "defeated": true, "defeated_day": WorldClock.day - 1})
	assert_eq(MineState.get_standing_guardian_names(10), PackedStringArray(["Fixture King"]), "until its respawn days pass")
	WorldState.set_value(key, {"health": 0, "defeated": "yes", "defeated_day": WorldClock.day})
	assert_eq(MineState.get_standing_guardian_names(10), PackedStringArray(["Fixture King"]), "a defeat a hand edit left no bool is none")

func test_a_floor_table_reports_ids_that_are_not_content() -> void:
	var table := _table(&"fixture_stone", [_rock_tier(&"fixture_gold", 0.1, 0.2)], [_enemy_tier(&"fixture_slime", 1)])
	assert_eq(table.find_problems(_registry), PackedStringArray())
	var broken := _table(&"fixture_missing_rock", [_rock_tier(&"fixture_slime", 0.1, 0.2)], [_enemy_tier(&"fixture_stone", 1)])
	assert_eq(broken.find_problems(_registry), PackedStringArray([
		"mine floor table default rock 'fixture_missing_rock' is not a mining node",
		"mine floor table rock tier 'fixture_slime' is not a mining node",
		"mine floor table enemy tier 'fixture_stone' is not an enemy",
	]))

func test_malformed_mine_floor_state_falls_back_to_safe_bounds() -> void:
	WorldState.set_value(&"mine:depth", {"bad": true})
	WorldState.set_value(&"mine:deepest", [999])
	assert_eq(MineState.get_current_floor(), 1)
	assert_eq(MineState.get_deepest_floor(), 1)
	assert_eq(MineState.set_floor(5), 5)
	assert_eq(MineState.get_current_floor(), 5)
	assert_eq(MineState.get_deepest_floor(), 5)

func test_floor_state_and_elevator_checkpoints_are_world_persistent() -> void:
	assert_eq(MineState.get_current_floor(), 1)
	assert_eq(MineState.get_deepest_floor(), 1)
	MineState.set_floor(4)
	assert_eq(MineState.get_current_floor(), 4)
	assert_eq(MineState.get_deepest_floor(), 4)
	assert_eq(MineState.get_deepest_checkpoint(), 1)
	MineState.set_floor(5)
	assert_eq(MineState.get_deepest_floor(), 5)
	assert_eq(MineState.get_deepest_checkpoint(), 5)
	assert_true(MineState.can_use_elevator_floor(1))
	assert_true(MineState.can_use_elevator_floor(5))
	assert_false(MineState.can_use_elevator_floor(4))
	MineState.set_floor(12)
	assert_eq(MineState.get_deepest_checkpoint(), 10)
	assert_eq(Array(MineState.get_elevator_floors()), [1, 5, 10])
	MineState.set_floor(1)
	assert_eq(MineState.get_deepest_floor(), 12)

func test_max_floor_never_leads_deeper() -> void:
	MineState.set_floor(MineRunState.DEFAULT_FLOORS)
	assert_eq(MineState.descend(), MineRunState.DEFAULT_FLOORS)
	assert_eq(MineState.get_current_floor(), MineRunState.DEFAULT_FLOORS)
	assert_true(MineState.is_on_bottom_floor())

func test_a_floor_table_sets_how_deep_the_mine_goes_and_where_the_elevator_stops() -> void:
	var table := _table(&"fixture_stone", [], [_enemy_tier(&"fixture_slime", 1)])
	table.floors = 12
	table.elevator_every = 4
	MineState.floor_table = table
	assert_eq(MineState.get_bottom_floor(), 12)
	MineState.set_floor(30)
	assert_eq(MineState.get_current_floor(), 12, "no floor below the table's last")
	assert_true(MineState.is_on_bottom_floor())
	assert_eq(MineState.descend(), 12)
	assert_eq(Array(MineState.get_elevator_floors()), [1, 4, 8, 12])
	assert_false(MineState.can_use_elevator_floor(5), "the default stops are gone")
	assert_eq(MineState.generate_floor_layout(40), MineState.generate_floor_layout(12), "a floor past the last lays out as the last")
	table.elevator_every = 0
	MineState.floor_table = table
	assert_eq(Array(MineState.get_elevator_floors()), [1], "an elevator that stops at floor 1 only")
	MineState.floor_table = null
	assert_eq(MineState.get_bottom_floor(), MineRunState.DEFAULT_FLOORS, "a mine without a table has the default floors")
	assert_true(MineState.can_use_elevator_floor(5), "and stops")

func test_the_elevator_of_a_very_deep_mine_rides_to_a_stop_its_list_leaves_off() -> void:
	var table := _table(&"fixture_stone", [], [_enemy_tier(&"fixture_slime", 1)])
	table.floors = 2000
	MineState.floor_table = table
	MineState.set_floor(2000)
	var elevator: MineElevator = autofree(MineElevator.new())
	assert_false(elevator.get_stops().has(500), "the list keeps the deepest stops")
	assert_true(elevator.can_ride_to(500), "but floor 500 was reached")
	assert_true(elevator.can_ride_to(1))
	assert_false(elevator.can_ride_to(2000), "not to the floor the player is on")
	assert_false(elevator.can_ride_to(502), "nor to a floor it does not stop at")

func test_a_floor_table_lays_a_floor_out_on_its_own_area_clear_of_its_own_ways() -> void:
	var table := _table(&"fixture_stone", [], [_enemy_tier(&"fixture_slime", 1)])
	table.area = Rect2(0, 0, 400, 240)
	table.spacing = 30.0
	table.way_in = Vector2(0, 120)
	table.way_down = Vector2(400, 120)
	table.way_in_clearance = 60.0
	table.way_down_clearance = 50.0
	MineState.floor_table = table
	var layout := MineState.generate_floor_layout(9)
	assert_eq(layout["rocks"].size() + layout["enemies"].size(), 11)
	var places: Array[Vector2] = []
	for entry: Dictionary in layout["rocks"] + layout["enemies"]:
		var place: Vector2 = entry["position"]
		assert_true(table.area.has_point(place), "on the table's area")
		assert_gte(place.distance_to(table.way_in), 60.0, "clear of its way in")
		assert_gte(place.distance_to(table.way_down), 50.0, "and its way down")
		for other: Vector2 in places:
			assert_gte(place.distance_to(other), 30.0, "its spacing apart")
		places.append(place)
	assert_eq(table.find_problems(_registry), PackedStringArray())
	table.way_in_clearance = 600.0
	assert_eq(table.find_problems(_registry), PackedStringArray(["mine floor table leaves no room on its floors clear of the ways in and down"]))
	# Room in a corner of the area that no grid of the spacing would reach.
	var cornered := MineFloorTable.new()
	cornered.default_rock_id = &"fixture_stone"
	cornered.area = Rect2(0, 0, 100, 100)
	cornered.spacing = 400.0
	cornered.way_in = Vector2.ZERO
	cornered.way_in_clearance = 50.0
	assert_eq(cornered.find_problems(_registry), PackedStringArray(), "the corner far from the way in is clear")
	cornered.way_down = Vector2(100, 100)
	cornered.way_down_clearance = 110.0
	assert_eq(cornered.find_problems(_registry), PackedStringArray(), "by an edge, where the way in's circle crosses it")
	cornered.way_down_clearance = 130.0
	assert_eq(cornered.find_problems(_registry), PackedStringArray(["mine floor table leaves no room on its floors clear of the ways in and down"]))
	table.area = Rect2()
	assert_eq(table.find_problems(_registry), PackedStringArray(["mine floor table lays its floors out on no area"]))

func test_a_floor_table_tells_of_what_lies_below_its_last_floor() -> void:
	var table := _table(&"fixture_stone", [_rock_tier(&"fixture_gold", 0.1, 0.25)], [_enemy_tier(&"fixture_slime", 1), _enemy_tier(&"fixture_deep_slime", 15)])
	assert_eq(table.find_problems(_registry), PackedStringArray())
	table.floors = 10
	assert_eq(table.find_problems(_registry), PackedStringArray([
		"mine floor table rock tier 'fixture_gold' is found from floor 20, below the mine's last floor 10",
		"mine floor table enemy tier 'fixture_deep_slime' comes from floor 15, below the mine's last floor 10",
	]))
	table.floors = 0
	table.elevator_every = -1
	table.rock_count.least = 12
	table.enemy_count = null
	assert_eq(table.find_problems(_registry), PackedStringArray([
		"mine floor table has no floors",
		"mine floor table elevator stops every -1 floors",
		"mine floor table rock count holds at least 12 but at most 10",
		"mine floor table has no enemy count",
	]))

func test_a_floor_table_sets_how_many_rocks_and_creatures_a_floor_holds() -> void:
	var table := _table(&"fixture_stone", [], [_enemy_tier(&"fixture_slime", 1)])
	MineState.floor_table = table
	var floor9 := MineState.generate_floor_layout(9)
	assert_eq(floor9["rocks"].size(), 7, "3 and one every second floor")
	assert_eq(floor9["enemies"].size(), 4, "1 and one every third floor")
	table.rock_count = DepthCount.make(2, 0, 0, 2)
	table.enemy_count = DepthCount.make(0, 4, 0, 6)
	floor9 = MineState.generate_floor_layout(9)
	assert_eq(floor9["rocks"].size(), 2, "the table's rocks")
	assert_eq(floor9["enemies"].size(), 2, "and its creatures")
	assert_eq(MineState.generate_floor_layout(3)["enemies"].size(), 0, "none on a floor too shallow for one")

func _rock(id: StringName, minimum_floor: int) -> MiningNodeData:
	var rock := MiningNodeData.new()
	rock.id = id
	rock.minimum_mine_floor = minimum_floor
	return rock

func _enemy(id: StringName) -> EnemyData:
	var enemy := EnemyData.new()
	enemy.id = id
	return enemy

func _rock_tier(rock_id: StringName, base_chance: float, max_chance: float) -> MineRockTier:
	var tier := MineRockTier.new()
	tier.rock_id = rock_id
	tier.base_chance = base_chance
	tier.max_chance = max_chance
	return tier

func _enemy_tier(enemy_id: StringName, minimum_floor: int) -> EnemyTier:
	var tier := EnemyTier.new()
	tier.enemy_id = enemy_id
	tier.minimum_depth = minimum_floor
	return tier

func _table(default_rock_id: StringName, rock_tiers: Array[MineRockTier], enemy_tiers: Array[EnemyTier]) -> MineFloorTable:
	var table := MineFloorTable.new()
	table.default_rock_id = default_rock_id
	table.rock_tiers = rock_tiers
	table.enemy_tiers = enemy_tiers
	return table

func _rock_kinds(layout: Dictionary) -> Array[String]:
	var kinds: Array[String] = []
	for entry: Dictionary in layout["rocks"]:
		kinds.append(String(entry["kind"]))
	return kinds
