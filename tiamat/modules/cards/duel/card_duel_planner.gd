class_name CardDuelPlanner
extends RefCounted

## A plain way to play a card duel (`CardDuel`), one card at a time: what a
## game's balance check plays many duels with to tell how hard one is, and
## what may play a duel for a player who leaves it to the game. It never looks
## at the draw pile. Each card it picks is the first that applies of:
##
## - one that fells a foe outright, at the foe with the least health and
##   block (what a blow must get through) it fells;
## - while the foes' intents would still take health through the player's
##   block (`CardDuel.get_incoming_damage()`), the one that blocks the most;
## - one that costs nothing and draws or gives energy;
## - below half health, the one that heals the most;
## - the one that does the most damage for its energy, at every foe or, aimed
##   at one, at the foe with the least health and block.
##
## Once none applies, it ends the turn.

## The most cards `play_out()` plays in one turn.
const PLAYS_A_TURN := 30

## The card it plays next in `duel`, as {"index": its place in the hand,
## "target": the foe it aims at in `CardDuel.foes`, -1 for none}; empty: it ends
## the turn.
static func next_play(duel: CardDuel) -> Dictionary:
	var playable: Array[int] = []
	for index: int in duel.hand.size():
		if duel.can_play(index):
			playable.append(index)
	if playable.is_empty():
		return {}
	var weakest := _weakest(duel)
	for index: int in playable:
		var card := duel.hand[index]
		if card.damage <= 0:
			continue
		for foe: DuelFighter in _by_health(duel):
			if card.get_total_damage() >= foe.health + foe.block:
				return {"index": index, "target": duel.foes.find(foe) if card.aim == CardData.Aim.FOE else -1}
	if duel.get_incoming_damage() > 0:
		var guard := _best(duel, playable, func(card: CardData) -> float: return card.block)
		if guard >= 0:
			return {"index": guard, "target": -1}
	for index: int in playable:
		var card := duel.hand[index]
		if card.cost == 0 and (card.draw > 0 or card.energy > 0):
			return {"index": index, "target": -1}
	if duel.player.health * 2 < duel.player.max_health:
		var mend := _best(duel, playable, func(card: CardData) -> float: return card.heal)
		if mend >= 0:
			return {"index": mend, "target": -1}
	var standing := duel.get_targets().size()
	var attack := _best(duel, playable, func(card: CardData) -> float:
		var total := card.get_total_damage() * (standing if card.aim == CardData.Aim.ALL_FOES else 1)
		return total / maxf(card.cost, 0.5))
	if attack >= 0:
		return {"index": attack, "target": duel.foes.find(weakest)}
	return {}

## Plays `duel` out, at most `turns` turns of the player's (a duel that drags
## on past them is left unfinished) and `PLAYS_A_TURN` cards a turn (a deck of
## free cards that draw each other plays on no longer). Whether the player won.
static func play_out(duel: CardDuel, turns := 50) -> bool:
	var played := 0
	while not duel.is_over and duel.turn <= turns:
		var play := next_play(duel) if played < PLAYS_A_TURN else {}
		if play.is_empty():
			duel.end_turn()
			played = 0
		else:
			duel.play(play["index"], play["target"])
			played += 1
	return duel.is_over and duel.won

# The playable card that `worth` rates highest, above 0; -1 when none is.
static func _best(duel: CardDuel, playable: Array[int], worth: Callable) -> int:
	var best := -1
	var best_worth := 0.0
	for index: int in playable:
		var value: float = worth.call(duel.hand[index])
		if value > best_worth:
			best = index
			best_worth = value
	return best

# The foes still standing, the least health and block first: block takes a
# blow before health does.
static func _by_health(duel: CardDuel) -> Array[DuelFighter]:
	var standing := duel.get_targets()
	standing.sort_custom(func(a: DuelFighter, b: DuelFighter) -> bool: return a.health + a.block < b.health + b.block)
	return standing

static func _weakest(duel: CardDuel) -> DuelFighter:
	var standing := _by_health(duel)
	return standing[0] if not standing.is_empty() else null
