class_name ShotBurst
extends Node2D

## The ring a shot (`Projectile`) leaves where it ends, on a foe, on a wall or
## past its reach, so the player sees where it landed: as large as the shot,
## it grows (`CombatSettings.shot_burst_scale`, not at all with reduced
## motion) and fades over `CombatSettings.shot_burst_seconds`, then is gone.

## The colour of the ring.
var color := Color.WHITE
## How large the ring is now, in pixels of radius.
var radius := Projectile.RADIUS:
	set(value):
		radius = value
		queue_redraw()

## Leaves a burst in `tint`, `size` pixels in radius, where `shot` is, beside
## it in the world; the burst, or null where the game shows none.
static func leave(shot: Node2D, size: float, tint: Color) -> ShotBurst:
	var settings := CombatSettings.current()
	var parent := shot.get_parent()
	if settings.shot_burst_seconds <= 0.0 or parent == null:
		return null
	var burst := ShotBurst.new()
	burst.color = tint
	burst.radius = size
	burst.z_index = shot.z_index
	parent.add_child(burst)
	burst.global_position = shot.global_position
	var grown := size * (1.0 if GameSettings.reduced_motion else settings.shot_burst_scale)
	var fade := burst.create_tween().set_parallel()
	fade.tween_property(burst, "radius", grown, settings.shot_burst_seconds) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	fade.tween_property(burst, "modulate:a", 0.0, settings.shot_burst_seconds)
	fade.chain().tween_callback(burst.queue_free)
	return burst

func _draw() -> void:
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 24, color, maxf(radius * 0.35, 1.0), true)
