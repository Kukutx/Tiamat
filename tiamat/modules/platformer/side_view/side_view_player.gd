class_name SideViewPlayer
extends TopDownPlayer

## A player seen from the side, which a game's player extends. It runs left
## and right with the move controls at `TopDownPlayer.get_move_speed()`,
## picking up and losing speed (`run_acceleration`, `run_deceleration`, less
## of both in the air, `air_control`), falls under gravity and jumps on the
## jump control (`JUMP_ACTION`) `jump_height` high, rising for `jump_seconds`
## and falling faster than it rose (`fall_gravity_scale`).
##
## A jump forgives the player's timing: it still leaves a ledge they ran off a
## moment ago (`coyote_seconds`), a press a moment before they land jumps as
## they land (`jump_buffer_seconds`), and letting go of the control early
## ends the rise `min_jump_height` on, so a tap hops and a hold leaps. It
## jumps again in the air `air_jumps` times before it lands (more with jump
## assist, `ASSIST_OPTION`, which also forgives a late or an early press
## longer), and down with jump on a platform of `drop_through_mask` (a
## one-way platform, whose shapes have `one_way_collision`) drops it through.
##
## Given a `wall_slide_speed`, the player pressing against a wall in the air
## (of `wall_mask`, so a course marks the walls it means) slides down it no
## faster; given a `wall_jump_push`, a jump while they press
## against one (or did a moment ago, `coyote_seconds`) throws them up
## `jump_height` and away from it, spending no air jump, and for
## `wall_jump_lock` the run does not steer them back, so the push carries them
## clear of it.
##
## In all else it is a `TopDownPlayer`, so what reaches, hurts, dodges and
## shoots with one works with it: it faces left or right, and its reach and
## its drawing (`turned_look`) turn with it; a stagger or held controls
## (`InputLock`) stop its run and its jumps while it still falls; and a dash
## (combat's dodge roll) carries it along the ground. A game's player that reads input of its own in
## `_unhandled_input` calls `super(event)` there, which reads the jump.
##
## Up on a `SideViewLadder` it overlaps, or down from the top of one, has the player
## climb it at `climb_speed`, through the one-way platforms on its way; it
## leaves the ladder with a jump, by stepping off it to a side, at its foot
## or past its top.
##
## A fall into a pit or onto spikes (a `RespawnZone`) puts the player back at
## `respawn_point` (`respawn()`): where they first stood in the scene, until a
## `SideViewCheckpoint` they touch moves it. A spring (`SideViewSpring`)
## throws them up (`bounce()`), and so does a creature they come down on
## (`SideViewPatroller`), higher with jump held.

## Emitted as the player leaves the ground or the air in a jump.
signal jumped
## Emitted as the player comes down on the floor.
signal landed
## Emitted when the player is put back at `respawn_point` (`respawn()`).
signal respawned
## Emitted when something throws the player up (`bounce()`).
signal bounced

## The action the player jumps with (the module's `jump` control).
const JUMP_ACTION := &"jump"
## How long down and jump let the player through the platform under them.
const DROP_SECONDS := 0.25
## The player's option of jump assist (`GameOption`, the module's): on, the
## player jumps in the air `assist_air_jumps` more times and a late or an
## early press is forgiven `assist_timing` times as long.
const ASSIST_OPTION := &"jump_assist"

