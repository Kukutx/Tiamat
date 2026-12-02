extends GutTest

## The player seen from the side (`SideViewPlayer`), on a floor of its own far
## from anything else, moved by real physics frames: it falls and lands,
## jumps as high as asked and lower on a tap, forgives a late jump off a
## ledge and an early one before landing, jumps in the air as often as
## allowed (once more with jump assist on, which forgives a press longer,
## and turned on or off in the air counts at once),
## drops through a one-way platform, runs up to speed and stops, slides down
## and jumps off a wall when its settings say, and faces and dashes only left
## or right, its drawing turned with it.

const FLOOR_Y := 9000.0
const HALF_HEIGHT := 8.0
## The layer of the one-way platforms.
const PLATFORM_LAYER := 2
const MOVES: Array[StringName] = [&"move_left", &"move_right", &"move_up", &"move_down"]

var _assist_was: Variant

func before_each() -> void:
	_assist_was = GameSettings.get_option(SideViewPlayer.ASSIST_OPTION)
	GameSettings.set_option(SideViewPlayer.ASSIST_OPTION, false)

func after_each() -> void:
	for action: StringName in MOVES:
		Input.action_release(action)
	InputLock.unlock(&"test_side_view_player")
	GameSettings.set_option(SideViewPlayer.ASSIST_OPTION, _assist_was)

func test_the_player_falls_onto_the_floor_and_lands() -> void:
	var player := _player(Vector2(-9000, FLOOR_Y - 80.0))
	watch_signals(player)
	assert_true(await _frames_until(player, func() -> bool: return player.is_on_floor(), 120), "it reaches the floor")
	assert_almost_eq(player.global_position.y, FLOOR_Y - HALF_HEIGHT, 1.0, "and stands on it")
	assert_signal_emit_count(player, "landed", 1)
	assert_false(player.is_falling())

func test_a_held_jump_rises_its_height_and_a_tap_hops_lower() -> void:
	var player := await _standing(Vector2(-9000, 0))
	watch_signals(player)
	var ground := player.global_position.y
	assert_true(player.press_jump())
	var peak := await _peak(player)
	assert_almost_eq(ground - peak, player.jump_height, 1.5, "a held jump rises its height")
	assert_signal_emit_count(player, "jumped", 1)
	assert_true(await _frames_until(player, func() -> bool: return player.is_on_floor(), 120), "and comes down")
	player.release_jump()
	player.press_jump()
	player.release_jump()
	peak = await _peak(player)
	assert_almost_eq(ground - peak, player.min_jump_height, 1.5, "a tap hops the least")

func test_a_jump_still_leaves_a_ledge_run_off_a_moment_ago() -> void:
	# The floor ends 10 right of the player.
	var player := await _standing(Vector2(-9000, 0), -140.0)
	watch_signals(player)
	Input.action_press(&"move_right")
	assert_true(await _frames_until(player, func() -> bool: return not player.is_on_floor(), 60), "it runs off the ledge")
	await _frames(player, 2)
	assert_true(player.press_jump())
	await _frames(player, 1)
	assert_signal_emit_count(player, "jumped", 1, "a moment after, it still jumps")
	assert_true(player.velocity.y < 0.0)
	var late := await _standing(Vector2(-7000, 0), -140.0)
	watch_signals(late)
	assert_true(await _frames_until(late, func() -> bool: return not late.is_on_floor(), 60))
	await _frames(late, 12)
	late.press_jump()
	await _frames(late, 1)
	assert_signal_not_emitted(late, "jumped", "too late, it falls")

func test_a_press_just_before_landing_jumps_as_the_player_lands() -> void:
	var player := _player(Vector2(-9000, FLOOR_Y - 60.0))
	watch_signals(player)
	assert_true(await _frames_until(player, func() -> bool: return player.global_position.y > FLOOR_Y - HALF_HEIGHT - 6.0, 120))
	player.press_jump()
	assert_true(await _frames_until(player, func() -> bool: return player.velocity.y < 0.0, 20), "it jumps as it lands")
	assert_signal_emit_count(player, "jumped", 1)
	player.release_jump()
	var early := _player(Vector2(-7000, FLOOR_Y - 200.0))
	watch_signals(early)
	await _frames(early, 2)
	early.press_jump()
	assert_true(await _frames_until(early, func() -> bool: return early.is_on_floor(), 120))
	await _frames(early, 3)
	assert_signal_not_emitted(early, "jumped", "a press long before landing is forgotten")

