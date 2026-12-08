extends "res://tiamat/core/test/runtime_smoke.gd"

## Plays a game at random for a while, as a player who presses everything
## would: the soak of each game that extends this file by its path
## (`test/runtime/random_play_soak.gd`, setting `smoke_name`, `save_directory`,
## and `frames` or `play_seed` if it likes, in `_init()`). From a new game it
## holds one or two of the game's actions at a time for a moment each (its
## moves more often, while the player is in play; its uses, its attacks, its
## menus, and their arrows, accept and cancel; none a developer's, `debug_`),
## and now and then walks to a thing of the place (a way elsewhere, something
## to use) and uses it, so it goes from place to place, with each line of the
## game's English a third longer, as a long translation has it
## (`menu_fit.gd`). A share of those steps (`MOUSE_SHARE`) it plays with the
## mouse instead, as a desktop player does (`mouse_hand.gd`): it points near
## the player, at a thing of the place or at a control of the screen in play,
## at a control of what is open, or anywhere, and clicks either button, turns
## the wheel or drags there. A game nobody walks (cards, a desk pet) is in
## play in a location of its own with no player in it. The part before the last (`PAD_SHARE`) it plays with a
## gamepad of a maker it draws (an Xbox, a PlayStation or a Nintendo pad):
## each action by a button or a way of a stick the input map gives it on a
## pad, so the prompts name the pad's buttons as its maker prints them and
## the menus step by the d-pad and the stick, as the engine reads them; an action no pad
## presses it leaves alone then. The last part of the run (`TOUCH_SHARE`) it
## plays as a phone player does, by touch, in the view a phone held sideways shows the
## game (the size it names for phones, as wide as a phone where a wider screen
## widens it), in the game's next language after its English
## (`GameLocales.supported()`), switched to as a player does in the settings:
## it holds the stick, presses the game's buttons and the corner one, and taps
## the buttons of what is open (a menu, a talk), none of a dialog window's. Whatever is open, in either part, must lie inside the view, as a
## phone shows it whole or not at all: what holds the player (a menu, a talk's
## balloon, a minigame's screen; `InputLock.get_top_owner()`) and each dialog
## window, a list's rows that scroll aside. Played with keys or a pad, what
## holds the player and has controls to use (a menu, a talk's answers) must hold the
## focus on one of its own that is not disabled, as a gamepad needs
## (`menu_fit.gd`), whatever the run did in it. It plays under settings it
## draws as a player sets them (`play_settings.gd`): switches turned, a text
## speed, the touch controls' size, the game's options, its fades half the
## time, and half the time a clock that passes the day in a minute, so it
## meets the evening and the next day in whatever it has open; a run that
## passes tells where the clock stood as play started and where it ends. Its
## choices come from a stream of its own seed, so a run that fails plays the
## same again with its seed and its length (another seed plays
## another run: `TIAMAT_PLAY_SEED=7` in the environment; another length plays
## that long: `TIAMAT_PLAY_FRAMES=36000`, ten minutes counted from the start of
## play, its checks included, and never under `CHECK_EVERY`), and so does the
## world of each new game where the game rolls a fresh one; up to its first
## travel, since a place loads in the background, for as many frames as the
## machine takes, and the run goes on from wherever play stands by then. An
## error or a warning the game prints fails it, as in every smoke, at the
## step it printed it in, told with the latest presses. A dialog window (a
## load, a return to the title, a quit) it mostly cancels, and says yes to now
## and then (`YES_SHARE`); a quit (`GameSession.quit_game()`) ends no run: the
## player starts the game again, as after the system ended it away, and
## continues the slot on the title they returned to. And `AWAYS` times, at frames drawn at random, it sends the game away as a
## phone or a browser tab does (`_go_away()`): the game must come back to it,
## or start again on its title and continue the slot with a player in the
## world; `TURNS` times too it turns the view to another shape the game shows
## (as wide as a phone, as tall as a tablet, or back), as a window resized or
## a tablet turned does, whatever is open, which must fit the new view, a
## dialog window in its middle. Every `CHECK_EVERY` frames, and at the end, it
## checks that Back (`TouchControls.back_step()`, the corner button of a
## phone), pressed again and again, brings the game back to play from
## whatever is open: a menu, a talk, a minigame, a dialog window. A player is
## never stuck. It times the
## game's own work the while (`frame_cost_probe.gd`), in each place it plays
## in, travels left out: a place whose work cost more than `FRAME_BUDGET_MS` a
## frame, on average, in whatever the run did there (a crowd of creatures, a
## menu, a minigame), fails it. Once it played, it reads the save of where it
## stands back edited by hand, `EDITS_EACH` of the values of each section in
## turn made another kind of value or taken out, loads `SCRAMBLED_LOADS` saves
## edited all over in full, the place opened anew (`save_edits.gd`), and then
## the save as it was: the error a section or a thing of the place prints
## that reads a value in a shape it did not write fails it. A failure tells what holds the game and the
## latest presses; a run that passes, the places it played in and what a frame
## cost in each.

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
## The environment variable that plays another number of frames than `frames`.
const FRAMES_VARIABLE := "TIAMAT_PLAY_FRAMES"
## The script of the game's definition, whose `world_seed` it reads.
const GAME_DEFINITION := "res://tiamat/core/session/game_definition.gd"
## The script of the languages a game speaks: the keys play in its English,
## lengthened, and the touch part in the next.
const GAME_LOCALES := "res://tiamat/core/settings/game_locales.gd"
## The share of the run, at its end, it plays by touch.
const TOUCH_SHARE := 0.5
## The share of the run, before the touch part, it plays with a gamepad.
const PAD_SHARE := 0.2
## The share of its steps with keys (before the gamepad's part) it plays with
## the mouse instead, as a desktop player plays with both.
const MOUSE_SHARE := 0.25
## How far from the player it points the mouse in play, at most, in pixels of
## the view: about where a player aims what they use.
const MOUSE_REACH := 40.0
## The physics frames a layout that reaches outside the view is given to
## settle (a list just rebuilt, a line that wraps) before the run fails.
const SETTLE_FRAMES := 3
## The checks of the game's screens whose measures it shares.
const SCREEN_FIT := "res://tiamat/core/test/screen_fit.gd"
const MENU_FIT := "res://tiamat/core/test/menu_fit.gd"
## Its fingers on the screen while it plays by touch.
const TouchFingers := preload("res://tiamat/core/test/touch_fingers.gd")
const MouseHand := preload("res://tiamat/core/test/mouse_hand.gd")
const PadHand := preload("res://tiamat/core/test/pad_hand.gd")
const SaveEdits := preload("res://tiamat/core/test/save_edits.gd")
const PlaySettings := preload("res://tiamat/core/test/play_settings.gd")
## How many of the values of each part of the save (a section, the header)
## it edits by hand once it played (`save_edits.gd`).
const EDITS_EACH := 64
## How many saves edited all over it then loads in full (`save_edits.gd`).
const SCRAMBLED_LOADS := 4
## How many times, at frames drawn at random, it sends the game away
## (`_go_away()`).
const AWAYS := 3
## What the system tells a game it leaves for another app, a tab or the home
## screen, in turn; and what it tells one the player comes back to.
const AWAY_NOTIFICATIONS: Array[int] = [Node.NOTIFICATION_APPLICATION_FOCUS_OUT, Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT, Node.NOTIFICATION_APPLICATION_PAUSED]
const BACK_NOTIFICATIONS: Array[int] = [Node.NOTIFICATION_APPLICATION_RESUMED, Node.NOTIFICATION_APPLICATION_FOCUS_IN, Node.NOTIFICATION_WM_WINDOW_FOCUS_IN]
## The share of its steps over a dialog window that say yes to it
## (`_say_yes()`): a load, a return to the title, a quit, the settings put
## back, a sale. The rest cancel it or move along its buttons.
const YES_SHARE := 0.1
## How many times, at frames drawn at random, it turns the view to another
## shape the game shows (`_turn_view()`), whatever is open.
const TURNS := 2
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
# The places it saw a player walk, by scene path: true.
var _walked: Dictionary[String, bool] = {}
# Times the game's own work each frame, from the start of the run, and books
# it to the place it was played in.
var _probe: Node
# The world's clock as play started (`GameClock.get_time_text()`), told with
# where it stands at the end, so a run tells how much of the day it played.
var _clock_from := ""
# Whether it plays by touch now, and its fingers on the screen.
var _by_touch := false
var _fingers: TouchFingers
# Its hand on the mouse, while it plays with keys.
var _hand: MouseHand
# Whether it plays with a gamepad now; the actions a pad presses; and the
# pad in its hands.
var _by_pad := false
var _pad_actions: Array[StringName] = []
var _pad: PadHand
# The frames it sends the game away at, the latest first; and how many times
# the player came back to it as it was, and started it again and continued,
# from the autosave it wrote on leaving or from an older save.
var _aways: Array[int] = []
var _came_back := 0
var _continued := 0
var _continued_older := 0
# How many times the game asked to quit (`GameSession.quitting`), and how
# many of them the player started it again after; how many times it pressed
# yes to a dialog window, and returned to the title.
var _quits_asked := 0
var _quits := 0
var _yeses := 0
var _titles := 0
# The frames it turns the view at, the latest first; and the size of the
# view it plays in, which the shapes it turns to are drawn about.
var _turns: Array[int] = []
var _view_base := Vector2.ZERO

