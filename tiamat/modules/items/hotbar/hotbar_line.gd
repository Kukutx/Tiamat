class_name HotbarLine
extends HudLine

## The hotbar on the HUD: each slot's item, how many the inventory holds of
## what is not a tool, and which slot is in hand (`HotbarService.get_text()`),
## underlined.
## A line that cuts its text at its width (`clip_text`, as one between the
## touch controls does) keeps the slot in hand in view: when the slots before
## it leave it no room, the line leaves out as many of them as it must and
## begins with `LEFT_OUT` instead.
## A click or a tap on a slot's part of the line picks that slot, so a player
## on a phone reaches any slot at once instead of stepping through them, and
## one on `LEFT_OUT` picks the last slot left out, which brings it into view;
## the press goes no further (it uses no tool). A press beside the slots, or
## while the player cannot act (`InputLock`), passes on to the game.
## A screen reader speaks the slot the player picks: its number and its item
## (`describe_slot()`).

## What begins the line in place of the slots it leaves out.
const LEFT_OUT := "\u2026"

# The parts the line's text shows, as it last told them, which a press and the
# underline find their slots in until it tells them again.
var _shown: Array[Dictionary] = []
var _spoken := SpokenLine.new()

func _init() -> void:
	add_child(_spoken)

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	super._ready()
	# Drawn back between the touch controls, it may have room for more slots, or for fewer.
	resized.connect(_queue_refresh)

func _watch() -> void:
	watch(Hotbar.changed)
	watch(Hotbar.selected_slot_changed)
	Hotbar.selected_slot_changed.connect(_speak_slot)
	watch(InventoryState.changed)

func _get_parts() -> PackedStringArray:
	_shown = _shown_parts()
	return PackedStringArray([_joined(_shown)])

## Slot `index` in words: "1:Hoe", "5:Parsnip Seeds x12", or its number alone
## while it is empty.
static func describe_slot(index: int) -> String:
	for part: Dictionary in Hotbar.get_slot_parts():
		if int(part["slot"]) == index:
			return String(part["text"]).trim_prefix(">").strip_edges()
	return str(index + 1)

func _speak_slot(index: int, _item_id: StringName) -> void:
	_spoken.say(describe_slot(index))

## The slot whose part of the line is at `x`, in the line's own coordinates,
## or -1 beside every part. A part reaches halfway into the space on each side
## of it, so a tap between two slots picks the nearer.
func get_slot_at(x: float) -> int:
	var spans := _spans()
	for index: int in spans.size():
		var span := spans[index]
		var before := (span.y - spans[index - 1].z) / 2.0 if index > 0 else 0.0
		var after := (spans[index + 1].y - span.z) / 2.0 if index + 1 < spans.size() else 0.0
		if x >= span.y - before and x < span.z + after:
			return int(span.x)
	return -1

## Where the slot in hand's part of the line runs, from its left to its right
## (`Vector2(left, right)`, in the line's own coordinates), which the line
## underlines; `Vector2.ZERO` while that slot is empty.
func get_selected_span() -> Vector2:
	for span: Vector3 in _spans():
		if int(span.x) == Hotbar.selected_slot:
			return Vector2(span.y, span.z)
	return Vector2.ZERO

func _draw() -> void:
	var span := get_selected_span()
	if span == Vector2.ZERO:
		return
	var font_size := get_theme_font_size(&"font_size")
	var line_height := get_theme_font(&"font").get_height(font_size)
	var top := get_theme_stylebox(&"normal").get_margin(SIDE_TOP)
	match vertical_alignment:
		VERTICAL_ALIGNMENT_CENTER:
			top = (size.y - line_height) / 2.0
		VERTICAL_ALIGNMENT_BOTTOM:
			top = size.y - line_height - get_theme_stylebox(&"normal").get_margin(SIDE_BOTTOM)
	var thickness := maxf(roundf(font_size / 6.0), 1.0)
	var bar := Rect2(span.x, top + line_height, span.y - span.x, thickness)
	draw_rect(bar.grow(1.0), ReadableText.OUTLINE_COLOR)
	draw_rect(bar, get_theme_color(&"font_color"))

