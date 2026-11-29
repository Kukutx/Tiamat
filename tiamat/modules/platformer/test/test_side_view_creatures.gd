extends GutTest

## What throws a player seen from the side about, on real physics frames far
## from anything else: a creature that walks to and fro keeps to its ledge
## and turns at a wall, its drawing with it (`SideViewPatroller`), a player who comes down on it
## stomps it and bounces off, one it touches otherwise is put back, a bounce
## off a creature rises higher with jump held (`SideViewPlayer.bounce()`),
## and a spring throws a player who lands on it its height (`SideViewSpring`).

const FLOOR_Y := 7000.0
const HALF_HEIGHT := 8.0
## The layer of the creatures, which the player does not collide with.
const CREATURE_LAYER := 3
const MOVES: Array[StringName] = [&"move_left", &"move_right", &"move_up", &"move_down"]

func after_each() -> void:
	for action: StringName in MOVES:
		Input.action_release(action)

func test_a_patroller_keeps_to_its_ledge_and_turns_at_a_wall() -> void:
	_floor(Vector2(-9000, FLOOR_Y), 120.0)
	_wall(Vector2(-9000 - 40, FLOOR_Y - 20))
	var patroller := _patroller(Vector2(-9000 + 20, FLOOR_Y - 6), 1)
	assert_eq(patroller.turned_look.scale.x, 1.0, "its drawing, made facing right, faces the way it walks")
	assert_true(await _frames_until(func() -> bool: return patroller.get_direction() < 0.0, 120), "it turns at the ledge's edge")
	assert_lt(patroller.global_position.x, -9000.0 + 60.0, "before it walks off")
	assert_almost_eq(patroller.global_position.y, FLOOR_Y - 6.0, 1.0, "still on its ledge")
	assert_eq(patroller.turned_look.scale.x, -1.0, "and turns with it")
	assert_true(await _frames_until(func() -> bool: return patroller.get_direction() > 0.0, 240), "and at the wall")
	assert_gt(patroller.global_position.x, -9000.0 - 36.0, "short of it")
	assert_eq(patroller.turned_look.scale.x, 1.0)
	var walker := _patroller(Vector2(-8000 + 20, FLOOR_Y - 6), 1)
	walker.walks_off_edges = true
	_floor(Vector2(-8000, FLOOR_Y), 120.0)
	assert_true(await _frames_until(func() -> bool: return walker.global_position.y > FLOOR_Y, 180), "one that walks off edges falls")
	var big := _patroller(Vector2(-7500, FLOOR_Y - 12), -1)
	assert_eq(big.turned_look.scale.x, -1.0, "one that starts left faces left")
	big.scale = Vector2(2, 2)
	_floor(Vector2(-7500, FLOOR_Y), 120.0)
	await _frames(30)
	assert_lt(big.global_position.x, -7500.0 - 10.0, "a larger one walks on")
	assert_true(await _frames_until(func() -> bool: return big.get_direction() > 0.0, 180), "and turns at its edge too")
	assert_gt(big.global_position.x, -7560.0 + 11.0, "with its front at the edge")
	assert_almost_eq(big.global_position.y, FLOOR_Y - 12.0, 1.0, "still on its ledge")

func test_a_patroller_finds_its_edge_by_its_enabled_shapes_as_they_stand() -> void:
	_floor(Vector2(-6000, FLOOR_Y), 120.0)
	var circle := CollisionShape2D.new()
	var round_shape := CircleShape2D.new()
	round_shape.radius = 6.0
	circle.shape = round_shape
	# Its bounds, turned with it, reach past the circle.
	circle.rotation = PI / 4.0
	var ball := _patroller(Vector2(-6000, FLOOR_Y - 6), -1, [circle])
	_floor(Vector2(-5000, FLOOR_Y), 120.0)
	var off := _box(Vector2(12, 12))
	off.position = Vector2(0, 16)
	off.disabled = true
	var boxed := _patroller(Vector2(-5000, FLOOR_Y - 6), -1, [_box(Vector2(12, 12)), off])
	await _frames(30)
	assert_eq(ball.get_direction(), -1.0, "a turned circle walks on over the floor")
	assert_lt(ball.global_position.x, -6000.0 - 10.0)
	assert_eq(boxed.get_direction(), -1.0, "and so does one with a shape turned off below it")
	assert_lt(boxed.global_position.x, -5000.0 - 10.0)
	assert_true(await _frames_until(func() -> bool: return ball.get_direction() > 0.0, 180), "each turns at its edge")
	assert_gt(ball.global_position.x, -6060.0 + 4.0, "short of it")
	assert_true(await _frames_until(func() -> bool: return boxed.get_direction() > 0.0, 180))
	assert_gt(boxed.global_position.x, -5060.0 + 4.0)

func test_a_player_who_comes_down_on_a_patroller_stomps_it_and_bounces() -> void:
	_floor(Vector2(-7000, FLOOR_Y), 300.0)
	var patroller := _patroller(Vector2(-7000, FLOOR_Y - 6), -1)
	patroller.speed = 0.0
	var player := _player(Vector2(-7000, FLOOR_Y - 60.0))
	watch_signals(patroller)
	watch_signals(player)
	assert_true(await _frames_until(func() -> bool: return patroller.is_defeated(), 60), "it is stomped")
	assert_signal_emitted_with_parameters(patroller, "stomped", [player])
	assert_signal_emit_count(player, "bounced", 1)
	assert_signal_not_emitted(patroller, "hurt_player")
	assert_lt(player.velocity.y, 0.0, "the player bounces off it")
	await _frames(2)
	assert_false(is_instance_valid(patroller), "and it leaves the level")

