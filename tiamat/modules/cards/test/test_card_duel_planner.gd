extends GutTest

## The plain way to play a card duel (`CardDuelPlanner`): a card that fells
## a foe first, a guard while the foes' intents would hurt, free draws and
## energy, healing below half health, then the most damage for the energy; and
## whole duels played out, which a game's balance check counts wins of.

const ContentFixture := preload("res://tiamat/core/test/content_fixture.gd")
const CardsFixture := preload("res://tiamat/modules/cards/test/cards_fixture.gd")

func before_each() -> void:
	ContentFixture.use(self, CardsFixture.entries())

func test_a_card_that_fells_a_foe_comes_before_a_guard() -> void:
	var duel := _duel_with([&"fixture_guard", &"fixture_strike"], [&"fixture_brute", &"fixture_wolf"])
	duel.foes[1].health = 6
	assert_eq(CardDuelPlanner.next_play(duel), {"index": 1, "target": 1}, "the strike of 6 fells the wolf at 6")
	duel.foes[1].block = 1
	assert_eq(CardDuelPlanner.next_play(duel), {"index": 0, "target": -1}, "through a block of 1 it no longer does, and the bites are coming")

func test_it_guards_while_the_intents_would_hurt_and_then_attacks_the_weakest() -> void:
	var duel := _duel_with([&"fixture_strike", &"fixture_guard", &"fixture_strike"], [&"fixture_brute", &"fixture_wolf"])
	assert_eq(duel.get_incoming_damage(), 11, "a double bite of 3 and a bite of 5")
	assert_eq(CardDuelPlanner.next_play(duel), {"index": 1, "target": -1})
	duel.player.block = 11
	assert_eq(CardDuelPlanner.next_play(duel), {"index": 0, "target": 1}, "all blocked: a strike at the wolf, of less health")

func test_free_draws_come_first_and_healing_below_half_health() -> void:
	var duel := _duel_with([&"fixture_mend", &"fixture_strike", &"fixture_focus"])
	duel.player.block = 5
	assert_eq(CardDuelPlanner.next_play(duel), {"index": 2, "target": -1}, "the focus draws for nothing")
	duel.hand.remove_at(2)
	assert_eq(CardDuelPlanner.next_play(duel), {"index": 1, "target": 0}, "at full health the strike, not the mend")
	duel.player.health = 14
	assert_eq(CardDuelPlanner.next_play(duel), {"index": 0, "target": -1}, "below half the mend")

func test_a_cleave_is_worth_more_against_more_foes() -> void:
	var duel := _duel_with([&"fixture_strike", &"fixture_cleave"], [&"fixture_brute", &"fixture_brute"])
	duel.player.block = 20
	duel.foes[1].health = 29
	assert_eq(CardDuelPlanner.next_play(duel), {"index": 1, "target": 1}, "8 at two brutes beats 6 at one")
	var alone := _duel_with([&"fixture_strike", &"fixture_cleave"], [&"fixture_brute"])
	alone.player.block = 20
	assert_eq(CardDuelPlanner.next_play(alone), {"index": 0, "target": 0})

func test_it_ends_the_turn_once_nothing_plays() -> void:
	var duel := _duel_with([&"fixture_strike", &"fixture_guard"])
	duel.energy = 0
	assert_eq(CardDuelPlanner.next_play(duel), {})

func test_it_wins_the_wolf_duel_and_loses_to_three_brutes() -> void:
	var wins := 0
	for run: int in 10:
		var duel := CardDuel.new(CardDuelData.find(&"fixture_wolf_duel"), CardsFixture.stream("planner:%d" % run))
		duel.start()
		if CardDuelPlanner.play_out(duel):
			wins += 1
	assert_eq(wins, 10, "five strikes and five guards against a wolf of 12")
	var brutes := CardsFixture.duel(&"fixture_brutes", [&"fixture_strike", &"fixture_guard"], [&"fixture_brute", &"fixture_brute", &"fixture_brute"])
	var lost := CardDuel.new(brutes, CardsFixture.stream())
	lost.start()
	assert_false(CardDuelPlanner.play_out(lost))
	assert_true(lost.is_over)

func test_a_deck_of_free_draws_still_ends_its_turns() -> void:
	var surge := CardsFixture.card(&"fixture_loop", 0, 0, 0, CardData.Aim.SELF)
	surge.draw = 1
	ContentFixture.use(self, CardsFixture.entries() + [surge])
	var loops := CardsFixture.duel(&"fixture_loops", [&"fixture_loop", &"fixture_loop"], [&"fixture_wolf"])
	var duel := CardDuel.new(loops, CardsFixture.stream())
	duel.start()
	assert_false(CardDuelPlanner.play_out(duel, 3), "the wolf never falls")
	assert_eq(duel.turn, 4, "three turns played out")

# A duel of `foe_ids` whose hand is `cards`, in that order.
func _duel_with(cards: Array[StringName], foe_ids: Array[StringName] = [&"fixture_wolf"]) -> CardDuel:
	var duel := CardDuel.new(CardsFixture.duel(&"fixture_duel", cards, foe_ids), CardsFixture.stream())
	duel.start()
	duel.hand.clear()
	for card_id: StringName in cards:
		duel.hand.append(CardData.find(card_id))
	duel.draw_pile.clear()
	return duel