func _run() -> void:
	var asked := OS.get_environment(SEED_VARIABLE)
	if asked.is_valid_int():
		play_seed = asked.to_int()
	var length := OS.get_environment(FRAMES_VARIABLE)
	if length.is_valid_int() and length.to_int() > 0:
		# Its checks of Back count in its frames: a run shorter than the time
		# between two would play none.
		frames = maxi(length.to_int(), CHECK_EVERY)
	_random.seed = play_seed
	var settings := PlaySettings.draw(root, _random, game_fade_seconds)
	# Told before the new game starts, so a run that never reaches play tells
	# them too.
	print("%s: plays with %s" % [smoke_name, ", ".join(settings)])
	_fingers = TouchFingers.new(root)
	_fingers.told = _tell
	_hand = MouseHand.new(root)
	_hand.told = _tell
	_pad = PadHand.new(_random)
	_seed_new_games()
	var session := root.get_node("GameSession")
	session.set(&"quits", false)
	session.connect(&"quitting", func() -> void: _quits_asked += 1)
	_probe = FrameCostProbe.new()
	root.add_child(_probe)
	load(MENU_FIT).call("show_text", self, load(GAME_LOCALES).get("SOURCE"), true)
	if not await _start_play():
		return
	_clock_from = _clock_text()
	var actions := _actions()
	print("%s: seed %d, %d frames, actions %s" % [smoke_name, play_seed, frames, ", ".join(actions)])
	for _away: int in AWAYS:
		_aways.append(_random.randi_range(BACK_WAIT, frames - 1))
	_aways.sort()
	_aways.reverse()
	for _turn: int in TURNS:
		_turns.append(_random.randi_range(1, frames - 1))
	_turns.sort()
	_turns.reverse()
	_view_base = Vector2(root.content_scale_size)
	var next_check := CHECK_EVERY
	while _played < frames:
		if not _by_touch and _played >= frames - int(frames * TOUCH_SHARE) and _in_play():
			_play_by_touch()
		elif not _by_pad and not _by_touch and _played >= frames - int(frames * (TOUCH_SHARE + PAD_SHARE)) and _in_play():
			_play_by_pad(actions)
		if not await _open_is_sound():
			return
		await _press_some(actions)
		# What the press printed fails the run here, before Back, a restart
		# or a turn of the view moves on.
		if not _printed_nothing(_describe()):
			return
		if _quits_asked > _quits:
			_quits = _quits_asked
			if not await _play_on("quit"):
				return
		elif _on_title():
			_titles += 1
			if not await _play_on("returned to its title"):
				return
		# A turn due waits a while for something to be open, where a view
		# that changes shape shows the most.
		while not _turns.is_empty() and _played >= _turns.back() and (not _in_play() or _played >= _turns.back() + CHECK_EVERY):
			_turns.pop_back()
			if not await _turn_view():
				return
		if _played >= next_check:
			next_check += CHECK_EVERY
			if not await _back_to_play():
				return
		# A restart, and a check of Back, play on past the next frame drawn:
		# each one due goes now, so all go before the run's last frame.
		while not _aways.is_empty() and _played >= _aways.back():
			_aways.pop_back()
			if not await _go_away():
				return
	# A turn still waiting for something to be open turns the view now.
	while not _turns.is_empty():
		_turns.pop_back()
		if not await _turn_view():
			return
	if await _back_to_play():
		print("%s: played %d frames in %s, from %s to %s on the clock" % [smoke_name, _played, ", ".join(_places.keys().map(func(place: String) -> String: return place.get_file().get_basename())), _clock_from, _clock_text()])
		print("%s: went away %d times: came back %d, started again and continued %d, %d of them from an older save than one written on leaving" % [smoke_name, _came_back + _continued, _came_back, _continued, _continued_older])
		print("%s: said yes to a dialog window %d times, quit and started again %d times and returned to the title %d" % [smoke_name, _yeses, _quits, _titles])
		_check_costs()
		await _read_edited_saves()
		_printed_nothing("as it read its save back edited and loaded the saves edited all over; %s" % _describe())

