class_name SideViewCheckpoint
extends Area2D

## A place a player seen from the side comes back to after a fall or a hazard
## (`SideViewPlayer.respawn()`): the player touching it moves their
## `respawn_point` here. Its `lit` node, a flag or a flame the game draws,
## shows once the player has reached it; another checkpoint reached after it
## does not put it out, and the last one reached is where the player comes
## back.
##
## Its shape belongs to the game, and its `collision_mask` must see the
## player's layer.

## Emitted the first time the player reaches it.
signal reached

## What shows once the player has reached the checkpoint; hidden until then.
@export var lit: CanvasItem

var _reached := false

func _ready() -> void:
	monitorable = false
	body_entered.connect(_on_body_entered)
	if lit != null:
		lit.visible = false

## Whether the player has reached the checkpoint.
func is_reached() -> bool:
	return _reached

func _on_body_entered(body: Node2D) -> void:
	var player := body as SideViewPlayer
	if player == null:
		return
	player.set_respawn_point(global_position)
	if _reached:
		return
	_reached = true
	if lit != null:
		lit.visible = true
	reached.emit()
