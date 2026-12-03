class_name FishingReelMiniGame
extends MiniGame

## Stop the moving marker inside the catch zone to land the fish. A harder fish
## has a smaller zone and a faster marker; each miss costs one attempt.
##
## Settings: `difficulty` (1-10), `zone_scale` (multiplies the zone width, e.g.
## from a fishing buff), `attempts`, `seed` (places the zone deterministically),
## and the curve a game tunes in its definition, each defaulting to `CURVE`:
## `zone_width`, the zone's share of the bar at difficulty 1, `zone_shrink`, the
## share it loses each level above, `narrowest_zone`, the least it shrinks to,
## `marker_speed`, the bar widths a second the marker crosses at difficulty 1,
## and `marker_speedup`, the speed it gains each level above.

const BAR_WIDTH := 220.0
const BAR_HEIGHT := 14.0
## The reel a definition that tunes nothing plays.
const CURVE := {
	"attempts": 3,
	"zone_width": 0.34,
	"zone_shrink": 0.025,
	"narrowest_zone": 0.08,
	"marker_speed": 0.6,
	"marker_speedup": 0.12,
}
## The widest a zone grows, a buff's too: the bar keeps room at its ends.
const WIDEST_ZONE := 0.9

## The bar's, the catch zone's and the marker's colors.
@export var bar_color := Color(0.12, 0.2, 0.3)
@export var zone_color := Color(0.35, 0.75, 0.4)
@export var marker_color := Color(0.95, 0.9, 0.6)

## Zone and marker positions are fractions of the bar width.
var zone_start := 0.4
var zone_width := 0.3
## Bar widths per second.
var marker_speed := 0.7
var marker := 0.0
var attempts_left := 3

var _direction := 1.0
var _zone_rect: ColorRect
var _marker_rect: ColorRect
var _status: Label

func setup(settings: Dictionary) -> void:
	var level := float(clampi(int(settings.get("difficulty", 1)), 1, 10) - 1)
	var narrowest := clampf(_curve(settings, "narrowest_zone"), 0.01, WIDEST_ZONE)
	var width := _curve(settings, "zone_width") - _curve(settings, "zone_shrink") * level
	zone_width = clampf(width * float(settings.get("zone_scale", 1.0)), narrowest, WIDEST_ZONE)
	marker_speed = maxf(_curve(settings, "marker_speed") + _curve(settings, "marker_speedup") * level, 0.05)
	attempts_left = maxi(int(_curve(settings, "attempts")), 1)
	var rng := GameRandom.stream("reel:%s" % str(settings.get("seed", 0)))
	zone_start = rng.randf_range(0.1, 0.9 - zone_width)
	_build()
	_refresh()

## A curve that is not numbers, leaves no zone or one wider than the bar
## keeps, makes a harder fish easier, stands the marker still or gives no try.
func find_settings_problems(settings: Dictionary, _registry: ContentRegistry) -> PackedStringArray:
	var problems := PackedStringArray()
	for key: String in CURVE:
		if settings.has(key) and typeof(settings[key]) not in [TYPE_INT, TYPE_FLOAT]:
			problems.append("sets %s to %s, which is not a number" % [key, settings[key]])
	if not problems.is_empty():
		return problems
	var narrowest := _curve(settings, "narrowest_zone")
	var widest := _curve(settings, "zone_width")
	if narrowest <= 0.0 or narrowest > widest or widest > WIDEST_ZONE:
		problems.append("gives a catch zone from %s to %s of the bar, but it must be above 0, at most %s" % [narrowest, widest, WIDEST_ZONE])
	if _curve(settings, "zone_shrink") < 0.0 or _curve(settings, "marker_speedup") < 0.0:
		problems.append("makes a harder fish easier to reel in")
	if _curve(settings, "marker_speed") <= 0.0:
		problems.append("gives the marker no speed")
	if _curve(settings, "attempts") < 1.0:
		problems.append("gives no try at the zone")
	return problems

## A win scores the tries left: all of them, at the first press.
func get_best_possible_score(settings: Dictionary, _registry: ContentRegistry) -> int:
	return maxi(int(_curve(settings, "attempts")), 1)

func _process(delta: float) -> void:
	if not is_finished():
		advance(delta)

## Moves the marker; it bounces between the ends of the bar, as often as a
## fast one reaches them in `delta`.
func advance(delta: float) -> void:
	# Its way there and back is one stretch of 2 bar widths: out on the first
	# half, back on the second.
	var way := marker if _direction > 0.0 else 2.0 - marker
	way = fposmod(way + marker_speed * delta, 2.0)
	marker = clampf(way if way <= 1.0 else 2.0 - way, 0.0, 1.0)
	_direction = 1.0 if way < 1.0 else -1.0
	_refresh()

## The player stops the marker. Returns whether it was inside the zone.
func press() -> bool:
	if is_finished():
		return false
	var hit := marker >= zone_start and marker <= zone_start + zone_width
	if hit:
		finish(MiniGameResult.won(attempts_left))
		return true
	attempts_left -= 1
	_refresh()
	if attempts_left <= 0:
		finish(MiniGameResult.lost())
	return false

func get_touch_actions() -> Array[StringName]:
	return [&"interact"]

func _unhandled_input(event: InputEvent) -> void:
	if has_input() and event.is_action_pressed("interact"):
		press()
		get_viewport().set_input_as_handled()
		return
	super(event)

func _build() -> void:
	var panel := PanelContainer.new()
	# In the middle of the view, growing as much each way as its lines need:
	# a position set once held it where the view's middle was then, half off
	# the screen's corner where the view had no size yet or changed after.
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)
	var title := Label.new()
	title.text = tr("Reel it in!")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var bar := ColorRect.new()
	bar.custom_minimum_size = Vector2(BAR_WIDTH, BAR_HEIGHT)
	bar.color = bar_color
	box.add_child(bar)
	_zone_rect = ColorRect.new()
	_zone_rect.color = zone_color
	bar.add_child(_zone_rect)
	_marker_rect = ColorRect.new()
	_marker_rect.color = marker_color
	bar.add_child(_marker_rect)
	_status = Label.new()
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_status)

func _refresh() -> void:
	if _zone_rect == null:
		return
	_zone_rect.position = Vector2(zone_start * BAR_WIDTH, 0.0)
	_zone_rect.size = Vector2(zone_width * BAR_WIDTH, BAR_HEIGHT)
	_marker_rect.position = Vector2(marker * BAR_WIDTH - 1.0, -2.0)
	_marker_rect.size = Vector2(3.0, BAR_HEIGHT + 4.0)
	_status.text = InputPrompts.name_controls(tr("Press {interact} in the catch zone · tries left: %d") % attempts_left)

static func _curve(settings: Dictionary, key: String) -> float:
	var value: Variant = settings.get(key, CURVE[key])
	return float(value) if typeof(value) in [TYPE_INT, TYPE_FLOAT] else float(CURVE[key])