@export_group("Run")
## Pixels a second the run gains each second, toward the speed the controls ask.
@export var run_acceleration := 1200.0
## Pixels a second the run loses each second, stopping or turning.
@export var run_deceleration := 1600.0
## How much of both the player has in the air, from none to all.
@export_range(0.0, 1.0) var air_control := 0.6
@export_group("Jump")
## How high a held jump rises, in pixels.
@export var jump_height := 48.0
## How many seconds a held jump rises before it falls.
@export var jump_seconds := 0.36
## How much harder gravity pulls the player down than up.
@export var fall_gravity_scale := 1.6
## The fastest the player falls, in pixels a second.
@export var max_fall_speed := 420.0
## How much further the player rises after letting go of the jump early.
@export var min_jump_height := 16.0
## How long after running off a ledge the player still jumps from it.
@export var coyote_seconds := 0.1
## How long before landing a press of jump still jumps as the player lands.
@export var jump_buffer_seconds := 0.12
## How many more times the player jumps in the air before they land.
@export var air_jumps := 0
## The physics layers of the platforms that down and jump drop the player
## through.
@export_flags_2d_physics var drop_through_mask := 0
@export_group("Wall")
## The fastest the player slides down a wall they press against in the air,
## in pixels a second; 0 lets them fall past it as fast as anywhere.
@export var wall_slide_speed := 0.0
## How fast a jump off a wall the player presses against throws them away from
## it, in pixels a second; 0 jumps off no wall.
@export var wall_jump_push := 0.0
## How long after a jump off a wall the run does not steer the player.
@export var wall_jump_lock := 0.15
## The physics layers of the walls the player slides down and jumps off, so a
## course keeps its edges from being climbed; 0, any wall.
@export_flags_2d_physics var wall_mask := 0
@export_group("Climb")
## How fast the player climbs a ladder, in pixels a second.
@export var climb_speed := 70.0
@export_group("Assist")
## How many more times the player jumps in the air with jump assist on.
@export var assist_air_jumps := 1
## How many times as long jump assist forgives a late jump off a ledge and an
## early one before landing.
@export var assist_timing := 2.0
@export_group("")
## The player's drawing, made facing right, which turns to face left as the
## player does (its scale's x the other way); none for a look that turns
## itself.
@export var turned_look: Node2D

## Where `respawn()` puts the player back: where they first stood in the scene
## (the spawn point a travel or a load put them at), until a checkpoint moves
## it (`set_respawn_point()`).
var respawn_point := Vector2.ZERO

# How long ago the player last stood on the floor, for the grace of a late
# jump off a ledge (`coyote_seconds`); INF once a jump, a drop or a bounce
# used it up, or before they first stood.
var _off_floor_for := INF
# How long ago the player pressed jump, for the grace of an early press before
# landing (`jump_buffer_seconds`); INF once something used it or let it go.
var _since_press := INF
# A press of jump that the next frame of the controls has not seen yet.
var _press_waiting := false
var _jump_held := false
# How long ago the player last pressed against a wall in the air, for the
# grace of a late jump off it; INF once a jump used it up, or before any.
var _off_wall_for := INF
# Which way is away from that wall: 1 right, -1 left.
var _wall_away := 0.0
# How long the run does not steer the player yet, after a jump off a wall.
var _steer_left := 0.0
# How many jumps in the air the player took since they last stood or bounced,
# against `get_air_jumps()` as it is now, so turning assist on or off counts
# at once and never gives a jump twice.
var _air_jumps_spent := 0
# Whether the player rises in a jump that letting go may still cut short.
var _rising := false
var _drop_left := 0.0
# The bits of `drop_through_mask` taken off the collision mask while the player
# drops or climbs through platforms.
var _passed_mask := 0
# The ladders the player overlaps, and whether they climb one.
var _ladders: Array[SideViewLadder] = []
var _climbing := false
var _was_on_floor := true
var _has_respawn_point := false

func _init() -> void:
	facing = Vector2.RIGHT

func _physics_process(delta: float) -> void:
	# The scene places the player after it is ready: where it stands on its
	# first frame is where it came in.
	if not _has_respawn_point:
		set_respawn_point(global_position)
	_since_press += delta
	if is_on_floor():
		_off_floor_for = 0.0
		_air_jumps_spent = 0
	else:
		_off_floor_for += delta
	var away := _wall_touched()
	if away != 0.0:
		_off_wall_for = 0.0
		_wall_away = away
	else:
		_off_wall_for += delta
	_steer_left = maxf(_steer_left - delta, 0.0)
	if _drop_left > 0.0:
		_drop_left = maxf(_drop_left - delta, 0.0)
		_update_passing()
	super(delta)
	var on_floor := is_on_floor()
	if on_floor and not _was_on_floor:
		landed.emit()
	_was_on_floor = on_floor

