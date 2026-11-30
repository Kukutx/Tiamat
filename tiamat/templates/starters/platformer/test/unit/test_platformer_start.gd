extends GutTest

## What the platformer starter gives a new game: a player seen from the side
## who runs and jumps, and at the lookout a flower on a perch out of a jump's
## reach, which the spring on the ledge throws the player up to
## (`SideViewSpring`); the perch is a plank the player rises through and
## stands on. Extend these with the game's own tests.

const LOOKOUT_FLOWER := &"flower:lookout"
## Physics frames the player gets to land, rise and land again.
const SETTLE_FRAMES := 240

var _world: Dictionary

func before_each() -> void:
	_world = WorldState.to_save_data()
	WorldState.clear()

func after_each() -> void:
	WorldState.load_save_data(_world)

func test_a_jump_from_the_ledge_falls_short_of_the_perch() -> void:
	var lookout := _lookout()
	var player := lookout.get_node("Player") as SideViewPlayer
	player.global_position = Vector2(420, -70)
	assert_true(await _until(func() -> bool: return player.is_on_floor()), "the player stands on the ledge")
	var perch_top := _perch_top(lookout)
	assert_true(player.press_jump())
	var peak := player.global_position.y
	for _frame: int in SETTLE_FRAMES:
		await get_tree().physics_frame
		peak = minf(peak, player.global_position.y)
		if player.is_on_floor():
			break
	player.release_jump()
	assert_gt(peak + _half_height(player), perch_top, "the jump's top leaves the player's feet below the perch")

func test_the_spring_throws_the_player_up_to_the_perch_and_its_flower() -> void:
	var lookout := _lookout()
	var player := lookout.get_node("Player") as SideViewPlayer
	var spring := lookout.get_node("Spring") as SideViewSpring
	watch_signals(spring)
	player.global_position = spring.global_position + Vector2(0, -24)
	assert_true(await _until(func() -> bool: return get_signal_emit_count(spring, "sprung") > 0), "the player lands on the spring")
	assert_true(await _until(func() -> bool: return player.is_on_floor() and player.velocity.y >= 0.0), "and lands again")
	assert_almost_eq(player.global_position.y + _half_height(player), _perch_top(lookout), 1.5, "on the perch")
	assert_true(WorldState.get_bool(LOOKOUT_FLOWER), "where the flower is found")

func _lookout() -> Node:
	var lookout := (load("res://game/world/lookout.tscn") as PackedScene).instantiate()
	add_child_autofree(lookout)
	return lookout

func _perch_top(lookout: Node) -> float:
	var shape := lookout.get_node("Perch/Shape") as CollisionShape2D
	return shape.global_position.y - (shape.shape as RectangleShape2D).size.y / 2.0

func _half_height(player: SideViewPlayer) -> float:
	var shape := player.get_node("CollisionShape2D") as CollisionShape2D
	return (shape.shape as RectangleShape2D).size.y / 2.0

# Whether `condition` holds within `SETTLE_FRAMES` physics frames.
func _until(condition: Callable) -> bool:
	for _frame: int in SETTLE_FRAMES:
		await get_tree().physics_frame
		if condition.call():
			return true
	return false
