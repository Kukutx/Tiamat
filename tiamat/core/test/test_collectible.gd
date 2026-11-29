extends GutTest

## A collectible in the world (`Collectible`), on real physics frames far from
## anything else: the player's touch takes it once, counts it in its world
## tally and runs its actions, a body that is not the player takes nothing,
## one whose reward cannot be given yet stays until it can, and one with a
## world flag stays taken when its location loads again.

const FOUND := &"test_collectible:found"

var _state: Dictionary

func before_each() -> void:
	_state = WorldState.to_save_data()

func after_each() -> void:
	WorldState.load_save_data(_state)

func test_the_player_s_touch_takes_it_once_and_counts_it() -> void:
	var first := _collectible(Vector2(-8000, -8000), &"test_collectible:first", ["ADD_FLAG test_collectible:ran"])
	var second := _collectible(Vector2(-7900, -8000), &"", [])
	var stranger := _body(Vector2(-8000, -8100), false)
	var player := _body(Vector2(-7950, -8100), true)
	watch_signals(first)
	await _frames(2)
	stranger.global_position = first.global_position
	await _frames(3)
	assert_false(first.is_taken(), "a body that is not the player takes nothing")
	player.global_position = first.global_position
	assert_true(await _frames_until(func() -> bool: return first.is_taken(), 5), "the player's touch takes it")
	assert_signal_emit_count(first, "collected", 1)
	assert_eq(WorldState.get_int(FOUND), 1, "it counts")
	assert_true(WorldState.get_bool(&"test_collectible:first"), "its world remembers it")
	assert_eq(WorldState.get_int(&"test_collectible:ran"), 1, "and its actions run")
	player.global_position = second.global_position
	assert_true(await _frames_until(func() -> bool: return second.is_taken(), 5))
	assert_eq(WorldState.get_int(FOUND), 2, "each one counts")
	player.global_position = first.global_position + Vector2(0, -100)
	await _frames(2)
	player.global_position = first.global_position
	await _frames(2)
	assert_signal_emit_count(first, "collected", 1, "once")
	assert_eq(WorldState.get_int(FOUND), 2)
	var left: WeakRef = weakref(first)
	assert_true(await _frames_until(func() -> bool: return left.get_ref() == null, 60), "it leaves the level")

func test_one_with_a_world_flag_stays_taken_when_its_location_loads_again() -> void:
	WorldState.set_value(&"test_collectible:kept", true)
	var kept := _collectible(Vector2(-6000, -8000), &"test_collectible:kept", [])
	var back := _collectible(Vector2(-5900, -8000), &"", [])
	assert_true(kept.is_taken(), "one its world remembers is gone")
	assert_true(kept.is_queued_for_deletion())
	assert_false(back.is_taken(), "one without a flag is back")
	assert_eq(kept.get_persistent_keys(), PackedStringArray(["test_collectible:kept", "test_collectible:kept:actions_done"]), "its flag is the state it keeps")
	assert_eq(back.get_persistent_keys(), PackedStringArray())

func test_one_whose_reward_cannot_be_given_yet_stays_until_it_can() -> void:
	# Succeeds only once the world allows it, as an item needs room in the bag.
	GameRules.register_action(&"FIXTURE_WHEN_ROOM", func(_args: PackedStringArray, _context: Dictionary) -> bool:
		return WorldState.get_bool(&"test_collectible:room"), 0, 0)
	var held := _collectible(Vector2(-2000, -8000), &"test_collectible:held", ["ADD_FLAG test_collectible:given", "FIXTURE_WHEN_ROOM, ADD_FLAG test_collectible:after"])
	watch_signals(held)
	assert_false(held.take(), "with no room it is not taken")
	assert_false(held.is_taken())
	assert_false(held.is_queued_for_deletion(), "it stays where it is")
	assert_false(WorldState.get_bool(&"test_collectible:held"))
	assert_eq(WorldState.get_int(FOUND), 0, "uncounted")
	assert_eq((WorldState.get_value(&"test_collectible:held:actions_done", {}) as Dictionary).get("done"), 1, "its world remembers how far its actions got")
	assert_false(held.take(), "a touch with still no room gives nothing again")
	assert_eq(WorldState.get_int(&"test_collectible:given"), 1, "nor what it gave before")
	WorldState.set_value(&"test_collectible:room", true)
	assert_true(held.take(), "once there is room it is taken")
	assert_eq([WorldState.get_int(&"test_collectible:given"), WorldState.get_int(&"test_collectible:after")], [1, 1], "each action given once")
	assert_eq(WorldState.get_int(FOUND), 1)
	assert_true(WorldState.get_bool(&"test_collectible:held"))
	assert_false(WorldState.has_value(&"test_collectible:held:actions_done"), "and its progress let go")
	assert_signal_emit_count(held, "collected", 1)
	GameRules._actions.erase(&"FIXTURE_WHEN_ROOM")

