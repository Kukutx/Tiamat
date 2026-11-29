class_name SideViewSpring
extends Area2D

## A spring a player seen from the side lands on or walks onto: it throws them
## up `bounce_height` pixels (`SideViewPlayer.bounce()`), to a ledge out of a
## jump's reach. A player rising through it from below is not thrown.
##
## Its shape and its look are the game's, and its `collision_mask` must see
## the player's layer. `sprung` lets the game play a sound or squash its
## drawing.

## Emitted when the spring throws `player` up.
signal sprung(player: SideViewPlayer)

## How high it throws a player, in pixels.
@export var bounce_height := 96.0

func _ready() -> void:
	monitorable = false
	body_entered.connect(_on_body_entered)

func _on_body_entered(body: Node2D) -> void:
	var player := body as SideViewPlayer
	if player == null or player.velocity.y < 0.0:
		return
	player.bounce(bounce_height)
	sprung.emit(player)
