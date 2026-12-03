extends "res://tiamat/core/test/runtime_smoke.gd"

## Plays a game at random for a while, as a player who presses everything
## would: the soak of each game that extends this file by its path
## (`test/runtime/random_play_soak.gd`, setting `smoke_name`,
## `save_directory`, and `frames` or `play_seed` if it likes, in `_init()`).
## From a new game it holds one or two of the game's actions at a time for a
## moment each (its moves more often, while the player is in play; its uses,
## its attacks, its menus, and their arrows, accept and cancel; none a
## developer's, `debug_`), and now and then walks to a thing of the place (a
## way elsewhere, something to use) and uses it, so it goes from place to
## place. The last part of the run (`TOUCH_SHARE`) it plays as a phone player
## does, by touch, in the view a phone held sideways shows the game (the size
## it names for phones, as wide as a phone where a wider screen widens it): it
## holds the stick, presses the game's buttons and the corner one, and taps
## the buttons of what is open (a menu, a talk), none of a dialog window's.
## Whatever is open, in either part, must lie inside the view, as a phone
## shows it whole or not at all: what holds the player (a menu, a talk's
## balloon, a minigame's screen; `InputLock.get_top_owner()`) and each dialog
## window, a list's rows that scroll aside. Its choices come from a stream of its own seed, so a run that fails
## plays the same again (another seed plays another run:
## `TIAMAT_PLAY_SEED=7` in the environment), and so does the world of each new
## game where the game rolls a fresh one; up to its first travel, since a
## place loads in the background, for as many frames as the machine takes,
## and the run goes on from wherever play stands by then. An error the game
## prints fails it, as in every smoke. It accepts nothing in a dialog window (a quit, a
## return to the title), so it plays on to its end, and every `CHECK_EVERY`
## frames, and at the end, it checks that Back (`TouchControls.back_step()`,
## the corner button of a phone), pressed again and again, brings the game
## back to play from whatever is open: a menu, a talk, a minigame, a dialog
## window. A player is never stuck. It times the game's own work the while
## (`frame_cost_probe.gd`), in each place it plays in, travels left out: a
## place whose work cost more than `FRAME_BUDGET_MS` a frame, on average, in
## whatever the run did there (a crowd of creatures, a menu, a minigame),
## fails it. A failure tells what holds the game and the latest presses; a run
## that passes, the places it played in and what a frame cost in each.

## How often it checks that Back brings play back, in physics frames.
const CHECK_EVERY := 600
## The most presses of Back that may take.
const BACK_MOST := 12
## The physics frames it waits after a press of Back, for what it closes to
## go (a fade, a travel).
const BACK_WAIT := 30
## How many of the latest presses a failure tells.
const PRESSES_TOLD := 24
## The longest a new game may take to reach play, in physics frames.
const START_MOST := 600
## The actions that move the player, which it holds more often in play.
const MOVES: Array[StringName] = [&"move_left", &"move_right", &"move_up", &"move_down"]
## The share of its choices in play that walk to a thing of the place.
const WALK_SHARE := 0.3
## The longest it walks to one, in physics frames.
const WALK_MOST := 300
## How close to a thing counts as there, in the world's pixels.
const ARRIVED := 12.0
## The environment variable that plays another seed than `play_seed`.
const SEED_VARIABLE := "TIAMAT_PLAY_SEED"
## The script of the game's definition, whose `world_seed` it reads.
const GAME_DEFINITION := "res://tiamat/core/session/game_definition.gd"
## The share of the run, at its end, it plays by touch.
const TOUCH_SHARE := 0.5
## The finger on the stick, which also taps what is open (the engine makes a
## mouse of the first finger alone), and the finger on a touch button.
const STICK_FINGER := 0
const BUTTON_FINGER := 1
## The physics frames a layout that reaches outside the view is given to
## settle (a list just rebuilt, a line that wraps) before the run fails.
const SETTLE_FRAMES := 3
## The checks of the game's screens whose measures it shares.
const SCREEN_FIT := "res://tiamat/core/test/screen_fit.gd"
const MENU_FIT := "res://tiamat/core/test/menu_fit.gd"
## The actions of the menus it presses besides the game's own.
const MENU_ACTIONS: Array[StringName] = [&"ui_accept", &"ui_cancel", &"ui_up", &"ui_down", &"ui_left", &"ui_right"]

## How many physics frames it plays (60 a second).
var frames := 3600
## The seed of the stream its choices come from.
var play_seed := 1

