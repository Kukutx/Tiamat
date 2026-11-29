extends GutTest

## What a side view's course is built of, on real physics frames far from
## anything else: the player comes back where they came in, or at the last
## checkpoint they reached, from a pit (`RespawnZone`), a checkpoint at a
## goal runs its actions once and stays lit in its world, and a moving
## platform keeps its timetable and carries who stands on it
## (`MovingPlatform`).

const FLOOR_Y := -9000.0
const HALF_HEIGHT := 8.0

func test_the_player_comes_back_where_they_came_in() -> void:
	var player := await _standing(-9000.0)
	var start := player.respawn_point
	assert_almost_eq(start, player.global_position, Vector2(0.01, 3.0), "where the player first stood")
	watch_signals(player)
	player.global_position += Vector2(100, -300)
	player.velocity = Vector2(50, 200)
	player.respawn()
	assert_eq(player.global_position, start)
	assert_eq(player.velocity, Vector2.ZERO, "standing still")
	assert_signal_emit_count(player, "respawned", 1)

func test_a_pit_puts_the_player_back_at_the_last_checkpoint_reached() -> void:
	var player := await _standing(-7000.0)
	var lit := Node2D.new()
	var checkpoint := SideViewCheckpoint.new()
	checkpoint.add_child(lit)
	checkpoint.lit = lit
	var first := _area(checkpoint, Vector2(-7000.0 + 60.0, FLOOR_Y - 20.0)) as SideViewCheckpoint
	var pit := _area(RespawnZone.new(), Vector2(-7000.0, FLOOR_Y + 400.0)) as RespawnZone
	await _frames(2)
	assert_false(lit.visible, "an unreached checkpoint is dark")
	watch_signals(first)
	watch_signals(pit)
	player.global_position = first.global_position
	await _frames(3)
	assert_true(first.is_reached())
	assert_true(lit.visible, "and lights once reached")
	assert_signal_emit_count(first, "reached", 1)
	assert_eq(player.respawn_point, first.global_position)
	player.global_position = pit.global_position
	assert_true(await _frames_until(func() -> bool: return player.global_position.distance_to(first.global_position) < 1.0, 10), "the pit sends the player to the checkpoint")
	assert_signal_emitted_with_parameters(pit, "caught", [player])
	player.global_position = first.global_position
	await _frames(3)
	assert_signal_emit_count(first, "reached", 1, "a checkpoint is reached once")

func test_a_goal_runs_its_actions_once_and_its_world_remembers_it() -> void:
	var player := await _standing(-6000.0)
	var lit := Node2D.new()
	var goal := SideViewCheckpoint.new()
	goal.add_child(lit)
	goal.lit = lit
	goal.actions = PackedStringArray(["ADD_FLAG test_course:goal_runs"])
	goal.world_flag = &"test_course:goal"
	assert_true(goal.find_scene_problems(ContentDB, null).is_empty(), "its actions pass validation")
	_area(goal, Vector2(-6000.0 + 60.0, FLOOR_Y - 20.0))
	await _frames(2)
	player.global_position = goal.global_position
	await _frames(3)
	assert_true(WorldState.get_bool(&"test_course:goal"), "reaching it sets its flag")
	assert_eq(WorldState.get_int(&"test_course:goal_runs"), 1, "and runs its actions")
	player.global_position.x -= 60.0
	await _frames(3)
	player.global_position = goal.global_position
	await _frames(3)
	assert_eq(WorldState.get_int(&"test_course:goal_runs"), 1, "once")
	var again := SideViewCheckpoint.new()
	var lit_again := Node2D.new()
	again.add_child(lit_again)
	again.lit = lit_again
	again.world_flag = &"test_course:goal"
	_area(again, Vector2(-6000.0 - 60.0, FLOOR_Y - 20.0))
	assert_true(again.is_reached(), "a goal loaded again in that world is reached")
	assert_true(lit_again.visible, "and lit")
	var broken := SideViewCheckpoint.new()
	broken.actions = PackedStringArray(["NO_SUCH_ACTION"])
	assert_false(broken.find_scene_problems(ContentDB, null).is_empty(), "an unknown action is a problem")
	broken.free()
	WorldState.erase(&"test_course:goal")
	WorldState.erase(&"test_course:goal_runs")

func test_a_moving_platform_keeps_its_timetable() -> void:
	var platform := _platform(Vector2(-5000, FLOOR_Y), [Vector2(40, 0)], 0.5, false)
	await get_tree().process_frame
	var start := Vector2(-5000, FLOOR_Y)
	assert_eq(platform.position_at(0.5), start + Vector2(20, 0), "out at its speed")
	assert_eq(platform.position_at(1.25), start + Vector2(40, 0), "waiting at the end")
	assert_eq(platform.position_at(2.0), start + Vector2(20, 0), "and back")
	assert_eq(platform.position_at(2.75), start, "waiting at the start")
	assert_eq(platform.position_at(3.5), start + Vector2(20, 0), "and out again")
	var circuit := _platform(Vector2(-4000, FLOOR_Y), [Vector2(40, 0), Vector2(40, 30)], 0.5, true)
	await get_tree().process_frame
	start = Vector2(-4000, FLOOR_Y)
	assert_eq(circuit.position_at(1.5 + 0.375), start + Vector2(40, 15), "through its places")
	assert_almost_eq(circuit.position_at(2.75 + 0.625), start + Vector2(20, 15), Vector2(0.01, 0.01), "and straight back to the start")

func test_a_moving_platform_carries_who_stands_on_it() -> void:
	var platform := _platform(Vector2(-3000, FLOOR_Y), [Vector2(400, 0)], 0.0, false)
	var player := _player(Vector2(-3000, FLOOR_Y - 4.0 - HALF_HEIGHT - 2.0))
	assert_true(await _frames_until(func() -> bool: return player.is_on_floor(), 60), "the player stands on the platform")
	var from := player.global_position.x
	var platform_from := platform.global_position.x
	await _frames(30)
	assert_almost_eq(player.global_position.x - from, platform.global_position.x - platform_from, 2.0, "and rides along")
	assert_gt(platform.global_position.x - platform_from, 15.0)

func _player(at: Vector2) -> SideViewPlayer:
	var player := SideViewPlayer.new()
	var shape := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = Vector2(10, HALF_HEIGHT * 2.0)
	shape.shape = box
	player.add_child(shape)
	player.global_position = at
	add_child_autofree(player)
	return player

# A player standing on a floor 300 wide at `x`.
func _standing(x: float) -> SideViewPlayer:
	var floor_body := StaticBody2D.new()
	floor_body.add_child(_box(Vector2(300, 20)))
	floor_body.global_position = Vector2(x, FLOOR_Y + 10.0)
	add_child_autofree(floor_body)
	var player := _player(Vector2(x, FLOOR_Y - HALF_HEIGHT - 2.0))
	await _frames_until(func() -> bool: return player.is_on_floor(), 60)
	await _frames(1)
	return player

func _platform(at: Vector2, points: Array[Vector2], wait: float, round_trip: bool) -> MovingPlatform:
	var platform := MovingPlatform.new()
	platform.points = PackedVector2Array(points)
	platform.wait_seconds = wait
	platform.round_trip = round_trip
	platform.add_child(_box(Vector2(60, 8)))
	platform.position = at
	add_child_autofree(platform)
	return platform

func _area(area: Area2D, at: Vector2) -> Area2D:
	area.add_child(_box(Vector2(40, 40)))
	area.global_position = at
	add_child_autofree(area)
	return area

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
