extends GutTest

## The content of command battles: what is wrong with a unit or a map, and the
## battle a map sets up.

const ContentFixture := preload("res://tiamat/core/test/content_fixture.gd")
const RtsFixture := preload("res://tiamat/modules/rts/test/rts_fixture.gd")

var _registry: ContentRegistry

func before_each() -> void:
	_registry = ContentFixture.use(self, RtsFixture.entries())

func test_a_unit_needs_a_name_and_sees_at_least_as_far_as_it_attacks() -> void:
	var unit := RtsUnitData.find(&"fixture_bowman")
	assert_eq(unit.find_problems(_registry), PackedStringArray())
	unit.display_name = ""
	unit.sight_range = 40.0
	assert_eq(unit.find_problems(_registry), PackedStringArray(["has no display name", "sees 40.0, less far than it attacks, 50.0"]))
	unit.display_name = "Bowman"
	unit.sight_range = 70.0
	unit.leash = 0.8
	assert_eq(unit.find_problems(_registry), PackedStringArray(["lets a foe go at 0.8 of its sight, while it still sees it"]))

func test_a_unit_is_strong_against_known_units_and_only_when_it_fights() -> void:
	var footman := RtsUnitData.find(&"fixture_footman")
	footman.strong_against.assign([&"fixture_brute", &"fixture_ghost"])
	assert_eq(footman.find_problems(_registry), PackedStringArray(["is strong against unknown unit 'fixture_ghost'"]))
	var medic := RtsUnitData.find(&"fixture_medic")
	medic.strong_against.assign([&"fixture_brute"])
	assert_eq(medic.find_problems(_registry), PackedStringArray(["heals, yet is strong against units it never strikes"]))

func test_a_unit_lays_and_is_immune_to_known_afflictions_and_only_when_it_fights() -> void:
	var torch := RtsUnitData.find(&"fixture_torch")
	assert_eq(torch.find_problems(_registry), PackedStringArray())
	assert_eq(torch.get_affliction(), AfflictionData.find(&"fixture_burn"))
	assert_null(RtsUnitData.find(&"fixture_footman").get_affliction(), "none laid")
	torch.affliction_id = &"fixture_frost"
	torch.immune_to.assign([&"fixture_burn", &"fixture_rot"])
	assert_eq(torch.find_problems(_registry), PackedStringArray(["lays unknown affliction 'fixture_frost'", "is immune to unknown affliction 'fixture_rot'"]))
	var medic := RtsUnitData.find(&"fixture_medic")
	medic.affliction_id = &"fixture_burn"
	assert_eq(medic.find_problems(_registry), PackedStringArray(["heals, yet lays an affliction with the blows it never strikes"]))
	var footman := RtsUnitData.find(&"fixture_footman")
	footman.cures = true
	assert_eq(footman.find_problems(_registry), PackedStringArray(["cures, yet never mends"]))

func test_a_map_places_known_units_on_open_ground_with_both_sides() -> void:
	var map := _map()
	assert_eq(map.find_problems(_registry), PackedStringArray())
	map.obstacles.append(Rect2(500.0, 500.0, 10.0, 10.0))
	map.placements.append(RtsFixture.placement(&"fixture_ghost", FactionData.MONSTERS, Vector2(150.0, 20.0)))
	map.placements.append(RtsFixture.placement(&"fixture_raider", &"", Vector2(100.0, 50.0)))
	map.placements.append(RtsFixture.placement(&"fixture_raider", FactionData.MONSTERS, Vector2(250.0, 50.0)))
	assert_eq(map.find_problems(_registry), PackedStringArray([
		"has obstacle [P: (500.0, 500.0), S: (10.0, 10.0)] outside its field",
		"places unknown unit 'fixture_ghost'",
		"places unit 'fixture_raider' on no side",
		"places unit 'fixture_raider' at (100.0, 50.0), in an obstacle or outside its field",
		"places unit 'fixture_raider' at (250.0, 50.0), in an obstacle or outside its field",
	]))
	var lonely := _map()
	lonely.placements.resize(1)
	assert_eq(lonely.find_problems(_registry), PackedStringArray(["places no unit against the player that joins without a condition"]))
	var called := _map()
	called.placements[called.placements.size() - 1].condition = "WORLD_FLAG test:reinforced"
	assert_eq(called.find_problems(_registry), PackedStringArray(["places no unit against the player that joins without a condition"]), "a foe that may not come")
	var tiny := _map()
	tiny.size = Vector2(32.0, 100.0)
	assert_eq(tiny.find_problems(_registry), PackedStringArray(["has size (32.0, 100.0) outside (64.0, 64.0) to (2048.0, 2048.0)"]))