var _random := RandomNumberGenerator.new()
var _held: Array[StringName] = []
var _played := 0
# The latest presses, for a failure: "<frame> <action>".
var _pressed: PackedStringArray = []
# The places it played in, by scene path: true.
var _places: Dictionary[String, bool] = {}
# Times the game's own work each frame, from the start of the run.
var _probe: Node
# What the game's own work cost in each place, by scene path: the
# milliseconds of its frames' process work and of its physics steps, and how
# many frames and steps it timed there.
var _costs: Dictionary[String, PackedFloat64Array] = {}
# The place of the frames it timed last.
var _timed_place := ""
# Whether it plays by touch now, and its fingers down: where each is, in the
# view.
var _by_touch := false
var _fingers: Dictionary[int, Vector2] = {}

func _run() -> void:
	var asked := OS.get_environment(SEED_VARIABLE)
	if asked.is_valid_int():
		play_seed = asked.to_int()
	_random.seed = play_seed
	_seed_new_games()
	_probe = FrameCostProbe.new()
	root.add_child(_probe)
	if not await _start_play():
		return
	var actions := _actions()
	print("%s: seed %d, %d frames, actions %s" % [smoke_name, play_seed, frames, ", ".join(actions)])
	var next_check := CHECK_EVERY
	while _played < frames:
		if not _by_touch and _played >= frames - int(frames * TOUCH_SHARE) and _in_play():
			_play_by_touch()
		if not await _shown_fits():
			return
		await _press_some(actions)
		if _played >= next_check:
			next_check += CHECK_EVERY
			if not await _back_to_play():
				return
	if await _back_to_play():
		print("%s: played %d frames in %s" % [smoke_name, _played, ", ".join(_places.keys().map(func(place: String) -> String: return place.get_file().get_basename()))])
		_check_costs()

# Books the frames the probe timed since it last asked to the place the
# player is in, but leaves out those of a travel and the first in a place:
# the work of loading and setting up a place is no frame of play there.
func _tally_costs() -> void:
	var place := _scene_name()
	var process: PackedFloat64Array = _probe.get(&"process_ms")
	var physics: PackedFloat64Array = _probe.get(&"physics_ms")
	_probe.set(&"process_ms", PackedFloat64Array())
	_probe.set(&"physics_ms", PackedFloat64Array())
	var arrived := current_scene != null and not bool(root.get_node("WorldTravel").call("is_traveling"))
	var settled := arrived and place == _timed_place
	# A travel forgets the place, so the first frames after it, which may
	# still hold the arrival's work, are left out too.
	_timed_place = place if arrived else ""
	if not settled:
		return
	_places[place] = true
	var cost: PackedFloat64Array = _costs.get(place, PackedFloat64Array([0.0, 0.0, 0.0, 0.0]))
	for ms: float in process:
		cost[0] += ms
	for ms: float in physics:
		cost[1] += ms
	cost[2] += process.size()
	cost[3] += physics.size()
	_costs[place] = cost

# Prints what a frame cost in each place, and fails the run where the game's
# own work cost more than `FRAME_BUDGET_MS` a frame on average.
func _check_costs() -> void:
	_tally_costs()
	for place: String in _costs:
		var cost := _costs[place]
		var where := place.get_file().get_basename()
		var process_ms := cost[0] / maxf(cost[2], 1.0)
		var physics_ms := cost[1] / maxf(cost[3], 1.0)
		print("Frame cost in %s: process %.2f ms, physics %.2f ms, over %d frames of play." % [where, process_ms, physics_ms, int(cost[2])])
		_check(process_ms <= FRAME_BUDGET_MS, "The game's own process work in %s cost %.2f ms a frame in play, over the budget of %.1f ms" % [where, process_ms, FRAME_BUDGET_MS])
		_check(physics_ms <= FRAME_BUDGET_MS, "The game's own physics work in %s cost %.2f ms a step in play, over the budget of %.1f ms" % [where, physics_ms, FRAME_BUDGET_MS])

# Starts a new game and waits until the player is in play there.
func _start_play() -> bool:
	if not bool(root.get_node("GameSession").call("start_new_game")):
		_fail("No new game started")
		return false
	for _frame: int in START_MOST:
		await physics_frame
		if _has_player() and not root.get_node("WorldTravel").call("is_traveling"):
			return await _back_to_play()
	_fail("The new game reached no place with a player in %d frames" % START_MOST)
	return false

