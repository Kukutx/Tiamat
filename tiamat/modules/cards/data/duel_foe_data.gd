class_name DuelFoeData
extends ContentEntry

## A kind of foe the player meets in card duels (`CardDuelData.foe_ids`): a
## bandit, a wolf, a duellist. It has no hand: on each of its turns it plays
## its next move (`move_ids`, cards it plays for nothing), and the player sees
## that move a turn ahead, as its intent (`DuelFighter.intent`). Its damage
## reaches the player, its block, healing and afflictions its own.

const KIND := &"duel_foe"

## The name the player reads.
@export var display_name := ""
## What it shows; none: a disc of `color` with its name's initial.
@export var texture: Texture2D
@export var color := Color(0.6, 0.35, 0.3)
## Its health as the duel starts, and the most healing gives back.
@export_range(1, 9999) var max_health := 20
## The moves it plays, one a turn, in this order and then from the first
## again (`CardData`).
@export var move_ids: Array[StringName] = []
## The afflictions that never take hold of it (`AfflictionData`).
@export var immune_to: Array[StringName] = []

## The foe with `entry_id` in the running game's content, or null.
static func find(entry_id: StringName) -> DuelFoeData:
	return ContentRegistry.active.get_entry(KIND, entry_id) as DuelFoeData

## The running game's duel foes, sorted by id.
static func find_all() -> Array[DuelFoeData]:
	var result: Array[DuelFoeData] = []
	result.assign(ContentRegistry.active.get_entries(KIND))
	return result

## Its moves, in the order it plays them; unknown ids are left out.
func get_moves() -> Array[CardData]:
	var result: Array[CardData] = []
	for move_id: StringName in move_ids:
		var move := CardData.find(move_id)
		if move != null:
			result.append(move)
	return result

func find_problems(registry: ContentRegistry) -> PackedStringArray:
	var problems := PackedStringArray()
	if display_name.is_empty():
		problems.append("has no display name")
	if move_ids.is_empty():
		problems.append("has no move")
	for move_id: StringName in move_ids:
		if not registry.has_entry(CardData.KIND, move_id):
			problems.append("plays unknown card '%s'" % move_id)
			continue
		var move := registry.get_entry(CardData.KIND, move_id) as CardData
		if move.draw > 0 or move.energy > 0:
			problems.append("plays card '%s', whose draw and energy a foe has no use for" % move_id)
	for immune: StringName in immune_to:
		if not registry.has_entry(AfflictionData.KIND, immune):
			problems.append("is immune to unknown affliction '%s'" % immune)
	return problems
