class_name AlertMark
extends Node2D

## The mark over a creature that has just noticed the player
## (`FightState.hunter_alerted` of its parent): an exclamation mark that pops
## up, stays `show_seconds` and fades, so the player sees what has turned on
## them before it reaches them. With reduced motion it shows and fades without
## the pop. It rides as high over its creature's tag as it stood at first
## (`above`), so a tag risen above another's (`CreatureTag`) never covers it,
## and draws over the creatures' tags. A child of `hostile_creature.tscn`,
## drawn in shapes, so no font or language changes it.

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
## What it stays above as that rises while it shows (its creature's tag);
## none, or hidden, and it keeps its own place.
@export var above: Control

var _tween: Tween
# Where it stands, and where what it stays above stood, before either moved.
var _home_y := 0.0
var _above_home_y := 0.0

func _ready() -> void:
	visible = false
	_home_y = position.y
	if above != null:
		_above_home_y = above.position.y
	set_process(false)
	FightState.hunter_alerted.connect(_on_hunter_alerted)

func _process(_delta: float) -> void:
	_follow()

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
	_follow()
	set_process(true)
	_tween = create_tween()
	if not GameSettings.reduced_motion:
		scale = Vector2.ONE * 0.4
		_tween.tween_property(self, "scale", Vector2.ONE * POP_OVERSHOOT, pop_seconds * 0.6)
		_tween.tween_property(self, "scale", Vector2.ONE, pop_seconds * 0.4)
	_tween.tween_interval(show_seconds)
	_tween.tween_property(self, "modulate:a", 0.0, fade_seconds)
	_tween.tween_callback(_finish)

## How far what it stays above has risen from where it stood, in pixels; 0
## while that hides.
func get_rise() -> float:
	if above == null or not above.is_visible_in_tree():
		return 0.0
	return _above_home_y - above.position.y

func _follow() -> void:
	position.y = _home_y - get_rise()

func _finish() -> void:
	hide()
	set_process(false)

# A bar narrowing downward and a dot under it, each outlined.
func _draw() -> void:
	var bar := PackedVector2Array([Vector2(-2.5, -9.0), Vector2(2.5, -9.0), Vector2(1.2, 1.0), Vector2(-1.2, 1.0)])
	var closed := bar.duplicate()
	closed.append(bar[0])
	draw_polyline(closed, outline_color, 2.0, true)
	draw_colored_polygon(bar, color)
	draw_circle(Vector2(0.0, 4.5), 2.6, outline_color)
	draw_circle(Vector2(0.0, 4.5), 1.8, color)
