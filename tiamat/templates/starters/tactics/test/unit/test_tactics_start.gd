extends GutTest

## What the tactics starter gives a new game: a war table at the lookout that
## plays the meadow skirmish, a grid battle of two squires and an archer against
## three bandits, which the player's side wins when both sides fight it on
## their own. Extend these with the game's own tests.

const SKIRMISH := &"skirmish"
const MEADOW := &"meadow"
## Battle seconds the skirmish gets to end in when both sides fight it.
const BATTLE_SECONDS := 180.0
const STEP := 1.0 / 20.0

func test_the_war_table_at_the_lookout_plays_the_skirmish() -> void:
	var lookout := (load("res://game/world/lookout.tscn") as PackedScene).instantiate()
	add_child_autofree(lookout)
	var table := lookout.get_node("WarTable") as MiniGameStation
	assert_eq(table.minigame_id, SKIRMISH, "the war table plays the skirmish")
	var skirmish := MiniGameDefinition.find(SKIRMISH)
	assert_not_null(skirmish, "a minigame of the game's content")
	assert_eq(StringName(str(skirmish.settings.get("map", ""))), MEADOW, "on the meadow")
	assert_eq(BattleMapData.find(MEADOW).find_problems(ContentDB), PackedStringArray(), "whose units and cells hold")

func test_the_skirmish_sets_two_squires_and_an_archer_against_three_bandits() -> void:
	var battle := AtbBattle.from_map(BattleMapData.find(MEADOW))
	var ours := PackedStringArray()
	var theirs := PackedStringArray()
	for unit: GridUnit in battle.units:
		if battle.is_on_player_side(unit):
			ours.append(String(unit.data.id))
		else:
			theirs.append(String(unit.data.id))
	ours.sort()
	assert_eq(ours, PackedStringArray(["archer", "squire", "squire"]))
	assert_eq(theirs, PackedStringArray(["bandit", "bandit", "bandit"]))

func test_the_company_wins_the_skirmish_when_both_sides_fight_on_their_own() -> void:
	var battle := AtbBattle.from_map(BattleMapData.find(MEADOW))
	for unit: GridUnit in battle.units:
		unit.player_controlled = false
	var seconds := 0.0
	while not battle.is_over() and seconds < BATTLE_SECONDS:
		battle.advance(STEP)
		seconds += STEP
	assert_true(battle.is_over(), "one side holds the meadow within three minutes")
	assert_true(battle.is_won(), "and the player's, even unled: a first battle teaches, it does not punish")