func test_a_map_s_ground_to_hold_has_its_middle_on_open_ground() -> void:
	var map := _map()
	assert_null(RtsBattle.from_map(map).goal, "no ground, nothing to hold")
	map.goal_area = Rect2(80.0, 30.0, 40.0, 40.0)
	assert_eq(map.find_problems(_registry), PackedStringArray(["holds ground [P: (80.0, 30.0), S: (40.0, 40.0)] whose middle is in an obstacle or outside its field"]))
	map.goal_area = Rect2(120.0, 30.0, 40.0, 40.0)
	map.goal_seconds = 20.0
	assert_eq(map.find_problems(_registry), PackedStringArray())
	var battle := RtsBattle.from_map(map)
	assert_eq(battle.goal.area, map.goal_area)
	assert_eq(battle.goal.seconds, 20.0)
	assert_eq(battle.goal.taker, FactionData.PLAYER, "the player's side takes it unless the map names another")
	map.goal_faction_id = FactionData.MONSTERS
	assert_eq(RtsBattle.from_map(map).goal.taker, FactionData.MONSTERS)

func test_a_unit_placed_to_arrive_later_is_on_its_way_as_the_battle_starts() -> void:
	var map := _map()
	var late := RtsFixture.placement(&"fixture_footman", FactionData.PLAYER, Vector2(20.0, 80.0))
	late.arrive_seconds = 15.0
	map.placements.append(late)
	var battle := RtsBattle.from_map(map)
	assert_eq(battle.units.size(), 2, "the others are there")
	assert_eq(battle.arrivals.size(), 1)
	assert_eq(battle.arrivals.get_next(), 15.0)
	assert_eq(battle.arrivals.get_all()[0].point, late.position)
	assert_eq(map.count_player_side(), 2, "it counts toward the units its side can field")

func test_a_map_sets_up_its_battle_with_the_player_ordering_their_side() -> void:
	var map := _map()
	map.computer_advances = false
	var battle := RtsBattle.from_map(map)
	assert_eq(battle.size, Vector2(200.0, 100.0))
	assert_false(battle.navigation.is_open(Vector2(100.0, 50.0)))
	assert_false(battle.computer_advances)
	assert_eq(battle.units.map(func(unit: RtsUnit) -> String: return "%s %s %s" % [unit.data.id, unit.position, unit.player_controlled]), [
		"fixture_footman (20.0, 50.0) true",
		"fixture_raider (180.0, 50.0) false",
	])

# A field 200 by 100 with a rock in the middle, a footman at the left and a
# raider at the right.
func test_a_unit_with_a_condition_joins_only_while_it_holds() -> void:
	var map := _map()
	var reinforcement := RtsFixture.placement(&"fixture_footman", FactionData.PLAYER, Vector2(20.0, 80.0))
	reinforcement.condition = "WORLD_FLAG test:reinforced"
	map.placements.append(reinforcement)
	assert_eq(map.find_problems(_registry), PackedStringArray())
	var world := WorldState.to_save_data()
	WorldState.clear()
	var without := RtsBattle.from_map(map).units.size()
	WorldState.set_value(&"test:reinforced", true)
	var with := RtsBattle.from_map(map).units.size()
	WorldState.load_save_data(world)
	assert_eq(without, 2)
	assert_eq(with, 3, "the reinforcement joins once the condition holds")

func test_a_map_s_time_limit_ends_its_battle_for_the_side_it_names() -> void:
	var map := _map()
	assert_null(RtsBattle.from_map(map).time_limit, "none unless the map sets one")
	map.time_limit = 90.0
	var limit := RtsBattle.from_map(map).time_limit
	assert_eq([limit.seconds, limit.faction], [90.0, FactionData.PLAYER], "the player's side holds out, unless the map names another")
	map.time_faction_id = FactionData.MONSTERS
	assert_eq(RtsBattle.from_map(map).time_limit.faction, FactionData.MONSTERS)
	assert_eq(map.find_problems(_registry), PackedStringArray())
	map.time_limit = 0.0
	assert_eq(map.find_problems(_registry), PackedStringArray(["names side 'monsters' that wins once time runs out, but sets no time limit"]))

func _map() -> RtsMapData:
	var map := RtsMapData.new()
	map.id = &"fixture_meadow"
	map.display_name = "Fixture Meadow"
	map.size = Vector2(200.0, 100.0)
	map.obstacles.assign([Rect2(90.0, 40.0, 20.0, 20.0)])
	map.placements.assign([
		RtsFixture.placement(&"fixture_footman", FactionData.PLAYER, Vector2(20.0, 50.0)),
		RtsFixture.placement(&"fixture_raider", FactionData.MONSTERS, Vector2(180.0, 50.0)),
	])
	return map
