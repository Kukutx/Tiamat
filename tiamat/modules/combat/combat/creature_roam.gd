class_name CreatureRoam
extends RefCounted

## Where an idle creature strolls (`EnemyData.wander_radius`): it rests
## between `rest_from` and `rest_to` seconds (`EnemyData.rest_from`), then
## walks to a spot within its `radius` of its `home` (a few pixels off it at
## least), at the speed it is given (`EnemyData.roam_pace`), and rests again
## once there. A spot it cannot reach (a wall in the way, the player's body) it
## gives up on, resting, after `PATIENCE` times as long as the walk should
## take. A creature a chase drew away walks back within its radius the same
## way. Its spots and rests come
## from its own stream (`GameRandomStream`), so a world plays the same from the
## same seed.

## How long it rests before each stroll, in seconds, unless it is told.
const REST_FROM := 1.0
const REST_TO := 3.0
## How many times as long as a stroll should take it walks before it gives
## the spot up.
const PATIENCE := 2.0
## How near the spot it counts as there, in pixels (at least one frame's step).
const ARRIVED := 2.0

## Where it strolls around.
var home: Vector2
## How far from `home` the spots lie, in pixels.
var radius: float
## The shortest and longest it rests before each stroll, in seconds.
var rest_from: float
var rest_to: float
var _rolls: GameRandomStream
var _spot := Vector2.ZERO
var _walk_left := 0.0
var _rest_left := 0.0

## Strolls within `within` pixels of `around`, its spots and rests drawn from
## `rolls`, resting between `shortest` and `longest` seconds; it rests first.
func _init(around: Vector2, within: float, rolls: GameRandomStream, shortest := REST_FROM, longest := REST_TO) -> void:
	home = around
	_spot = around
	radius = maxf(within, 0.0)
	rest_from = maxf(shortest, 0.0)
	rest_to = maxf(longest, rest_from)
	_rolls = rolls
	_rest_left = _rolls.randf_range(rest_from, rest_to)

## Which way it walks from `at` this frame, `delta` seconds long, strolling at
## `speed` pixels a second: toward its spot, or zero while it rests.
func step(at: Vector2, delta: float, speed: float) -> Vector2:
	if is_walking():
		_walk_left -= delta
		var way := _spot - at
		if _walk_left > 0.0 and way.length() > maxf(ARRIVED, speed * delta):
			return way
		_rest()
		return Vector2.ZERO
	_rest_left -= delta
	if _rest_left > 0.0 or speed <= 0.0:
		return Vector2.ZERO
	# Uniform over the disc, as many spots near its rim as near its middle,
	# but for the middle itself: a spot it stood at already would end its
	# stroll before it took a step, and it would rest twice over.
	var nearest := minf(ARRIVED * 2.0, radius)
	var reach := sqrt(lerpf(nearest * nearest, radius * radius, _rolls.randf()))
	_spot = home + Vector2.from_angle(_rolls.randf_range(0.0, TAU)) * reach
	var way := _spot - at
	if way.length() <= ARRIVED:
		_rest()
		return Vector2.ZERO
	_walk_left = way.length() / speed * PATIENCE
	return way

## Whether it is on its way to a spot, not resting.
func is_walking() -> bool:
	return _walk_left > 0.0

## The spot it walks to, or last walked to: its `home` before its first.
func get_spot() -> Vector2:
	return _spot

func _rest() -> void:
	_walk_left = 0.0
	_rest_left = _rolls.randf_range(rest_from, rest_to)
