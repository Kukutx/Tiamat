extends GutTest

## A card duel (`CardDuel`): the hand drawn each turn and the energy to play
## it, damage through block, cards that hit every foe or many times, draw,
## energy, healing and single use, the discard pile shuffled back, the foes'
## intents, afflictions that tick on a fighter's turn, the end of the duel,
## listeners that act only once what they hear has resolved, and the same
## duel playing the same way.

const ContentFixture := preload("res://tiamat/core/test/content_fixture.gd")
const CardsFixture := preload("res://tiamat/modules/cards/test/cards_fixture.gd")

var _events: Array[String] = []
var _registry: ContentRegistry

func before_each() -> void:
	_registry = ContentFixture.use(self, CardsFixture.entries())
	_events.clear()

func test_a_turn_draws_a_hand_and_fills_the_energy() -> void:
	var duel := _duel()
	assert_eq(duel.turn, 1)
	assert_eq(duel.hand.size(), 5)
	assert_eq(duel.draw_pile.size(), 5, "ten cards, five in hand")
	assert_eq(duel.energy, 3)
	assert_eq(duel.foes.size(), 1)
	assert_eq(duel.foes[0].intent.id, &"fixture_bite", "the wolf shows its first move ahead")
	assert_eq(duel.get_incoming_damage(), 5)

func test_a_card_costs_its_energy_and_goes_to_the_discard_pile() -> void:
	var duel := _duel_with([&"fixture_strike", &"fixture_strike", &"fixture_strike", &"fixture_strike", &"fixture_strike"])
	var wolf := duel.foes[0]
	assert_true(duel.play(0))
	assert_eq(wolf.health, 6, "a strike of 6 at the only foe")
	assert_eq(duel.energy, 2)
	assert_eq(duel.discard_pile.size(), 1)
	assert_eq(duel.hand.size(), 4)
	assert_true(duel.play(0))
	assert_true(duel.is_over, "the second strike fells the wolf of 12")
	assert_true(duel.won)
	assert_false(duel.play(0), "nothing plays once the duel is over")

func test_without_the_energy_a_card_waits() -> void:
	var duel := _duel_with([&"fixture_guard", &"fixture_guard", &"fixture_guard", &"fixture_guard", &"fixture_guard"])
	for _played: int in 3:
		assert_true(duel.play(0))
	assert_eq(duel.energy, 0)
	assert_false(duel.can_play(0))
	assert_false(duel.play(0))
	assert_eq(duel.hand.size(), 2)

func test_block_stops_damage_until_the_next_turn() -> void:
	var duel := _duel_with([&"fixture_guard", &"fixture_guard", &"fixture_guard", &"fixture_strike", &"fixture_strike"])
	assert_true(duel.play(0))
	assert_eq(duel.player.block, 5)
	assert_eq(duel.get_incoming_damage(), 0, "the guard stops the bite ahead")
	duel.end_turn()
	assert_eq(duel.player.health, 30, "the bite of 5 took the block of 5")
	assert_eq(duel.player.block, 0, "the block falls away as the turn begins")
	assert_eq(duel.foes[0].intent.id, &"fixture_brace", "the wolf bit and braces next")
	assert_eq(duel.turn, 2)

func test_a_foe_block_takes_the_hit_first() -> void:
	var duel := _duel_with([&"fixture_strike", &"fixture_strike", &"fixture_strike", &"fixture_strike", &"fixture_strike"])
	duel.end_turn()
	assert_eq(duel.player.health, 25, "the bite took 5")
	duel.end_turn()
	assert_eq(duel.foes[0].block, 6, "the wolf braced")
	assert_true(duel.play(0))
	assert_eq(duel.foes[0].block, 0)
	assert_eq(duel.foes[0].health, 12, "the strike of 6 took the block of 6")

