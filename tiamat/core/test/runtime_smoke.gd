extends SceneTree

## What the runtime smokes of every game share. A script under a game's
## `test/runtime/`, which validation runs as the main loop, extends this file
## by its path, since a main loop compiles before the autoloads exist and
## names no class: `extends "res://tiamat/core/test/runtime_smoke.gd"`. It
## sets `smoke_name` and `save_directory` in `_init()` and writes its steps in
## `_run()`. The smoke reads English text, plays with the default settings
## whatever the player's own file says (a key bound anew, the stick at the
## right, reduced motion), keeps its saves, profile and settings in
## `save_directory` (deleted before and after), so the player's stay as they
## were, and quits with 1 when a check failed. In each place it arrives in
## (`_arrive()`) it times the game's own work for a while (`_time_frames()`):
## a place whose work grew past `FRAME_BUDGET_MS` a frame fails the smoke.
## What the game prints as an error or a warning while the smoke runs
## (`error_catcher.gd`) fails it too, at its end, or where a smoke asks
## sooner (`_printed_nothing()`) with what it was doing then. A game that
## quits by itself before the smoke's end (a Quit button that asks nothing)
## fails it as well, told with what the smoke last did (`_last_words()`),
## rather than end it early with nothing failed.

const FrameCostProbe := preload("res://tiamat/core/test/frame_cost_probe.gd")
const ErrorCatcher := preload("res://tiamat/core/test/error_catcher.gd")
## The most the game's own work may cost a frame, on average, in a place the
## smoke arrives in, in milliseconds. The games' places cost about a tenth of
## a millisecond: a slow machine stays far below it, and a place whose work
## grew out of hand (a creature that searches every other one each frame)
## fails, before a phone shows it.
const FRAME_BUDGET_MS := 4.0
## How many frames the smoke times in a place it arrives in.
const TIMED_FRAMES := 60

## The longest the smoke waits for the audio server to let go of the sounds
## it stopped, in milliseconds of real time (`_silence()`).
const AUDIO_RELEASE_MSEC := 5000

## The name the smoke reports itself by.
var smoke_name := "Runtime smoke"
## Where the smoke keeps its saves, profile and settings.
var save_directory := "user://runtime_smoke"
## The seconds each of the game's fades takes (`Transition.fade_seconds` as
## the game set it), which the smoke plays without.
var game_fade_seconds := 0.0

var _failed := false
# Whether the smoke reached its end, so a quit before it is the game's.
var _ended := false
# What the engine prints as an error or a warning, from the start.
var _catcher: ErrorCatcher

func _initialize() -> void:
	_catcher = ErrorCatcher.new(smoke_name)
	OS.add_logger(_catcher)
	_run_smoke.call_deferred()

## The smoke's steps.
func _run() -> void:
	await process_frame

# The game quit before the smoke's end: the smoke fails, as the tree is
# already gone, with what it last did.
func _finalize() -> void:
	if _ended:
		return
	push_error("%s: the game quit before the smoke ended%s" % [smoke_name, _last_words()])
	quit(1)

## What the smoke last did, told when the game quits before its end, with
## its separator ("; the latest presses: ..."), or "". The tree is gone by
## then: it reads only what the smoke kept itself.
func _last_words() -> String:
	return ""

## Records a failure when `condition` does not hold.
func _check(condition: bool, message: String) -> void:
	if not condition:
		_fail(message)

func _fail(message: String) -> void:
	_failed = true
	push_error("%s: %s" % [smoke_name, message])

## Fails the smoke on each error or warning the game printed since it last
## asked (`error_catcher.gd`), told with `context` (what it was doing): false
## when there was one.
func _printed_nothing(context := "") -> bool:
	var printed := _catcher.take()
	if printed.is_empty():
		return true
	_fail("The game printed %d error(s) or warning(s): %s%s" % [printed.size(), " | ".join(printed), "; " + context if not context.is_empty() else ""])
	return false

## Waits until the travel to `scene_path` is over: false when it is not over
## within `frames` frames.
func _arrive(scene_path: String, frames := 300) -> bool:
	var travel := root.get_node("WorldTravel")
	for _frame: int in frames:
		if current_scene != null and current_scene.scene_file_path == scene_path and not travel.is_traveling():
			await process_frame
			await _time_frames(scene_path.get_file().get_basename())
			return true
		await process_frame
	_fail("Did not arrive at %s" % scene_path)
	return false

## Times the game's own work for `TIMED_FRAMES` frames where the player now
## is (`frame_cost_probe.gd`), prints it, and fails the smoke when its process
## or physics steps cost more than `FRAME_BUDGET_MS` a frame on average.
func _time_frames(where: String) -> void:
	var probe: Node = FrameCostProbe.new()
	root.add_child(probe)
	for _frame: int in TIMED_FRAMES:
		await process_frame
	print("Frame cost in %s: %s." % [where, probe.call(&"describe")])
	for step: String in ["process", "physics"]:
		var cost := float(probe.call("mean_%s_ms" % step))
		_check(cost <= FRAME_BUDGET_MS, "The game's own %s work in %s cost %.2f ms a frame, over the budget of %.1f ms" % [step, where, cost, FRAME_BUDGET_MS])
	probe.free()