func test_a_patroller_puts_back_a_player_it_walks_into() -> void:
	_floor(Vector2(-6000, FLOOR_Y), 300.0)
	var player := await _standing(Vector2(-6000 - 40, FLOOR_Y))
	var start := player.respawn_point
	var patroller := _patroller(Vector2(-6000 + 40, FLOOR_Y - 6), -1)
	watch_signals(patroller)
	Input.action_press(&"move_right")
	assert_true(await _frames_until(func() -> bool: return get_signal_emit_count(patroller, "hurt_player") > 0, 120), "it hurts the player it meets")
	Input.action_release(&"move_right")
	await _frames(2)
	assert_almost_eq(player.global_position, start, Vector2(1, 2), "who is put back")
	assert_false(patroller.is_defeated())
	var kind := _patroller(Vector2(-5000 + 40, FLOOR_Y - 6), -1)
	kind.respawns_player = false
	_floor(Vector2(-5000, FLOOR_Y), 300.0)
	var other := await _standing(Vector2(-5000 - 40, FLOOR_Y))
	watch_signals(kind)
	Input.action_press(&"move_right")
	assert_true(await _frames_until(func() -> bool: return get_signal_emit_count(kind, "hurt_player") > 0, 120))
	assert_gt(other.global_position.x, -5000.0 - 30.0, "one that leaves it to the game does not put the player back")

func test_a_bounce_off_a_creature_rises_higher_with_jump_held() -> void:
	var player := _player(Vector2(-4000, FLOOR_Y - 100.0))
	# Held in the air, past the moment a press waits to jump.
	player.press_jump()
	await _frames(12)
	var from := player.global_position.y
	player.bounce(80.0, true)
	assert_almost_eq(from - await _peak(player), 80.0, 2.5, "a bounce with jump held rises its height")
	player.release_jump()
	await _frames(20)
	from = player.global_position.y
	player.bounce(80.0, true)
	assert_almost_eq(from - await _peak(player), player.min_jump_height, 2.5, "and the jump's least without")

func test_a_press_waiting_to_jump_does_not_cut_a_bounce_short() -> void:
	var player := _player(Vector2(-3500, FLOOR_Y - 200.0))
	await _frames(2)
	# An air jump the bounce gives back, which the press would spend.
	player.air_jumps = 1
	player.press_jump()
	var from := player.global_position.y
	player.bounce(72.0)
	assert_almost_eq(from - await _peak(player), 72.0, 2.5, "the bounce rises its height")
	player.release_jump()

func test_a_spring_throws_a_player_who_lands_on_it() -> void:
	_floor(Vector2(-3000, FLOOR_Y), 300.0)
	var spring := SideViewSpring.new()
	spring.collision_mask = 2
	spring.bounce_height = 72.0
	spring.add_child(_box(Vector2(16, 6)))
	spring.global_position = Vector2(-3000, FLOOR_Y - 3)
	add_child_autofree(spring)
	var player := _player(Vector2(-3000, FLOOR_Y - 40.0))
	watch_signals(spring)
	assert_true(await _frames_until(func() -> bool: return get_signal_emit_count(spring, "sprung") > 0, 60), "it throws the player who lands on it")
	var from := player.global_position.y
	assert_almost_eq(from - await _peak(player), 72.0, 2.5, "its height, jump held or not")
	assert_signal_emit_count(spring, "sprung", 1, "once")

# A patroller made of `shapes`, a box 12 by 12 when none.
func _patroller(at: Vector2, direction: int, shapes: Array[CollisionShape2D] = []) -> SideViewPatroller:
	var patroller := SideViewPatroller.new()
	patroller.collision_layer = 1 << (CREATURE_LAYER - 1)
	patroller.start_direction = direction
	if shapes.is_empty():
		shapes.append(_box(Vector2(12, 12)))
	for shape: CollisionShape2D in shapes:
		patroller.add_child(shape)
	patroller.turned_look = Node2D.new()
	patroller.add_child(patroller.turned_look)
	patroller.global_position = at
	add_child_autofree(patroller)
	return patroller

func _player(at: Vector2) -> SideViewPlayer:
	var player := SideViewPlayer.new()
	player.add_child(_box(Vector2(10, HALF_HEIGHT * 2.0)))
	player.collision_layer = 2
	player.global_position = at
	add_child_autofree(player)
	return player

# A player standing on the floor at `at.x`.
func _standing(at: Vector2) -> SideViewPlayer:
	var player := _player(Vector2(at.x, at.y - HALF_HEIGHT - 1.0))
	await _frames_until(func() -> bool: return player.is_on_floor(), 60)
	await _frames(1)
	return player

# A floor `width` wide whose top middle is `at`.
func _floor(at: Vector2, width: float) -> void:
	var body := StaticBody2D.new()
	body.add_child(_box(Vector2(width, 20)))
	body.global_position = at + Vector2(0, 10)
	add_child_autofree(body)

func _wall(at: Vector2) -> void:
	var body := StaticBody2D.new()
	body.add_child(_box(Vector2(8, 40)))
	body.global_position = at
	add_child_autofree(body)

func _box(size: Vector2) -> CollisionShape2D:
	var shape := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = size
	shape.shape = box
	return shape

func _frames(count: int) -> void:
	for _frame: int in count:
		await get_tree().physics_frame

func _frames_until(condition: Callable, limit: int) -> bool:
	for _frame: int in limit:
		await get_tree().physics_frame
		if condition.call():
			return true
	return false

# The highest the player gets (the least y) before it starts falling.
func _peak(player: SideViewPlayer) -> float:
	var peak := player.global_position.y
	for _frame: int in 120:
		await get_tree().physics_frame
		peak = minf(peak, player.global_position.y)
		if player.velocity.y > 0.0 and player.global_position.y > peak:
			break
	return peak