# Has each new game of the run seed its world from the run's stream where the
# game fixes no world seed (`GameDefinition.world_seed` 0) and would roll a
# fresh one: so a run plays the same again in a game whose world differs from
# game to game. A game that fixes one keeps it.
func _seed_new_games() -> void:
	var session := root.get_node("GameSession")
	var after_random := int(session.get_script().get_script_constant_map()["NEW_GAME_ORDER_RANDOM"]) + 1
	session.call("register_new_game_step", &"play_seed", after_random, _seed_world)

func _seed_world() -> void:
	var definition := load(GAME_DEFINITION).call("current") as Resource
	if int(definition.get("world_seed")) == 0:
		root.get_node("GameRandom").call("set_seed", _random.randi_range(1, 0x7fffffff))

# The game's actions it presses: its own (none a developer's, `debug_`), and
# the menus'.
func _actions() -> Array[StringName]:
	var actions: Array[StringName] = []
	for action: StringName in InputMap.get_actions():
		var name := String(action)
		if not name.begins_with("ui_") and not name.begins_with("debug_"):
			actions.append(action)
	actions.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	for action: StringName in MENU_ACTIONS:
		if InputMap.has_action(action):
			actions.append(action)
	return actions

# Plays on as a phone player does: the touch controls show, in the view a
# phone held sideways shows (from play, so no dialog window stays where the
# view it opened in had its middle).
func _play_by_touch() -> void:
	_release_all()
	_by_touch = true
	root.get_node("InputPrompts").call("_set_using_touch", true)
	var screen_fit: GDScript = load(SCREEN_FIT)
	var phone: Vector2 = screen_fit.call("phone_size")
	if bool(screen_fit.call("widens")):
		phone.x = maxf(phone.x, roundf(phone.y * float(screen_fit.get(&"PHONE_ASPECT"))))
	root.content_scale_size = Vector2i(phone)
	print("%s: plays by touch in a view of %s from frame %d" % [smoke_name, root.content_scale_size, _played])

# Whether what is open lies inside the view (`_overflow()`), given a few
# frames to settle; false, with a failure, when it does not.
func _shown_fits() -> bool:
	if _overflow().is_empty():
		return true
	await _frames(SETTLE_FRAMES)
	var problems := _overflow()
	if problems.is_empty():
		return true
	_fail("After %d frames, what is open reaches outside the view %s: %s; %s" % [_played, root.get_visible_rect().size, ", ".join(problems), _describe()])
	return false

# The parts of what holds the player (a menu, a talk's balloon, a minigame's
# screen) and the dialog windows that reach outside the view, each with its
# rect; a list's rows that scroll are none.
func _overflow() -> PackedStringArray:
	var menu_fit: GDScript = load(MENU_FIT)
	var view := root.get_visible_rect()
	var problems := PackedStringArray()
	var holder := root.get_node("InputLock").call("get_top_owner") as Node
	if holder is Control or holder is CanvasLayer:
		problems.append_array(menu_fit.call("find_overflow", holder, view))
	for window: Window in root.get_embedded_subwindows():
		var line: String = menu_fit.call("find_window_overflow", window, view)
		if not line.is_empty():
			problems.append(line)
	return problems

# Holds one or two actions for a moment, then lets go.
func _press_some(actions: Array[StringName]) -> void:
	var in_play := _in_play()
	if in_play:
		_places[_scene_name()] = true
		if _random.randf() < WALK_SHARE:
			await _walk_to_something()
			return
	if _by_touch:
		await _touch_some(in_play)
		return
	var chosen: Array[StringName] = []
	for _choice: int in (1 if _random.randf() < 0.7 else 2):
		var action := _choose(actions, in_play)
		if not chosen.has(action):
			chosen.append(action)
	# A dialog window asks before what cannot be undone: a quit, a return to
	# the title. Its cancel and its arrows are pressed, never its accept.
	if _has_window():
		chosen.erase(&"ui_accept")
	for action: StringName in chosen:
		_press(action, true)
	var hold := _random.randi_range(10, 60) if in_play else _random.randi_range(2, 8)
	await _frames(hold)
	_release_all()
	await _frames(2)