func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action(JUMP_ACTION) or event.is_echo():
		return
	if not event.is_pressed():
		release_jump()
	elif press_jump():
		get_viewport().set_input_as_handled()

## Presses jump, as the jump control does: the player jumps on their next
## frame when they can, or as they land within `jump_buffer_seconds`. False
## while they cannot act.
func press_jump() -> bool:
	if is_input_locked() or is_staggered():
		return false
	_jump_held = true
	_press_waiting = true
	_since_press = 0.0
	return true

## Lets go of jump: a jump still rising rises `min_jump_height` more at most.
func release_jump() -> void:
	_jump_held = false

## Moves `respawn_point` to `point`, as a checkpoint does.
func set_respawn_point(point: Vector2) -> void:
	respawn_point = point
	_has_respawn_point = true

## Puts the player back at `respawn_point`, standing still, the view with
## them at once.
func respawn() -> void:
	if not _has_respawn_point:
		set_respawn_point(global_position)
	global_position = respawn_point
	velocity = Vector2.ZERO
	_rising = false
	_press_waiting = false
	_since_press = INF
	_off_wall_for = INF
	_steer_left = 0.0
	reset_physics_interpolation()
	GameCamera.snap_all(get_tree())
	respawned.emit()

## Throws the player up `height` pixels, as a spring does. With
## `cut_by_release` letting go of jump cuts the rise short as it cuts a
## jump's, so the player bounces off a creature they stomp higher with jump
## held. It ends a climb, gives back the air jumps and takes up a press of
## jump still waiting, which would otherwise spend one at once.
func bounce(height: float, cut_by_release := false) -> void:
	_stop_climbing()
	_press_waiting = false
	_since_press = INF
	velocity.y = -_speed_to_rise(height)
	_rising = cut_by_release
	_off_floor_for = INF
	_air_jumps_spent = 0
	bounced.emit()

## Whether the player turned on jump assist (`ASSIST_OPTION`).
func is_assisted() -> bool:
	return GameSettings.get_option(ASSIST_OPTION) == true

## How many times the player jumps in the air before they land: `air_jumps`,
## and `assist_air_jumps` more with jump assist.
func get_air_jumps() -> int:
	return air_jumps + (assist_air_jumps if is_assisted() else 0)

## Whether the player climbs a ladder.
func is_climbing() -> bool:
	return _climbing

## Tells the player whether it overlaps `ladder`, as the ladder does; leaving
## the last one it climbs ends the climb.
func touch_ladder(ladder: SideViewLadder, touching: bool) -> void:
	if touching:
		if not _ladders.has(ladder):
			_ladders.append(ladder)
		return
	_ladders.erase(ladder)
	if _ladders.is_empty():
		_stop_climbing()

## The speed a jump leaves the ground at, in pixels a second.
func get_jump_speed() -> float:
	return _speed_to_rise(jump_height)

## The gravity of a rise, in pixels a second each second.
func get_rise_gravity() -> float:
	var seconds := maxf(jump_seconds, 0.01)
	return 2.0 * jump_height / (seconds * seconds)

## Whether the player rises in a jump.
func is_rising() -> bool:
	return not is_on_floor() and velocity.y < 0.0

## Whether the player falls, not standing on anything.
func is_falling() -> bool:
	return not is_on_floor() and velocity.y >= 0.0

## Seen from the side, the player faces only left or right; a direction with
## no left or right in it keeps the facing.
func face(direction: Vector2) -> void:
	if absf(direction.x) <= 0.01:
		return
	super(Vector2(signf(direction.x), 0.0))
	if turned_look != null:
		turned_look.scale.x = absf(turned_look.scale.x) * facing.x

