class_name BurstRing
extends Node2D

## A ring that marks where something ended, so the player sees it: where a
## shot (`Projectile`) landed, on a foe, on a wall or past its reach
## (`CombatSettings.shot_burst_seconds`), and where a creature fell
## (`HostileCreature`, `CombatSettings.defeat_burst_seconds`), even one drawn
## as a shape that is gone at once. It grows from its size (not at all with
## reduced motion) as it fades, then is gone.

## The colour of the ring.
var color := Color.WHITE
## How large the ring is now, in pixels of radius.
var radius := Projectile.RADIUS:
	set(value):
		radius = value
		queue_redraw()

## Leaves a ring in `tint`, `size` pixels in radius, where `spot` is, beside
## it in the world, that grows to `scale` times that (not at all with reduced
## motion) and fades over `seconds`; the ring, or null for no time or a spot
## out of the world.
static func leave(spot: Node2D, size: float, tint: Color, seconds: float, scale: float) -> BurstRing:
	var parent := spot.get_parent()
	if seconds <= 0.0 or parent == null:
		return null
	var ring := BurstRing.new()
	ring.color = tint
	ring.radius = size
	ring.z_index = spot.z_index
	parent.add_child(ring)
	ring.global_position = spot.global_position
	var grown := size * (1.0 if GameSettings.reduced_motion else scale)
	var fade := ring.create_tween().set_parallel()
	fade.tween_property(ring, "radius", grown, seconds) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	fade.tween_property(ring, "modulate:a", 0.0, seconds)
	fade.chain().tween_callback(ring.queue_free)
	return ring

func _draw() -> void:
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 24, color, maxf(radius * 0.35, 1.0), true)
