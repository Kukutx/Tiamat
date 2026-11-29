class_name RespawnZone
extends Area2D

## A pit, spikes or water that a player seen from the side cannot stay in:
## the player entering it is put back at their `respawn_point`
## (`SideViewPlayer.respawn()`, their last checkpoint), after the physics
## frame that found them there. A game that takes a life or some health for
## it listens to `caught`.
##
## Its shape belongs to the game, and its `collision_mask` must see the
## player's layer.

## Emitted when the zone catches the player, before they are put back.
signal caught(player: SideViewPlayer)

func _ready() -> void:
	monitorable = false
	body_entered.connect(_on_body_entered)

func _on_body_entered(body: Node2D) -> void:
	var player := body as SideViewPlayer
	if player == null:
		return
	caught.emit(player)
	# A body moves out of a physics callback, not in it.
	player.respawn.call_deferred()