func test_a_cleave_hits_every_foe_and_a_flurry_hits_three_times() -> void:
	var duel := _duel_with([&"fixture_cleave", &"fixture_flurry", &"fixture_strike", &"fixture_strike", &"fixture_strike"], [&"fixture_wolf", &"fixture_brute"])
	assert_true(duel.play(0))
	assert_eq(duel.foes[0].health, 8)
	assert_eq(duel.foes[1].health, 26)
	assert_true(duel.play(0, 1))
	assert_eq(duel.foes[1].health, 20, "three hits of 2")
	assert_true(duel.play(0, 0))
	assert_eq(duel.foes[0].health, 2, "the strike went where the player aimed")

func test_hits_stop_at_a_fallen_foe_and_a_card_aimed_at_one_finds_the_next() -> void:
	var duel := _duel_with([&"fixture_flurry", &"fixture_strike", &"fixture_strike", &"fixture_strike", &"fixture_strike"], [&"fixture_salamander", &"fixture_wolf"])
	duel.foes[0].health = 3
	assert_true(duel.play(0, 0))
	assert_true(duel.foes[0].is_down())
	assert_eq(_events.count("defeated fixture_salamander"), 1, "felled once")
	var played: Array = []
	duel.card_played.connect(func(card: CardData, hits: Array[Dictionary]) -> void: played.append([card, hits]))
	assert_true(duel.play(0, 0), "a card aimed at a fallen foe")
	assert_eq(duel.foes[1].health, 6, "goes at the next standing")
	assert_eq(played[0][1][0]["fighter"], duel.foes[1])

func test_draw_energy_heal_and_single_use() -> void:
	var duel := _duel_with([&"fixture_focus", &"fixture_surge", &"fixture_mend", &"fixture_strike", &"fixture_guard", &"fixture_strike", &"fixture_strike"])
	duel.player.health = 20
	assert_true(duel.play(duel.hand.find(CardData.find(&"fixture_focus"))))
	assert_eq(duel.hand.size(), 6, "five less the focus, and two drawn")
	assert_eq(duel.spent.size(), 1, "the focus left the duel")
	assert_true(duel.discard_pile.is_empty())
	assert_true(duel.play(duel.hand.find(CardData.find(&"fixture_surge"))))
	assert_eq(duel.energy, 5)
	assert_true(duel.play(duel.hand.find(CardData.find(&"fixture_mend"))))
	assert_eq(duel.player.health, 24)
	duel.player.health = 29
	duel.discard_pile.clear()
	duel.hand.append(CardData.find(&"fixture_mend"))
	assert_true(duel.play(duel.hand.size() - 1))
	assert_eq(duel.player.health, 30, "never above the most")

func test_the_discard_pile_shuffles_back_once_the_draw_pile_runs_out() -> void:
	var duel := _duel_with([&"fixture_guard", &"fixture_guard", &"fixture_guard", &"fixture_guard", &"fixture_guard", &"fixture_strike", &"fixture_strike"])
	assert_eq(duel.draw_pile.size(), 2)
	duel.end_turn()
	assert_eq(_events.count("reshuffled"), 1, "two left to draw, then the five discarded shuffled in")
	assert_eq(duel.hand.size(), 5)
	assert_eq(duel.draw_pile.size() + duel.discard_pile.size(), 2)

func test_a_full_hand_sends_a_drawn_card_to_the_discard_pile() -> void:
	var deck: Array[StringName] = []
	for _index: int in 12:
		deck.append(&"fixture_focus")
	var duel := _duel_with(deck)
	for _index: int in 5:
		duel.hand.append(CardData.find(&"fixture_guard"))
	assert_true(duel.play(0), "a focus from a hand of ten draws two")
	assert_eq(duel.hand.size(), CardDuelData.MAX_HAND)
	assert_eq(duel.discard_pile.size(), 1, "the second card drawn found the hand full")
	assert_eq(_events.count("drawn fixture_focus discarded"), 1)

