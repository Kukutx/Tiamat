class_name CardData
extends ContentEntry

## A card of a card duel (`CardDuel`): a strike, a guard, a second wind. The
## player plays it from their hand for its `cost` in energy, and a foe plays
## it as its move (`DuelFoeData.move_ids`), for nothing. It does each of its
## effects in turn: it takes `damage` of health `hits` times from the foe it
## aims at, or from every foe (`aim`), each hit first through their block;
## it raises its player's block by `block`, which stops that much damage
## until their next turn; it gives back `heal` of their health; it draws
## `draw` more cards and gives `energy` more energy (the player's alone); and
## it lays an affliction (`AfflictionData`) on the foes it hits and leaves
## standing. A played card goes to the discard pile, or out of the duel when
## it is `single_use`.

const KIND := &"card"

## What a card's damage reaches.
enum Aim {
	## The one foe its player picks.
	FOE,
	## Every foe still standing.
	ALL_FOES,
	## None: a card of guard, healing, drawing or energy.
	SELF,
}

## The name the player reads on the card.
@export var display_name := ""
## What the card shows above its text; none: its name on a face of `color`.
@export var texture: Texture2D
@export var color := Color(0.62, 0.56, 0.46)
## The energy its player spends to play it; a foe plays it for nothing.
@export_range(0, 9) var cost := 1
## What its damage reaches.
@export var aim := Aim.FOE
## The health each of its hits takes, through the block of what it hits; 0:
## it hits nothing.
@export_range(0, 999) var damage := 0
## How many times it hits.
@export_range(1, 9) var hits := 1
## How much it raises its player's block until their next turn.
@export_range(0, 999) var block := 0
## How much of its player's health it gives back, never above their most.
@export_range(0, 999) var heal := 0
## How many more cards it draws (the player's cards alone).
@export_range(0, 9) var draw := 0
## How much more energy it gives this turn (the player's cards alone).
@export_range(0, 9) var energy := 0
## What it lays on each foe it hits and leaves standing (`AfflictionData`):
## a burn that takes health at the start of each of their turns for as many
## turns as the affliction ticks (`AfflictionData.get_ticks()`); empty,
## nothing.
@export var affliction_id: StringName
## Whether it leaves the duel once played, rather than going to the discard
## pile to be drawn again.
@export var single_use := false

## The card with `entry_id` in the running game's content, or null.
static func find(entry_id: StringName) -> CardData:
	return ContentRegistry.active.get_entry(KIND, entry_id) as CardData

## The running game's cards, sorted by id.
static func find_all() -> Array[CardData]:
	var result: Array[CardData] = []
	result.assign(ContentRegistry.active.get_entries(KIND))
	return result

## Whether its damage needs a foe picked to play it.
func needs_target() -> bool:
	return damage > 0 and aim == Aim.FOE

## The health its hits take from a foe with no block, all told.
func get_total_damage() -> int:
	return damage * hits

func find_problems(registry: ContentRegistry) -> PackedStringArray:
	var problems := PackedStringArray()
	if display_name.is_empty():
		problems.append("has no display name")
	if damage == 0 and block == 0 and heal == 0 and draw == 0 and energy == 0:
		problems.append("does nothing: no damage, block, heal, draw or energy")
	if damage > 0 and aim == Aim.SELF:
		problems.append("does %d damage but aims at no foe" % damage)
	if damage == 0 and not affliction_id.is_empty():
		problems.append("lays affliction '%s' but hits nothing" % affliction_id)
	if not affliction_id.is_empty() and not registry.has_entry(AfflictionData.KIND, affliction_id):
		problems.append("lays unknown affliction '%s'" % affliction_id)
	return problems
