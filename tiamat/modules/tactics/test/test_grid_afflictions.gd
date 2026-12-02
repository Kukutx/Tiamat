extends GutTest

## Afflictions in a grid battle (`BattleActionData.affliction_id`,
## `GridUnit.afflict()`): an action lays one on the foes it leaves standing,
## which the forecast tells; it ticks in battle time, which stands still while
## the player chooses; its last tick of a unit's health defeats it and can end
## the battle; a kind immune to it never takes it; the foes' plans count it;
## a heal that cures lifts it, which the forecast, the hit and the plans tell;
## one that slows fills the gauge slower while it lasts, which the plans count
## as a delay; and what is wrong with the content that names one or cures.

const ContentFixture := preload("res://tiamat/core/test/content_fixture.gd")
const TacticsFixture := preload("res://tiamat/modules/tactics/test/tactics_fixture.gd")
const POISON := &"fixture_poison"

func before_each() -> void:
	ContentFixture.use(self, TacticsFixture.entries())

func test_an_action_lays_its_affliction_which_ticks_in_battle_time() -> void:
	var battle := TacticsFixture.battle()
	var adder := _add(battle, &"fixture_adder", FactionData.PLAYER, Vector2i(0, 0))
	var raider := _add(battle, &"fixture_raider", FactionData.MONSTERS, Vector2i(1, 0))
	var poison := AfflictionData.find(POISON)
	var venom := BattleActionData.find(&"fixture_venom")
	watch_signals(battle)
	TacticsFixture.give_turn(battle, adder)
	assert_eq(battle.forecast(adder, venom, raider.cell)[0].get("affliction"), poison, "the forecast tells it")
	assert_true(battle.act(adder, venom, raider.cell))
	assert_eq(raider.health.current, 10, "the adder's 3 less the raider's 1")
	var hits: Array = get_signal_parameters(battle, "unit_acted")[3]
	assert_eq(hits[0].get("affliction"), poison, "the hit tells it")
	assert_true(raider.afflictions.has(POISON))
	battle.advance(3.0)
	assert_eq(raider.health.current, 10, "time stands still while the adder's turn waits")
	battle.time_flows_while_choosing = true
	assert_true(battle.end_turn(adder))
	battle.advance(2.5)
	assert_eq(raider.health.current, 8, "a tick each second of battle time")
	assert_signal_emitted_with_parameters(battle, "unit_ailed", [raider, poison, 1])
	battle.advance(2.0)
	assert_eq(raider.health.current, 6, "four ticks in all")
	assert_signal_emit_count(battle, "unit_ailed", 4)
	assert_true(raider.afflictions.is_empty(), "then it wears off")

func test_the_tick_that_takes_the_last_health_defeats_a_unit_and_can_end_the_battle() -> void:
	var battle := TacticsFixture.battle()
	_add(battle, &"fixture_knight", FactionData.PLAYER, Vector2i(0, 0))
	var raider := _add(battle, &"fixture_raider", FactionData.MONSTERS, Vector2i(7, 5))
	watch_signals(battle)
	raider.health.take(10)
	assert_true(raider.afflict(AfflictionData.find(POISON), FactionData.PLAYER))
	battle.advance(1.5)
	assert_eq(raider.health.current, 1)
	battle.advance(1.0)
	assert_false(raider.is_alive())
	assert_signal_emitted_with_parameters(battle, "unit_defeated", [raider])
	assert_true(battle.is_over() and battle.is_won(), "the player's last foe gone, before the knight's turn at the same moment")
	assert_true(raider.afflictions.is_empty(), "a fallen unit's afflictions go with it")

func test_a_tick_that_fells_the_unit_whose_turn_it_is_hands_the_turn_on() -> void:
	var battle := TacticsFixture.battle()
	battle.time_flows_while_choosing = true
	var knight := _add(battle, &"fixture_knight", FactionData.PLAYER, Vector2i(0, 0))
	var archer := _add(battle, &"fixture_archer", FactionData.PLAYER, Vector2i(0, 2))
	_add(battle, &"fixture_raider", FactionData.MONSTERS, Vector2i(7, 5))
	knight.health.take(19)
	assert_true(knight.afflict(AfflictionData.find(POISON), FactionData.MONSTERS))
	TacticsFixture.give_turn(battle, knight)
	archer.gauge = 99.0
	battle.advance(0.5)
	assert_eq(battle.get_turn_unit(), knight, "the archer, full, waits for the knight's turn")
	battle.advance(0.6)
	assert_false(knight.is_alive(), "the poison's first tick fells the knight")
	assert_eq(battle.get_turn_unit(), archer, "and the archer's turn begins")

func test_a_kind_immune_to_it_never_takes_it_and_the_foes_plans_count_it() -> void:
	var battle := TacticsFixture.battle()
	var adder := _add(battle, &"fixture_adder", FactionData.MONSTERS, Vector2i(0, 0))
	var raider := _add(battle, &"fixture_raider", FactionData.PLAYER, Vector2i(1, 0))
	var venom := BattleActionData.find(&"fixture_venom")
	var poison := AfflictionData.find(POISON)
	var ai := GridBattleAi.new()
	assert_eq(ai.score(battle, adder, venom, raider.cell, adder.cell), 2 + 4, "its bite and the poison's four ticks")
	assert_true(raider.afflict(poison, FactionData.MONSTERS))
	assert_eq(ai.score(battle, adder, venom, raider.cell, adder.cell), 2, "not on a raider poisoned already")
	raider.afflictions.clear()
	raider.data.immune_to.assign([POISON])
	assert_false(raider.can_be_afflicted(poison))
	assert_false(raider.afflict(poison, FactionData.MONSTERS))
	assert_false(battle.forecast(adder, venom, raider.cell)[0].has("affliction"), "the forecast leaves it out")
	assert_eq(ai.score(battle, adder, venom, raider.cell, adder.cell), 2, "nor on one immune to it")
	assert_false(raider.afflict(null, FactionData.MONSTERS))

