class_name SwingEffect
extends Node2D

## The arc a melee swing draws for a moment where it reaches, turned the way
## the swing goes (`rotation`), fading out over `seconds`. `MeleeAttack` keeps
## them in a `NodePool`; `finished` tells it one is done. A game draws its own
## swing with a scene of its own whose root is one of these
## (`MeleeAttack.swing_scene`): an inherited scene with another `color` or
## `radius`, or a script extending this one that draws a slash sprite.

signal finished(swing: SwingEffect)

## How long a swing's arc takes to fade out by default.
const SECONDS := 0.14

## The colour of the arc.
@export var color := Color(1.0, 0.95, 0.85)
## How far from the swing's middle the arc is drawn, in pixels.
@export_range(1.0, 64.0, 0.5) var radius := 14.0
## How thick the arc is drawn, in pixels.
@export_range(0.5, 16.0, 0.5) var width := 3.0
## How wide the arc sweeps, in degrees, centred on the way the swing goes.
@export_range(10.0, 360.0, 1.0) var arc_degrees := 120.0
## Seconds the arc takes to fade out.
@export_range(0.02, 1.0, 0.01) var seconds := SECONDS

var _fade: Tween

## Starts the swing over, as the pool takes it again.
func reuse() -> void:
	if _fade != null and _fade.is_valid():
		_fade.kill()
	modulate.a = 1.0
	queue_redraw()
	_fade = create_tween()
	_fade.tween_property(self, "modulate:a", 0.0, seconds)
	_fade.tween_callback(finished.emit.bind(self))

func _draw() -> void:
	var half := deg_to_rad(arc_degrees) / 2.0
	draw_arc(Vector2.ZERO, radius, -half, half, 12, color, width, true)
