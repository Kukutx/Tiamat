class_name ChargeLane
extends Node2D

## The lane a creature winding up a charge (`CreatureCharge`) will rush along,
## laid on the ground under it so the player sees which way to step aside: as
## wide as the creature and as long as its charge, toward where the player
## stood, in the game's `CombatSettings.charge_lane_color` (clear: none). It
## shows while the creature winds up and neither moves nor flickers, with
## reduced motion as without.

## How long and how wide the lane is, in pixels, and its colour; its edges
## show in that colour twice as opaque.
var length := 0.0
var width := 0.0
var color := Color.TRANSPARENT

## Lays the lane along `direction` from its creature, `lane_length` long and
## `lane_width` wide, in `tint`; none in a clear one.
func lay(direction: Vector2, lane_length: float, lane_width: float, tint: Color) -> void:
	rotation = direction.angle()
	length = lane_length
	width = lane_width
	color = tint
	visible = tint.a > 0.0 and length > 0.0 and not direction.is_zero_approx()
	queue_redraw()

func _draw() -> void:
	var lane := Rect2(0.0, -width / 2.0, length, width)
	draw_rect(lane, color)
	draw_rect(lane, Color(color, minf(color.a * 2.0, 1.0)), false, 1.0)
