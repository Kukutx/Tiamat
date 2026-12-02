extends GutTest

## Beacon Climb as it is played: the definition and its content, the ways
## between the levels, and each level climbed on real physics frames by the
## moves a player makes (a run, a jump at the edge, a ride, a climb, a stomp,
## a spring, a run over loose stones, leaps off a cleft's sides), finding the
## two feathers of each on the way and the one atop the summit's cleft, so a
## change to the player's jump or to a level that leaves a gap too wide, a
## ledge too high or a feather out of reach fails here; and the signs that
## tell how to play name controls the game has.

const LEVELS: Array[StringName] = [&"cliff_foot", &"windy_ledges", &"beacon_summit"]
const MOVES: Array[StringName] = [&"move_left", &"move_right", &"move_up", &"move_down"]
## How long a level's climb may take at most, in physics frames.
const CLIMB_FRAMES := 60 * 20
## The world tally of the feathers found.
const FEATHERS := &"feathers"

var _state: Dictionary
var _profile: Dictionary
var _level: Node

func before_each() -> void:
	_state = WorldState.to_save_data()
	WorldState.erase(FEATHERS)
	_profile = GameProfile.to_save_data()
	GameProfile.load_save_data({})

func after_each() -> void:
	for action: StringName in MOVES:
		Input.action_release(action)
	WorldState.load_save_data(_state)
	GameProfile.load_save_data(_profile)

func test_definition_names_registered_locations() -> void:
	var definition := GameDefinition.current()
	assert_not_null(definition, "tiamat/game_definition names a GameDefinition")
	assert_not_null(WorldLocationData.find(definition.start_location_id), "The start location is registered")
	assert_not_null(WorldLocationData.find(definition.home_location_id), "The home location is registered")

func test_content_passes_the_rules_check() -> void:
	var problems := GameRules.validate_content(ContentDB)
	assert_true(problems.is_empty(), "Content rule problems: %s" % [problems])

func test_the_player_runs_jumps_and_drops_through_planks() -> void:
	var player := (load("res://game/player/player.tscn") as PackedScene).instantiate() as SideViewPlayer
	assert_not_null(player, "the player is a SideViewPlayer")
	add_child_autofree(player)
	assert_ne(player.drop_through_mask, 0, "planks let it drop through")
	assert_eq(player.collision_mask & player.drop_through_mask, player.drop_through_mask, "and hold it otherwise")
	assert_not_null((player.get_node("InteractionController") as InteractionController).prompt_label, "the HUD shows what is near")

func test_every_way_leads_to_a_spawn_of_a_level() -> void:
	for id: StringName in LEVELS:
		var location := WorldLocationData.find(id)
		var spawns := _spawns(location)
		assert_has(spawns, location.default_spawn_id, "%s has its default spawn" % id)
		var level := (load(location.scene_path) as PackedScene).instantiate()
		for way: Node in level.find_children("*", "Area2D", true, false):
			var portal := way as ScenePortal
			if portal == null:
				continue
			var target := WorldLocationData.find(portal.target_location_id)
			assert_not_null(target, "%s's %s leads to a level" % [id, portal.name])
			if target != null:
				assert_has(_spawns(target), portal.target_spawn_id, "%s's %s leads to a spawn there" % [id, portal.name])
		level.free()

func test_every_sign_that_tells_how_to_play_names_controls_the_game_has() -> void:
	var named := 0
	for id: StringName in LEVELS:
		var level := (load(WorldLocationData.find(id).scene_path) as PackedScene).instantiate()
		for board: Node in level.find_children("*", "Label", true, false):
			var source := (board as Label).text
			for control: String in InputPromptService.controls_in(source):
				named += 1
				assert_true(control == InputPromptService.MOVE or GameSettings.bindings.get_control(StringName(control)) != null, "%s's %s names %s, a control of the game" % [id, board.name, control])
			if not InputPromptService.controls_in(source).is_empty():
				assert_true(board is ControlsLabel, "%s's %s names its controls as the device in use performs them" % [id, board.name])
		level.free()
	assert_gt(named, 0, "the signs name their controls")

