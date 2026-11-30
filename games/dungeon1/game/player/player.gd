class_name DelverPlayer
extends TopDownPlayer

## The player of Ember Depths: walks, swings the weapon selected in the hotbar
## (its `MeleeAttack`) and uses what is near (its `InteractionController`), as
## a `TopDownPlayer`; picks another item of the hotbar (its `HotbarInput`) and
## drinks a potion (its `PotionDrinker`): an antidote while poisoned, else one
## that heals.

@onready var facing_marker: Node2D = $Facing

func _ready() -> void:
	facing_changed.connect(_on_facing_changed)

func _on_facing_changed(direction: Vector2) -> void:
	# The marker is drawn pointing up.
	facing_marker.rotation = direction.angle() + PI / 2.0
