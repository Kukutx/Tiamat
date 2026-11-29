class_name Collectible
extends Area2D

## Something in the world the player takes by walking into it: a coin, a
## feather, a relic. Seen from above or from the side, the player's touch
## (a body in the `player` group) takes it: it runs its `actions`
## (`GameRules`), adds one to the world's `count_flag`, the tally that
## `FLAG_AT_LEAST` conditions, triggers and a `CountLine` read, emits
## `collected` and rises out of sight. With a `world_flag` it is taken for
## good in its world (`WorldState`): it is gone whenever its location loads
## again; without one it is back each time.
##
## A reward that cannot be given yet (an `ADD_ITEM` with the bag full) leaves
## it where it is, untaken: the player's next touch runs the actions on from
## the one that failed, so none is given twice, and with a `world_flag` the
## world remembers how far they got, unless an update changed the actions.
##
## Its shape and its look are the game's, and its `collision_mask` must see
## the player's layer.

## Emitted as the player takes it.
signal collected

## The world tally it adds one to; empty for none.
@export var count_flag: StringName = &""
## The world flag that remembers it was taken; empty for one that comes back
## each time its location loads.
@export var world_flag: StringName = &""
## Actions run as the player takes it.
@export var actions: PackedStringArray = PackedStringArray()

## How long it takes to rise out of sight once taken, and how far it rises.
const RISE_SECONDS := 0.25
const RISE_PIXELS := 12.0

var _taken := false
# How many of its actions ran on a touch that one of them failed, without a
# world flag to keep it in.
var _actions_done := 0

func _ready() -> void:
	monitorable = false
	if world_flag != &"" and WorldState.get_bool(world_flag):
		_taken = true
		queue_free()
		return
	body_entered.connect(_on_body_entered)

## Whether the player took it.
func is_taken() -> bool:
	return _taken

## Takes it, as the player's touch does: false, and it stays, while one of
## its actions fails.
func take() -> bool:
	if _taken:
		return true
	var done := GameRules.run_actions_from(actions, _get_actions_done())
	# An action list that cannot run as written (which validation reports)
	# gives nothing; one that stopped at an action waits for the next touch.
	if done >= 0 and done < GameRules.count_actions(actions):
		_set_actions_done(done)
		return false
	_taken = true
	set_deferred(&"monitoring", false)
	if world_flag != &"":
		WorldState.erase(_done_key())
		WorldState.set_value(world_flag, true)
	if count_flag != &"":
		WorldState.add_int(count_flag, 1)
	collected.emit()
	var rise := create_tween()
	rise.tween_property(self, ^"position:y", position.y - RISE_PIXELS, RISE_SECONDS)
	rise.parallel().tween_property(self, ^"modulate:a", 0.0, RISE_SECONDS)
	rise.tween_callback(queue_free)
	return true

func find_scene_problems(_registry: ContentRegistry, _location: WorldLocationData) -> PackedStringArray:
	var problems := PackedStringArray()
	for problem: String in GameRules.validate_actions(actions):
		problems.append("collectible '%s': %s" % [name, problem])
	return problems

## The world tally it counts toward, for `ContentRegistry`'s check that a
## HUD's total (`CountLine`) is as many as the locations hold.
func get_tally_counts() -> Dictionary:
	return {count_flag: 1} if count_flag != &"" else {}

## The world state the node saves, for `ContentRegistry`'s check that no two
## nodes share it.
func get_persistent_keys() -> PackedStringArray:
	return PackedStringArray([String(world_flag), String(_done_key())]) if world_flag != &"" else PackedStringArray()

func _on_body_entered(body: Node2D) -> void:
	if body.is_in_group("player"):
		take()

# How many of its actions ran on an earlier touch that one of them failed:
# none when the world kept it for actions other than these, as after an
# update changed them.
func _get_actions_done() -> int:
	if world_flag == &"":
		return _actions_done
	var saved: Variant = WorldState.get_value(_done_key())
	if not saved is Dictionary:
		return 0
	var fingerprint: Variant = (saved as Dictionary).get("actions")
	if not fingerprint is String or fingerprint != _actions_fingerprint():
		return 0
	var done: Variant = SaveValues.whole_number((saved as Dictionary).get("done"))
	return clampi(int(done), 0, GameRules.count_actions(actions)) if done != null else 0

func _set_actions_done(done: int) -> void:
	_actions_done = done
	if world_flag != &"":
		WorldState.set_value(_done_key(), {"done": done, "actions": _actions_fingerprint()})

# What tells these actions from others, kept with how far they got.
func _actions_fingerprint() -> String:
	return "\n".join(actions).sha256_text()

# Where the world keeps how far its actions got.
func _done_key() -> StringName:
	return StringName(String(world_flag) + ":actions_done")
