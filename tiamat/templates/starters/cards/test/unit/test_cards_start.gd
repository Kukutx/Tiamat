extends GutTest

## What the cards starter gives a new game: a duel ring at the lookout that
## plays a card duel of a starter deck against two bandits, which the cards
## module's plain player (`CardDuelPlanner`) wins nearly every time. Extend
## these with the game's own tests.

const DUEL_MINIGAME := &"duel"
const BANDITS := &"bandits"
## The duels the plain player plays to tell how often it wins.
const RUNS := 40
## The fewest of them it wins: nine in ten.
const MOST_WINS := 36

func test_the_duel_ring_at_the_lookout_plays_the_duel() -> void:
	var lookout := (load("res://game/world/lookout.tscn") as PackedScene).instantiate()
	add_child_autofree(lookout)
	var ring := lookout.get_node("DuelRing") as MiniGameStation
	assert_eq(ring.minigame_id, DUEL_MINIGAME, "the duel ring plays the duel")
	var duel := MiniGameDefinition.find(DUEL_MINIGAME)
	assert_not_null(duel, "a minigame of the game's content")
	assert_eq(StringName(str(duel.settings.get("duel", ""))), BANDITS, "against the bandits")
	assert_eq(CardDuelData.find(BANDITS).find_problems(ContentDB), PackedStringArray(), "whose deck and foes hold")

func test_the_duel_deals_the_deck_against_two_bandits() -> void:
	var duel := CardDuel.new(CardDuelData.find(BANDITS), GameRandomStream.new("starter".sha256_buffer()))
	duel.start()
	assert_eq(duel.foes.map(func(foe: DuelFighter) -> StringName: return foe.data.id), [&"bandit", &"bandit"])
	assert_eq(duel.hand.size(), 5, "a hand of five")
	assert_eq(duel.hand.size() + duel.draw_pile.size(), 10, "from a deck of ten")
	assert_eq(duel.energy, 3)

func test_the_plain_player_wins_the_duel_nearly_every_time() -> void:
	var wins := 0
	var health_left := 0
	for run: int in RUNS:
		var duel := CardDuel.new(CardDuelData.find(BANDITS), GameRandomStream.new(("starter:%d" % run).sha256_buffer()))
		duel.start()
		if CardDuelPlanner.play_out(duel):
			wins += 1
			health_left += duel.player.health
	gut.p("Plain play wins the duel %d of %d, with %.1f health left on average." % [wins, RUNS, float(health_left) / maxi(wins, 1)])
	assert_gte(wins, MOST_WINS, "a first duel teaches, it does not punish")
	var goals := MiniGameDefinition.find(DUEL_MINIGAME).score_goals
	assert_between(float(health_left) / maxi(wins, 1), float(goals[0]), float(goals[-1]), "its first star comes with a win, its last asks for care")