func test_the_cliff_foot_is_climbed_with_jumps_a_plank_and_the_ladder() -> void:
	var player := await _play(&"cliff_foot")
	Input.action_press(&"move_right")
	assert_true(await _jump_at(player, 160.0, -24.0), "onto the rock")
	assert_true(await _jump_at(player, 274.0, 0.0, 328.0), "over the gap")
	Input.action_release(&"move_right")
	await _walk_to(player, 432.0)
	assert_true(await _jump_at(player, 0.0, -40.0), "up through the plank")
	Input.action_press(&"move_down")
	player.press_jump()
	player.release_jump()
	assert_true(await _until(func() -> bool: return player.is_on_floor() and _feet(player) > -1.0, 90), "and down through it")
	Input.action_release(&"move_down")
	await _walk_to(player, 568.0)
	Input.action_press(&"move_up")
	assert_true(await _until(func() -> bool: return player.is_climbing(), 10), "the ladder takes hold")
	assert_true(await _until(func() -> bool: return not player.is_climbing() and player.is_on_floor(), 180), "and climbs to the top")
	Input.action_release(&"move_up")
	assert_almost_eq(_feet(player), -80.0, 1.0, "on the cliff's height")
	await _walk_to(player, 900.0)
	assert_almost_eq(_feet(player), -80.0, 1.0, "which leads to the way on")
	assert_eq(WorldState.get_int(FEATHERS), 2, "the climb finds the level's feathers, on the rock and atop the ladder")
	await get_tree().process_frame
	assert_eq((player.get_node("HUD/Feathers") as Label).text, "Feathers 2/7", "which the HUD counts")

func test_the_windy_ledges_are_crossed_on_the_platform_the_planks_and_the_stones() -> void:
	var player := await _play(&"windy_ledges")
	var lift := _node(&"Lift1") as MovingPlatform
	await _walk_to(player, 210.0)
	assert_true(await _until(func() -> bool: return lift.global_position.x < 249.0, CLIMB_FRAMES), "the platform comes to the near side")
	await _walk_to(player, 240.0)
	assert_true(await _until(func() -> bool: return lift.global_position.x > 423.0, CLIMB_FRAMES), "and carries the player")
	assert_almost_eq(_feet(player), 0.0, 1.0, "standing on it")
	assert_true(await _stomp(player, _node(&"Beetle1") as SideViewPatroller), "onto the far side and onto the beetle there")
	assert_true(await _until(func() -> bool: return player.is_on_floor(), 120), "and down again")
	Input.action_release(&"move_right")
	await _walk_to(player, 500.0)
	Input.action_press(&"move_right")
	assert_true(await _jump_at(player, 548.0, -40.0), "onto the first plank")
	assert_true((_node(&"Checkpoint1") as SideViewCheckpoint).is_reached(), "past a flag")
	assert_true(await _jump_at(player, 612.0, -80.0), "the second")
	assert_true(await _jump_at(player, 700.0, -120.0), "and the third")
	Input.action_release(&"move_right")
	var flag := _node(&"Checkpoint2") as SideViewCheckpoint
	var stone := _node(&"Stone1") as CrumblingPlatform
	await _walk_to(player, 908.0)
	assert_true(flag.is_reached(), "past the second flag")
	assert_true(await _until(func() -> bool: return stone.is_gone(), 60), "a loose stone gives way under a player who stops on it")
	assert_true(await _until(func() -> bool: return player.global_position.distance_to(flag.global_position) < 1.0, 120), "and the flag brings them back")
	assert_true(await _until(func() -> bool: return not stone.is_gone(), CLIMB_FRAMES), "where the stone comes back")
	await _walk_to(player, 1060.0)
	assert_true((_node(&"Stone2") as CrumblingPlatform).is_gone(), "a run over the stones outruns them")
	assert_almost_eq(_feet(player), -120.0, 1.0, "to the way on")
	assert_eq(WorldState.get_int(FEATHERS), 2, "the crossing finds the level's feathers, on a plank and over the stones")

