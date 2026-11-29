extends GutTest

## A player seen from the side on a `SideViewLadder`, on real physics frames: a
## ladder from a floor up through a one-way platform 64 pixels above it. Up
## climbs it to the platform, down climbs from there back to the floor, a
## jump or a step aside leaves it, held controls hold the player on it, and
## walking past it climbs nothing.

const FLOOR_Y := 9000.0
const HALF_HEIGHT := 8.0
const PLATFORM_TOP := FLOOR_Y - 64.0
## The layer of the one-way platforms.
const PLATFORM_LAYER := 2
const MOVES: Array[StringName] = [&"move_left", &"move_right", &"move_up", &"move_down"]

func after_each() -> void:
	for action: StringName in MOVES:
		Input.action_release(action)
	InputLock.unlock(&"test_side_view_ladder")

func test_up_climbs_to_the_platform_and_down_climbs_back_to_the_floor() -> void:
	var player := await _beside_ladder(-9000.0)
	Input.action_press(&"move_up")
	assert_true(await _frames_until(func() -> bool: return player.is_climbing(), 10), "up takes hold of the ladder")
	assert_eq(player.global_position.x, -9000.0, "in its middle")
	var height := player.global_position.y
	await _frames(10)
	assert_almost_eq(height - player.global_position.y, player.climb_speed * 10.0 / 60.0, 3.0, "and climbs at its speed")
	assert_true(await _frames_until(func() -> bool: return not player.is_climbing() and player.is_on_floor(), 150), "past the top it stands")
	assert_almost_eq(player.global_position.y, PLATFORM_TOP - HALF_HEIGHT, 1.0, "on the platform")
	Input.action_release(&"move_up")
	await _frames(5)
	assert_almost_eq(player.global_position.y, PLATFORM_TOP - HALF_HEIGHT, 1.0, "which holds it")
	Input.action_press(&"move_down")
	assert_true(await _frames_until(func() -> bool: return player.is_climbing(), 10), "down from the top takes hold again")
	assert_true(await _frames_until(func() -> bool: return not player.is_climbing(), 150), "through the platform to the foot")
	assert_almost_eq(player.global_position.y, FLOOR_Y - HALF_HEIGHT, 1.0, "where it stands on the floor")
	assert_eq(player.collision_mask & player.drop_through_mask, player.drop_through_mask, "and platforms hold it again")

func test_a_jump_or_a_step_aside_leaves_the_ladder() -> void:
	var player := await _beside_ladder(-7000.0)
	watch_signals(player)
	Input.action_press(&"move_up")
	await _frames(20)
	Input.action_release(&"move_up")
	assert_true(player.is_climbing())
	var height := player.global_position.y
	await _frames(5)
	assert_eq(player.global_position.y, height, "with no up or down it hangs")
	player.press_jump()
	await _frames(2)
	assert_false(player.is_climbing(), "a jump leaves the ladder")
	assert_signal_emit_count(player, "jumped", 1)
	assert_lt(player.velocity.y, 0.0)
	player.release_jump()
	assert_true(await _frames_until(func() -> bool: return player.is_on_floor(), 120))
	Input.action_press(&"move_up")
	assert_true(await _frames_until(func() -> bool: return player.is_climbing(), 10))
	await _frames(10)
	Input.action_release(&"move_up")
	Input.action_press(&"move_right")
	await _frames(2)
	assert_false(player.is_climbing(), "and so does a step aside")

func test_held_controls_hold_the_player_on_the_ladder() -> void:
	var player := await _beside_ladder(-5000.0)
	Input.action_press(&"move_up")
	await _frames(20)
	assert_true(player.is_climbing())
	InputLock.lock(&"test_side_view_ladder")
	var at := player.global_position
	await _frames(10)
	assert_eq(player.global_position, at, "it neither climbs nor falls")
	assert_true(player.is_climbing())

func test_walking_past_a_ladder_climbs_nothing() -> void:
	var player := await _beside_ladder(-3000.0)
	Input.action_press(&"move_right")
	for _frame: int in 30:
		await get_tree().physics_frame
		assert_false(player.is_climbing())
	assert_gt(player.global_position.x, -3000.0 + 20.0, "it walked on past")

# A player standing on the floor 4 pixels left of a ladder's middle at `x`, the
# ladder reaching from the floor to 6 pixels past a one-way platform 64 above.
func _beside_ladder(x: float) -> SideViewPlayer:
	_body(Vector2(x, FLOOR_Y + 10.0), Vector2(300, 20), 1, false)
	_body(Vector2(x, PLATFORM_TOP + 4.0), Vector2(60, 8), PLATFORM_LAYER, true)
	var ladder := SideViewLadder.new()
	ladder.add_child(_box(Vector2(12, 70)))
	ladder.global_position = Vector2(x, FLOOR_Y - 35.0)
	add_child_autofree(ladder)
	var player := SideViewPlayer.new()
	player.add_child(_box(Vector2(10, HALF_HEIGHT * 2.0)))
	player.collision_mask = 1 | (1 << (PLATFORM_LAYER - 1))
	player.drop_through_mask = 1 << (PLATFORM_LAYER - 1)
	player.global_position = Vector2(x - 4.0, FLOOR_Y - HALF_HEIGHT - 2.0)
	add_child_autofree(player)
	await _frames_until(func() -> bool: return player.is_on_floor(), 60)
	await _frames(2)
	return player

func _body(at: Vector2, size: Vector2, layer: int, one_way: bool) -> void:
	var body := StaticBody2D.new()
	body.collision_layer = 1 << (layer - 1)
	var shape := _box(size)
	shape.one_way_collision = one_way
	body.add_child(shape)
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