## Puts the player on `portal` (a `ScenePortal`) once portals take the
## player again after an arrival, so the player walks through it.
func _walk_into(portal: Node2D) -> void:
	var travel := root.get_node("WorldTravel")
	var deadline := Time.get_ticks_msec() + 3000
	while not bool(travel.call("can_enter_portal")) and Time.get_ticks_msec() < deadline:
		await process_frame
	(get_first_node_in_group("player") as Node2D).global_position = portal.global_position

## Loads the player's own save in the active slot, as the load menu does for
## it: true when it loaded. A travel after the save may write an autosave a
## few seconds of real time later (`AutoSaveService.MIN_SAVE_GAP_MSEC`), on a
## slow run, and a load of the latest would take that one instead.
func _load_own_save() -> bool:
	var save_manager := root.get_node("SaveManager")
	var kinds: Dictionary = (save_manager.get_script() as Script).get_script_constant_map()["SaveKind"]
	return bool(await save_manager.load_game(kinds["MANUAL"]))

## Uses `interactable` as the player does.
func _use(interactable: Node) -> void:
	interactable.call("interact", get_first_node_in_group("player"))

## Deletes the smoke's saves, profile and settings.
func _cleanup() -> void:
	var save_manager := root.get_node("SaveManager")
	for slot in range(1, int(save_manager.call("get_slot_count")) + 1):
		save_manager.delete_slot(slot)
	# Each written first, so nothing waits to be written when the smoke quits.
	var profile := root.get_node("GameProfile")
	profile.call("write_now")
	var settings := root.get_node("GameSettings")
	settings.call("save_settings")
	for written: String in [String(profile.get("profile_path")), String(settings.get("settings_path"))]:
		for path: String in [written, written + ".tmp"]:
			if path.begins_with(save_directory) and FileAccess.file_exists(path):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

# Stops every sound, then waits until the audio server has let go of each
# one that played: quitting while the server still holds a playback leaks it,
# which fails the run. The server lets go as its own thread mixes, in real
# time, so the wait is for each playback itself rather than a count of frames,
# which run as fast as they can headless and can all pass between two mixes
# on a busy machine.
func _silence() -> void:
	var playing := _playbacks()
	var audio := root.get_node("GameAudio")
	audio.call("stop_music")
	audio.call("stop_all_sfx")
	for _frame: int in 3:
		await process_frame
	playing.append_array(_playbacks())
	for node: Node in _audio_players():
		node.call("stop")
		node.set("stream", null)
	var deadline := Time.get_ticks_msec() + AUDIO_RELEASE_MSEC
	while playing.any(func(playback: WeakRef) -> bool: return playback.get_ref() != null):
		if Time.get_ticks_msec() > deadline:
			_fail("The audio server still held a sound %d ms after it stopped" % AUDIO_RELEASE_MSEC)
			return
		await process_frame

# What each sound player in the tree plays now, held weakly so the wait for
# the server to let go of it does not hold it itself.
func _playbacks() -> Array[WeakRef]:
	var found: Array[WeakRef] = []
	for node: Node in _audio_players():
		if bool(node.call("has_stream_playback")):
			found.append(weakref(node.call("get_stream_playback")))
	return found

func _audio_players() -> Array[Node]:
	var players := root.find_children("*", "AudioStreamPlayer", true, false)
	players.append_array(root.find_children("*", "AudioStreamPlayer2D", true, false))
	return players

func _run_smoke() -> void:
	# The default settings, kept apart: the first hint shows, every key is
	# where the game binds it, whatever the player's own file says.
	var settings := root.get_node("GameSettings")
	settings.set("settings_path", save_directory.path_join("settings.json"))
	settings.call("reset_all")
	# The checks compare text with the English source strings.
	settings.set("locale", "en")
	TranslationServer.set_locale("en")
	# Travels change scenes behind the transition as in play, without its fades.
	var transition := root.get_node("Transition")
	game_fade_seconds = float(transition.get("fade_seconds"))
	transition.set("fade_seconds", 0.0)
	var save_manager := root.get_node("SaveManager")
	save_manager.save_directory = save_directory
	save_manager.select_slot(1)
	var profile := root.get_node("GameProfile")
	profile.set("profile_path", save_directory.path_join("profile.json"))
	_cleanup()
	profile.call("load_profile")
	await _run()
	await _silence()
	_cleanup()
	_printed_nothing()
	OS.remove_logger(_catcher)
	_ended = true
	if _failed:
		quit(1)
		return
	print("%s passed." % smoke_name)
	quit(0)
