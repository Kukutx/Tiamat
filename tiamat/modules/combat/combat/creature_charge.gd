class_name CreatureCharge
extends RefCounted

## How a creature whose kind charges (`EnemyData.charge_speed`) strikes: as
## it winds up it eyes where the player stands (`aim()`), then rushes at that
## spot and on past it, as far as its `charge_reach` of its `attack_range`
## from where it set off, and strikes the player it runs into, once
## (`CreatureStrike.strike()`). Whatever it runs into stops it, the player
## too, struck or not; a step or a roll aside dodges it.

## The way it rushes, once it set off.
var direction := Vector2.ZERO

var _creature: HostileCreature
var _strikes: CreatureStrike
var _spot := Vector2.ZERO
var _left := 0.0

func _init(creature: HostileCreature, strikes: CreatureStrike) -> void:
	_creature = creature
	_strikes = strikes

## Eyes `spot`, where the player stands as it winds up: where it will rush.
func aim(spot: Vector2) -> void:
	_spot = spot

## Sets off toward the spot it eyed.
func begin() -> void:
	var data := _creature.data
	direction = (_spot - _creature.global_position).normalized()
	_left = data.attack_range * data.charge_reach if not direction.is_zero_approx() else 0.0

## Rushes on for `delta` seconds at `speed`, in pixels a second, striking
## `player` if it runs into them; false once the charge is over.
func run(delta: float, speed: float, player: Node2D) -> bool:
	if _left <= 0.0 or delta <= 0.0:
		return false
	var step := minf(speed * delta, _left)
	_left -= step
	_creature.velocity = direction * step / delta
	_creature.move_and_slide()
	if _creature.get_slide_collision_count() == 0:
		return _left > 0.0
	for index: int in _creature.get_slide_collision_count():
		if player != null and _creature.get_slide_collision(index).get_collider() == player:
			_strikes.strike(player, direction)
	_left = 0.0
	return false
