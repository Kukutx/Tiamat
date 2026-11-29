class_name SideViewCheckpoint
extends Area2D

## A place a player seen from the side comes back to after a fall or a hazard
## (`SideViewPlayer.respawn()`): the player touching it moves their
## `respawn_point` here. Its `lit` node, a flag or a flame the game draws,
## shows once the player has reached it; another checkpoint reached after it
## does not put it out, and the last one reached is where the player comes
## back.
##
## A checkpoint can also be a goal, a beacon or a shrine at a level's end:
## the first time the player reaches it, it runs its `actions` (`GameRules`:
## `UNLOCK_ACHIEVEMENT summit`), which validation checks with the location,
## and with a `world_flag` it sets that flag in the world (`WorldState`) and
## stays lit, reached, whenever the location loads again in that world, its
## actions run once.
##
## Its shape belongs to the game, and its `collision_mask` must see the
## player's layer. The player comes back where it stands, so it stands as
## high above the ground as the player's middle.

## Emitted the first time the player reaches it.
signal reached

## What shows once the player has reached the checkpoint; hidden until then.
@export var lit: CanvasItem
## Actions run the first time the player reaches the checkpoint.
@export var actions: PackedStringArray = PackedStringArray()
## The world flag that remembers the checkpoint was reached; empty for none.
@export var world_flag: StringName = &""

var _reached := false

func _ready() -> void:
	monitorable = false
	body_entered.connect(_on_body_entered)
	_reached = world_flag != &"" and WorldState.get_bool(world_flag)
	if lit != null:
		lit.visible = _reached

## Whether the player has reached the checkpoint.
func is_reached() -> bool:
	return _reached

func find_scene_problems(_registry: ContentRegistry, _location: WorldLocationData) -> PackedStringArray:
	var problems := PackedStringArray()
	for problem: String in GameRules.validate_actions(actions):
		problems.append("checkpoint '%s': %s" % [name, problem])
	return problems

## The world state the node saves, for `ContentRegistry`'s check that no two
## nodes share it.
func get_persistent_keys() -> PackedStringArray:
	return PackedStringArray([String(world_flag)]) if world_flag != &"" else PackedStringArray()

func _on_body_entered(body: Node2D) -> void:
	var player := body as SideViewPlayer
	if player == null:
		return
	player.set_respawn_point(global_position)
	if _reached:
		return
	_reached = true
	if world_flag != &"":
		WorldState.set_value(world_flag, true)
	if lit != null:
		lit.visible = true
	GameRules.run_actions(actions)
	reached.emit()