func test_a_heal_that_cures_lifts_the_afflictions_of_those_it_heals() -> void:
	var battle := TacticsFixture.battle()
	var healer := _add(battle, &"fixture_healer", FactionData.PLAYER, Vector2i(0, 0))
	var knight := _add(battle, &"fixture_knight", FactionData.PLAYER, Vector2i(1, 0))
	_add(battle, &"fixture_raider", FactionData.MONSTERS, Vector2i(7, 5))
	var poison := AfflictionData.find(POISON)
	var mend := BattleActionData.find(&"fixture_mend")
	var ai := GridBattleAi.new()
	knight.health.take(3)
	assert_true(knight.afflict(poison, FactionData.MONSTERS))
	assert_eq(ai.score(battle, healer, mend, knight.cell, healer.cell), 3, "a mend gives back what the knight lost")
	assert_false(battle.forecast(healer, mend, knight.cell)[0].has("cures"), "and lifts nothing")
	mend.cures = true
	assert_eq(ai.score(battle, healer, mend, knight.cell, healer.cell), 3 + 4, "one that cures spares the poison's four ticks too")
	assert_eq(battle.forecast(healer, mend, knight.cell)[0].get("cures"), [poison] as Array[AfflictionData], "the forecast tells it")
	watch_signals(battle)
	TacticsFixture.give_turn(battle, healer)
	assert_true(battle.act(healer, mend, knight.cell))
	assert_true(knight.afflictions.is_empty(), "the poison is lifted")
	assert_eq(knight.health.current, 20)
	var hits: Array = get_signal_parameters(battle, "unit_acted")[3]
	assert_eq(hits[0].get("cured"), [poison] as Array[AfflictionData], "the hit tells it")
	battle.time_flows_while_choosing = true
	battle.advance(5.0)
	assert_signal_not_emitted(battle, "unit_ailed", "no tick after the cure")

func test_one_that_slows_fills_the_gauge_slower_while_it_lasts() -> void:
	var battle := TacticsFixture.battle()
	_add(battle, &"fixture_knight", FactionData.PLAYER, Vector2i(0, 0))
	var raider := _add(battle, &"fixture_raider", FactionData.MONSTERS, Vector2i(7, 5))
	assert_true(raider.afflict(_slow(), FactionData.PLAYER))
	assert_almost_eq(raider.get_speed(), 15.0, 0.001, "0.6 of its 25")
	battle.advance(1.0)
	assert_almost_eq(raider.gauge, 15.0, 0.001)
	battle.advance(1.0)
	assert_almost_eq(raider.gauge, 30.0, 0.001, "slowed until it lifts, two seconds in, as the knight's turn comes")
	assert_true(raider.afflictions.is_empty())
	assert_eq(raider.get_speed(), 25.0, "then as fast as ever")

func test_the_foes_plans_count_a_slow_as_a_delay() -> void:
	var slow := _slow()
	var sap := TacticsFixture.action(&"fixture_sap", 0)
	sap.affliction_id = slow.id
	ContentFixture.use(self, TacticsFixture.entries() + [slow, sap])
	var battle := TacticsFixture.battle()
	var adder := _add(battle, &"fixture_adder", FactionData.MONSTERS, Vector2i(0, 0))
	var raider := _add(battle, &"fixture_raider", FactionData.PLAYER, Vector2i(1, 0))
	# The blow's 3 less the raider's 1, and two seconds at 0.6 of its 25: 20
	# points of gauge it loses, at a tenth each.
	assert_eq(GridBattleAi.new().score(battle, adder, sap, raider.cell, adder.cell), 2 + 2)

func test_what_is_wrong_with_an_action_or_a_unit_that_names_an_affliction() -> void:
	var registry := ContentRegistry.active
	var venom := BattleActionData.find(&"fixture_venom")
	assert_eq(venom.find_problems(registry), PackedStringArray())
	venom.affliction_id = &"fixture_missing"
	assert_eq(venom.find_problems(registry), PackedStringArray(["lays unknown affliction 'fixture_missing'"]))
	var mend := BattleActionData.find(&"fixture_mend")
	mend.affliction_id = POISON
	assert_eq(mend.find_problems(registry), PackedStringArray(["lays an affliction on the units it heals"]))
	var strike := BattleActionData.find(&"fixture_strike")
	strike.cures = true
	assert_eq(strike.find_problems(registry), PackedStringArray(["cures the foes it hits"]))
	var raider := BattleUnitData.find(&"fixture_raider")
	raider.immune_to.assign([&"fixture_missing"])
	assert_eq(raider.find_problems(registry), PackedStringArray(["is immune to unknown affliction 'fixture_missing'"]))

# A slow: 0.6 of its speed for two seconds of battle time, taking no health.
static func _slow() -> AfflictionData:
	var slow := AfflictionData.new()
	slow.id = &"fixture_slow"
	slow.display_name = "Fixture Slow"
	slow.seconds = 2.0
	slow.tick_seconds = 1.0
	slow.tick_damage = 0
	slow.speed_scale = 0.6
	return slow

func _add(battle: AtbBattle, unit_id: StringName, faction: StringName, cell: Vector2i) -> GridUnit:
	return battle.add_unit(BattleUnitData.find(unit_id), faction, cell)
