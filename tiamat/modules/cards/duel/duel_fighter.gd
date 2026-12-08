class_name DuelFighter
extends RefCounted

## The player or a foe in a card duel (`CardDuel`), as the duel goes: its
## health, its block, the afflictions on it and, for a foe, the move it plays
## next (`intent`). A hit takes its block first and its health after
## (`take_hit()`); an affliction takes its health at the start of each of its
## turns (`tick_afflictions()`), through no block.

## The foe it is (`DuelFoeData`); null: the player.
var data: DuelFoeData
var max_health := 1
var health := 1
## The damage it stops before its health takes any, until its next turn.
var block := 0
## The afflictions on it (`AfflictionData` ids) and how many of its turns
## each takes health at the start of yet.
var afflictions: Dictionary[StringName, int] = {}
## A foe's move on its next turn, which the player sees ahead; null for the
## player.
var intent: CardData

var _moves: Array[CardData] = []
var _next_move := 0

## The player, at `most_health`, their most too.
static func player(most_health: int) -> DuelFighter:
	var fighter := DuelFighter.new()
	fighter.max_health = maxi(most_health, 1)
	fighter.health = fighter.max_health
	return fighter

## A foe of `kind`, its intent its first move, with `health_scale` times its
## kind's health (at least 1).
static func foe(kind: DuelFoeData, health_scale := 1.0) -> DuelFighter:
	var fighter := DuelFighter.new()
	fighter.data = kind
	fighter.max_health = maxi(roundi(kind.max_health * health_scale), 1)
	fighter.health = fighter.max_health
	fighter._moves = kind.get_moves()
	fighter.intent = fighter._moves[0] if not fighter._moves.is_empty() else null
	return fighter

func is_player() -> bool:
	return data == null

func is_down() -> bool:
	return health <= 0

## Takes `amount` off its block, then what is left off its health. What it
## took: {"blocked": the block it took, "taken": the health}.
func take_hit(amount: int) -> Dictionary:
	var blocked := mini(block, maxi(amount, 0))
	block -= blocked
	var taken := mini(health, maxi(amount, 0) - blocked)
	health -= taken
	return {"blocked": blocked, "taken": taken}

## Gives back up to `amount` of its health, never above its most; what it
## gave back.
func heal(amount: int) -> int:
	if is_down():
		return 0
	var given := mini(maxi(amount, 0), max_health - health)
	health += given
	return given

## Lays `affliction` on it for as many of its turns as the affliction ticks
## (`AfflictionData.get_ticks()`), as long again if it already holds it
## rather than twice; false when it is down, immune or the affliction never
## ticks.
func afflict(affliction: AfflictionData) -> bool:
	if affliction == null or is_down() or affliction.get_ticks() <= 0:
		return false
	if data != null and data.immune_to.has(affliction.id):
		return false
	afflictions[affliction.id] = affliction.get_ticks()
	return true

## Has each affliction on it take its health at the start of one of its
## turns, and lifts those whose last turn this was: for each that took any,
## {"affliction": the AfflictionData, "amount": the health it took}. An
## affliction the game no longer has is lifted.
func tick_afflictions() -> Array[Dictionary]:
	var ticks: Array[Dictionary] = []
	for affliction_id: StringName in afflictions.keys():
		var affliction := AfflictionData.find(affliction_id)
		var left := afflictions[affliction_id] - 1
		if left <= 0 or affliction == null:
			afflictions.erase(affliction_id)
		else:
			afflictions[affliction_id] = left
		if affliction == null or is_down():
			continue
		var taken := mini(health, affliction.tick_damage)
		health -= taken
		if taken > 0:
			ticks.append({"affliction": affliction, "amount": taken})
	return ticks

## A foe's move this turn, its intent, and the next one becomes its intent;
## null for the player or a foe with no move.
func take_move() -> CardData:
	if _moves.is_empty():
		return null
	var move := _moves[_next_move % _moves.size()]
	_next_move += 1
	intent = _moves[_next_move % _moves.size()]
	return move
