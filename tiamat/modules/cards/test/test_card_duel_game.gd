extends GutTest

## The cards module's minigame (`CardDuelGame`) run by `MiniGameHost`: the
## player plays cards and wins, and the duel's end is told; a card aimed at
## one of several foes asks which, and cancel goes back to the hand; ending
## the turn tells what the foes did and draws a new hand; a finger's tap on a
## card shows it and a second tap plays it; cancel twice gives the duel up;
## the caller's deck replaces the duel's; an unknown duel ends it at once, and
## a definition that names one, or a deck of unknown cards, is a content
## problem; the player's choice of foe strength; each fight of a duel shuffles
## anew; a line told again keeps what it told, and a language picked
## mid-duel tells it all anew; the duel fits each view; the words serve any
## view (`CardDuelText`).

const ContentFixture := preload("res://tiamat/core/test/content_fixture.gd")
const CardsFixture := preload("res://tiamat/modules/cards/test/cards_fixture.gd")
const SCENE := preload("res://tiamat/modules/cards/view/card_duel_game.tscn")
const MenuFit := preload("res://tiamat/core/test/menu_fit.gd")
const MINIGAME := &"fixture_card_table"
const PACK_MINIGAME := &"fixture_pack_table"

var _ended: Array = []
var _felled: Array[StringName] = []
var _options: GameOptions
var _world: Dictionary

func before_each() -> void:
	_options = GameSettings.options
	_world = WorldState.to_save_data()
	_ended.clear()
	_felled.clear()
	var strikes: Array[StringName] = []
	for _index: int in 10:
		strikes.append(&"fixture_strike")
	var entries := CardsFixture.entries()
	entries.append(CardsFixture.duel(&"fixture_strike_duel", strikes, [&"fixture_wolf"]))
	entries.append(CardsFixture.duel(&"fixture_pack_duel", strikes, [&"fixture_wolf", &"fixture_brute"]))
	entries.append(_minigame(MINIGAME, &"fixture_strike_duel"))
	entries.append(_minigame(PACK_MINIGAME, &"fixture_pack_duel"))
	ContentFixture.use(self, entries)
	CardsEvents.duel_ended.connect(_on_duel_ended)
	CardsEvents.foe_defeated.connect(_on_foe_defeated)

func after_each() -> void:
	InputPrompts.call("_set_using_touch", false)
	CardsEvents.duel_ended.disconnect(_on_duel_ended)
	CardsEvents.foe_defeated.disconnect(_on_foe_defeated)
	MiniGameHost.cancel()
	GameSettings.options = _options
	ContentRegistry.active = ContentDB
	WorldState.load_save_data(_world)

func test_the_player_strikes_and_wins() -> void:
	var outcome := {}
	(func() -> void: outcome["result"] = await MiniGameHost.run(MINIGAME)).call()
	var game := _game()
	assert_eq(game.get_mode(), CardDuelGame.Mode.HAND)
	assert_true(get_tree().paused, "the world waits for the duel")
	assert_eq(game.get_card_buttons().size(), 5, "a hand of five")
	assert_true(game.get_card_buttons()[0].has_focus(), "the keys start on the first card")
	assert_true(_tells(game, tr("Next: %s (%s)") % [tr("Fixture Bite"), tr("Deal %d") % 5]), "the wolf shows its bite ahead")
	game.choose_card(0)
	assert_eq(game.duel.foes[0].health, 6)
	assert_true(_shows(game, "%s: %s" % [tr("Fixture Strike"), tr("%s takes %d.") % [tr("Fixture Wolf"), 6]]))
	game.get_card_buttons()[0].pressed.emit()
	assert_eq(game.get_mode(), CardDuelGame.Mode.DONE)
	assert_true(await _until(func() -> bool: return outcome.has("result")), "the minigame ends a moment after the duel")
	var result: MiniGameResult = outcome["result"]
	assert_true(result.success)
	assert_eq(result.score, 30, "the player's health left")
	assert_eq(result.data, {"duel": &"fixture_strike_duel"})
	assert_eq(_ended, [[&"fixture_strike_duel", true]])
	assert_eq(_felled, [&"fixture_wolf"] as Array[StringName])
	assert_false(get_tree().paused)