# Reads the save of where the run stands edited by hand, and loads a few
# edited all over (`save_edits.gd`), then the save as it was: Back must still
# find play.
func _read_edited_saves() -> void:
	var manager := root.get_node("SaveManager")
	var save := SaveEdits.save_of(manager)
	var edits := 0
	var loaded := 0
	for key: String in save:
		for path: Array in SaveEdits.paths_of(save, key, EDITS_EACH, _random):
			loaded += SaveEdits.read_edited(manager, save, path)
			edits += SaveEdits.WRONGS.size() + 1
		await physics_frame
	var scrambled := 0
	for _load: int in SCRAMBLED_LOADS:
		# None drawn that this build loads (each edited where the place or the
		# day was) is the seed's, not the game's: that load is left out.
		var data := SaveEdits.scrambled(manager, save, _random)
		if data.is_empty():
			continue
		root.get_node("GameSession").call("end_activities")
		if not bool(await manager.apply_snapshot(data)):
			_fail("A save edited all over that this build loads did not load")
			continue
		scrambled += 1
		await _frames(BACK_WAIT)
		var player := get_first_node_in_group("player") as Node2D
		if not _in_place():
			_fail("A save edited all over loaded no place, or one with no player in it: %s" % _scene_name())
		elif player != null:
			_check(player.global_position.is_finite(), "A save edited all over put the player out of the world, at %s" % player.global_position)
	root.get_node("GameSession").call("end_activities")
	_check(bool(await manager.apply_snapshot(save.duplicate(true))), "The save of where the run stood did not load again")
	print("%s: read its save back with %d values edited by hand, %d of them a save it loads, and loaded %d saves edited all over" % [smoke_name, edits, loaded, scrambled])
	await _back_to_play()

