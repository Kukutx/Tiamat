class_name InputLockService
extends Node

## Who holds the player's controls and the world's pause, by reason. A menu, a
## dialogue, a minigame or a cutscene takes a lock under a reason of its own
## and gives it back when it is done. The player acts only while no reason
## holds a lock, and the world (the scene tree) is paused while any lock that
## pauses is held. Locks add up, so one that ends never frees what another
## holds: a menu that closes while a minigame runs leaves the world paused.
##
## A lock taken with an `owner` is given back when the owner leaves the tree,
## so a menu freed by a scene change never leaves the game locked; one the
## owner takes again meanwhile (answering `changed`) is refused, as nothing
## would give it back. Nothing but this service sets `SceneTree.paused`
## (`tools/check_code.js`).
##
## The locks stack as the modes that take them nest: the latest one is on top
## (a menu opened over a minigame over the world), and a lock taken again goes
## back on top. A mode that reads input of its own (a menu's cancel, a
## minigame's keys) reads it only while its lock is on top (`is_top()`), so
## two nested modes never both take one key press.
##
## The world paused in a physics frame runs again as the locks are given back;
## given back in one (a minigame that ends in its own `_physics_process`, a
## press a test makes after a physics frame), it runs again from the next idle
## frame (`process_frame`), while `is_locked()` is false at once. The engine
## (Godot 4.7) keeps a body that moves in sync with physics (a moving
## platform) queued from the last physics step before a pause, and a step
## right after a pause given back in a physics frame queues it again, which
## prints an error.

signal changed

# reason -> {"pause": bool, "owner": Node or null, "release": Callable}
var _locks: Dictionary[StringName, Dictionary] = {}
# Whether the world waits for the next idle frame to run again.
var _resuming := false
# The owner leaving the tree whose locks are given back now.
var _leaving: Node = null

## Takes the lock `reason` names; taking it again replaces it.
func lock(reason: StringName, pause_world := false, owner: Node = null) -> void:
	if reason == &"" or (owner != null and owner == _leaving):
		return
	_release_owner(reason)
	# Taken again, it goes back on top.
	_locks.erase(reason)
	var entry := {"pause": pause_world, "owner": owner, "release": Callable()}
	if owner != null:
		# A callable of its own per lock: bound callables of one method compare
		# equal whatever they bind, so one owner's second lock would not connect.
		var release := func() -> void: _give_back_as_leaving(owner, reason)
		owner.tree_exiting.connect(release)
		entry["release"] = release
	_locks[reason] = entry
	_apply()

func unlock(reason: StringName) -> void:
	if not _locks.has(reason):
		return
	_release_owner(reason)
	_locks.erase(reason)
	_apply()

## Whether any reason holds a lock: the player may not act.
func is_locked() -> bool:
	return not _locks.is_empty()

## Whether `event` presses `action` for the player: the input map has the
## action, the event presses it (once, for a trigger held:
## `ControlAction.is_press()`) and no reason holds a lock. A handler of a
## player action acts only then, leaving a press made while the controls are
## locked to whoever holds them (a fishing cast reels in with it).
func is_player_press(event: InputEvent, action: StringName) -> bool:
	return ControlAction.is_press(event, action) and not is_locked()

## Whether the player holds `action` down now and may act on it: the input
## map has the action, it is pressed (a touch button's too) and no reason
## holds a lock. What repeats while held (a weapon swung again as it cools
## down) asks this each time, so a menu opened meanwhile stops it.
func is_player_holding(action: StringName) -> bool:
	return InputMap.has_action(action) and Input.is_action_pressed(action) and not is_locked()

func is_held(reason: StringName) -> bool:
	return _locks.has(reason)

## Whether `owner` took the lock on top, the latest one held: the mode it
## stands for reads input now. False while no lock is held.
func is_top(owner: Node) -> bool:
	if _locks.is_empty() or owner == null:
		return false
	return _locks[get_top_reason()]["owner"] == owner

## The reason of the lock on top, the latest one held; empty while none is.
func get_top_reason() -> StringName:
	return _locks.keys().back() if not _locks.is_empty() else &""

## Who took the lock on top: the mode that reads input now (a menu, a talk's
## balloon, a minigame), so a test can look at what holds the player. Null
## while no lock is held, or the one on top has no owner (a travel).
func get_top_owner() -> Node:
	return _locks[get_top_reason()]["owner"] as Node if not _locks.is_empty() else null

## The reasons holding a lock, sorted.
func get_reasons() -> Array[StringName]:
	var reasons: Array[StringName] = []
	reasons.assign(_locks.keys())
	reasons.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	return reasons

## Gives back every lock, as when the game returns to its title.
func clear() -> void:
	for reason: StringName in _locks.keys():
		_release_owner(reason)
	_locks.clear()
	_apply()

func _apply() -> void:
	var pause := _pauses()
	if get_tree().paused and not pause and Engine.is_in_physics_frame():
		_resume_when_idle()
	elif get_tree().paused != pause:
		get_tree().paused = pause
	changed.emit()

# Whether a lock held pauses the world.
func _pauses() -> bool:
	for entry: Dictionary in _locks.values():
		if bool(entry["pause"]):
			return true
	return false

# Runs the world again from the next idle frame, unless a lock that pauses is
# taken meanwhile.
func _resume_when_idle() -> void:
	if _resuming:
		return
	_resuming = true
	await get_tree().process_frame
	_resuming = false
	if get_tree().paused and not _pauses():
		get_tree().paused = false

func _give_back_as_leaving(owner: Node, reason: StringName) -> void:
	var outer := _leaving
	_leaving = owner
	unlock(reason)
	_leaving = outer

func _release_owner(reason: StringName) -> void:
	var entry: Dictionary = _locks.get(reason, {})
	var owner: Variant = entry.get("owner")
	var release: Callable = entry.get("release", Callable())
	if is_instance_valid(owner) and release.is_valid() and (owner as Node).tree_exiting.is_connected(release):
		(owner as Node).tree_exiting.disconnect(release)
