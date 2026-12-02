class_name CreatureCrowd
extends RefCounted

## How a creature (`HostileCreature`) keeps out of the other creatures' way,
## though their bodies pass through each other: within its kind's
## `EnemyData.spacing` of another's body it turns aside from it as it walks,
## and steps aside from it as it stands, the more the nearer, so a pack round
## the player spreads round them rather than piling into one, and a brood fans
## out as it comes. A kind with no spacing walks through and over the others,
## as a swarm does.

## How fast it steps aside where it stands, in its speed.
const ASIDE_PACE := 0.5
## The most creatures it keeps out of the way of at once, the nearest
## first found.
const MOST := 8
## How often it looks round for the creatures in its way, in physics frames,
## each on a frame of its own among its siblings: between looks it keeps to
## the way it last found, so a crowd costs a share of the looks.
const LOOK_EVERY := 4
## The turn between the ways creatures standing on one spot step out of it,
## each by its place among its siblings: the golden angle, so no two of a
## brood take the same way.
const SPLIT_TURN := 2.39996

var _creature: HostileCreature
var _query := PhysicsShapeQueryParameters2D.new()
var _reach := CircleShape2D.new()
# The way it was pushed at its last look, and the physics frame of its next.
var _away := Vector2.ZERO
var _next_look := -1

func _init(creature: HostileCreature) -> void:
	_creature = creature
	_query.shape = _reach
	_query.collide_with_areas = false
	_query.exclude = [creature.get_rid()]

## Which way and how hard it is pushed away from the creatures whose bodies
## stand within its spacing of its own, as it last looked (`LOOK_EVERY`):
## from each, 0 at the edge of that room to 1 where they stand on one spot;
## zero with none, or for a kind with no spacing.
func push() -> Vector2:
	var spacing := _creature.data.spacing
	if spacing <= 0.0 or not _creature.is_inside_tree():
		return Vector2.ZERO
	var frame := Engine.get_physics_frames()
	if _next_look < 0:
		_next_look = frame + _creature.get_index() % LOOK_EVERY
	if frame < _next_look:
		return _away
	_next_look = frame + LOOK_EVERY
	_away = _look(spacing)
	return _away

# Which way and how hard the creatures within its `spacing` push it now.
func _look(spacing: float) -> Vector2:
	var body := _creature.body_shape
	var radius := radius_of(_creature)
	_reach.radius = radius * spacing
	_query.transform = body.global_transform
	_query.collision_mask = _creature.collision_layer
	var away := Vector2.ZERO
	for hit: Dictionary in _creature.get_world_2d().direct_space_state.intersect_shape(_query, MOST):
		var other := hit["collider"] as HostileCreature
		if other == null or other.is_defeated or other.data == null:
			continue
		var gap := body.global_position - other.body_shape.global_position
		var room := (radius + radius_of(other)) * spacing
		var apart := gap.length()
		if apart >= room:
			continue
		var way := gap / apart if apart > 0.01 else Vector2.from_angle(SPLIT_TURN * _creature.get_index())
		away += way * (1.0 - apart / room)
	return away

## Half the longer side of `creature`'s body, in pixels.
static func radius_of(creature: HostileCreature) -> float:
	var box := creature.body_shape.shape as RectangleShape2D
	return maxf(box.size.x, box.size.y) * 0.5 if box != null else 0.0
