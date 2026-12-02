class_name CreatureLoot
extends RefCounted

## What a creature (`HostileCreature`) drops as it falls: its kind's
## `EnemyData.drop_item_id`, as many as `get_quantity()` says, into the
## player's bag, and what the bag cannot hold waiting where it fell (its
## `drop`, which saves with it). One another called to its side drops nothing
## (`HostileCreature.spoils`).

var _creature: HostileCreature

func _init(creature: HostileCreature) -> void:
	_creature = creature

## How many of its drop it leaves now: `EnemyData.drop_quantity` (and an
## elite form's `extra_drops`) changed by the loot stat
## (`PlayerHurtbox.LOOT_STAT`), its fraction rounded by chance (a stream of the
## creature and the minute it fell).
func get_quantity() -> int:
	var elite := _creature.elite
	var quantity := GameStats.apply(PlayerHurtbox.LOOT_STAT, _creature.data.drop_quantity + (elite.extra_drops if elite != null else 0))
	var rolls := GameRandom.stream("loot:%s:%d" % [_creature.get_path(), WorldClock.get_absolute_minute()])
	return rolls.round_by_chance(quantity)

## Gives the player its drop. A hit can come from a physics callback, where no
## area may enter the world: what their bag cannot hold lands once the
## frame's queries are done.
func give() -> void:
	var data := _creature.data
	if data.drop_item_id == &"" or data.drop_quantity <= 0:
		return
	_creature.drop.give(ItemData.find(data.drop_item_id), get_quantity())
	show.call_deferred()

## Lays what waits of its drop where it fell, if any.
func show() -> void:
	if _creature.data != null and _creature.drop.quantity > 0:
		_creature.drop.show(_creature, ItemData.find(_creature.data.drop_item_id))