# Sends the game away, wherever it stands, as a phone does that leaves it for
# another app or the home screen, or a browser a tab left behind: the focus
# goes, then the app pauses (the game autosaves where it can, the pause menu
# opens over what runs unwatched, the touch controls let go), and the player
# comes back. Half the time the game is as it was; the other half the system
# ended it away and the player starts it again (`_start_again()`), from the
# autosave it wrote on leaving where it could (a run or a minigame may hold
# saves back: then an older one). False, with a failure, when the game did
# not start again or continue.
func _go_away() -> bool:
	_release_all()
	var auto_save := root.get_node("AutoSave")
	var written: Array[bool] = [false]
	var on_saved := func(success: bool, _reason: String) -> void:
		written[0] = written[0] or success
	auto_save.connect(&"autosave_completed", on_saved)
	for what: int in AWAY_NOTIFICATIONS:
		root.propagate_notification(what)
	auto_save.disconnect(&"autosave_completed", on_saved)
	for what: int in BACK_NOTIFICATIONS:
		root.propagate_notification(what)
	var ended := _random.randf() < 0.5 and bool(root.get_node("SaveManager").call("has_save"))
	_tell("away and %s" % ("ended" if ended else "back"))
	if not ended:
		_came_back += 1
		return true
	if not await _start_again("sent away and ended"):
		return false
	_continued += 1
	if not written[0]:
		_continued_older += 1
	return await _back_to_play()

# The game left play (`how`): it quit (`GameSession.quit_game()`, which quits
# nothing in the run), or returned to its title. The player continues the
# slot (`_start_again()`), or starts a new game where it holds no save.
func _play_on(how: String) -> bool:
	_release_all()
	await _settle()
	if not bool(root.get_node("SaveManager").call("has_save")):
		_tell("%s, then a new game" % how)
		return await _start_play()
	_tell("%s, then continued" % how)
	return await _start_again(how) and await _back_to_play()

# Whether the game stands on its title (its main scene, in no place), done
# changing: the player said yes to a return to it.
func _on_title() -> bool:
	return _scene_name() == String(ProjectSettings.get_setting("application/run/main_scene")) and not _in_place() and not bool(root.get_node("GameSession").call("is_changing")) and not bool(root.get_node("Transition").call("is_covering"))

# Waits, for as long as a new game may take, until no new game, load, travel
# or fade changes the scene.
func _settle() -> void:
	var session := root.get_node("GameSession")
	var travel := root.get_node("WorldTravel")
	var transition := root.get_node("Transition")
	for _frame: int in START_MOST:
		if not bool(session.call("is_changing")) and not bool(travel.call("is_traveling")) and not bool(transition.call("is_covering")):
			return
		await _frames(1)

# Starts the game again once it ended (`how`, for a failure): it returns to
# the title (where it is not there already), as a game started again opens on
# it, and continues the slot there
# (`GameSession.continue_game()`), or waits for the game's first scene to
# continue it where the game has no title (a desk pet). The game must stand in
# a place again (`_in_place()`): one a player walks, with its player in the
# world. False, with a failure, when it did not.
func _start_again(how: String) -> bool:
	var manager := root.get_node("SaveManager")
	var session := root.get_node("GameSession")
	await _settle()
	# What the load told, whether it ended, and whether it loaded.
	var told: Array = ["", false, false]
	var on_loaded := func(success: bool, message: String) -> void:
		told[0] = message
		told[1] = true
		told[2] = success
	manager.connect(&"load_completed", on_loaded)
	if not _on_title() and not bool(session.call("return_to_title")):
		manager.disconnect(&"load_completed", on_loaded)
		_fail("After %d frames, the game %s did not start again on its title: %s" % [_played, how, _describe()])
		return false
	var title := String(ProjectSettings.get_setting("application/run/main_scene"))
	for _frame: int in START_MOST:
		await _frames(1)
		if current_scene != null and current_scene.scene_file_path == title and not bool(root.get_node("Transition").call("is_covering")):
			break
	# A game with no title (a desk pet) continues the slot from its first
	# scene itself: the run waits for that load rather than starting another.
	var loaded := false
	if bool(told[1]) or bool(session.call("is_changing")):
		for _frame: int in START_MOST:
			if bool(told[1]):
				break
			await _frames(1)
		loaded = bool(told[2])
	else:
		loaded = bool(await session.call("continue_game"))
	manager.disconnect(&"load_completed", on_loaded)
	if not loaded:
		_fail("After %d frames, the game %s and started again did not continue the slot (%s): %s" % [_played, how, told[0], _describe()])
		return false
	await _frames(BACK_WAIT)
	var player := get_first_node_in_group(&"player") as Node2D
	if not _in_place():
		_fail("After %d frames, the game %s and continued opened no place, or one with no player in it: %s" % [_played, how, _scene_name()])
		return false
	if player != null:
		_check(player.global_position.is_finite(), "The game %s and continued put the player out of the world, at %s" % [how, player.global_position])
	return true

