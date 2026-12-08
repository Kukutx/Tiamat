class_name CardDuelData
extends ContentEntry

## A card duel the player can fight (`CardDuel`): the deck they play, the
## foes they face and how a turn of theirs goes. A minigame definition names it
## in its settings ("duel"), and the caller's context may hand the player
## another deck ("deck": the card ids), one they built in play.

const KIND := &"card_duel"

## The most foes a duel holds.
const MAX_FOES := 4
## The most cards a hand holds; a card drawn past it goes to the discard pile.
const MAX_HAND := 10

## The name the player reads as the duel starts (the place, the foe).
@export var display_name := ""
## The cards the player's deck holds as the duel starts (`CardData`), a card
## as many times as it is listed.
@export var deck: Array[StringName] = []
## The foes the player faces, left to right (`DuelFoeData`), a foe as many
## times as it is listed.
@export var foe_ids: Array[StringName] = []
## The player's health as the duel starts, and the most healing gives back.
@export_range(1, 9999) var player_health := 40
## The energy the player has to play cards at the start of each of their
## turns.
@export_range(1, 9) var energy := 3
## How many cards the player draws at the start of each of their turns.
@export_range(1, 10) var hand_size := 5

## The duel with `entry_id` in the running game's content, or null.
static func find(entry_id: StringName) -> CardDuelData:
	return ContentRegistry.active.get_entry(KIND, entry_id) as CardDuelData

## The running game's card duels, sorted by id.
static func find_all() -> Array[CardDuelData]:
	var result: Array[CardDuelData] = []
	result.assign(ContentRegistry.active.get_entries(KIND))
	return result

## What is wrong with `cards` as a deck of a duel in `registry`: no card, or a
## card it lacks.
static func find_deck_problems(cards: Array[StringName], registry: ContentRegistry) -> PackedStringArray:
	var problems := PackedStringArray()
	if cards.is_empty():
		problems.append("has an empty deck")
	for card_id: StringName in cards:
		if not registry.has_entry(CardData.KIND, card_id):
			problems.append("deals unknown card '%s'" % card_id)
	return problems

func find_problems(registry: ContentRegistry) -> PackedStringArray:
	var problems := PackedStringArray()
	if display_name.is_empty():
		problems.append("has no display name")
	problems.append_array(find_deck_problems(deck, registry))
	if foe_ids.is_empty():
		problems.append("has no foe")
	if foe_ids.size() > MAX_FOES:
		problems.append("has %d foes, more than the %d a duel holds" % [foe_ids.size(), MAX_FOES])
	for foe_id: StringName in foe_ids:
		if not registry.has_entry(DuelFoeData.KIND, foe_id):
			problems.append("references unknown foe '%s'" % foe_id)
	return problems