func test_air_jumps_jump_again_before_landing() -> void:
	var player := await _standing(Vector2(-9000, 0))
	player.air_jumps = 1
	watch_signals(player)
	player.press_jump()
	await _frames(player, 10)
	player.release_jump()
	player.press_jump()
	await _frames(player, 1)
	assert_signal_emit_count(player, "jumped", 2, "it jumps again in the air")
	assert_true(player.velocity.y < 0.0)
	player.release_jump()
	player.press_jump()
	await _frames(player, 1)
	assert_signal_emit_count(player, "jumped", 2, "but only as often as allowed")
	player.release_jump()
	assert_true(await _frames_until(player, func() -> bool: return player.is_on_floor(), 180))
	await _frames(player, 1)
	player.press_jump()
	await _frames(player, 10)
	player.release_jump()
	player.press_jump()
	await _frames(player, 1)
	assert_signal_emit_count(player, "jumped", 4, "landing gives the air jump back")

func test_jump_assist_jumps_again_in_the_air_and_forgives_a_later_press() -> void:
	var player := await _standing(Vector2(-9000, 0))
	assert_false(player.is_assisted(), "jump assist starts off")
	assert_eq(player.get_air_jumps(), 0)
	GameSettings.set_option(SideViewPlayer.ASSIST_OPTION, true)
	assert_true(player.is_assisted())
	assert_eq(player.get_air_jumps(), 1, "on, it gives a jump in the air")
	await _frames(player, 1)
	watch_signals(player)
	player.press_jump()
	await _frames(player, 10)
	player.release_jump()
	player.press_jump()
	await _frames(player, 1)
	assert_signal_emit_count(player, "jumped", 2, "which the player jumps")
	player.release_jump()
	var late := await _standing(Vector2(-7000, 0), -140.0)
	late.assist_air_jumps = 0
	watch_signals(late)
	Input.action_press(&"move_right")
	assert_true(await _frames_until(late, func() -> bool: return not late.is_on_floor(), 60), "it runs off the ledge")
	# Past the moment a jump off a ledge is forgiven without assist.
	await _frames(late, 9)
	late.press_jump()
	await _frames(late, 1)
	assert_signal_emit_count(late, "jumped", 1, "and a later press still jumps")

func test_turning_jump_assist_on_or_off_in_the_air_counts_at_once() -> void:
	var player := await _standing(Vector2(-9000, 0))
	watch_signals(player)
	player.press_jump()
	await _frames(player, 10)
	player.release_jump()
	GameSettings.set_option(SideViewPlayer.ASSIST_OPTION, true)
	player.press_jump()
	await _frames(player, 1)
	assert_signal_emit_count(player, "jumped", 2, "turned on in the air, its jump is there at once")
	player.release_jump()
	GameSettings.set_option(SideViewPlayer.ASSIST_OPTION, false)
	GameSettings.set_option(SideViewPlayer.ASSIST_OPTION, true)
	player.press_jump()
	await _frames(player, 1)
	assert_signal_emit_count(player, "jumped", 2, "and turning it off and on again gives no second one")
	player.release_jump()
	GameSettings.set_option(SideViewPlayer.ASSIST_OPTION, true)
	var late := await _standing(Vector2(-7000, 0), -140.0)
	late.assist_air_jumps = 0
	watch_signals(late)
	Input.action_press(&"move_right")
	assert_true(await _frames_until(late, func() -> bool: return not late.is_on_floor(), 60), "it runs off the ledge")
	await _frames(late, 9)
	GameSettings.set_option(SideViewPlayer.ASSIST_OPTION, false)
	late.press_jump()
	await _frames(late, 1)
	assert_signal_not_emitted(late, "jumped", "turned off, the longer grace off a ledge ends with it")

func test_down_and_jump_drop_through_a_one_way_platform() -> void:
	var platform_y := FLOOR_Y - 60.0
	_body(Vector2(-9000, platform_y + 4.0), Vector2(80, 8), PLATFORM_LAYER, true)
	var player := _player(Vector2(-9000, platform_y - 30.0))
	player.collision_mask = 1 | (1 << (PLATFORM_LAYER - 1))
	player.drop_through_mask = 1 << (PLATFORM_LAYER - 1)
	assert_true(await _frames_until(player, func() -> bool: return player.is_on_floor(), 120))
	assert_almost_eq(player.global_position.y, platform_y - HALF_HEIGHT, 1.0, "it stands on the platform")
	watch_signals(player)
	Input.action_press(&"move_down")
	player.press_jump()
	player.release_jump()
	await _frames(player, 3)
	Input.action_release(&"move_down")
	assert_signal_not_emitted(player, "jumped", "down and jump is no jump on a platform")
	assert_true(await _frames_until(player, func() -> bool: return player.is_on_floor() and player.global_position.y > platform_y, 120), "it drops to the floor")
	await _frames(player, int(SideViewPlayer.DROP_SECONDS * 60.0) + 2)
	assert_eq(player.collision_mask & player.drop_through_mask, player.drop_through_mask, "and the platform holds it again")
	Input.action_press(&"move_down")
	player.press_jump()
	await _frames(player, 1)
	assert_signal_emit_count(player, "jumped", 1, "on solid ground down and jump jumps")

