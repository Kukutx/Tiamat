extends GutTest

## The duels of the duel ring, played many times by the cards module's plain
## player (`CardDuelPlanner`) at each foe strength: Raiders at the Gate is
## won most times, the Warlord's Challenge, which only a win at the gate
## opens, about as often as not at Standard and seldom on Strong, so the
## player's own play matters; and each duel's stars ask for health a careful
## player keeps.

const RUNS := 100

func test_the_gate_is_won_most_times_and_the_warlord_about_half() -> void:
	var gate := _wins(&"camp_gate", 1.0)
	var warlord := _wins(&"warlord", 1.0)
	gut.p("Plain play wins the gate %d and the warlord %d of %d at Standard; %d and %d when Weak, %d and %d when Strong." % [
		gate, warlord, RUNS, _wins(&"camp_gate", 0.75), _wins(&"warlord", 0.75), _wins(&"camp_gate", 1.5), _wins(&"warlord", 1.5)])
	assert_gte(gate, 90, "the first duel is won most times")
	assert_between(warlord, 35, 75, "the warlord about as often as not")
	assert_lt(_wins(&"warlord", 1.5), 10, "a strong warlord seldom falls")
	assert_gt(_wins(&"warlord", 0.75), warlord, "a weak one is easier")

func test_the_warlord_waits_for_a_win_at_the_gate() -> void:
	var definition := MiniGameDefinition.find(&"warlord_duel")
	assert_eq(definition.condition, "MINIGAME_WON gate_duel")
	assert_eq(MiniGameDefinition.find(&"gate_duel").condition, "")

# How many of `RUNS` duels of `duel_id` the plain player wins with the foes at
# `foe_health` of their health.
func _wins(duel_id: StringName, foe_health: float) -> int:
	var wins := 0
	for run: int in RUNS:
		var duel := CardDuel.new(CardDuelData.find(duel_id), GameRandomStream.new(("balance:%s:%d" % [duel_id, run]).sha256_buffer()), [], foe_health)
		duel.start()
		if CardDuelPlanner.play_out(duel):
			wins += 1
	return wins