func test_the_spring_by_the_ladder_throws_the_player_onto_the_plank() -> void:
	var player := await _play(&"cliff_foot")
	player.global_position = Vector2(536.0, -9.0)
	await _frames(2)
	watch_signals(player)
	await _walk_to(player, 592.0)
	assert_signal_emit_count(player, "bounced", 1, "the spring throws the player")
	assert_true(await _until(func() -> bool: return player.is_on_floor() and absf(_feet(player) + 80.0) < 1.5, 120), "who lands on the plank")

func test_the_beacon_summit_is_climbed_and_its_beacon_lit() -> void:
	var player := await _play(&"beacon_summit")
	var lift := _node(&"Lift1") as MovingPlatform
	var beacon := _node(&"Beacon") as SideViewCheckpoint
	assert_false(beacon.is_reached())
	Input.action_press(&"move_right")
	assert_true(await _jump_at(player, 128.0, 0.0, 180.0), "over the spikes")
	Input.action_release(&"move_right")
	await _walk_to(player, 310.0)
	assert_true(await _until(func() -> bool: return lift.global_position.y > 3.9, CLIMB_FRAMES), "the lift comes down")
	await _walk_to(player, 360.0)
	assert_true(await _until(func() -> bool: return lift.global_position.y < -131.9, CLIMB_FRAMES), "and rises")
	assert_almost_eq(_feet(player), -136.0, 1.5, "with the player on it")
	Input.action_press(&"move_right")
	assert_true(await _jump_at(player, 462.0, -136.0, 516.0), "over the spikes on the ledge")
	Input.action_release(&"move_right")
	await _walk_to(player, 584.0)
	Input.action_press(&"move_up")
	assert_true(await _until(func() -> bool: return player.is_climbing(), 10), "the ladder takes hold")
	assert_true(await _until(func() -> bool: return not player.is_climbing() and player.is_on_floor(), 180), "and climbs to the summit")
	Input.action_release(&"move_up")
	await _walk_to(player, 900.0)
	assert_eq(WorldState.get_int(FEATHERS), 2, "the climb finds the level's feathers, over the spikes and on the summit")
	assert_true(beacon.is_reached(), "the beacon is lit")
	assert_true(WorldState.get_bool(beacon.world_flag), "and stays lit in this world")
	assert_true(GameProfile.is_unlocked(&"beacon_keeper"), "which is Beacon Keeper")
	assert_eq(GameProfile.get_int(&"beacons_lit"), 1, "counted among the beacons lit")
	assert_true(GameProfile.has_int(&"fastest_climb"), "and the climb's time kept as the fastest yet")
	assert_string_contains(RecordData.find(&"fastest_climb").get_value_text(), ":", "which reads as a time")

func test_the_cleft_over_the_summit_is_climbed_off_its_sides_to_a_feather() -> void:
	var player := await _play(&"beacon_summit")
	var feather := _node(&"Feather3") as Collectible
	# On the summit, as its climb (above) comes there.
	player.global_position = Vector2(720.0, -225.0)
	assert_true(await _until(func() -> bool: return player.is_on_floor(), 60), "on the summit")
	await _walk_to(player, 668.0)
	player.press_jump()
	assert_true(await _until(func() -> bool: return _feet(player) < -250.0, 30), "a jump takes the player up into the cleft")
	var toward := &"move_right"
	for leap: int in 8:
		Input.action_press(toward)
		if not await _until(func() -> bool: return player.is_on_wall_only(), 60):
			break
		player.release_jump()
		player.press_jump()
		Input.action_release(toward)
		toward = &"move_left" if toward == &"move_right" else &"move_right"
		if await _until(func() -> bool: return feather.is_taken(), 12):
			break
	player.release_jump()
	assert_true(feather.is_taken(), "leaping off one side and the other, the player climbs to the feather at its top")
	assert_eq(WorldState.get_int(FEATHERS), 1)