# Books the frames the probe timed since it last asked to the place the
# player is in (`FrameCostProbe.book()`): travels and the first frames in a
# place left out.
func _tally_costs() -> void:
	var place := _scene_name()
	if _probe.call(&"book", place, current_scene != null and not bool(root.get_node("WorldTravel").call("is_traveling"))):
		_places[place] = true

# Prints what a frame cost in each place, and fails the run where the game's
# own work cost more than `FRAME_BUDGET_MS` a frame on average.
func _check_costs() -> void:
	_tally_costs()
	var costs: Dictionary = _probe.call(&"costs_by_place")
	for place: String in costs:
		var cost: PackedFloat64Array = costs[place]
		var where := place.get_file().get_basename()
		print("Frame cost in %s: process %.2f ms, physics %.2f ms, over %d frames of play." % [where, cost[0], cost[1], int(cost[2])])
		_check(cost[0] <= FRAME_BUDGET_MS, "The game's own process work in %s cost %.2f ms a frame in play, over the budget of %.1f ms" % [where, cost[0], FRAME_BUDGET_MS])
		_check(cost[1] <= FRAME_BUDGET_MS, "The game's own physics work in %s cost %.2f ms a step in play, over the budget of %.1f ms" % [where, cost[1], FRAME_BUDGET_MS])

# Starts a new game and waits until the player is in play there.
func _start_play() -> bool:
	if not bool(root.get_node("GameSession").call("start_new_game")):
		_fail("No new game started")
		return false
	for _frame: int in START_MOST:
		await physics_frame
		if _in_place() and not root.get_node("WorldTravel").call("is_traveling"):
			return await _back_to_play()
	_fail("The new game reached no place in %d frames" % START_MOST)
	return false

# Where the world's clock stands, as a log tells it.
func _clock_text() -> String:
	return String(root.get_node("WorldClock").call("get_time_text"))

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

# Whether `holder` holds a control the player could focus and use: one that
# shows, takes the focus and is not a disabled button.
func _has_open_control(holder: Node) -> bool:
	for node: Node in holder.find_children("*", "Control", true, false):
		var control := node as Control
		if control.is_visible_in_tree() and control.focus_mode == Control.FOCUS_ALL and not (control is BaseButton and (control as BaseButton).disabled):
			return true
	return false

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
# view it opened in had its middle), in the game's next language after its
# English, at its own length.
func _play_by_touch() -> void:
	_release_all()
	_by_pad = false
	_by_touch = true
	root.get_node("InputPrompts").call("_set_using_touch", true)
	var screen_fit: GDScript = load(SCREEN_FIT)
	var phone: Vector2 = screen_fit.call("phone_size")
	_view_base = phone
	if bool(screen_fit.call("widens")):
		phone.x = maxf(phone.x, roundf(phone.y * float(screen_fit.get(&"PHONE_ASPECT"))))
	root.content_scale_size = Vector2i(phone)
	# As a player picks it in the settings, what shows changes its words then;
	# the player's own settings, on the machine that runs it, stay as they are.
	var locales: PackedStringArray = load(GAME_LOCALES).call("supported")
	var settings := root.get_node("GameSettings")
	settings.set("locale", locales[1 % locales.size()])
	load(MENU_FIT).call("show_text", self, settings.get("locale"))
	print("%s: plays by touch in a view of %s, in %s, from frame %d" % [smoke_name, root.content_scale_size, settings.get("locale"), _played])

# Plays on with a gamepad, in the view and the language of the keys: the
# actions of `actions` a pad presses.
func _play_by_pad(actions: Array[StringName]) -> void:
	_release_all()
	_by_pad = true
	_pad_actions.assign(actions.filter(func(action: StringName) -> bool: return not PadHand.events_of(action).is_empty()))
	# A pad of a maker drawn from the run's stream, whose buttons the prompts
	# name as it prints them; the styles as the service names them.
	var prompts := root.get_node("InputPrompts")
	var styles: Dictionary = prompts.get_script().get_script_constant_map()["GamepadStyle"]
	var style: String = styles.keys()[_random.randi_range(0, styles.size() - 1)]
	prompts.set("_gamepad_device", PadHand.DEVICE)
	prompts.call("_set_gamepad_style", styles[style])
	print("%s: plays with a %s gamepad from frame %d, %d of its actions on the pad" % [smoke_name, style.capitalize(), _played, _pad_actions.size()])