func test_a_card_aimed_at_one_of_several_foes_asks_which() -> void:
	(func() -> void: await MiniGameHost.run(PACK_MINIGAME)).call()
	var game := _game()
	var foes := game.get_foe_buttons()
	assert_eq(foes.size(), 2)
	assert_true(foes[0].disabled, "the foes wait until a card asks for one")
	game.choose_card(0)
	assert_eq(game.get_mode(), CardDuelGame.Mode.TARGET)
	assert_false(foes[1].disabled)
	assert_true(foes[0].has_focus(), "the keys start on the first foe")
	_press(game, &"ui_cancel")
	assert_eq(game.get_mode(), CardDuelGame.Mode.HAND, "cancel goes back to the hand")
	assert_eq(game.duel.hand.size(), 5, "and plays nothing")
	game.choose_card(0)
	foes[1].pressed.emit()
	assert_eq(game.duel.foes[1].health, 24, "the strike went at the brute")
	assert_eq(game.get_mode(), CardDuelGame.Mode.HAND)
	assert_eq(game.duel.energy, 2)

func test_ending_the_turn_tells_what_the_foes_did_and_draws_a_new_hand() -> void:
	(func() -> void: await MiniGameHost.run(PACK_MINIGAME)).call()
	var game := _game()
	game.get_end_turn_button().pressed.emit()
	assert_eq(game.duel.turn, 2)
	assert_eq(game.duel.player.health, 19, "a double bite of 3 and a bite of 5")
	var told := "%s %s %s %s" % [
		tr("%s plays %s.") % [tr("Fixture Wolf"), tr("Fixture Bite")], tr("You take %d.") % 5,
		tr("%s plays %s.") % [tr("Fixture Brute"), tr("Fixture Double Bite")], tr("You take %d.") % 6]
	assert_true(_shows(game, told), "the line tells each foe's move")
	assert_eq(game.get_card_buttons().size(), 5, "a new hand")
	assert_true(_tells(game, tr("Next: %s (%s)") % [tr("Fixture Brace"), tr("Block %d") % 6]), "the wolf shows its next move")

func test_a_finger_shows_a_card_then_plays_it_on_a_second_tap() -> void:
	(func() -> void: await MiniGameHost.run(MINIGAME)).call()
	var game := _game()
	InputPrompts.call("_set_using_touch", true)
	var card := game.get_card_buttons()[1]
	card.grab_focus()
	card.pressed.emit()
	assert_eq(game.duel.hand.size(), 5, "the first tap only shows it")
	assert_true(_shows(game, "%s: %s" % [tr("Fixture Strike"), tr("Deal %d") % 6]))
	card.pressed.emit()
	assert_eq(game.duel.hand.size(), 4, "the second plays it")
	assert_eq(game.duel.foes[0].health, 6)

func test_cancel_twice_gives_the_duel_up() -> void:
	var outcome := {}
	(func() -> void: outcome["result"] = await MiniGameHost.run(MINIGAME)).call()
	var game := _game()
	_press(game, &"ui_cancel")
	assert_false(game.duel.is_over, "one cancel only asks")
	assert_true(_shows(game, game.get_give_up_prompt()))
	_press(game, &"ui_cancel")
	assert_true(game.duel.is_over)
	assert_true(await _until(func() -> bool: return outcome.has("result")))
	var result: MiniGameResult = outcome["result"]
	assert_false(result.success)
	assert_false(result.cancelled, "giving up loses the duel")
	assert_eq(_ended, [[&"fixture_strike_duel", false]])

func test_the_caller_s_deck_replaces_the_duel_s() -> void:
	var deck: Array = []
	for _index: int in 6:
		deck.append("fixture_guard")
	(func() -> void: await MiniGameHost.run(MINIGAME, {"deck": deck})).call()
	var game := _game()
	assert_eq(game.duel.hand.size() + game.duel.draw_pile.size(), 6)
	assert_true(game.duel.hand.all(func(card: CardData) -> bool: return card.id == &"fixture_guard"))