## A dash runs along the ground, the way it leans left or right or else the
## way the player faces, as fast as asked.
func dash(motion: Vector2, seconds: float) -> void:
	_stop_climbing()
	var along := signf(motion.x) if absf(motion.x) > 0.01 else facing.x
	super(Vector2(along * motion.length(), 0.0), seconds)

func _walk(delta: float, direction: Vector2) -> void:
	if _climbing or _grabs_ladder(direction):
		_climb(delta, direction)
		return
	var run := Input.get_axis(&"move_left", &"move_right")
	_run(delta, run)
	if _press_waiting or _has_buffered_press():
		if direction.y > 0.5 and _stands_on_drop_through():
			_drop()
		elif _can_wall_jump():
			_wall_jump()
		elif _can_jump():
			_jump()
	_press_waiting = false
	_fall(delta)
	if absf(run) > 0.1 and _steer_left <= 0.0:
		face(Vector2(run, 0.0))

func _hold_still(delta: float) -> void:
	_press_waiting = false
	_since_press = INF
	if _climbing:
		velocity = Vector2.ZERO
		move_and_slide()
		return
	_run(delta, 0.0)
	_fall(delta)

# Speeds the run up or slows it down toward `axis` (-1 left, 1 right) of the
# player's speed.
func _run(delta: float, axis: float) -> void:
	if _steer_left > 0.0:
		return
	var target := axis * get_move_speed()
	var speeding_up := absf(target) > 0.01 and absf(target) >= absf(velocity.x) and (is_zero_approx(velocity.x) or signf(target) == signf(velocity.x))
	var rate := run_acceleration if speeding_up else run_deceleration
	if not is_on_floor():
		rate *= air_control
	velocity.x = move_toward(velocity.x, target, rate * delta)

# Pulls the player down for `delta` seconds and moves them: half the pull
# before the move and half after, so a jump rises as high at any frame rate.
func _fall(delta: float) -> void:
	if _rising and (velocity.y >= 0.0 or not _jump_held):
		if velocity.y < 0.0:
			velocity.y = maxf(velocity.y, -_speed_to_rise(min_jump_height))
		_rising = false
	_pull(delta * 0.5)
	move_and_slide()
	_pull(delta * 0.5)

func _pull(seconds: float) -> void:
	var gravity := get_rise_gravity() * (1.0 if velocity.y < 0.0 else fall_gravity_scale)
	var fastest := max_fall_speed
	if wall_slide_speed > 0.0 and _wall_touched() != 0.0:
		fastest = minf(wall_slide_speed, max_fall_speed)
	velocity.y = minf(velocity.y + gravity * seconds, fastest)

func _can_jump() -> bool:
	return is_on_floor() or _in_coyote_time() or _air_jumps_spent < get_air_jumps()

# Whether the player ran off a ledge late enough ago to still jump from it,
# forgiven as long as jump assist forgives now.
func _in_coyote_time() -> bool:
	return _off_floor_for < coyote_seconds * _forgiveness()

# Whether the player pressed jump early enough ago to still jump as they
# land, forgiven as long as jump assist forgives now.
func _has_buffered_press() -> bool:
	return _since_press < jump_buffer_seconds * _forgiveness()

# Which way is away from a wall of `wall_mask` the player pressed against in
# the air in their last move: 1 right, -1 left, 0 none.
func _wall_touched() -> float:
	if not is_on_wall_only():
		return 0.0
	for index: int in get_slide_collision_count():
		var hit := get_slide_collision(index)
		var normal := hit.get_normal()
		if absf(normal.x) > 0.7 and (wall_mask == 0 or (PhysicsServer2D.body_get_collision_layer(hit.get_collider_rid()) & wall_mask) != 0):
			return signf(normal.x)
	return 0.0