# Whether pressing `action` accepts what is open: `ui_accept`, or, with a
# gamepad, an action the pad presses with a button that accepts too.
func _accepts(action: StringName) -> bool:
	return action == &"ui_accept" or (_by_pad and PadHand.accepts(action))

# Whether nothing is wrong with what is open (`_open_problems()`) for long:
# a problem the same a few frames later fails the run; one that changed
# meanwhile (a picture sliding in, a list laying itself out) is still in
# motion, and is measured again at the next check.
func _open_is_sound() -> bool:
	# What the game printed fails the run where it printed it, told with the
	# latest presses.
	if not _printed_nothing(_describe()):
		return false
	var before := _open_problems()
	if before.is_empty():
		return true
	await _frames(SETTLE_FRAMES)
	var kept := PackedStringArray()
	for problem: String in _open_problems():
		if before.has(problem):
			kept.append(problem)
	if kept.is_empty():
		return true
	_fail("After %d frames, in the view %s: %s; %s" % [_played, root.get_visible_rect().size, ", ".join(kept), _describe()])
	return false

# What is wrong with what is open: the parts of what holds the player (a
# menu, a talk's balloon, a minigame's screen) and the dialog windows that
# reach outside the view, each with its rect (a list's rows that scroll are
# none); and, played with keys, what holds the player with controls to use
# (a menu, a talk's answers) without one of its own in focus, or with a
# disabled one, as a gamepad needs.
func _open_problems() -> PackedStringArray:
	var menu_fit: GDScript = load(MENU_FIT)
	var view := root.get_visible_rect()
	var problems := PackedStringArray()
	var holder := root.get_node("InputLock").call("get_top_owner") as Node
	if holder is Control or holder is CanvasLayer:
		for part: String in menu_fit.call("find_overflow", holder, view):
			problems.append("%s reaches outside the view" % part)
		# A dialog window over it holds the focus meanwhile.
		if not _by_touch and not _has_window() and _has_open_control(holder):
			var focus: String = menu_fit.call("find_focus_problem", holder)
			if not focus.is_empty():
				problems.append(focus)
	for window: Window in root.get_embedded_subwindows():
		var line: String = menu_fit.call("find_window_overflow", window, view)
		if not line.is_empty():
			problems.append("%s reaches outside the view" % line)
	return problems

# Holds one or two actions for a moment, then lets go.
func _press_some(actions: Array[StringName]) -> void:
	if _has_window() and _random.randf() < YES_SHARE:
		await _say_yes()
		return
	var in_play := _in_play()
	if in_play:
		_places[_scene_name()] = true
		if _random.randf() < WALK_SHARE:
			await _walk_to_something()
			return
	if _by_touch:
		await _touch_some(in_play)
		return
	if not _by_pad and _random.randf() < MOUSE_SHARE:
		await _mouse_some(in_play)
		return
	var chosen: Array[StringName] = []
	for _choice: int in (1 if _random.randf() < 0.7 else 2):
		var action := _choose(actions, in_play)
		if not chosen.has(action):
			chosen.append(action)
	# A dialog window asks before what cannot be undone: a load, a return to
	# the title, a quit. Its cancel and its arrows are pressed here, not its
	# accept, nor what a pad presses with the button that accepts (its A,
	# which uses too): the player says yes on purpose (`_say_yes()`).
	if _has_window():
		chosen.assign(chosen.filter(func(action: StringName) -> bool: return not _accepts(action)))
	for action: StringName in chosen:
		_press(action, true)
	var hold := _random.randi_range(10, 60) if in_play else _random.randi_range(2, 8)
	await _frames(hold)
	_release_all()
	await _frames(2)

# Says yes to the dialog window on top, as the player does with what they
# play with: taps its accept button by touch, clicks it with the mouse, or
# moves the focus to it and presses accept (a pad's button for it).
func _say_yes() -> void:
	var windows := root.get_embedded_subwindows().filter(func(window: Window) -> bool: return window is AcceptDialog and window.visible)
	if windows.is_empty():
		return
	var dialog := windows.back() as AcceptDialog
	var ok := dialog.get_ok_button()
	var at := Vector2(dialog.position) + ok.get_global_transform_with_canvas() * (ok.size * 0.5)
	_yeses += 1
	if _by_touch:
		_fingers.press(TouchFingers.STICK, at, "yes to '%s'" % dialog.title)
	elif not _by_pad and _random.randf() < MOUSE_SHARE:
		_hand.move_to(at, 2)
		_hand.press(MOUSE_BUTTON_LEFT)
	else:
		ok.grab_focus()
		_press(&"ui_accept", true)
	await _frames(4)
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
			_fingers.lift(TouchFingers.BUTTON)
			_fingers.hold_stick(to.normalized())
			if jump:
				_fingers.hold_button(&"jump")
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
		_fingers.hold_button(&"interact")
	elif InputMap.has_action(&"interact"):
		_press(&"interact", true)
	await _frames(3)
	_release_all()