func test_a_feather_found_stays_found_and_all_seven_make_a_feather_finder() -> void:
	var player := await _play(&"cliff_foot")
	var feather := _node(&"Feather1") as Collectible
	player.global_position = feather.global_position
	assert_true(await _until(func() -> bool: return feather.is_taken(), 10), "the player takes a feather")
	assert_true(WorldState.get_bool(feather.world_flag), "for good in this world")
	_level.queue_free()
	await get_tree().process_frame
	await _play(&"cliff_foot")
	assert_false(_level.has_node(^"Feather1") and not (_node(&"Feather1") as Collectible).is_queued_for_deletion(), "it is gone when the level loads again")
	assert_true(_level.has_node(^"Feather2"), "while the other waits")
	assert_false(GameProfile.is_unlocked(&"feather_finder"), "Feather Finder starts locked")
	WorldState.set_value(FEATHERS, 6)
	assert_false(GameProfile.is_unlocked(&"feather_finder"), "six are not all")
	WorldState.set_value(FEATHERS, 7)
	assert_true(GameProfile.is_unlocked(&"feather_finder"), "seven feathers make a Feather Finder")

# Puts the level `id` in the tree, with its player standing where they come
# in.
func _play(id: StringName) -> SideViewPlayer:
	var location := WorldLocationData.find(id)
	_level = (load(location.scene_path) as PackedScene).instantiate()
	add_child_autofree(_level)
	var player := _level.get_node("Player") as SideViewPlayer
	await _until(func() -> bool: return player.is_on_floor(), 60)
	await _frames(1)
	return player

func _node(node_name: StringName) -> Node:
	return _level.get_node(NodePath(node_name))

# How high the player's feet are: the ground's top is 0, and up is less.
func _feet(player: SideViewPlayer) -> float:
	return player.global_position.y + 9.0

# Runs until the player is at `x` (from either side), and stops there.
func _walk_to(player: SideViewPlayer, x: float) -> void:
	var action := &"move_right" if x > player.global_position.x else &"move_left"
	var ahead := func() -> bool: return absf(player.global_position.x - x) < 2.0 or (player.global_position.x > x) == (action == &"move_right")
	Input.action_press(action)
	assert_true(await _until(ahead, CLIMB_FRAMES), "the player reaches %s" % x)
	Input.action_release(action)
	await _until(func() -> bool: return is_zero_approx(player.velocity.x), 30)

# Runs right at `beetle` and jumps to come down on it: false when the beetle
# is not stomped.
func _stomp(player: SideViewPlayer, beetle: SideViewPatroller) -> bool:
	Input.action_press(&"move_right")
	# A jump comes down to a beetle's height about this long after it leaves.
	var seconds := 0.58
	var close := func() -> bool: return beetle.global_position.x - player.global_position.x <= (player.get_move_speed() - beetle.speed * beetle.get_direction()) * seconds
	if not await _until(close, CLIMB_FRAMES):
		return false
	player.press_jump()
	var stomped := await _until(func() -> bool: return not is_instance_valid(beetle) or beetle.is_defeated(), 90)
	player.release_jump()
	return stomped

# Jumps once the player, running right, is at `x` (at once for 0), holding
# the jump, and waits until they stand with their feet at `height`, past
# `past` on the way.
func _jump_at(player: SideViewPlayer, x: float, height: float, past := -INF) -> bool:
	if not await _until(func() -> bool: return player.global_position.x >= x, CLIMB_FRAMES):
		return false
	player.press_jump()
	var landed := await _until(func() -> bool: return player.is_on_floor() and not player.is_rising() and player.global_position.x > past and absf(_feet(player) - height) < 1.5, 120)
	player.release_jump()
	return landed

func _frames(count: int) -> void:
	for _frame: int in count:
		await get_tree().physics_frame

func _until(condition: Callable, limit: int) -> bool:
	for _frame: int in limit:
		await get_tree().physics_frame
		if condition.call():
			return true
	return false

func _spawns(location: WorldLocationData) -> Array[StringName]:
	var level := (load(location.scene_path) as PackedScene).instantiate()
	var ids: Array[StringName] = []
	for spawn: Node in level.find_children("*", "Marker2D", true, false):
		if spawn is WorldSpawnPoint:
			ids.append((spawn as WorldSpawnPoint).spawn_id)
	level.free()
	return ids
