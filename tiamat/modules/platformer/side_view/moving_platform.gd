class_name MovingPlatform
extends AnimatableBody2D

## A platform that moves from where it stands through its `points` (offsets
## from there) at `speed` pixels a second, waiting `wait_seconds` at each, and
## back the same way, or round to the start (`round_trip`). What stands on it
## rides along, as Godot's moving bodies carry what stands on them
## (`sync_to_physics`). Where it is follows the time it has moved, so the
## same time always finds it at the same place (`position_at()`).
##
## Its shape and its look are the game's: a `CollisionShape2D`, one-way when
## the player jumps up through it, and a drawing.

## The places the platform moves through, as offsets from where it stands.
@export var points: PackedVector2Array = PackedVector2Array([Vector2(64, 0)])
## How fast it moves, in pixels a second.
@export var speed := 40.0
## How long it waits at each place.
@export var wait_seconds := 0.5
## Whether it goes from its last place straight back to where it started,
## rather than back through its places.
@export var round_trip := false

var _origin := Vector2.ZERO
var _seconds := 0.0

func _ready() -> void:
	sync_to_physics = true
	_origin = position

func _physics_process(delta: float) -> void:
	_seconds += delta
	position = position_at(_seconds)

## Where the platform stands `seconds` after it started moving, in its
## parent's space.
func position_at(seconds: float) -> Vector2:
	var stops := _stops()
	if stops.size() < 2 or speed <= 0.0:
		return _origin
	var cycle := 0.0
	for index: int in stops.size():
		cycle += stops[index].distance_to(stops[(index + 1) % stops.size()]) / speed + maxf(wait_seconds, 0.0)
	var left := fposmod(seconds, cycle) if cycle > 0.0 else 0.0
	for index: int in stops.size():
		var from := stops[index]
		var to := stops[(index + 1) % stops.size()]
		var travel := from.distance_to(to) / speed
		if left < travel:
			return _origin + from.lerp(to, left / travel)
		left -= travel
		if left < maxf(wait_seconds, 0.0):
			return _origin + to
		left -= maxf(wait_seconds, 0.0)
	return _origin

# The offsets the platform stops at in one cycle, from the start: out through
# its points and back through them, or round to the start.
func _stops() -> PackedVector2Array:
	var stops := PackedVector2Array([Vector2.ZERO])
	stops.append_array(points)
	if not round_trip:
		for index: int in range(points.size() - 2, -1, -1):
			stops.append(points[index])
	return stops
