class_name Projectile
extends Area2D

## A shot thrown in the world: a creature's from afar (`EnemyData.shot_speed`)
## or the player's from a bow (`RangedAttack`). It flies straight at its speed
## and is gone on the first hurtbox of a side hostile to its own it touches
## (`Hurtbox`), which it hurts unless that is still invincible, on a wall
## (`wall_mask`) or once it has flown its `reach`; it passes the hurtboxes of
## its own side, and those a wall stands between it and (a large shot's edge
## reaching past a thin wall it flies beside) until it clears the wall while
## it still touches them. Aimed where its target stood, it is dodged by moving
## aside. It draws itself as a glowing ball in its `color`, as large as its
## `radius` (a creature's kind and the player's bow say how large), with a
## streak behind it as long as its `trail`, so the player sees which way it
## flies, or as a game's own scene turned the way it flies (`show_look()`: an
## arrow's sprite), and leaves a ring where it ends (`BurstRing`). Its
## collision mask names the hurtboxes it touches: the game's
## `CombatSettings.hurtbox_layers`.

## The radius of a shot no one sized.
const RADIUS := 3.5

## Its radius, drawn and touching.
var radius := RADIUS:
	set(value):
		radius = maxf(value, 0.5)
		_circle.radius = radius
		queue_redraw()

## How long a streak it draws behind it, along its flight, in pixels: an
## arrow's shaft, a fireball's tail; 0 a ball alone. It grows out of where
## the shot was thrown, never drawn behind the one who threw it.
var trail := 0.0:
	set(value):
		trail = maxf(value, 0.0)
		queue_redraw()

## What draws it instead of its ball and streak (`show_look()`), a child
## turned the way it flies; null, the ball.
var look: Node2D:
	set(value):
		if look != null and look != value:
			look.queue_free()
		look = value
		if look != null:
			if look.get_parent() == null:
				add_child(look)
			look.rotation = velocity.angle()
		queue_redraw()

## The hit it lands.
var damage: Damage
## Where it flies and how fast, in pixels a second.
var velocity := Vector2.ZERO
## How far it flies before it fades, in pixels.
var reach := 120.0
var color := Color(1.0, 0.62, 0.25)
## The layers of the world's walls, which stop it (the games' layer 1).
var wall_mask := 1
# What the last ray of any shot or look met (`wall_between()`), kept so a ray
# allocates no result of its own.
static var _met := PhysicsIntersectRayResult2D.new()
var _flown := 0.0
var _spent := false
# The hurtboxes it touches that a wall stood between it and, tried again each
# frame while it still touches them.
var _blocked: Array[Hurtbox] = []
var _circle := CircleShape2D.new()

func _init() -> void:
	collision_layer = 0
	collision_mask = CombatSettings.current().hurtbox_layers
	monitorable = false
	z_index = 9
	var shape := CollisionShape2D.new()
	_circle.radius = radius
	shape.shape = _circle
	add_child(shape)
	area_entered.connect(_on_area_entered)

## Throws a shot of `hit` from where `from` (the actor that throws it) stands
## toward `toward`, flying `speed` pixels a second for `distance` pixels, in
## `tint` and `size` pixels in radius, beside `from` in the world.
static func fire(from: Node2D, toward: Vector2, speed: float, distance: float, hit: Damage, tint: Color, size := RADIUS) -> Projectile:
	var shot := Projectile.new()
	shot.damage = hit
	shot.velocity = (toward - from.global_position).normalized() * speed
	shot.reach = distance
	shot.color = tint
	shot.radius = size
	from.get_parent().add_child(shot)
	shot.global_position = from.global_position
	return shot

## Whether `scene` can draw a shot (`show_look()`): its root is a `Node2D`.
static func can_look(scene: PackedScene) -> bool:
	if scene == null or not scene.can_instantiate():
		return false
	var root := scene.instantiate()
	var fits := root is Node2D
	root.free()
	return fits