func test_a_burn_ticks_at_the_start_of_each_of_the_foes_turns() -> void:
	var duel := _duel_with([&"fixture_ember", &"fixture_ember", &"fixture_guard", &"fixture_guard", &"fixture_guard"], [&"fixture_brute", &"fixture_salamander"])
	duel.player.max_health = 100
	duel.player.health = 100
	assert_true(duel.play(0, 0))
	assert_eq(duel.foes[0].health, 27)
	assert_eq(duel.foes[0].afflictions, {&"fixture_burn": 3} as Dictionary[StringName, int])
	assert_true(duel.play(0, 1))
	assert_true(duel.foes[1].afflictions.is_empty(), "the salamander never burns")
	duel.end_turn()
	assert_eq(duel.foes[0].health, 25, "the burn took 2 as the brute's turn began")
	assert_eq(_events.count("ailed fixture_brute 2"), 1)
	duel.end_turn()
	duel.end_turn()
	assert_eq(duel.foes[0].health, 21, "three turns of 2")
	assert_true(duel.foes[0].afflictions.is_empty())
	duel.end_turn()
	assert_eq(duel.foes[0].health, 21, "and no more")

func test_a_burn_that_fells_a_foe_skips_its_move() -> void:
	var duel := _duel_with([&"fixture_ember", &"fixture_guard", &"fixture_guard", &"fixture_guard", &"fixture_guard"])
	duel.foes[0].health = 5
	assert_true(duel.play(0))
	assert_eq(duel.foes[0].health, 2)
	duel.end_turn()
	assert_true(duel.is_over)
	assert_true(duel.won)
	assert_eq(duel.player.health, 30, "the wolf fell before it could bite")

func test_the_player_falls_and_the_duel_is_lost() -> void:
	var duel := _duel_with([&"fixture_guard", &"fixture_guard", &"fixture_guard", &"fixture_guard", &"fixture_guard"], [&"fixture_brute", &"fixture_wolf"])
	duel.player.health = 8
	duel.end_turn()
	assert_true(duel.is_over)
	assert_false(duel.won)
	assert_eq(duel.player.health, 0)
	assert_eq(_events.count("ended lost"), 1)
	assert_eq(duel.turn, 1, "no turn begins after the end")

func test_a_listener_acts_only_once_what_it_hears_has_resolved() -> void:
	var duel := CardDuel.new(CardDuelData.find(&"fixture_wolf_duel"), CardsFixture.stream())
	var tried: Array[bool] = []
	duel.card_drawn.connect(func(_card: CardData, _kept: bool) -> void:
		tried.append(duel.can_play(0) or duel.play(0))
		duel.end_turn())
	duel.foe_moved.connect(func(_foe: DuelFighter, _move: CardData, _hits: Array[Dictionary]) -> void: duel.end_turn())
	duel.start()
	assert_eq(tried, [false, false, false, false, false], "no card plays while the opening hand is drawn")
	assert_eq(duel.turn, 1, "and no turn ends")
	assert_eq(duel.hand.size(), 5)
	duel.card_drawn.disconnect(duel.card_drawn.get_connections()[0]["callable"])
	duel.end_turn()
	assert_eq(duel.turn, 2, "a foe's move ends no turn of the player's")
	var played: Array[bool] = []
	duel.turn_started.connect(func(_turn: int) -> void: played.append(duel.play(0)))
	duel.end_turn()
	assert_eq(played, [true], "the turn begun, its hand plays")
	# The listeners hold the duel that holds them: let it go.
	for heard: Signal in [duel.card_drawn, duel.foe_moved, duel.turn_started]:
		for connection: Dictionary in heard.get_connections():
			heard.disconnect(connection["callable"])

func test_the_same_stream_and_plays_go_the_same_way() -> void:
	var first := _play_out(CardsFixture.stream("same"))
	var second := _play_out(CardsFixture.stream("same"))
	assert_eq(first, second)
	assert_ne(first, _play_out(CardsFixture.stream("other")), "another stream shuffles another way")

