class_name CreatureRage
extends RefCounted

## A creature's fury as a fight turns against it (`HostileCreature`): at or
## below its kind's `EnemyData.enrage_below` share of its full health it
## rages until it falls or comes back whole, moving its `enrage_speed_scale`
## as fast, striking again after its `enrage_cooldown_scale` of its
## `attack_cooldown` (`CreatureStrike.get_cooldown()`) and drawn in its
## `enrage_tint`. As a hit sets it raging it bursts a ring in that tint
## (`BurstRing`, `CombatSettings.defeat_burst_seconds`) and
## `CombatEvents.enemy_enraged` lets the game roar; one that loads that hurt
## just rages. Its health says whether it rages, so nothing of it is saved.

var _creature: HostileCreature
var _raging := false

func _init(creature: HostileCreature) -> void:
	_creature = creature

## Whether it rages now.
func is_raging() -> bool:
	return _raging

## Rages or calms as its health says; with `announce`, as a hit sets it raging
## the ring bursts and the game is told. Whether that changed.
func update(announce := false) -> bool:
	var data := _creature.data
	var health := _creature.health
	var raging := data != null and data.enrage_below > 0.0 and not health.is_depleted() \
		and health.get_fraction() <= data.enrage_below
	if raging == _raging:
		return false
	_raging = raging
	if raging and announce:
		var settings := CombatSettings.current()
		_creature.leave_ring(data.enrage_tint, settings.defeat_burst_seconds, settings.defeat_burst_scale)
		CombatEvents.enemy_enraged.emit(data.id, _creature.global_position)
	return true

## How much of its speed it has for its rage: its kind's `enrage_speed_scale`
## while it rages, else all of it.
func get_speed_scale() -> float:
	return _creature.data.enrage_speed_scale if _raging else 1.0

## How much of its `attack_cooldown` it waits between strikes for its rage:
## its kind's `enrage_cooldown_scale` while it rages, else all of it.
func get_cooldown_scale() -> float:
	return _creature.data.enrage_cooldown_scale if _raging else 1.0

## What its rage tints it: its kind's `enrage_tint` while it rages, else
## nothing.
func get_tint() -> Color:
	return _creature.data.enrage_tint if _raging else Color.WHITE