func test_how_far_its_actions_got_is_forgotten_once_they_change() -> void:
	GameRules.register_action(&"FIXTURE_WHEN_ROOM", func(_args: PackedStringArray, _context: Dictionary) -> bool:
		return WorldState.get_bool(&"test_collectible:room"), 0, 0)
	var first := _collectible(Vector2(-1000, -8000), &"test_collectible:changed", ["ADD_FLAG test_collectible:first", "FIXTURE_WHEN_ROOM"])
	assert_false(first.take())
	assert_eq(WorldState.get_int(&"test_collectible:first"), 1)
	first.free()
	# An update put an action before the one that failed.
	var updated := _collectible(Vector2(-1000, -8000), &"test_collectible:changed", ["ADD_FLAG test_collectible:inserted", "ADD_FLAG test_collectible:first", "FIXTURE_WHEN_ROOM"])
	WorldState.set_value(&"test_collectible:room", true)
	assert_true(updated.take())
	assert_eq([WorldState.get_int(&"test_collectible:inserted"), WorldState.get_int(&"test_collectible:first")], [1, 2], "the changed actions run from the start")
	GameRules._actions.erase(&"FIXTURE_WHEN_ROOM")

func test_progress_kept_in_a_shape_it_does_not_know_starts_over() -> void:
	WorldState.set_value(&"test_collectible:odd:actions_done", {"done": 1, "actions": {}})
	var odd := _collectible(Vector2(-2000, -8000), &"test_collectible:odd", ["ADD_FLAG test_collectible:odd_first", "ADD_FLAG test_collectible:odd_second"])
	assert_true(odd.take(), "it is taken")
	assert_eq([WorldState.get_int(&"test_collectible:odd_first"), WorldState.get_int(&"test_collectible:odd_second")], [1, 1], "its actions all ran from the start")

func test_its_actions_are_checked_with_its_location() -> void:
	var good := _collectible(Vector2(-4000, -8000), &"", ["ADD_FLAG test_collectible:ran"])
	assert_eq(good.find_scene_problems(ContentDB, null), PackedStringArray())
	var bad := _collectible(Vector2(-3900, -8000), &"", ["NO_SUCH_ACTION"])
	var problems := bad.find_scene_problems(ContentDB, null)
	assert_eq(problems.size(), 1, "an unknown action is a problem")
	assert_string_contains(problems[0] if not problems.is_empty() else "", "collectible '%s'" % bad.name)

func _collectible(at: Vector2, flag: StringName, actions: Array[String]) -> Collectible:
	var collectible := Collectible.new()
	collectible.count_flag = FOUND
	collectible.world_flag = flag
	collectible.actions = PackedStringArray(actions)
	collectible.add_child(_box(Vector2(16, 16)))
	collectible.global_position = at
	add_child_autofree(collectible)
	return collectible

func _body(at: Vector2, player: bool) -> CharacterBody2D:
	var body := CharacterBody2D.new()
	body.add_child(_box(Vector2(10, 16)))
	if player:
		body.add_to_group("player")
	body.global_position = at
	add_child_autofree(body)
	return body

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
