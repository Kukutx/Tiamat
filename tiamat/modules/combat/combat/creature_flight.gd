class_name CreatureFlight
extends RefCounted

## A creature's flight from the player (`HostileCreature`): hurt to its kind's
## `EnemyData.flee_below` share of its full health, and not raging
## (`CreatureRage`), it runs straight away from them, striking no more, until
## it falls or comes back whole. One that gets no farther away for
## `CORNERED_AFTER` seconds, backed against a wall or into a corner, is
## cornered: it turns on them and strikes as they come in reach, until a step
## takes it away again. Its health says whether it flees, so nothing of it is
## saved.

## How long it runs and gets no farther away before it is cornered, in
## seconds.
const CORNERED_AFTER := 0.5
## The share of its speed it must get away by to be getting away.
const HEADWAY := 0.25

var _creature: HostileCreature
# How long it has run and got no farther away.
var _stuck := 0.0

func _init(creature: HostileCreature) -> void:
	_creature = creature

## Whether it runs from the player now. One that does not is not cornered
## either.
func is_fleeing() -> bool:
	var data := _creature.data
	var fleeing := data != null and data.flee_below > 0.0 and not _creature.is_defeated \
		and not _creature.rage.is_raging() and _creature.health.get_fraction() <= data.flee_below
	if not fleeing:
		_stuck = 0.0
	return fleeing

## Forgets that it was cornered, as its health is set anew
## (`CreatureSave.load_data()`), so a flight after it starts uncornered.
func calm() -> void:
	_stuck = 0.0

## Whether it is cornered: it flees and got no farther away for
## `CORNERED_AFTER` seconds.
func is_cornered() -> bool:
	return is_fleeing() and _stuck >= CORNERED_AFTER

## After its step of `delta` seconds `away` from the player at `speed`, whether
## it is cornered: a step that got it away by its `HEADWAY` share of that speed
## is not.
func is_cornered_after(delta: float, away: Vector2, speed: float) -> bool:
	if _creature.get_real_velocity().dot(away.normalized()) >= speed * HEADWAY:
		_stuck = 0.0
	else:
		_stuck += delta
	return is_cornered()