func test_the_problems_of_cards_foes_and_duels() -> void:
	var registry := _registry
	assert_eq(CardData.find(&"fixture_strike").find_problems(registry), PackedStringArray())
	var idle := CardsFixture.card(&"fixture_idle", 1)
	assert_eq(idle.find_problems(registry), PackedStringArray(["does nothing: no damage, block, heal, draw or energy"]))
	var wild := CardsFixture.card(&"fixture_wild", 1, 3, 0, CardData.Aim.SELF)
	wild.affliction_id = &"fixture_frost"
	assert_eq(wild.find_problems(registry), PackedStringArray(["does 3 damage but aims at no foe", "lays unknown affliction 'fixture_frost'"]))
	var greedy := CardsFixture.foe(&"fixture_greedy", 5, [&"fixture_focus", &"fixture_howl"])
	assert_eq(greedy.find_problems(registry), PackedStringArray(["plays card 'fixture_focus', whose draw and energy a foe has no use for", "plays unknown card 'fixture_howl'"]))
	var crowded := CardsFixture.duel(&"fixture_crowded", [], [&"fixture_wolf", &"fixture_wolf", &"fixture_wolf", &"fixture_wolf", &"fixture_bear"])
	assert_eq(crowded.find_problems(registry), PackedStringArray(["has an empty deck", "has 5 foes, more than the 4 a duel holds", "references unknown foe 'fixture_bear'"]))

# The wolf's duel, started with its own deck on the fixture stream.
func _duel() -> CardDuel:
	var duel := CardDuel.new(CardDuelData.find(&"fixture_wolf_duel"), CardsFixture.stream())
	_listen(duel)
	duel.start()
	return duel

# A duel of `foe_ids` whose first hand is the first five of `deck`, drawn in
# its order: the deck's own shuffle undone.
func _duel_with(deck: Array[StringName], foe_ids: Array[StringName] = [&"fixture_wolf"]) -> CardDuel:
	var duel := CardDuel.new(CardsFixture.duel(&"fixture_duel", deck, foe_ids), CardsFixture.stream())
	_listen(duel)
	duel.start()
	var cards: Array[CardData] = []
	for card_id: StringName in deck:
		cards.append(CardData.find(card_id))
	duel.hand = cards.slice(0, mini(5, cards.size()))
	duel.draw_pile = cards.slice(mini(5, cards.size()))
	duel.draw_pile.reverse()
	return duel

func _listen(duel: CardDuel) -> void:
	duel.card_drawn.connect(func(card: CardData, kept: bool) -> void: _events.append("drawn %s%s" % [card.id, "" if kept else " discarded"]))
	duel.reshuffled.connect(func() -> void: _events.append("reshuffled"))
	duel.fighter_ailed.connect(func(fighter: DuelFighter, _affliction: AfflictionData, amount: int) -> void: _events.append("ailed %s %d" % [fighter.data.id if fighter.data != null else &"player", amount]))
	duel.fighter_defeated.connect(func(fighter: DuelFighter) -> void: _events.append("defeated %s" % (fighter.data.id if fighter.data != null else &"player")))
	duel.ended.connect(func(won: bool) -> void: _events.append("ended %s" % ("won" if won else "lost")))

# Plays the wolf's duel on `random`, the first card it can each turn, and
# tells the hands it drew and how it ended.
func _play_out(random: GameRandomStream) -> Array:
	var duel := CardDuel.new(CardDuelData.find(&"fixture_wolf_duel"), random)
	var told: Array = []
	duel.start()
	while not duel.is_over and duel.turn < 20:
		told.append(duel.hand.map(func(card: CardData) -> StringName: return card.id))
		while duel.can_play(0):
			duel.play(0)
		duel.end_turn()
	told.append([duel.won, duel.player.health, duel.turn])
	return told