# The parts the line shows (`HotbarService.get_slot_parts()`): every filled
# slot's, or, on a line that cuts its text, those from the first that leaves
# the slot in hand room, after a `LEFT_OUT` part that stands for the last slot
# left out.
func _shown_parts() -> Array[Dictionary]:
	var parts := Hotbar.get_slot_parts()
	if not clip_text:
		return parts
	var held := parts.find_custom(func(part: Dictionary) -> bool: return int(part["slot"]) == Hotbar.selected_slot)
	var first := 0
	while first < held and not _keeps_in_view(parts, first, held):
		first += 1
	return _from(parts, first, parts.size())

# Whether the line, shown from part `first` of `parts`, shows part `held`
# whole: it fits the line, and so does the ellipsis a line cut after it ends
# with (`text_overrun_behavior`), which takes its room from the end of what
# shows.
func _keeps_in_view(parts: Array[Dictionary], first: int, held: int) -> bool:
	var through := _width_of_text(_joined(_from(parts, first, held + 1)))
	var cut := held + 1 < parts.size() and _width_of_text(_joined(_from(parts, first, parts.size()))) > _room()
	if cut and text_overrun_behavior != TextServer.OVERRUN_NO_TRIMMING:
		through += _width_of_text(LEFT_OUT)
	return through <= _room()

# Parts `first` up to `end` of `parts`, after a `LEFT_OUT` part when `first`
# leaves any out.
static func _from(parts: Array[Dictionary], first: int, end: int) -> Array[Dictionary]:
	var shown: Array[Dictionary] = []
	if first > 0:
		shown.append({"slot": int(parts[first - 1]["slot"]), "text": LEFT_OUT})
	shown.append_array(parts.slice(first, end))
	return shown

static func _joined(parts: Array[Dictionary]) -> String:
	var texts := PackedStringArray()
	for part: Dictionary in parts:
		texts.append(String(part["text"]))
	return HotbarService.PART_SEPARATOR.join(texts)

# How wide `text` draws in the line's font.
func _width_of_text(text: String) -> float:
	return get_theme_font(&"font").get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, get_theme_font_size(&"font_size")).x

# The width the line draws its text in, inside its style's margins.
func _room() -> float:
	var style := get_theme_stylebox(&"normal")
	return size.x - style.get_margin(SIDE_LEFT) - style.get_margin(SIDE_RIGHT)

# Each part the line's text shows as (slot, left, right), in the line's own
# coordinates, laid out as the line draws its text: each edge is measured as
# the width of the whole line's text up to it, so the spaces and the letters'
# spacing come out as the line draws them.
func _spans() -> Array[Vector3]:
	var font := get_theme_font(&"font")
	var font_size := get_theme_font_size(&"font_size")
	var parts := _shown
	var texts := PackedStringArray()
	for part: Dictionary in parts:
		texts.append(String(part["text"]))
	var whole := HotbarService.PART_SEPARATOR.join(texts)
	var total := font.get_string_size(whole, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var style := get_theme_stylebox(&"normal")
	var room := _room()
	var left := style.get_margin(SIDE_LEFT)
	match horizontal_alignment:
		HORIZONTAL_ALIGNMENT_CENTER:
			left += maxf(room - total, 0.0) / 2.0
		HORIZONTAL_ALIGNMENT_RIGHT:
			left += maxf(room - total, 0.0)
	var spans: Array[Vector3] = []
	var at := 0
	for index: int in parts.size():
		var from := left + _width_of(whole, at, font, font_size)
		at += texts[index].length()
		spans.append(Vector3(int(parts[index]["slot"]), from, left + _width_of(whole, at, font, font_size)))
		at += HotbarService.PART_SEPARATOR.length()
	return spans

# How wide the first `count` characters of `text` draw.
static func _width_of(text: String, count: int, font: Font, font_size: int) -> float:
	return font.get_string_size(text.left(count), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x if count > 0 else 0.0

func _gui_input(event: InputEvent) -> void:
	var press := event as InputEventMouseButton
	if press == null or not press.pressed or press.button_index != MOUSE_BUTTON_LEFT or InputLock.is_locked():
		return
	var slot := get_slot_at(press.position.x)
	if slot >= 0:
		Hotbar.select_slot(slot)
		accept_event()