func test_pressing_against_a_wall_in_the_air_slides_down_it_slowly() -> void:
	var player := _by_wall(Vector2(-9000, FLOOR_Y - 200.0))
	player.wall_slide_speed = 40.0
	Input.action_press(&"move_right")
	assert_true(await _frames_until(player, func() -> bool: return player.is_on_wall_only() and player.velocity.y > 0.0, 60), "it presses against the wall")
	await _frames(player, 3)
	var from := player.global_position.y
	await _frames(player, 30)
	assert_almost_eq(player.velocity.y, 40.0, 0.01, "no faster than its slide")
	assert_almost_eq(player.global_position.y - from, 20.0, 1.0, "half a second down at 40 a second")
	Input.action_release(&"move_right")
	await _frames(player, 10)
	assert_gt(player.velocity.y, 60.0, "let go, it falls as anywhere")
	var plain := _by_wall(Vector2(-7000, FLOOR_Y - 200.0))
	Input.action_press(&"move_right")
	assert_true(await _frames_until(plain, func() -> bool: return plain.is_on_wall_only() and plain.velocity.y > 100.0, 60), "with no slide it falls past the wall")

func test_a_jump_off_a_wall_throws_the_player_up_and_away_spending_no_air_jump() -> void:
	var player := _by_wall(Vector2(-9000, FLOOR_Y - 200.0))
	player.wall_jump_push = 150.0
	watch_signals(player)
	Input.action_press(&"move_right")
	assert_true(await _frames_until(player, func() -> bool: return player.is_on_wall_only() and player.velocity.y > 0.0, 60))
	assert_true(player.press_jump())
	await _frames(player, 1)
	assert_signal_emit_count(player, "jumped", 1, "it jumps with no air jumps")
	assert_lt(player.velocity.y, 0.0, "up")
	assert_eq(player.velocity.x, -150.0, "and away from the wall")
	assert_eq(player.facing, Vector2.LEFT, "facing away")
	await _frames(player, 5)
	assert_eq(player.velocity.x, -150.0, "the run does not steer it back yet, held toward the wall as it is")
	assert_true(await _frames_until(player, func() -> bool: return player.velocity.x > -150.0, 20), "then it does")
	var plain := _by_wall(Vector2(-7000, FLOOR_Y - 200.0))
	watch_signals(plain)
	assert_true(await _frames_until(plain, func() -> bool: return plain.is_on_wall_only() and plain.velocity.y > 0.0, 60))
	plain.press_jump()
	await _frames(plain, 1)
	assert_signal_not_emitted(plain, "jumped", "with no push it jumps off no wall")
	var edge := _by_wall(Vector2(-5000, FLOOR_Y - 200.0))
	edge.wall_jump_push = 150.0
	edge.wall_slide_speed = 40.0
	edge.wall_mask = 1 << (PLATFORM_LAYER - 1)
	watch_signals(edge)
	assert_true(await _frames_until(edge, func() -> bool: return edge.is_on_wall_only() and edge.velocity.y > 60.0, 60), "it falls past a wall of a layer it does not slide on")
	edge.press_jump()
	await _frames(edge, 1)
	assert_signal_not_emitted(edge, "jumped", "nor jumps off")

func test_a_wall_jump_needs_no_grace_and_leaves_an_air_jump_for_later() -> void:
	var player := _by_wall(Vector2(-9000, FLOOR_Y - 200.0))
	player.wall_jump_push = 150.0
	player.coyote_seconds = 0.0
	player.air_jumps = 1
	watch_signals(player)
	Input.action_press(&"move_right")
	assert_true(await _frames_until(player, func() -> bool: return player.is_on_wall_only() and player.velocity.y > 0.0, 60))
	player.press_jump()
	await _frames(player, 1)
	assert_signal_emit_count(player, "jumped", 1)
	assert_eq(player.velocity.x, -150.0, "a wall pressed against now counts with no grace: off it, not an air jump")
	Input.action_release(&"move_right")
	player.release_jump()
	await _frames(player, 10)
	player.press_jump()
	await _frames(player, 1)
	assert_signal_emit_count(player, "jumped", 2, "clear of the wall, its air jump is still there")
	player.release_jump()
	player.press_jump()
	await _frames(player, 1)
	assert_signal_emit_count(player, "jumped", 2, "and only the one")