# Walks the player toward a thing of the place (something to use, a way
# elsewhere), jumping now and then where it is higher, then uses what it
# reached: so the run goes from place to place and opens what they hold.
func _walk_to_something() -> void:
	var player := get_first_node_in_group(&"player") as Node2D
	var things := _things()
	if player == null or things.is_empty():
		return
	var thing := things[_random.randi_range(0, things.size() - 1)]
	for _step: int in WALK_MOST / 6:
		if not _in_play() or not is_instance_valid(thing) or not is_instance_valid(player):
			break
		var to := thing.global_position - player.global_position
		if to.length() < ARRIVED:
			break
		var jump := to.y < -ARRIVED / 2.0 and _random.randf() < 0.3
		if _by_touch:
			_lift(BUTTON_FINGER)
			_hold_stick(to.normalized())
			if jump:
				_hold_button(&"jump")
		else:
			_release_all()
			if absf(to.x) > ARRIVED / 2.0:
				_press(&"move_right" if to.x > 0.0 else &"move_left", true)
			if absf(to.y) > ARRIVED / 2.0:
				_press(&"move_down" if to.y > 0.0 else &"move_up", true)
			if jump and InputMap.has_action(&"jump"):
				_press(&"jump", true)
		await _frames(6)
	_release_all()
	if not _in_play():
		return
	if _by_touch:
		_hold_button(&"interact")
	elif InputMap.has_action(&"interact"):
		_press(&"interact", true)
	await _frames(3)
	_release_all()

# By touch: in play, holds the stick one way, a button of the game's, or both,
# or presses the corner button (a pause); where something holds the player,
# what it shows (a minigame's buttons and stick), or taps one of the buttons
# of what is open, or somewhere in the view, or the corner button (Back).
# Then lets go.
func _touch_some(in_play: bool) -> void:
	var touch := root.get_node("TouchControls")
	var shown: Array[StringName] = touch.call("get_shown_actions")
	var stick := touch.call("get_stick") as Control
	var roll := _random.randf()
	var tappable: Array[Control] = []
	if not in_play:
		tappable = _tappable()
	if roll < 0.9 and (in_play or (roll < 0.4 and not shown.is_empty())):
		if roll < 0.65 and stick.is_visible_in_tree():
			_hold_stick(Vector2.from_angle(_random.randf() * TAU))
		if (roll >= 0.45 or not stick.is_visible_in_tree()) and not shown.is_empty():
			_hold_button(shown[_random.randi_range(0, shown.size() - 1)])
	elif roll < 0.75 and not tappable.is_empty() and not _has_window():
		_tap(tappable[_random.randi_range(0, tappable.size() - 1)])
	elif roll < 0.85 and not _has_window():
		var view := root.get_visible_rect()
		_touch(STICK_FINGER, view.position + Vector2(_random.randf(), _random.randf()) * view.size, true, "the view")
	else:
		_hold_button(StringName(touch.call("back_action")))
	await _frames(_random.randi_range(10, 60) if in_play else _random.randi_range(2, 8))
	_release_all()
	await _frames(2)

# The buttons a finger may tap where something holds the player (a menu, a
# talk's answers): those that show and are open, in the view, none of a
# dialog window's (only Back closes one) nor of the touch controls.
func _tappable() -> Array[Control]:
	var touch := root.get_node("TouchControls")
	var view := root.get_visible_rect()
	var found: Array[Control] = []
	for node: Node in root.find_children("*", "BaseButton", true, false):
		var button := node as BaseButton
		if button.disabled or not button.is_visible_in_tree() or button.get_window() != root or touch.is_ancestor_of(button):
			continue
		if view.has_point(button.get_global_transform_with_canvas() * (button.size * 0.5)):
			found.append(button)
	return found

# Puts the stick's finger on the stick, pushed toward `direction`.
func _hold_stick(direction: Vector2) -> void:
	var stick := root.get_node("TouchControls").call("get_stick") as Control
	if not stick.is_visible_in_tree():
		return
	var center: Vector2 = stick.call("get_center")
	if not _fingers.has(STICK_FINGER):
		_touch(STICK_FINGER, center, true, "the stick")
	_drag(STICK_FINGER, center + direction * float(stick.get("radius")))

# Puts a finger on the touch button of `action` while one shows.
func _hold_button(action: StringName) -> void:
	var button := root.get_node("TouchControls").call("get_button", action) as Control
	if button == null or _fingers.has(BUTTON_FINGER):
		return
	var center: Vector2 = button.call("get_center")
	_touch(BUTTON_FINGER, center, true, "the %s button" % action)

# Taps `control` (lifted with the other fingers).
func _tap(control: Control) -> void:
	_touch(STICK_FINGER, control.get_global_transform_with_canvas() * (control.size * 0.5), true, "%s '%s'" % [control.name, (control as Button).text if control is Button else ""])

