class_name AlertMark
extends Node2D

## The mark over a creature that has just noticed the player
## (`FightState.hunter_alerted` of its parent): an exclamation mark that pops
## up, stays `show_seconds` and fades, so the player sees what has turned on
## them before it reaches them. With reduced motion it shows and fades without
## the pop. A child of `hostile_creature.tscn`, drawn in shapes, so no font or
## language changes it.

## How far it grows past its size as it pops up.
const POP_OVERSHOOT := 1.25

## Its fill, and the outline that keeps it seen on any ground.
@export var color := Color(1.0, 0.84, 0.28)
@export var outline_color := Color(0.12, 0.07, 0.05)
## How long it pops up (not at all with reduced motion), then stays, then
## fades, in seconds.
@export_range(0.0, 1.0, 0.01) var pop_seconds := 0.12
@export_range(0.0, 5.0, 0.05) var show_seconds := 0.6
@export_range(0.0, 2.0, 0.05) var fade_seconds := 0.2

var _tween: Tween

func _ready() -> void:
	visible = false
	FightState.hunter_alerted.connect(_on_hunter_alerted)

func _on_hunter_alerted(hunter: Node) -> void:
	if hunter == get_parent():
		pop()

## Pops the mark up, from the start if it shows already.
func pop() -> void:
	if _tween != null:
		_tween.kill()
	visible = true
	modulate.a = 1.0
	scale = Vector2.ONE
	_tween = create_tween()
	if not GameSettings.reduced_motion:
		scale = Vector2.ONE * 0.4
		_tween.tween_property(self, "scale", Vector2.ONE * POP_OVERSHOOT, pop_seconds * 0.6)
		_tween.tween_property(self, "scale", Vector2.ONE, pop_seconds * 0.4)
	_tween.tween_interval(show_seconds)
	_tween.tween_property(self, "modulate:a", 0.0, fade_seconds)
	_tween.tween_callback(hide)

# A bar narrowing downward and a dot under it, each outlined.
func _draw() -> void:
	var bar := PackedVector2Array([Vector2(-2.5, -9.0), Vector2(2.5, -9.0), Vector2(1.2, 1.0), Vector2(-1.2, 1.0)])
	var closed := bar.duplicate()
	closed.append(bar[0])
	draw_polyline(closed, outline_color, 2.0, true)
	draw_colored_polygon(bar, color)
	draw_circle(Vector2(0.0, 4.5), 2.6, outline_color)
	draw_circle(Vector2(0.0, 4.5), 1.8, color)
