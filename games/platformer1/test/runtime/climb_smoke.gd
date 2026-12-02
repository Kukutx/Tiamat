extends "res://tiamat/core/test/runtime_smoke.gd"

## Plays Beacon Climb from a new game: the Cliff Foot names itself on the HUD
## beside the time played,
## its way leads to the Windy Ledges (Into the Wind), a fall there brings the
## player back where they came in and then at the flag they touched, coming
## down on the beetle there stomps it, the way
## on leads to the Beacon Summit (Above the Clouds), touching the beacon lights
## it (Beacon Keeper), a feather taken there shows on the HUD, and a save made
## then loads back with the beacon still lit and the feather still found after
## the player went down to the foot.

const FOOT_SCENE := "res://game/world/cliff_foot.tscn"
const LEDGES_SCENE := "res://game/world/windy_ledges.tscn"
const SUMMIT_SCENE := "res://game/world/beacon_summit.tscn"
const BEACON_FLAG := &"beacon:summit"
const FEATHERS := &"feathers"

func _init() -> void:
	smoke_name = "Climb smoke"
	save_directory = "user://climb_smoke"

func _run() -> void:
	var session := root.get_node("GameSession")
	var save_manager := root.get_node("SaveManager")
	var world_state := root.get_node("WorldState")
	var profile := root.get_node("GameProfile")
	var rules := root.get_node("GameRules")

	_check(rules.validate_content(root.get_node("ContentDB")).is_empty(), "The content has rule problems")
	_check(bool(session.start_new_game()), "New game did not start")
	if not await _arrive(FOOT_SCENE):
		return
	var place := current_scene.get_node("Player/HUD/Place") as Label
	_check(place.text.begins_with("Cliff Foot · 0:0"), "The HUD does not name the Cliff Foot and the time played: '%s'" % place.text)
	_check((current_scene.get_node("Player/HUD/Status") as Label).text.begins_with("Run with "), "The new game does not tell how to run and jump")

	await _walk_into(current_scene.get_node("Way1"))
	if not await _arrive(LEDGES_SCENE):
		return
	_check(_player_at(current_scene.get_node("Spawn1")), "The player did not come in at the foot's end of the ledges")
	_check(bool(profile.call("is_unlocked", &"into_the_wind")), "Reaching the ledges did not unlock Into the Wind")
	var player := get_first_node_in_group("player") as Node2D
	player.global_position = (current_scene.get_node("Fall") as Node2D).global_position
	if not await _settle(func() -> bool: return _player_at(current_scene.get_node("Spawn1"))):
		_fail("A fall did not bring the player back where they came in")
	var flag := current_scene.get_node("Checkpoint2") as Node2D
	player.global_position = flag.global_position
	await _frames(3)
	player.global_position = (current_scene.get_node("Fall") as Node2D).global_position
	if not await _settle(func() -> bool: return player.global_position.distance_to(flag.global_position) < 1.0):
		_fail("A fall did not bring the player back at the flag they touched")

	var beetle := current_scene.get_node("Beetle1") as Node2D
	player.global_position = beetle.global_position + Vector2(0, -30)
	if not await _settle(func() -> bool: return not is_instance_valid(beetle) or bool(beetle.call("is_defeated"))):
		_fail("Coming down on the beetle did not stomp it")

	await _walk_into(current_scene.get_node("Way2"))
	if not await _arrive(SUMMIT_SCENE):
		return
	_check(bool(profile.call("is_unlocked", &"above_the_clouds")), "Reaching the summit did not unlock Above the Clouds")
	var beacon := current_scene.get_node("Beacon")
	_check(not bool(beacon.call("is_reached")), "The beacon was lit before the player reached it")
	(get_first_node_in_group("player") as Node2D).global_position = (beacon as Node2D).global_position
	await _frames(3)
	_check(bool(beacon.call("is_reached")) and (beacon.get_node("Lit") as CanvasItem).visible, "Touching the beacon did not light it")
	_check(bool(world_state.get_bool(BEACON_FLAG)), "The lit beacon is not remembered")
	_check(bool(profile.call("is_unlocked", &"beacon_keeper")), "Lighting the beacon did not unlock Beacon Keeper")
	_check(int(profile.call("get_int", &"beacons_lit")) == 1 and bool(profile.call("has_int", &"fastest_climb")), "Lighting the beacon did not keep the records of the climb")
	var feather := current_scene.get_node("Feather2") as Node2D
	(get_first_node_in_group("player") as Node2D).global_position = feather.global_position
	if not await _settle(func() -> bool: return bool(feather.call("is_taken"))):
		_fail("Touching a feather did not take it")
	await process_frame
	var feathers := current_scene.get_node("Player/HUD/Feathers") as Label
	_check(feathers.visible and feathers.text == "Feathers 1/7", "The HUD does not count the feather: '%s'" % feathers.text)

	var problem: String = save_manager.write_save()
	_check(problem.is_empty(), "Save failed: %s" % problem)
	await _walk_into(current_scene.get_node("Way2"))
	if not await _arrive(FOOT_SCENE):
		return
	world_state.set_value(BEACON_FLAG, false)
	world_state.set_value(FEATHERS, 0)
	var loaded: bool = await save_manager.load_game()
	_check(loaded, "Load failed")
	if not await _arrive(SUMMIT_SCENE):
		return
	_check(bool(current_scene.get_node("Beacon").call("is_reached")), "The beacon was not lit after loading")
	var kept := current_scene.get_node_or_null("Feather2")
	_check(kept == null or kept.is_queued_for_deletion(), "The feather came back after loading")
	_check(int(world_state.get_int(FEATHERS)) == 1, "The feathers found were not kept")

func _player_at(spawn: Node2D) -> bool:
	return (get_first_node_in_group("player") as Node2D).global_position.distance_to(spawn.global_position) < 1.0

func _frames(count: int) -> void:
	for _frame: int in count:
		await physics_frame

# Waits physics frames until `condition` holds: false when it does not within
# a second.
func _settle(condition: Callable) -> bool:
	for _frame: int in 60:
		await physics_frame
		if condition.call():
			return true
	return false
