class_name TouchButton
extends Control

## A round button of `TouchControls` that holds an input action pressed while
## a finger is on it, as a key would: the press and the release reach the game
## as `InputEventAction`s, so a handler that reads `event.is_action_pressed()`
## and one that polls `Input.is_action_pressed()` both see it. It shows the
## control's name, or a sign for the pause and back buttons. The name is as
## large as fits the button's width, never smaller than its view reads on a
## phone (`ReadableText.min_font_size()`): a name still too wide then takes
## two lines, split at the space nearest its middle, and a word too wide even
## so is cut with an ellipsis (`get_label_lines()`).

## What the button shows.
enum Sign { NAME, PAUSE, BACK }

## How far from its center a finger still presses the button, in its radius:
## a little beyond its edge, as a fingertip lands.
const REACH := 1.15
## How wide the name may be, in the button's radius, and how large it draws
## while it fits.
const LABEL_ROOM := 1.7
const LABEL_SCALE := 0.55
## The smallest the name draws, out of a view to read the smallest from.
const LABEL_SMALLEST := 6

## The action it presses.
var action: StringName = &""
## The words on the button, already in the player's language.
var label := "":
	set(value):
		label = value
		queue_redraw()
var sign_shown := Sign.NAME:
	set(value):
		sign_shown = value
		queue_redraw()
var radius := 24.0:
	set(value):
		radius = value
		queue_redraw()

# The finger on the button (its touch index), or -1.
var _finger := -1

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

## The button's center in the view.
func get_center() -> Vector2:
	return position + size * 0.5

## Whether a finger at `point` presses the button.
func reaches(point: Vector2) -> bool:
	return point.distance_to(get_center()) <= radius * REACH

## The shown button of `buttons` that a finger at `point` presses, or null:
## where two reach the point, the one whose edge is nearer, so a tap between
## two buttons presses the one it nearly touched.
static func nearest(buttons: Array[TouchButton], point: Vector2) -> TouchButton:
	var found: TouchButton = null
	var found_gap := INF
	for button: TouchButton in buttons:
		if button.visible and button.reaches(point):
			var gap := point.distance_to(button.get_center()) - button.radius
			if gap < found_gap:
				found = button
				found_gap = gap
	return found

## Whether a finger holds the button down.
func is_held() -> bool:
	return _finger >= 0

## Finger `index` pressed the button.
func press(index: int, _point: Vector2) -> void:
	if is_held() or action.is_empty():
		return
	_finger = index
	_send(true)
	queue_redraw()

## Finger `index` moved; a button stays held until the finger lifts.
func drag(_index: int, _point: Vector2) -> void:
	pass

## Finger `index` lifted.
func lift(index: int) -> void:
	if index == _finger:
		release()

## Lets the action go, if the button held it.
func release() -> void:
	if not is_held():
		return
	_finger = -1
	_send(false)
	queue_redraw()

func _send(pressed: bool) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = pressed
	event.strength = 1.0 if pressed else 0.0
	Input.parse_input_event(event)

func _draw() -> void:
	var center := size * 0.5
	var alpha := 0.8 if is_held() else 0.5
	draw_circle(center, radius, Color(0.08, 0.08, 0.1, alpha * 0.75))
	draw_arc(center, radius, 0.0, TAU, 40, Color(1, 1, 1, alpha), maxf(radius * 0.07, 1.0), true)
	var ink := Color(1, 1, 1, minf(alpha + 0.25, 1.0))
	match sign_shown:
		Sign.PAUSE:
			var bar := Vector2(radius * 0.22, radius * 0.9)
			draw_rect(Rect2(center + Vector2(-radius * 0.34, -bar.y * 0.5), bar), ink)
			draw_rect(Rect2(center + Vector2(radius * 0.12, -bar.y * 0.5), bar), ink)
		Sign.BACK:
			var arm := radius * 0.38
			var width := maxf(radius * 0.14, 1.0)
			draw_line(center + Vector2(-arm, -arm), center + Vector2(arm, arm), ink, width, true)
			draw_line(center + Vector2(-arm, arm), center + Vector2(arm, -arm), ink, width, true)
		_:
			_draw_label(center, ink)

## The lines the name shows in, and their font size: as large as fits the
## button's width (`LABEL_ROOM` of its radius), down to what its view reads
## on a phone; two lines where one does not fit then, each cut with an
## ellipsis where a word alone is wider still.
func get_label_lines(font: Font) -> Dictionary:
	var room := radius * LABEL_ROOM
	var smallest := ReadableText.min_font_size(get_viewport_rect().size) if is_inside_tree() else LABEL_SMALLEST
	var largest := maxi(roundi(radius * LABEL_SCALE), smallest)
	var font_size := largest
	while font_size > smallest and _width(font, label, font_size) > room:
		font_size -= 1
	var lines := PackedStringArray([label])
	if _width(font, label, font_size) > room and label.contains(" "):
		lines = _halves(label)
		# Two lines take the larger size they fit at, up to the one-line size.
		font_size = largest
		while font_size > smallest and maxf(_width(font, lines[0], font_size), _width(font, lines[1], font_size)) > room:
			font_size -= 1
	for index: int in lines.size():
		lines[index] = _cut(font, lines[index], font_size, room)
	return {"lines": lines, "font_size": font_size}

# The label centered, in its lines.
func _draw_label(center: Vector2, ink: Color) -> void:
	if label.is_empty():
		return
	var font := get_theme_default_font()
	var laid := get_label_lines(font)
	var lines: PackedStringArray = laid["lines"]
	var font_size: int = laid["font_size"]
	var height := font.get_height(font_size)
	var top := center.y - height * lines.size() * 0.5
	for index: int in lines.size():
		var width := _width(font, lines[index], font_size)
		var baseline := Vector2(center.x - width * 0.5, top + height * index + font.get_ascent(font_size))
		draw_string_outline(font, baseline, lines[index], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, maxi(floori(font_size / 6.0), 1), Color(0, 0, 0, 0.6))
		draw_string(font, baseline, lines[index], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, ink)

static func _width(font: Font, text: String, font_size: int) -> float:
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x

# `text` split in two at the space nearest its middle.
static func _halves(text: String) -> PackedStringArray:
	var middle := text.length() / 2.0
	var at := -1
	for index: int in text.length():
		if text[index] == " " and (at < 0 or absf(index - middle) < absf(at - middle)):
			at = index
	return PackedStringArray([text.substr(0, at).strip_edges(), text.substr(at + 1).strip_edges()])

# `text`, cut with an ellipsis to `room` where it is wider.
static func _cut(font: Font, text: String, font_size: int, room: float) -> String:
	if _width(font, text, font_size) <= room:
		return text
	var kept := text
	while kept.length() > 1 and _width(font, kept + "…", font_size) > room:
		kept = kept.left(-1)
	return kept + "…"
