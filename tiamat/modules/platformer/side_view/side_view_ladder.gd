class_name SideViewLadder
extends Area2D

## A ladder, a vine or a rope a player seen from the side climbs
## (`SideViewPlayer`): up while they overlap it, or down from its top, held
## to its middle and through the one-way platforms on its way. Its shape
## reaches from its foot to a little past the top of what it leads up to, so
## a player who climbs past its top stands there, and one standing there
## overlaps it to climb down.
##
## Its shape and its look are the game's, and its `collision_mask` must see
## the player's layer.

func _ready() -> void:
	monitorable = false
	body_entered.connect(_touch.bind(true))
	body_exited.connect(_touch.bind(false))

func _touch(body: Node2D, touching: bool) -> void:
	var player := body as SideViewPlayer
	if player != null:
		# The player's collision changes as it climbs: not in a physics callback.
		player.touch_ladder.call_deferred(self, touching)