# Whether a jump now leaves a wall: one the player presses against in the air
# (with no grace too), or did a moment ago, and not from the floor or a ledge
# just left.
func _can_wall_jump() -> bool:
	return wall_jump_push > 0.0 and not is_on_floor() and not _in_coyote_time() \
		and _off_wall_for <= coyote_seconds * _forgiveness()

# Jumps up and away from the wall, spending no air jump.
func _wall_jump() -> void:
	_jump(true)
	velocity.x = _wall_away * wall_jump_push
	face(Vector2(_wall_away, 0.0))
	_off_wall_for = INF
	_steer_left = wall_jump_lock

# Jumps; from the air, unless `from_hold` (a ladder, a wall), it takes an air
# jump.
func _jump(from_hold := false) -> void:
	if not from_hold and not is_on_floor() and not _in_coyote_time():
		_air_jumps_spent += 1
	velocity.y = -get_jump_speed()
	_off_floor_for = INF
	_since_press = INF
	_rising = true
	jumped.emit()

# How many times as long a late or an early press is forgiven.
func _forgiveness() -> float:
	return maxf(assist_timing, 1.0) if is_assisted() else 1.0

# The speed that rises `height` pixels under the rise's gravity.
func _speed_to_rise(height: float) -> float:
	return sqrt(2.0 * get_rise_gravity() * maxf(height, 0.0))

# Whether the player stands on a platform of `drop_through_mask`.
func _stands_on_drop_through() -> bool:
	if drop_through_mask == 0 or not is_on_floor():
		return false
	for index: int in get_slide_collision_count():
		var hit := get_slide_collision(index)
		if hit.get_normal().dot(up_direction) > 0.7 and (PhysicsServer2D.body_get_collision_layer(hit.get_collider_rid()) & drop_through_mask) != 0:
			return true
	return false

func _drop() -> void:
	_drop_left = DROP_SECONDS
	_update_passing()
	_since_press = INF
	_off_floor_for = INF

# Takes the platforms of `drop_through_mask` off the collision mask while the
# player drops or climbs through them, and gives them back after.
func _update_passing() -> void:
	var passing := _drop_left > 0.0 or _climbing
	if passing and _passed_mask == 0:
		_passed_mask = collision_mask & drop_through_mask
		collision_mask &= ~drop_through_mask
	elif not passing and _passed_mask != 0:
		collision_mask |= _passed_mask
		_passed_mask = 0

# Whether the controls take hold of a ladder the player overlaps: up, unless
# a jump still carries them up, or down from above its foot.
func _grabs_ladder(direction: Vector2) -> bool:
	_ladders = _ladders.filter(func(ladder: SideViewLadder) -> bool: return is_instance_valid(ladder))
	if _ladders.is_empty():
		return false
	if direction.y < -0.5:
		return velocity.y >= 0.0 or is_on_floor()
	return direction.y > 0.5 and (not is_on_floor() or _stands_on_drop_through())

# Climbs for `delta` seconds: up or down at `climb_speed`, held to the ladder's
# middle; a jump, a step to a side or the foot of the ladder ends the climb.
func _climb(delta: float, direction: Vector2) -> void:
	if not _climbing:
		_climbing = true
		_rising = false
		_update_passing()
		global_position.x = _ladders[0].global_position.x
	if _press_waiting or _has_buffered_press():
		_press_waiting = false
		_stop_climbing()
		_jump(true)
		_fall(delta)
		return
	if absf(direction.x) > 0.5 and absf(direction.y) < 0.3:
		_stop_climbing()
		_run(delta, signf(direction.x))
		_fall(delta)
		return
	velocity = Vector2(0.0, signf(direction.y) * climb_speed if absf(direction.y) > 0.3 else 0.0)
	move_and_slide()
	if is_on_floor() and direction.y > 0.5:
		_stop_climbing()

func _stop_climbing() -> void:
	if not _climbing:
		return
	_climbing = false
	_update_passing()
