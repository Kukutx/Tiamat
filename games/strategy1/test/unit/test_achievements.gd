extends GutTest

## Iron Banners' achievements, unlocked by its triggers (`game/data/triggers/`)
## as the player wins a battle or a duel and counts every raider defeated, and
## kept in the player's profile across saves.

const TEST_PATH := "user://test_strategy1_achievements/profile.json"

var _saved_path: String
var _saved_profile: Dictionary
var _saved_options: GameOptions

func before_each() -> void:
	_saved_options = GameSettings.options
	GameSettings.options = GameOptions.of_running_game()
	_saved_path = GameProfile.profile_path
	_saved_profile = GameProfile.to_save_data()
	GameProfile.profile_path = TEST_PATH
	GameProfile.load_save_data({})

func after_each() -> void:
	GameSettings.options = _saved_options
	GameProfile.load_save_data(_saved_profile)
	GameProfile.profile_path = _saved_path
	for path: String in [TEST_PATH, TEST_PATH + ".tmp"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

func test_winning_both_battles_unlocks_each_and_then_the_banner_bearer() -> void:
	GameTriggers.fire(&"TacticsEvents.battle_ended", {"battle_map_id": &"border_ford", "won": false})
	assert_false(GameProfile.is_unlocked(&"ford_held"), "a lost battle holds nothing")
	GameTriggers.fire(&"TacticsEvents.battle_ended", {"battle_map_id": &"border_ford", "won": true})
	assert_true(GameProfile.is_unlocked(&"ford_held"))
	assert_false(GameProfile.is_unlocked(&"banner_bearer"))
	GameTriggers.fire(&"RtsEvents.battle_ended", {"rts_map_id": &"hill_pass", "won": true})
	assert_true(GameProfile.is_unlocked(&"pass_held"))
	assert_true(GameProfile.is_unlocked(&"banner_bearer"), "both battles won")
	assert_eq(RecordData.find(&"battles_won").get_value(), 2, "the record counts the wins, not the loss")

func test_a_win_against_strong_foes_goes_against_the_odds() -> void:
	GameTriggers.fire(&"RtsEvents.battle_ended", {"rts_map_id": &"hill_pass", "won": true})
	assert_false(GameProfile.is_unlocked(&"against_the_odds"), "on standard foes")
	GameSettings.options.set_value(RtsBattleGame.FOE_STRENGTH_OPTION, "Strong")
	GameTriggers.fire(&"RtsEvents.battle_ended", {"rts_map_id": &"hill_pass", "won": false})
	assert_false(GameProfile.is_unlocked(&"against_the_odds"), "a loss")
	GameTriggers.fire(&"RtsEvents.battle_ended", {"rts_map_id": &"hill_pass", "won": true})
	assert_true(GameProfile.is_unlocked(&"against_the_odds"))

func test_raiders_defeated_in_every_battle_count_toward_veteran() -> void:
	# As if earlier battles had defeated 47.
	GameProfile.set_flag(&"foes_defeated", 47)
	GameTriggers.fire(&"TacticsEvents.foe_defeated", {"battle_unit_id": &"raider"})
	assert_eq(GameProfile.get_progress(&"veteran"), 48)
	GameTriggers.fire(&"RtsEvents.foe_defeated", {"rts_unit_id": &"raider"})
	assert_eq(GameProfile.get_progress(&"veteran"), 49)
	assert_false(GameProfile.is_unlocked(&"veteran"))
	GameTriggers.fire(&"CardsEvents.foe_defeated", {"duel_foe_id": &"raider"})
	assert_eq(GameProfile.get_progress(&"veteran"), 50, "a raider felled in the duel ring counts too")
	assert_true(GameProfile.is_unlocked(&"veteran"))

func test_each_later_battle_has_its_own_achievement() -> void:
	GameTriggers.fire(&"TacticsEvents.battle_ended", {"battle_map_id": &"old_mill", "won": false})
	assert_false(GameProfile.is_unlocked(&"mill_taken"), "a lost battle takes nothing")
	GameTriggers.fire(&"TacticsEvents.battle_ended", {"battle_map_id": &"old_mill", "won": true})
	assert_true(GameProfile.is_unlocked(&"mill_taken"))
	assert_false(GameProfile.is_unlocked(&"ford_held"), "the mill is not the ford")
	assert_false(GameProfile.is_unlocked(&"beacon_kept"))
	GameTriggers.fire(&"TacticsEvents.battle_ended", {"battle_map_id": &"watchtower", "won": true})
	assert_true(GameProfile.is_unlocked(&"beacon_kept"))
	GameTriggers.fire(&"RtsEvents.battle_ended", {"rts_map_id": &"raider_camp", "won": true})
	assert_true(GameProfile.is_unlocked(&"camp_stormed"))
	assert_false(GameProfile.is_unlocked(&"pass_held"))

func test_the_challenges_and_the_achievements_follow_the_campaign() -> void:
	assert_eq(MiniGameDefinition.find_all().map(func(minigame: MiniGameDefinition) -> StringName: return minigame.id), [&"ford_battle", &"mill_battle", &"tower_battle", &"pass_battle", &"camp_battle", &"gate_duel", &"warlord_duel"])
	assert_eq(AchievementData.find_all().slice(0, 6).map(func(achievement: AchievementData) -> StringName: return achievement.id), [&"ford_held", &"mill_taken", &"beacon_kept", &"pass_held", &"camp_stormed", &"blade_to_blade"], "each battle's achievement in the order it is fought, then the duel's")

func test_the_warlord_beaten_in_the_duel_ring_is_blade_to_blade() -> void:
	GameTriggers.fire(&"CardsEvents.duel_ended", {"card_duel_id": &"camp_gate", "won": true})
	assert_false(GameProfile.is_unlocked(&"blade_to_blade"), "the gate is not the warlord")
	GameTriggers.fire(&"CardsEvents.duel_ended", {"card_duel_id": &"warlord", "won": false})
	assert_false(GameProfile.is_unlocked(&"blade_to_blade"), "a lost duel")
	GameTriggers.fire(&"CardsEvents.duel_ended", {"card_duel_id": &"warlord", "won": true})
	assert_true(GameProfile.is_unlocked(&"blade_to_blade"))
	assert_eq(RecordData.find(&"duels_won").get_value(), 2, "the record counts the wins, not the loss")
	assert_eq(RecordData.find(&"battles_won").get_value(), 0, "a duel is not a battle")

func test_every_star_of_the_five_battles_makes_a_master_of_the_field() -> void:
	for battle: StringName in [&"ford_battle", &"mill_battle", &"tower_battle", &"pass_battle", &"camp_battle"]:
		var definition := MiniGameDefinition.find(battle)
		assert_eq(definition.score_goals.size(), 3, "%s has three stars" % battle)
		GameProfile.set_flag(MiniGameDefinition.best_score_key(battle), definition.score_goals[-1] - (1 if battle == &"camp_battle" else 0))
	GameTriggers.fire(&"MiniGameHost.minigame_finished", {"minigame_id": &"camp_battle", "result": MiniGameResult.won(1)})
	assert_false(GameProfile.is_unlocked(&"every_star"), "two stars at the camp")
	GameProfile.set_flag(MiniGameDefinition.best_score_key(&"camp_battle"), MiniGameDefinition.find(&"camp_battle").score_goals[-1])
	GameTriggers.fire(&"MiniGameHost.minigame_finished", {"minigame_id": &"camp_battle", "result": MiniGameResult.won(7)})
	assert_true(GameProfile.is_unlocked(&"every_star"))
