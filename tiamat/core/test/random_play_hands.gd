extends "res://tiamat/core/test/runtime_smoke.gd"

## The hands and eyes of a random-play run (`random_play_soak.gd`, which
## extends this file and plans the run): it presses the game's actions with
## keys or a gamepad (`pad_hand.gd`), points and clicks with the mouse
## (`mouse_hand.gd`) or touches the screen (`touch_fingers.gd`), walks to a
## thing of the place, says yes to a dialog window now and then, and tells
## where the game stands: in a place, in play, under a dialog window, and
## what holds it, with its latest presses, for a failure.

## How many of the latest presses a failure tells.
const PRESSES_TOLD := 24
## The actions that move the player, which it holds more often in play.
const MOVES: Array[StringName] = [&"move_left", &"move_right", &"move_up", &"move_down"]
## The share of its choices in play that walk to a thing of the place.
const WALK_SHARE := 0.3
## The longest it walks to one, in physics frames.
const WALK_MOST := 300
## How close to a thing counts as there, in the world's pixels.
const ARRIVED := 12.0
## The share of its steps with keys (before the gamepad's part) it plays with
## the mouse instead, as a desktop player plays with both.
const MOUSE_SHARE := 0.25
## How far from the player it points the mouse in play, at most, in pixels of
## the view: about where a player aims what they use.
const MOUSE_REACH := 40.0
## Its fingers on the screen while it plays by touch.
const TouchFingers := preload("res://tiamat/core/test/touch_fingers.gd")
const MouseHand := preload("res://tiamat/core/test/mouse_hand.gd")
const PadHand := preload("res://tiamat/core/test/pad_hand.gd")
## The share of its steps over a dialog window that say yes to it
## (`_say_yes()`): a load, a return to the title, a quit, the settings put
## back, a sale. The rest cancel it or move along its buttons.
const YES_SHARE := 0.1
## The actions of the menus it presses besides the game's own.
const MENU_ACTIONS: Array[StringName] = [&"ui_accept", &"ui_cancel", &"ui_up", &"ui_down", &"ui_left", &"ui_right"]

# The stream its choices come from, the actions it holds and the physics
# frames it played.
var _random := RandomNumberGenerator.new()
var _held: Array[StringName] = []
var _played := 0
# The latest presses, for a failure: "<frame> <action>".
var _pressed: PackedStringArray = []
# The places it played in, by scene path: true.
var _places: Dictionary[String, bool] = {}
# The places it saw a player walk, by scene path: true.
var _walked: Dictionary[String, bool] = {}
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
# How many times it said yes to a dialog window.
var _yeses := 0

# Whether pressing `action` accepts what is open: `ui_accept`, or, with a
# gamepad, an action the pad presses with a button that accepts too.
func _accepts(action: StringName) -> bool:
	return action == &"ui_accept" or (_by_pad and PadHand.accepts(action))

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
		_after_frame()

# What the run does after each frame it plays: nothing here (the soak
# books what the frame cost).
func _after_frame() -> void:
	pass
