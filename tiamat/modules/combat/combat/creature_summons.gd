class_name CreatureSummons
extends RefCounted

## How a creature whose kind summons (`EnemyData.summon_id`) calls others to
## its side while it chases the player: after each `summon_every` seconds of
## the chase it calls `summon_count` of that kind round it, never more than
## `summon_most` of those it called standing at once (a void monarch's
## slimes). Like a brood (`CreatureBrood.spawn()`) they go after the player at
## once and are not saved; they drop nothing and are worth no experience
## (`HostileCreature.spoils`), so no fight is farmed. A ring marks where each
## comes (`BurstRing`, `CombatSettings.defeat_burst_seconds`).

var _creature: HostileCreature
var _waited := 0.0
var _called: Array[WeakRef] = []

func _init(creature: HostileCreature) -> void:
	_creature = creature

## Counts `delta` seconds of the chase, then calls those it may; the creatures
## it called, if any.
func advance(delta: float) -> Array[HostileCreature]:
	var data := _creature.data
	var called: Array[HostileCreature] = []
	if data == null or data.summon_id == &"":
		return called
	_waited += delta
	if _waited < data.summon_every:
		return called
	_waited = 0.0
	var kind := EnemyData.find(data.summon_id)
	var room := data.summon_most - standing()
	if kind == null or room <= 0:
		return called
	var spread := (data.collision_size.length() + kind.collision_size.length()) * 0.5
	called = CreatureBrood.spawn(_creature, kind, mini(data.summon_count, room), "Summon", spread)
	var settings := CombatSettings.current()
	for one: HostileCreature in called:
		one.spoils = false
		_called.append(weakref(one))
		BurstRing.leave(one, kind.collision_size.length() * 0.5, kind.fallback_color, settings.defeat_burst_seconds, settings.defeat_burst_scale)
	return called

## How many of those it called stand now.
func standing() -> int:
	var alive: Array[WeakRef] = []
	for ref: WeakRef in _called:
		var one := ref.get_ref() as HostileCreature
		if one != null and not one.is_defeated:
			alive.append(ref)
	_called = alive
	return alive.size()