func test_held_controls_stop_the_run_and_the_jump_but_not_the_fall() -> void:
	var player := _player(Vector2(-9000, FLOOR_Y - 200.0))
	player.velocity.x = 100.0
	InputLock.lock(&"test_side_view_player")
	assert_false(player.press_jump(), "no jump while the controls are held")
	var height := player.global_position.y
	await _frames(player, 5)
	assert_lt(absf(player.velocity.x), 100.0, "the run slows")
	assert_gt(player.global_position.y, height, "and the player still falls")

func test_running_picks_up_speed_and_stops() -> void:
	var player := await _standing(Vector2(-9000, 0))
	Input.action_press(&"move_right")
	await _frames(player, 1)
	assert_between(player.velocity.x, 1.0, player.get_move_speed() - 1.0, "a run picks up speed")
	await _frames(player, 12)
	assert_almost_eq(player.velocity.x, player.get_move_speed(), 0.01, "up to the player's speed")
	assert_eq(player.facing, Vector2.RIGHT)
	Input.action_release(&"move_right")
	Input.action_press(&"move_left")
	await _frames(player, 14)
	assert_almost_eq(player.velocity.x, -player.get_move_speed(), 0.01, "and turns")
	assert_eq(player.facing, Vector2.LEFT)
	Input.action_release(&"move_left")
	await _frames(player, 8)
	assert_eq(player.velocity.x, 0.0, "and stops")

func test_the_player_faces_left_or_right_and_dashes_along_the_ground() -> void:
	var player := _player(Vector2(-9000, FLOOR_Y - HALF_HEIGHT))
	var look := Node2D.new()
	look.scale = Vector2(2, 2)
	player.add_child(look)
	player.turned_look = look
	assert_eq(player.facing, Vector2.RIGHT, "it starts facing right")
	player.face(Vector2.DOWN)
	assert_eq(player.facing, Vector2.RIGHT, "up or down keeps the facing")
	assert_eq(look.scale, Vector2(2, 2), "and its drawing, made facing right")
	player.face(Vector2(-1, 1))
	assert_eq(player.facing, Vector2.LEFT)
	assert_eq(look.scale, Vector2(-2, 2), "which turns with it")
	# A physics frame starts, so the one after the dash is its first.
	await _frames(player, 1)
	player.dash(Vector2(0, 300), 0.1)
	assert_true(player.is_dashing())
	await _frames(player, 1)
	assert_eq(player.velocity, Vector2(-300, 0), "a dash with no side to it goes the way the player faces")
	player.dash(Vector2(200, -200), 0.1)
	await _frames(player, 1)
	assert_almost_eq(player.velocity.x, Vector2(200, -200).length(), 0.01, "and one aimed up runs along the ground")
	assert_eq(player.velocity.y, 0.0)

# A player with a box 10 by 16 at `at`, above a floor 300 wide at `FLOOR_Y`
# whose middle is `floor_offset` right of the player.
func _player(at: Vector2, floor_offset := 0.0) -> SideViewPlayer:
	_body(Vector2(at.x + floor_offset, FLOOR_Y + 10.0), Vector2(300, 20), 1, false)
	var player := SideViewPlayer.new()
	var shape := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = Vector2(10, HALF_HEIGHT * 2.0)
	shape.shape = box
	player.add_child(shape)
	player.global_position = at
	add_child_autofree(player)
	return player

# A player in the air at `at` (see `_player()`), 5 pixels left of a wall 300
# high.
func _by_wall(at: Vector2) -> SideViewPlayer:
	_body(Vector2(at.x + 20.0, at.y - 100.0), Vector2(20, 300), 1, false)
	return _player(at)

# A player standing on its floor at `at.x` (see `_player()`).
func _standing(at: Vector2, floor_offset := 0.0) -> SideViewPlayer:
	var player := _player(Vector2(at.x, FLOOR_Y - HALF_HEIGHT - 2.0), floor_offset)
	await _frames_until(player, func() -> bool: return player.is_on_floor(), 60)
	await _frames(player, 1)
	return player

func _body(at: Vector2, size: Vector2, layer: int, one_way: bool) -> void:
	var body := StaticBody2D.new()
	body.collision_layer = 1 << (layer - 1)
	var shape := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = size
	shape.shape = box
	shape.one_way_collision = one_way
	body.add_child(shape)
	body.global_position = at
	add_child_autofree(body)

# Waits for the start of the `count`th physics frame from now: the frames
# before it have moved the player.
func _frames(_player: SideViewPlayer, count: int) -> void:
	for _frame: int in count:
		await get_tree().physics_frame

# Waits physics frames until `condition` holds, at most `limit` of them.
func _frames_until(_player: SideViewPlayer, condition: Callable, limit: int) -> bool:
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