# By touch: holds the stick one way, a button of the game's, or both, where
# they show (in play, and a minigame's), more often in play; or taps one of the
# buttons of the screen (what is open, the HUD's, a game nobody walks), or
# somewhere in the view, or presses the corner button (a pause, Back). Then
# lets go.
func _touch_some(in_play: bool) -> void:
	var touch := root.get_node("TouchControls")
	var shown: Array[StringName] = touch.call("get_shown_actions")
	var stick := touch.call("get_stick") as Control
	var roll := _random.randf()
	var tappable := _fingers.tappable()
	var holds := 0.6 if in_play else 0.4
	if roll < holds and (stick.is_visible_in_tree() or not shown.is_empty()):
		if roll < holds * 0.7 and stick.is_visible_in_tree():
			_fingers.hold_stick(Vector2.from_angle(_random.randf() * TAU))
		if (roll >= holds * 0.5 or not stick.is_visible_in_tree()) and not shown.is_empty():
			_fingers.hold_button(shown[_random.randi_range(0, shown.size() - 1)])
	elif roll < 0.75 and not tappable.is_empty() and not _has_window():
		_fingers.tap(tappable[_random.randi_range(0, tappable.size() - 1)])
	elif roll < 0.9 and not _has_window():
		var view := root.get_visible_rect()
		_fingers.press(TouchFingers.STICK, view.position + Vector2(_random.randf(), _random.randf()) * view.size, "the view")
	else:
		_fingers.hold_button(StringName(touch.call("back_action")))
	await _frames(_random.randi_range(10, 60) if in_play else _random.randi_range(2, 8))
	_release_all()
	await _frames(2)

# With the mouse, as a desktop player plays with keys and mouse: points near
# the player (where they aim what they use) or at a thing of the place in
# play, at a control of what is open (a button, a slot, a battle's board)
# where something holds them, or anywhere in the view, and there clicks either
# button, turns the wheel, drags to another spot or only rests. Over a dialog
# window it only moves (only Back closes one). Then lets go.
func _mouse_some(in_play: bool) -> void:
	var to := _mouse_spot(in_play)
	_hand.move_to(to, _random.randi_range(1, 4))
	var roll := _random.randf()
	if not _has_window():
		if roll < 0.45:
			_hand.press(MOUSE_BUTTON_LEFT)
		elif roll < 0.6:
			_hand.press(MOUSE_BUTTON_RIGHT)
		elif roll < 0.75:
			_hand.turn_wheel(_random.randi_range(1, 3) * (1 if _random.randf() < 0.5 else -1))
		elif roll < 0.85:
			_hand.press(MOUSE_BUTTON_LEFT)
			await _frames(2)
			_hand.move_to(_mouse_spot(in_play), _random.randi_range(4, 8))
	await _frames(_random.randi_range(2, 30) if in_play else _random.randi_range(2, 8))
	_release_all()
	await _frames(2)

# A spot of the view for the mouse to point at (`_mouse_some()`).
func _mouse_spot(in_play: bool) -> Vector2:
	var view := root.get_visible_rect()
	var spot := view.position + Vector2(_random.randf(), _random.randf()) * view.size
	var roll := _random.randf()
	if in_play:
		var player := get_first_node_in_group(&"player") as Node2D
		var things := _things()
		if roll < 0.4 and player != null:
			spot = player.get_global_transform_with_canvas().origin + Vector2.from_angle(_random.randf() * TAU) * _random.randf_range(0.0, MOUSE_REACH)
		elif roll < 0.6 and not things.is_empty():
			spot = things[_random.randi_range(0, things.size() - 1)].get_global_transform_with_canvas().origin
		elif roll < 0.8:
			# A control of the screen in play: a slot, a button of the HUD, the
			# whole game where nobody walks.
			spot = _clickable_spot(spot)
	elif roll < 0.7:
		spot = _clickable_spot(spot)
	return spot.clamp(view.position, view.end - Vector2.ONE)

# A spot inside a control a click may land on (`MouseHand.clickable()`), or
# `otherwise` where none shows.
func _clickable_spot(otherwise: Vector2) -> Vector2:
	var clickable := _hand.clickable()
	if clickable.is_empty():
		return otherwise
	var control := clickable[_random.randi_range(0, clickable.size() - 1)]
	return control.get_global_transform_with_canvas() * (control.size * Vector2(_random.randf_range(0.2, 0.8), _random.randf_range(0.2, 0.8)))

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
	if _by_pad and not _pad_actions.is_empty():
		actions = _pad_actions
	if in_play and _random.randf() < 0.5:
		var moves := MOVES.filter(func(action: StringName) -> bool: return actions.has(action))
		if not moves.is_empty():
			return moves[_random.randi_range(0, moves.size() - 1)]
	return actions[_random.randi_range(0, actions.size() - 1)]

