class_name SideViewPatroller
extends CharacterBody2D

## A creature seen from the side that walks to and fro: it walks at `speed`
## the way it faces, falls under gravity, and turns at a wall and, unless
## `walks_off_edges`, at the edge of what it walks on, so it keeps to its
## ledge. A player seen from the side (`SideViewPlayer`) who comes down on it
## stomps it: it is defeated (`stomped`) and the player bounces off it
## (`SideViewPlayer.bounce()`), higher with jump held. A player it touches
## any other way is hurt (`hurt_player`) and, unless the game keeps
## `respawns_player` off to take health or a life instead, put back at their
## last checkpoint (`SideViewPlayer.respawn()`).
##
## Its shapes and its look are the game's: the `CollisionShape2D`s it stands
## on are also what touches the player, which it finds on `touch_mask`. Its
## `collision_layer` is one the player does not collide with (an enemy
## layer), so the player meets it rather than stands on it, and its
## `collision_mask` holds what it walks on.

## Emitted when a player stomps it, as it is defeated.
signal stomped(player: SideViewPlayer)
## Emitted when it touches a player any other way.
signal hurt_player(player: SideViewPlayer)

## How fast it walks, in pixels a second.
@export var speed := 30.0
## Whether it walks off the edge of what it walks on rather than turning there.
@export var walks_off_edges := false
## How it starts: facing left (-1) or right (1).
@export_enum("Left:-1", "Right:1") var start_direction := -1
## How hard gravity pulls it down, in pixels a second each second.
@export var gravity := 900.0
## How high a player bounces off it, in pixels, with jump held; a player who
## lets go bounces the jump's least (`SideViewPlayer.min_jump_height`).
@export var bounce_height := 36.0
## Whether a touch that is not a stomp puts the player back at their last
## checkpoint.
@export var respawns_player := true
## The physics layers of the players it touches.
@export_flags_2d_physics var touch_mask := 2

## How far below its feet the ground ahead may be for it to walk on.
const EDGE_PROBE := 4.0

var _direction := -1.0
# The shapes it stands on, whose front foot looks for the ground ahead.
var _shapes: Array[CollisionShape2D] = []
var _defeated := false
var _touch: Area2D

func _ready() -> void:
	_direction = -1.0 if start_direction < 0 else 1.0
	_touch = Area2D.new()
	_touch.name = "Touch"
	_touch.collision_layer = 0
	_touch.collision_mask = touch_mask
	_touch.monitorable = false
	for child: Node in get_children():
		var shape := child as CollisionShape2D
		if shape != null:
			var copy := CollisionShape2D.new()
			copy.shape = shape.shape
			copy.transform = shape.transform
			_touch.add_child(copy)
			if shape.shape != null:
				_shapes.append(shape)
	add_child(_touch)
	_touch.body_entered.connect(_on_body_entered)

## Which way it walks: -1 left, 1 right.
func get_direction() -> float:
	return _direction

## Whether a player stomped it.
func is_defeated() -> bool:
	return _defeated

## Defeats it: it stops, stops touching anything and leaves the level.
func defeat() -> void:
	if _defeated:
		return
	_defeated = true
	set_physics_process(false)
	collision_layer = 0
	collision_mask = 0
	_touch.set_deferred(&"monitoring", false)
	queue_free.call_deferred()

func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y += gravity * delta
	elif not walks_off_edges and _at_edge():
		_direction = -_direction
	velocity.x = _direction * speed
	move_and_slide()
	if is_on_wall() and signf(get_wall_normal().x) == -_direction:
		_direction = -_direction

# Whether its front stands at the edge of what it walks on: there is no ground
# just past its front foot.
func _at_edge() -> bool:
	var foot := _front_foot() + Vector2(_direction, 0.0)
	var query := PhysicsRayQueryParameters2D.create(foot + Vector2(0.0, -2.0), foot + Vector2(0.0, EDGE_PROBE), collision_mask, [get_rid()])
	return get_world_2d().direct_space_state.intersect_ray(query).is_empty()

# The lowest point of its shapes' front, as they stand in the world, turned
# and scaled with it.
func _front_foot() -> Vector2:
	var front := -INF
	var bottom := -INF
	for shape: CollisionShape2D in _shapes:
		var rect := shape.shape.get_rect()
		for corner: Vector2 in [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]:
			var point := shape.global_transform * corner
			front = maxf(front, point.x * _direction)
			bottom = maxf(bottom, point.y)
	if is_inf(front):
		return global_position
	return Vector2(front * _direction, bottom)

func _on_body_entered(body: Node2D) -> void:
	var player := body as SideViewPlayer
	if player == null or _defeated:
		return
	if _is_stomp(player):
		player.bounce(bounce_height, true)
		stomped.emit(player)
		defeat()
		return
	hurt_player.emit(player)
	if respawns_player:
		# A body moves out of a physics callback, not in it.
		player.respawn.call_deferred()

# Whether `player` comes down on it from above: falling, with their middle
# above its middle.
func _is_stomp(player: SideViewPlayer) -> bool:
	return player.velocity.y >= 0.0 and not player.is_on_floor() and player.global_position.y < global_position.y
