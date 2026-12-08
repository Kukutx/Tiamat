class_name CardDuel
extends RefCounted

## A card duel (`CardDuelData`) as it is played: the player against one to
## four foes, in turns. On the player's turn their block falls away, their
## afflictions tick, their energy fills up again (`CardDuelData.energy`) and
## they draw a hand (`CardDuelData.hand_size`), shuffling their discard pile
## into the draw pile once that runs out; they play cards from it for their
## energy (`play()`), then end the turn (`end_turn()`), and the hand left goes
## to the discard pile. Then each foe still standing, left to right, loses its
## block, has its afflictions tick and plays its intent (`DuelFighter.intent`),
## and the next move it shows becomes its intent. The duel is won once every
## foe is down and lost once the player is.
##
## It is plain data, with no node or frame of its own: a view lets the player
## play and shows what the signals say happened. Every shuffle rolls on the
## stream it is given (`GameRandom.stream()`), so the same duel with the same
## stream and the same plays always goes the same way.

## The player's turn `turn` began, their hand drawn.
signal turn_started(turn: int)
## `card` came from the draw pile into the hand; `kept` is false when the
## hand was full and it went to the discard pile instead.
signal card_drawn(card: CardData, kept: bool)
## The discard pile was shuffled into the empty draw pile.
signal reshuffled
## The player played `card`; `hits` as `_hit()` tells them.
signal card_played(card: CardData, hits: Array[Dictionary])
## The hand left at the end of the player's turn went to the discard pile.
signal hand_discarded(cards: Array[CardData])
## `foe` played `move` on its turn; `hits` as `_hit()` tells them.
signal foe_moved(foe: DuelFighter, move: CardData, hits: Array[Dictionary])
## An affliction on `fighter` took `amount` of its health at the start of its
## turn.
signal fighter_ailed(fighter: DuelFighter, affliction: AfflictionData, amount: int)
signal fighter_defeated(fighter: DuelFighter)
signal ended(won: bool)

var data: CardDuelData
var player: DuelFighter
var foes: Array[DuelFighter] = []
var draw_pile: Array[CardData] = []
var hand: Array[CardData] = []
var discard_pile: Array[CardData] = []
## The single-use cards played, out of the duel.
var spent: Array[CardData] = []
## What the player has left this turn to play cards with.
var energy := 0
## The player's turns so far, the one under way among them.
var turn := 0
var is_over := false
var won := false

var _random: GameRandomStream
# While a play, the foes' turns or a turn's opening draw resolve, the player
# acts on none: a listener of a signal they emit waits for what it follows.
var _resolving := false

## A duel of `duel`, the player playing `deck` (card ids; empty: the duel's
## own), the foes starting with `foe_health` times their kinds' health, and
## every shuffle rolling on `random`. It starts with `start()`, so a view can
## listen first.
func _init(duel: CardDuelData, random: GameRandomStream, deck: Array[StringName] = [], foe_health := 1.0) -> void:
	data = duel
	_random = random
	player = DuelFighter.player(duel.player_health)
	for foe_id: StringName in duel.foe_ids:
		var foe := DuelFoeData.find(foe_id)
		if foe != null:
			foes.append(DuelFighter.foe(foe, foe_health))
	for card_id: StringName in (deck if not deck.is_empty() else duel.deck):
		var card := CardData.find(card_id)
		if card != null:
			draw_pile.append(card)

## Shuffles the deck and begins the player's first turn.
func start() -> void:
	_shuffle(draw_pile)
	if foes.is_empty():
		_end(true)
		return
	_begin_player_turn()

## Whether the player may play the card at `index` of their hand now: their
## turn, the duel on, nothing else resolving and the energy for it.
func can_play(index: int) -> bool:
	return not is_over and not _resolving and index >= 0 and index < hand.size() and hand[index].cost <= energy

## The foes the player may aim at, those still standing.
func get_targets() -> Array[DuelFighter]:
	var standing: Array[DuelFighter] = []
	for foe: DuelFighter in foes:
		if not foe.is_down():
			standing.append(foe)
	return standing

## Plays the card at `index` of the hand, at the foe at `target` of `foes`
## when it needs one (`CardData.needs_target()`; a foe down or none: the
## first standing). Whether it played it.
func play(index: int, target := -1) -> bool:
	if not can_play(index):
		return false
	_resolving = true
	var card: CardData = hand[index]
	hand.remove_at(index)
	energy -= card.cost
	var aimed: Array[DuelFighter] = []
	if card.damage > 0:
		if card.aim == CardData.Aim.ALL_FOES:
			aimed = get_targets()
		elif card.aim == CardData.Aim.FOE:
			aimed = get_targets().slice(0, 1)
			if target >= 0 and target < foes.size() and not foes[target].is_down():
				aimed = [foes[target]]
	var hits := _hit(card, player, aimed)
	if card.single_use:
		spent.append(card)
	else:
		discard_pile.append(card)
	for _drawn: int in card.draw:
		_draw()
	energy += card.energy
	_resolving = false
	card_played.emit(card, hits)
	_check_end()
	return true