# A finger `index` down or up at `at`, a point of the view, as the screen
# sends it: in the window's coordinates.
func _touch(index: int, at: Vector2, pressed: bool, what := "") -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = root.get_final_transform() * at
	event.pressed = pressed
	Input.parse_input_event(event)
	if pressed:
		_fingers[index] = at
		_tell("touch %s" % what)
	else:
		_fingers.erase(index)

func _drag(index: int, at: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = root.get_final_transform() * at
	Input.parse_input_event(event)
	_fingers[index] = at

func _lift(index: int) -> void:
	if _fingers.has(index):
		_touch(index, _fingers[index], false)

# The things of the place the player may walk to: what they use (an
# `Interactable`) and the ways elsewhere (a `ScenePortal`, or the trigger of a
# doorway that names where it goes, as a game's imported one does), told
# apart by what they have, since a main loop names no class.
func _things() -> Array[Node2D]:
	var things: Array[Node2D] = []
	if current_scene == null:
		return things
	for node: Node in current_scene.find_children("*", "Area2D", true, false):
		var area := node as Area2D
		if area.is_visible_in_tree() and (area.has_signal(&"interacted") or &"target_location_id" in area or &"target_location_id" in area.get_parent()):
			things.append(area)
	return things

func _choose(actions: Array[StringName], in_play: bool) -> StringName:
	if in_play and _random.randf() < 0.5:
		var moves := MOVES.filter(func(action: StringName) -> bool: return InputMap.has_action(action))
		if not moves.is_empty():
			return moves[_random.randi_range(0, moves.size() - 1)]
	return actions[_random.randi_range(0, actions.size() - 1)]

# Presses Back until play goes on, as a player stuck in something would; a
# scene of the game's own with no player (a title, an ending) starts a new
# game. False, with a failure, when play does not come back.
func _back_to_play() -> bool:
	_release_all()
	var touch := root.get_node("TouchControls")
	for _press_count: int in BACK_MOST:
		await _frames(BACK_WAIT)
		if _in_play():
			return true
		if not _has_player() and String(touch.call("back_action")).is_empty():
			print("%s: left play for %s after %d frames; a new game starts" % [smoke_name, _scene_name(), _played])
			return await _start_play()
		touch.call("back_step")
	_fail("After %d frames, %d presses of Back left the game out of play: %s" % [_played, BACK_MOST, _describe()])
	return false

# What holds the game out of play, for a failure: the locks, the dialog
# windows open, the focus and the scene.
func _describe() -> String:
	var windows: PackedStringArray = []
	for window: Window in root.get_embedded_subwindows():
		windows.append("%s '%s'" % [window.get_path(), window.title])
	var focus := root.gui_get_focus_owner()
	return "locks %s, windows [%s], focus %s, in %s; the latest presses: %s" % [
		root.get_node("InputLock").call("get_reasons"), ", ".join(windows),
		focus.get_path() if focus != null else "none", _scene_name(), ", ".join(_pressed)]

# Whether the player plays: in a place, nothing holding the controls, no
# dialog window open.
func _in_play() -> bool:
	return _has_player() and not bool(root.get_node("InputLock").call("is_locked")) and not _has_window() and not bool(root.get_node("WorldTravel").call("is_traveling"))

func _has_player() -> bool:
	return get_first_node_in_group(&"player") != null

func _has_window() -> bool:
	return not root.get_embedded_subwindows().is_empty()

func _scene_name() -> String:
	return current_scene.scene_file_path if current_scene != null else "no scene"

func _press(action: StringName, pressed: bool) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = pressed
	event.strength = 1.0 if pressed else 0.0
	Input.parse_input_event(event)
	if pressed:
		_held.append(action)
		_tell(String(action))

# Keeps `what` it pressed among the latest, for a failure.
func _tell(what: String) -> void:
	_pressed.append("%d %s%s" % [_played, what, " (window)" if _has_window() else ""])
	if _pressed.size() > PRESSES_TOLD:
		_pressed.remove_at(0)

func _release_all() -> void:
	var held := _held.duplicate()
	_held.clear()
	for action: StringName in held:
		_press(action, false)
	for index: int in _fingers.keys():
		_lift(index)

func _frames(count: int) -> void:
	for _frame: int in count:
		await physics_frame
		_played += 1
		_tally_costs()
