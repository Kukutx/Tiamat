class_name TopDownPlayer
extends CharacterBody2D

## A player seen from above, which a game's player extends. It walks with the
## core's move controls at `move_speed`, times the `MOVE_SPEED_STAT` stat
## (`GameStats`). It keeps the nodes it reaches with (`reach_nodes`, such as
## its `InteractionController`) `reach` in front of where it faces. It stands
## still while anything holds the controls (`InputLock`) or its
## `actor_visual` plays an action (combat's `PlayerHurtbox` plays `hurt` and
## `death` on it), and a `dash()` carries it for a moment. A game adds its own
## actions in `_unhandled_input`, checking `is_input_locked()` first. On a
## touchscreen it walks with the stick of `TouchControls`, as one of its
## `MOVER_GROUP`.
##
## A player that moves another way (seen from the side, under gravity) extends
## it and overrides `_walk()` and `_hold_still()`, the two steps of a physics
## frame that are not a dash; what reaches, hurts, dodges and shoots with a
## `TopDownPlayer` then works with it unchanged.

## Emitted when the player turns to face another way, not while it keeps
## walking the way it faces.
signal facing_changed(facing: Vector2)

## The stat that speeds the player up or slows them down.
const MOVE_SPEED_STAT := &"move_speed"

@export var move_speed := 110.0
## How far in front of the player its `reach_nodes` sit.
@export var reach := 16.0
## The nodes kept `reach` in front of the player: what it interacts, works or
## attacks with.
@export var reach_nodes: Array[NodePath] = []
## The player's animated look, if it has one.
@export var actor_visual: DirectionalActorVisual

## The way the player faces, a unit vector.
var facing := Vector2.DOWN

var _stagger_left := 0.0
var _dash := Vector2.ZERO
var _dash_left := 0.0

func _notification(what: int) -> void:
	# The touch stick shows while a player that walks is in the tree.
	if what == NOTIFICATION_ENTER_TREE:
		add_to_group(TouchControlsService.MOVER_GROUP)

func _physics_process(delta: float) -> void:
	if _stagger_left > 0.0:
		_stagger_left = maxf(_stagger_left - delta, 0.0)
		_dash_left = 0.0
		_hold_still(delta)
		return
	if _dash_left > 0.0:
		_dash_left = maxf(_dash_left - delta, 0.0)
		velocity = _dash
		move_and_slide()
		return
	if is_input_locked():
		_hold_still(delta)
		return
	_walk(delta, Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down"))

## Moves the player for `delta` seconds of a frame the controls lead, toward
## `direction` (the move controls, each axis from -1 to 1): seen from above,
## straight that way at `get_move_speed()`, facing it.
func _walk(_delta: float, direction: Vector2) -> void:
	velocity = direction * get_move_speed()
	move_and_slide()
	if direction.length_squared() > 0.01:
		face(direction)

## Keeps the player from walking for `delta` seconds of a frame, while a
## stagger holds them or something holds the controls: seen from above, it
## stands where it is.
func _hold_still(_delta: float) -> void:
	velocity = Vector2.ZERO

## How fast the player walks now: `move_speed` times the `MOVE_SPEED_STAT`
## stat.
func get_move_speed() -> float:
	return move_speed * GameStats.get_multiplier(MOVE_SPEED_STAT)

## Stops the player walking for `seconds`, while a hit's knockback carries
## them (combat's `PlayerHurtbox`). A longer stagger under way stays.
func stagger(seconds: float) -> void:
	_stagger_left = maxf(_stagger_left, seconds)

## Whether the player is staggered (`stagger()`) and does not walk.
func is_staggered() -> bool:
	return _stagger_left > 0.0

## Carries the player along `motion` (pixels a second) for `seconds`, facing
## it, whatever the controls say, as a dodge does (combat's `DodgeRoll`); walls
## still stop them, and a stagger cuts it short.
func dash(motion: Vector2, seconds: float) -> void:
	_dash = motion
	_dash_left = maxf(seconds, 0.0)
	face(motion)

## Whether a dash (`dash()`) still carries the player.
func is_dashing() -> bool:
	return _dash_left > 0.0

## Turns the player to face `direction`, and its reach with it.
func face(direction: Vector2) -> void:
	if direction.is_zero_approx():
		return
	var turned := not direction.normalized().is_equal_approx(facing)
	facing = direction.normalized()
	for path: NodePath in reach_nodes:
		var node := get_node_or_null(path) as Node2D
		if node != null:
			node.position = facing * reach
	if turned:
		facing_changed.emit(facing)

## Whether the player cannot act: something holds the controls (a menu, a
## dialogue, a minigame) or the player's own action is still playing.
func is_input_locked() -> bool:
	return InputLock.is_locked() or (actor_visual != null and actor_visual.is_action_playing())
