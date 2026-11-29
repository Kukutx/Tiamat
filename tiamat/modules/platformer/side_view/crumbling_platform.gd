class_name CrumblingPlatform
extends StaticBody2D

## A platform seen from the side that gives way under whoever stands on it: a
## body of `touch_mask` (the player) that comes to stand on it sets it
## shaking, `crumble_seconds` later it falls away (`crumbled`) and they fall
## with it unless they have moved on, and `return_seconds` after that it comes
## back (`restored`), once no one is where it stood. With `return_seconds` 0
## it stays gone until the level loads again.
##
## Its shapes and its look are the game's: the `CollisionShape2D`s it is made
## of, one-way or not, and the drawing (`look`) that shakes while it crumbles,
## drops out of sight as it falls away and stays hidden while it is gone.

## Emitted as it falls away.
signal crumbled
## Emitted as it comes back.
signal restored

## How long it shakes under whoever stands on it before it falls away.
@export var crumble_seconds := 0.5
## How long it stays gone before it comes back; 0 for never.
@export var return_seconds := 3.0
## The drawing of the platform: it shakes, then drops away and hides while
## the platform is gone.
@export var look: Node2D
## The physics layers of who sets it crumbling by standing on it.
@export_flags_2d_physics var touch_mask := 2

## How far its look shakes to either side, in pixels.
const SHAKE_PIXELS := 1.0
## How far above its shapes it finds who stands on them, in pixels.
const FEET_REACH := 2.0
## How long its look takes to drop out of sight, and how far it drops.
const DROP_SECONDS := 0.3
const DROP_PIXELS := 24.0

enum State { WHOLE, CRUMBLING, GONE }

var _state := State.WHOLE
var _left := 0.0
var _gone_for := 0.0
var _layer := 0
var _look_at := Vector2.ZERO
var _touch: Area2D

func _ready() -> void:
	_layer = collision_layer
	if look != null:
		_look_at = look.position
	_touch = Area2D.new()
	_touch.name = "Touch"
	_touch.collision_layer = 0
	_touch.collision_mask = touch_mask
	_touch.monitorable = false
	# Each shape twice: a little above it, to find who stands on it, and where
	# it is, so it does not come back into anyone.
	for child: Node in get_children():
		var shape := child as CollisionShape2D
		if shape != null:
			for lift: float in [FEET_REACH, 0.0]:
				var copy := CollisionShape2D.new()
				copy.shape = shape.shape
				copy.transform = shape.transform.translated(Vector2(0.0, -lift))
				copy.disabled = shape.disabled
				_touch.add_child(copy)
	add_child(_touch)

## Whether it is gone, crumbled and not yet back.
func is_gone() -> bool:
	return _state == State.GONE

## Whether it shakes, about to fall away.
func is_crumbling() -> bool:
	return _state == State.CRUMBLING

func _physics_process(delta: float) -> void:
	match _state:
		State.WHOLE:
			if _is_stood_on():
				_state = State.CRUMBLING
				_left = crumble_seconds
		State.CRUMBLING:
			_left -= delta
			if _left <= 0.0:
				_fall_away()
			elif look != null:
				look.position = _look_at + Vector2(SHAKE_PIXELS * signf(sin(_left * 60.0)), 0.0)
		State.GONE:
			_gone_for += delta
			_drop_look()
			if return_seconds <= 0.0:
				return
			_left -= delta
			if _left <= 0.0 and not _touch.has_overlapping_bodies():
				_come_back()

# Whether a body of `touch_mask` stands on it: it overlaps the strip above it
# and the floor it last stood on is this platform.
func _is_stood_on() -> bool:
	for body: Node2D in _touch.get_overlapping_bodies():
		var mover := body as CharacterBody2D
		if mover == null or not mover.is_on_floor():
			continue
		for index: int in mover.get_slide_collision_count():
			var hit := mover.get_slide_collision(index)
			if hit.get_collider() == self and hit.get_normal().dot(mover.up_direction) > 0.7:
				return true
	return false

func _fall_away() -> void:
	_state = State.GONE
	_left = return_seconds
	_gone_for = 0.0
	collision_layer = 0
	_drop_look()
	crumbled.emit()

# Drops its look from where it stood, fading, and hides it once it is down.
func _drop_look() -> void:
	if look == null or not look.visible:
		return
	var t := _gone_for / DROP_SECONDS
	if t >= 1.0:
		look.visible = false
		return
	look.position = _look_at + Vector2(0.0, DROP_PIXELS * t * t)
	look.modulate.a = 1.0 - t

func _come_back() -> void:
	_state = State.WHOLE
	collision_layer = _layer
	if look != null:
		look.position = _look_at
		look.modulate.a = 1.0
		look.visible = true
	restored.emit()