## Ends the player's turn: the hand goes to the discard pile, each foe takes
## its turn, and, the duel still on, the player's next begins.
func end_turn() -> void:
	if is_over or _resolving:
		return
	_resolving = true
	var left: Array[CardData] = hand.duplicate()
	discard_pile.append_array(hand)
	hand.clear()
	hand_discarded.emit(left)
	for foe: DuelFighter in foes:
		if is_over:
			break
		if foe.is_down():
			continue
		foe.block = 0
		if _tick(foe):
			continue
		var move := foe.take_move()
		if move != null:
			foe_moved.emit(foe, move, _hit(move, foe, [player]))
		_check_end()
	_resolving = false
	if not is_over:
		_begin_player_turn()

## Gives the duel up: it ends lost.
func forfeit() -> void:
	if not is_over:
		_end(false)

## What the duel would take from the player if every foe played its intent
## now, through the player's block: what the player sees coming.
func get_incoming_damage() -> int:
	var total := 0
	for foe: DuelFighter in foes:
		if not foe.is_down() and foe.intent != null:
			total += foe.intent.get_total_damage()
	return maxi(total - player.block, 0)

func _begin_player_turn() -> void:
	turn += 1
	player.block = 0
	_resolving = true
	if not _tick(player):
		energy = data.energy
		for _drawn: int in data.hand_size:
			_draw()
	_resolving = false
	if not is_over:
		turn_started.emit(turn)

# Plays `card` by `user` at `aimed`: its hits on each, then its block and
# healing for the user. For each fighter it reached, {"fighter": it,
# "taken": the health it took, "blocked": the block it took, "defeated":
# whether it fell}, and "affliction": the one it laid, when it laid one; then,
# for the user, "block": what it raised its block by and "healed": what it
# gave back, when either. A view tells a hit by these, not by how the fighter
# stands later.
func _hit(card: CardData, user: DuelFighter, aimed: Array[DuelFighter]) -> Array[Dictionary]:
	var hits: Array[Dictionary] = []
	var affliction := AfflictionData.find(card.affliction_id) if not card.affliction_id.is_empty() else null
	for fighter: DuelFighter in aimed:
		var told := {"fighter": fighter, "taken": 0, "blocked": 0}
		for _hit_number: int in card.hits:
			if fighter.is_down():
				break
			var hit := fighter.take_hit(card.damage)
			told["taken"] += hit["taken"]
			told["blocked"] += hit["blocked"]
		if fighter.afflict(affliction):
			told["affliction"] = affliction
		told["defeated"] = fighter.is_down()
		hits.append(told)
		if fighter.is_down():
			fighter_defeated.emit(fighter)
	var healed := user.heal(card.heal)
	user.block += card.block
	if card.block > 0 or healed > 0:
		hits.append({"fighter": user, "block": card.block, "healed": healed})
	return hits

# Has the afflictions on `fighter` tick at the start of its turn; whether that
# ended the duel or felled it.
func _tick(fighter: DuelFighter) -> bool:
	for tick: Dictionary in fighter.tick_afflictions():
		fighter_ailed.emit(fighter, tick["affliction"], tick["amount"])
	if not fighter.is_down():
		return false
	fighter_defeated.emit(fighter)
	_check_end()
	return true

func _draw() -> void:
	if draw_pile.is_empty():
		if discard_pile.is_empty():
			return
		draw_pile = discard_pile.duplicate()
		discard_pile.clear()
		_shuffle(draw_pile)
		reshuffled.emit()
	var card: CardData = draw_pile.pop_back()
	var kept := hand.size() < CardDuelData.MAX_HAND
	if kept:
		hand.append(card)
	else:
		discard_pile.append(card)
	card_drawn.emit(card, kept)

# Fisher-Yates on the duel's stream.
func _shuffle(cards: Array[CardData]) -> void:
	for index: int in range(cards.size() - 1, 0, -1):
		var other := _random.randi_range(0, index)
		var card := cards[index]
		cards[index] = cards[other]
		cards[other] = card

func _check_end() -> void:
	if is_over:
		return
	if player.is_down():
		_end(false)
	elif get_targets().is_empty():
		_end(true)

func _end(win: bool) -> void:
	is_over = true
	won = win
	ended.emit(win)