# Presses Back until play goes on, as a player stuck in something would; a
# scene of the game's own with no player (a title, an ending) starts a new
# game. What is open is checked before each press (`_open_is_sound()`), so
# what the last presses opened, and what a press uncovers, are too. False,
# with a failure, when play does not come back or something open is wrong.
func _back_to_play() -> bool:
	_release_all()
	var touch := root.get_node("TouchControls")
	for _press_count: int in BACK_MOST:
		await _frames(BACK_WAIT)
		if _in_play():
			return _printed_nothing(_describe())
		if not _in_place() and String(touch.call("back_action")).is_empty():
			print("%s: left play for %s after %d frames; a new game starts" % [smoke_name, _scene_name(), _played])
			return await _start_play()
		if not await _open_is_sound():
			return false
		touch.call("back_step")
	_fail("After %d frames, %d presses of Back left the game out of play: %s" % [_played, BACK_MOST, _describe()])
	return false

# Turns the view to another shape the game shows it in (`_view_shapes()`),
# as a player resizes a window, turns a tablet or splits a phone's screen,
# whatever is open then: what is open must fit the new view as it did the
# old (`_open_is_sound()`, before the next press), and a dialog window keep
# to its middle. False, with a failure, when one does not.
func _turn_view() -> bool:
	var shapes := _view_shapes()
	shapes.erase(Vector2(root.content_scale_size))
	if shapes.is_empty():
		return true
	var shape := shapes[_random.randi_range(0, shapes.size() - 1)]
	_tell("view %s" % shape)
	root.content_scale_size = Vector2i(shape)
	print("%s: turns the view to %s at frame %d" % [smoke_name, shape, _played])
	await _frames(SETTLE_FRAMES)
	# A dialog window keeps to the middle of the view (`DialogCenter`); one
	# larger than the view is told by `_open_is_sound()`, at the end, before
	# another turn can change the view again.
	var view := root.get_visible_rect()
	for window: Window in root.get_embedded_subwindows():
		var fits := Vector2(window.size).x <= view.size.x and Vector2(window.size).y <= view.size.y
		if window is AcceptDialog and window.visible and fits and (Vector2(window.position) + Vector2(window.size) / 2.0).distance_to(view.get_center()) > 1.0:
			_fail("After the view turned to %s, %s stays off its middle at %s; %s" % [shape, window.name, Rect2(window.position, window.size), _describe()])
			return false
	return await _open_is_sound()

# The shapes of view the game shows about the size it plays in now: that
# size, as wide as a phone held sideways where a wider screen widens it,
# and as tall as a tablet where a taller one heightens it
# (`screen_fit.gd`).
func _view_shapes() -> Array[Vector2]:
	var screen_fit: GDScript = load(SCREEN_FIT)
	var shapes: Array[Vector2] = [_view_base]
	var wide := Vector2(roundf(_view_base.y * float(screen_fit.get(&"PHONE_ASPECT"))), _view_base.y)
	if bool(screen_fit.call("widens")) and wide.x > _view_base.x:
		shapes.append(wide)
	var tall := Vector2(_view_base.x, roundf(_view_base.x / float(screen_fit.get(&"TABLET_ASPECT"))))
	if bool(screen_fit.call("heightens")) and tall.y > _view_base.y:
		shapes.append(tall)
	return shapes

# The frame it stood at and its latest presses, for a game that quits
# before the run's end.
func _last_words() -> String:
	return " at frame %d; the latest presses: %s" % [_played, ", ".join(_pressed)]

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
	return _in_place() and not bool(root.get_node("InputLock").call("is_locked")) and not _has_window() and not bool(root.get_node("WorldTravel").call("is_traveling"))

func _has_player() -> bool:
	return get_first_node_in_group(&"player") != null

# Whether the game stands in a place of its world: a player walks one, or,
# in a game nobody walks (cards, a desk pet), the scene is one of its
# locations. A location it saw a player walk needs its player.
func _in_place() -> bool:
	var scene := _scene_name()
	if _has_player():
		_walked[scene] = true
		return true
	return not _walked.has(scene) and root.get_node("ContentDB").call("get_location_for_scene", scene) != null

func _has_window() -> bool:
	return not root.get_embedded_subwindows().is_empty()

func _scene_name() -> String:
	return current_scene.scene_file_path if current_scene != null else "no scene"

func _press(action: StringName, pressed: bool) -> void:
	var event: InputEvent = _pad.event(action, pressed) if _by_pad else null
	if event == null and not (_by_pad and pressed):
		var key := InputEventAction.new()
		key.action = action
		key.pressed = pressed
		key.strength = 1.0 if pressed else 0.0
		event = key
	if event == null:
		return
	Input.parse_input_event(event)
	if pressed:
		_held.append(action)
		_tell(String(action) + (" (pad)" if _by_pad else ""))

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
	_fingers.lift_all()
	_hand.release_all()

func _frames(count: int) -> void:
	for _frame: int in count:
		await physics_frame
		_played += 1
		_tally_costs()