func test_an_unknown_duel_ends_the_minigame_at_once_and_is_a_content_problem() -> void:
	var outcome := {}
	(func() -> void: outcome["result"] = await MiniGameHost.run(MINIGAME, {"duel": "fixture_nowhere"})).call()
	assert_true(await _until(func() -> bool: return outcome.has("result")))
	assert_false((outcome["result"] as MiniGameResult).success)
	assert_false(MiniGameHost.is_running())
	var definition := MiniGameDefinition.find(MINIGAME)
	assert_eq(definition.find_problems(ContentRegistry.active), PackedStringArray())
	definition.settings = {"duel": "fixture_nowhere", "deck": ["fixture_strike", "fixture_howl"]}
	var problems := definition.find_problems(ContentRegistry.active)
	assert_true(problems.has("sets unknown card duel 'fixture_nowhere'"), str(problems))
	assert_true(problems.has("deals unknown card 'fixture_howl'"), str(problems))

func test_the_score_goals_ask_for_no_more_health_than_the_player_has() -> void:
	var definition := MiniGameDefinition.find(MINIGAME)
	definition.score_name = "Health Left"
	definition.score_goals = PackedInt32Array([10, 30])
	assert_eq(definition.find_problems(ContentRegistry.active), PackedStringArray())
	definition.score_goals = PackedInt32Array([10, 31])
	assert_eq(definition.find_problems(ContentRegistry.active), PackedStringArray(["asks for a score of 31, but 30 is the most it can give"]))

func test_the_player_chooses_how_strong_the_foes_are() -> void:
	GameSettings.options = GameOptions.new(CardsModule.new().get_options())
	assert_eq(GameSettings.get_option(CardDuelGame.FOE_STRENGTH_OPTION), "Standard", "the module offers the choice, standard at first")
	GameSettings.options.set_value(CardDuelGame.FOE_STRENGTH_OPTION, "Strong")
	(func() -> void: await MiniGameHost.run(PACK_MINIGAME)).call()
	var duel := _game().duel
	assert_eq(duel.foes[0].max_health, 18, "a wolf of 12 at half again")
	assert_eq(duel.foes[1].health, 45)
	assert_eq(duel.player.max_health, 30, "the player as they are")

func test_each_fight_of_a_duel_shuffles_anew() -> void:
	var key := StringName(CardDuelGame.FOUGHT_KEY % &"fixture_strike_duel")
	WorldState.erase(key)
	(func() -> void: await MiniGameHost.run(MINIGAME)).call()
	assert_eq(WorldState.get_int(key), 1)
	MiniGameHost.cancel()
	await get_tree().process_frame
	(func() -> void: await MiniGameHost.run(MINIGAME)).call()
	assert_eq(WorldState.get_int(key), 2, "the second fight rolls on its own stream")

func test_a_line_told_again_keeps_what_it_told() -> void:
	(func() -> void: await MiniGameHost.run(PACK_MINIGAME)).call()
	var game := _game()
	game.duel.player.health = 10
	game.get_end_turn_button().pressed.emit()
	assert_true(game.duel.is_over, "the wolf's bite leaves 5, the brute's double bite fells the player")
	var told: String = game.find_children("*", "Label", true, false).map(func(label: Node) -> String: return (label as Label).text).filter(func(text: String) -> bool: return text.contains(tr("You take %d.") % 5))[0]
	assert_eq(told.count(tr("You are defeated.")), 1, "the brute's blow fells the player, not the wolf's told after it")

func test_a_language_picked_mid_duel_tells_it_all_anew() -> void:
	(func() -> void: await MiniGameHost.run(PACK_MINIGAME)).call()
	var game := _game()
	game.get_end_turn_button().pressed.emit()
	var locale := TranslationServer.get_locale()
	TranslationServer.set_locale("zh_CN")
	GameSettings.locale_changed.emit("zh_CN")
	assert_eq(game.get_end_turn_button().text, "结束回合")
	assert_true(_shows(game, "能量 %d/%d，抽牌堆 %d，弃牌堆 %d" % [3, 3, game.duel.draw_pile.size(), game.duel.discard_pile.size()]), "the energy")
	assert_true(_shows(game, "%s %s %s %s" % [
		tr("%s plays %s.") % [tr("Fixture Wolf"), tr("Fixture Bite")], "你受到 5 伤害。",
		tr("%s plays %s.") % [tr("Fixture Brute"), tr("Fixture Double Bite")], "你受到 6 伤害。"]), "and the foes' moves told before")
	assert_true(game.get_card_buttons().all(func(button: Button) -> bool: return button.text.contains("（")), "and the hand")
	TranslationServer.set_locale(locale)
	GameSettings.locale_changed.emit(locale)
	assert_eq(game.get_end_turn_button().text, "End Turn", "and back")