## Draws it as `scene` (a game's own: an arrow's sprite) instead of its ball
## and streak, turned the way it flies; a scene whose root is not a `Node2D`
## takes off any look it had and leaves it the ball, and says so.
func show_look(scene: PackedScene) -> void:
	var made := scene.instantiate() if scene != null and scene.can_instantiate() else null
	if made is Node2D:
		look = made
		return
	push_warning("Projectile: the root of shot scene '%s' is not a Node2D; the shot flies as a ball" % (scene.resource_path if scene != null else ""))
	if made != null:
		made.free()
	look = null

func _physics_process(delta: float) -> void:
	if _spent:
		return
	for hurtbox: Hurtbox in _blocked.duplicate():
		if not is_instance_valid(hurtbox) or not overlaps_area(hurtbox):
			_blocked.erase(hurtbox)
		elif _hit(hurtbox):
			return
	var step := velocity * delta
	if wall_between(get_world_2d().direct_space_state, global_position, global_position + step, wall_mask):
		_end()
		return
	position += step
	if _flown < radius + trail:
		queue_redraw()
	_flown += step.length()
	if _flown >= reach or velocity.is_zero_approx():
		_end()

## Whether a wall lies on the way from `from` to `to` in `space`: a body on
## the layers `mask` names that is not an actor (a `CharacterBody2D`), whose
## hurtbox is what a shot hits; however many actors stand before it. A ray, so
## a fast shot never passes through a thin wall.
static func wall_between(space: PhysicsDirectSpaceState2D, from: Vector2, to: Vector2, mask: int) -> bool:
	var query := PhysicsRayQueryParameters2D.create(from, to, mask)
	var hit := space.intersect_ray_into(query, _met)
	if not hit:
		return false
	var passed: Array[RID] = []
	# Each actor met is passed over once, so the ray ends at a wall or clear.
	while hit and _met.get_collider() is CharacterBody2D:
		passed.append(_met.get_collider_rid())
		query.exclude = passed
		hit = space.intersect_ray_into(query, _met)
	return hit

## How long the streak behind it is drawn now, past its ball: its `trail`, or
## less while its tip would reach behind where it was thrown.
func get_trail_shown() -> float:
	return clampf(_flown - radius, 0.0, trail) if not velocity.is_zero_approx() else 0.0

## Where the tip of its streak is drawn, from its middle.
func get_trail_tip() -> Vector2:
	return -velocity.normalized() * (radius + get_trail_shown())

func _draw() -> void:
	if look != null:
		return
	if get_trail_shown() > 0.0:
		var side := velocity.normalized().orthogonal() * radius
		draw_polygon(PackedVector2Array([get_trail_tip(), side, -side]),
				PackedColorArray([Color(color, 0.0), Color(color, 0.8), Color(color, 0.8)]))
	draw_circle(Vector2.ZERO, radius + 1.5, Color(color, 0.35))
	draw_circle(Vector2.ZERO, radius, color)
	draw_circle(Vector2.ZERO, radius * 0.45, Color(1.0, 0.96, 0.85))

## Whether it has landed or faded, and hurts nothing more.
func is_spent() -> bool:
	return _spent

func _on_area_entered(area: Area2D) -> void:
	var hurtbox := area as Hurtbox
	if hurtbox != null:
		_hit(hurtbox)

# A foe's hurtbox with no wall between ends it, hurt or not (still invincible
# from the last hit); one behind a wall waits in `_blocked`. Whether it hit.
func _hit(hurtbox: Hurtbox) -> bool:
	if _spent or not hurtbox.enabled or not FactionData.are_hostile(damage.faction, hurtbox.faction):
		return false
	if wall_between(get_world_2d().direct_space_state, global_position, hurtbox.global_position, wall_mask):
		if not _blocked.has(hurtbox):
			_blocked.append(hurtbox)
		return false
	_end()
	# What a hit sets off (a knockout, a scene change) waits until the physics
	# queries it came from are done.
	hurtbox.receive.call_deferred(damage)
	return true

func _end() -> void:
	_spent = true
	set_deferred(&"monitoring", false)
	var settings := CombatSettings.current()
	BurstRing.leave(self, radius, color, settings.shot_burst_seconds, settings.shot_burst_scale)
	queue_free()