func test_the_duel_fits_each_view_in_longer_text_too() -> void:
	(func() -> void: await MiniGameHost.run(PACK_MINIGAME)).call()
	var game := _game()
	assert_eq(await MenuFit.find_overflow_in_views(game), PackedStringArray())
	game.choose_card(0)
	assert_eq(await MenuFit.find_overflow_in_views(game), PackedStringArray(), "and while it asks for a foe")

func test_the_words_serve_any_view_of_a_duel() -> void:
	var text := CardDuelText.new()
	assert_eq(text.describe_card(CardData.find(&"fixture_flurry")), tr("Deal %d x%d") % [2, 3])
	assert_eq(text.describe_card(CardData.find(&"fixture_cleave")), tr("%s to all") % (tr("Deal %d") % 4))
	assert_eq(text.describe_card(CardData.find(&"fixture_focus")), "%s, %s" % [tr("Draw %d") % 2, tr("Once")])
	assert_eq(text.describe_card(CardData.find(&"fixture_ember")), "%s, %s" % [tr("Deal %d") % 3, tr("Fixture Burn")])
	assert_eq(text.describe_hand_card(CardData.find(&"fixture_surge")), tr("%d: %s (%s)") % [0, tr("Fixture Surge"), tr("Energy +%d") % 2])
	var wolf := DuelFighter.foe(DuelFoeData.find(&"fixture_wolf"))
	wolf.health = 7
	wolf.block = 3
	wolf.afflict(AfflictionData.find(&"fixture_burn"))
	assert_eq(text.describe_fighter(wolf), "7/12, %s, %s 3" % [tr("Block %d") % 3, tr("Fixture Burn")])
	var you := DuelFighter.player(30)
	var hits: Array[Dictionary] = [{"fighter": you, "taken": 2, "blocked": 3}, {"fighter": wolf, "block": 6, "healed": 0}]
	assert_eq(text.describe_hits(hits), "%s %s" % [tr("You block %d and take %d.") % [3, 2], tr("%s blocks %d.") % [tr("Fixture Wolf"), 6]])
	wolf.health = 0
	assert_eq(text.describe_intent(wolf), "", "a foe down shows no move")

# The minigame the host runs now; the one the last test cancelled may still
# wait to be freed.
func _game() -> CardDuelGame:
	for node: Node in get_tree().root.find_children("*", "CardDuelGame", true, false):
		if not node.is_queued_for_deletion():
			return node as CardDuelGame
	return null

# Whether a label of `game` reads `text`.
func _shows(game: CardDuelGame, text: String) -> bool:
	return game.find_children("*", "Label", true, false).any(func(label: Node) -> bool: return (label as Label).text == text)

# Whether a button of `game` holds `text` among its lines.
func _tells(game: CardDuelGame, text: String) -> bool:
	return game.find_children("*", "Button", true, false).any(func(button: Node) -> bool: return (button as Button).text.split("\n").has(text))

# Presses `action` as the player would: through the viewport, past whatever
# has focus, to the duel.
func _press(_game: CardDuelGame, action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	Input.parse_input_event(event)
	Input.flush_buffered_events()

# Whether `condition` holds within `seconds`. GUT's own waits stop while the
# world is paused, as it is for a minigame; the tree's frames go on.
func _until(condition: Callable, seconds := 5.0) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while not condition.call():
		if Time.get_ticks_msec() > end:
			return false
		await get_tree().process_frame
	return true

func _on_duel_ended(card_duel_id: StringName, won: bool) -> void:
	_ended.append([card_duel_id, won])

func _on_foe_defeated(duel_foe_id: StringName) -> void:
	_felled.append(duel_foe_id)

func _minigame(id: StringName, duel: StringName) -> MiniGameDefinition:
	var minigame := MiniGameDefinition.new()
	minigame.id = id
	minigame.scene = SCENE
	minigame.settings = {"duel": String(duel)}
	return minigame
