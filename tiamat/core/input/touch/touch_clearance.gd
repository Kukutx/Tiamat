class_name TouchClearance
extends Node

## Keeps its parent, a HUD control placed by its anchors and offsets (not by a
## container), clear of the touch controls (`TouchControls`): while they show,
## the side of the parent that a control covers draws back to that control's
## edge, the left side from the stick, the right side from the buttons, so the
## HUD's text never sits under a thumb. The parent goes back to where it was
## when they hide. A line that clips its text (`Label.clip_text`) then shows
## what fits between them, with an ellipsis where it is cut
## (`text_overrun_behavior`); a line that does not, whose text needs more room
## than they leave (buttons on both sides of it, as the attack, dodge and
## interact buttons close in on a corner's "Autosaved"), rises above the
## controls it would sit under instead, keeping its width: above those its
## text lies on, so a label as wide as the screen with its text in the middle
## (a hotbar) rises above the button under its text, not above a taller
## column of buttons beside it. A line it would raise out of the view (one at
## the top, under the corner button a menu or a talk shows) draws back
## instead, its text cut or shrunk where the line does that
## (`HudLine.shrinks_to_fit`).
##
## Art rather than a line (a clock's dial, a portrait) would be squeezed by a
## side drawn back: one that `keeps_size` moves aside whole instead, toward
## the middle of the view, just clear of the controls that cover it.
##
## Add one as the child of each HUD line near the bottom of the screen, and of
## each at the top whose end the corner button reaches (the time at the top
## right); it does nothing while the player plays with keys, a mouse or a
## gamepad. It moves the line by how much it draws back, so the line may be
## moved by others meanwhile (`HudSafeArea`), who call `refresh()` after.

## Whether the parent keeps its size, moving aside whole rather than drawing
## a side back: for art, which a narrower rect would squeeze.
@export var keeps_size := false

var _parent: Control
# How far, in the parent's offsets, each side drew back, while drawn back.
var _left := 0.0
var _right := 0.0
# How far, in the parent's offsets, it rose above the controls, while risen.
var _up := 0.0
var _drawn_back := false
# Whether this node is moving the parent, whose resize is then its own.
var _moving := false

func _ready() -> void:
	_parent = get_parent() as Control
	if _parent == null:
		push_warning("TouchClearance %s: its parent is no Control" % get_path())
		return
	TouchControls.layout_changed.connect(_update)
	_parent.resized.connect(_on_parent_resized)
	_parent.minimum_size_changed.connect(_on_minimum_size_changed)
	_update.call_deferred()

func _exit_tree() -> void:
	_restore()

## How far, in the view, each side of the parent drew back: x the left, y the
## right; zero while nothing covers it, or while it rose above the controls.
## A parent that keeps its size draws one side back as far as the other goes
## out: (-8, 8) moved it 8 to the left.
func get_drawn_back() -> Vector2:
	if not _drawn_back:
		return Vector2.ZERO
	return Vector2(_left, _right) * _view_factor()

## How far, in the view, the parent rose above the controls; zero while it
## did not.
func get_risen() -> float:
	return _up * _view_factor() if _drawn_back else 0.0

## Measures the line again where it now is, as after anyone moved it.
func refresh() -> void:
	_update()

func _update() -> void:
	if _parent == null or not is_inside_tree():
		return
	_restore()
	var factor := _view_factor()
	if factor <= 0.0:
		return
	var rect := _view_rect()
	var controls := TouchControls.get_covered_rects()
	_up = 0.0
	if keeps_size:
		var aside := move_aside(rect, controls, _parent.get_viewport_rect().size.x)
		if aside == 0.0:
			return
		_left = aside / factor
		_right = -aside / factor
	elif not _draw_back(rect, controls, factor):
		return
	_drawn_back = true
	_moving = true
	_parent.offset_left += _left
	_parent.offset_right -= _right
	_parent.offset_top -= _up
	_parent.offset_bottom -= _up
	_moving = false

# Draws the sides of `rect`, the parent in the view, back from `controls` that
# cover them, or raises it above those where its text needs more room; false
# where none covers it.
func _draw_back(rect: Rect2, controls: Array[Rect2], factor: float) -> bool:
	var left := rect.position.x
	var right := rect.end.x
	for covered: Rect2 in controls:
		if not covered.intersects(rect):
			continue
		if covered.get_center().x < rect.get_center().x:
			left = maxf(left, covered.end.x)
		else:
			right = minf(right, covered.position.x)
	if left == rect.position.x and right == rect.end.x:
		return false
	right = maxf(right, left)
	if right - left < _parent.get_combined_minimum_size().x * factor - 0.5:
		var up := rect.end.y - rise_above(_text_rect(rect, factor), controls)
		# Risen out of the top of the view, it would show nothing.
		if rect.position.y - up >= 0.0:
			_up = up / factor
	if _up > 0.0:
		_left = 0.0
		_right = 0.0
	else:
		_left = (left - rect.position.x) / factor
		_right = (rect.end.x - right) / factor
	return true

func _restore() -> void:
	if not _drawn_back or _parent == null:
		return
	_drawn_back = false
	_moving = true
	_parent.offset_left -= _left
	_parent.offset_right += _right
	_parent.offset_top += _up
	_parent.offset_bottom += _up
	_moving = false

# A resize the game made (not this node) moves the line: measure it again.
func _on_parent_resized() -> void:
	if not _moving and not _drawn_back:
		_update.call_deferred()

## Where the bottom of `rect`, a line in the view, goes to sit above each of
## `controls` it lies on: rising above one may meet another above it (the
## interact button over the attack). Each move takes it higher, so a rounding
## that leaves it a hair over a control's top ends the search there.
static func rise_above(rect: Rect2, controls: Array[Rect2]) -> float:
	var risen := rect
	var moved := true
	while moved:
		moved = false
		for covered: Rect2 in controls:
			if covered.intersects(risen) and covered.position.y < risen.end.y:
				# Compared as stored: the rect holds 32-bit floats, a float 64.
				var before := risen.position.y
				risen.position.y = covered.position.y - risen.size.y
				if risen.position.y < before:
					moved = true
				else:
					risen.position.y = before
	return risen.end.y

## How far `rect`, art in a view `view_width` wide, moves to clear `controls`:
## toward the middle of the view, which has room, so art in its right half
## moves left of the controls it lies under and art in its left half right of
## them; negative to the left. Clear of one, it may meet another beside it.
static func move_aside(rect: Rect2, controls: Array[Rect2], view_width: float) -> float:
	var leftward := rect.get_center().x > view_width / 2.0
	var moved := rect
	var again := true
	while again:
		again = false
		for covered: Rect2 in controls:
			if not covered.intersects(moved):
				continue
			# Compared as stored: the rect holds 32-bit floats, `to` a float 64.
			var before := moved.position.x
			moved.position.x = covered.position.x - moved.size.x if leftward else covered.end.x
			# Each move goes further, so a rounding that leaves it a hair over
			# a control's edge ends the search there.
			if (moved.position.x < before) if leftward else (moved.position.x > before):
				again = true
			else:
				moved.position.x = before
	return moved.position.x - rect.position.x

## The part of `rect`, a line in the view, that its text `width` wide covers
## where `alignment` sets it; the whole line where the text fills it or is
## wider.
static func text_rect(rect: Rect2, width: float, alignment: HorizontalAlignment) -> Rect2:
	if width >= rect.size.x or alignment == HORIZONTAL_ALIGNMENT_FILL:
		return rect
	var left := rect.position.x
	if alignment == HORIZONTAL_ALIGNMENT_CENTER:
		left = rect.get_center().x - width / 2.0
	elif alignment == HORIZONTAL_ALIGNMENT_RIGHT:
		left = rect.end.x - width
	return Rect2(left, rect.position.y, width, rect.size.y)

# Text that needs another width (an "Autosaved" that shows) may now fit between
# the controls, or no longer: measure the line again. A line drawn back whose
# text still fits the width it was drawn back to stays: its own shrinking to
# the room left (a line that shrinks to fit) would otherwise measure it again
# and again.
func _on_minimum_size_changed() -> void:
	if not _drawn_back:
		return
	if _up == 0.0 and _parent.get_combined_minimum_size().x <= _laid_out_width() + 0.01:
		return
	_update.call_deferred()

# The parent's width as its anchors and offsets lay it out: text that outgrows
# that has already stretched the parent to its own width when it tells so.
func _laid_out_width() -> float:
	var anchored := _parent.get_parent_area_size().x * (_parent.anchor_right - _parent.anchor_left)
	return anchored + _parent.offset_right - _parent.offset_left

# Where `rect`, the line in the view, has its text, `factor` view pixels to
# each unit of the line's own: all of it but for a label whose text is
# narrower than it, there where its alignment sets the text.
func _text_rect(rect: Rect2, factor: float) -> Rect2:
	var label := _parent as Label
	if label == null:
		return rect
	var alignment := label.horizontal_alignment
	if label.is_layout_rtl() and alignment != HORIZONTAL_ALIGNMENT_CENTER and alignment != HORIZONTAL_ALIGNMENT_FILL:
		alignment = HORIZONTAL_ALIGNMENT_RIGHT if alignment == HORIZONTAL_ALIGNMENT_LEFT else HORIZONTAL_ALIGNMENT_LEFT
	return text_rect(rect, label.get_combined_minimum_size().x * factor, alignment)

# The parent's rect in the view, as the touch controls' are.
func _view_rect() -> Rect2:
	return _parent.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, _parent.size)

# How many of the view's pixels one unit of the parent's offsets spans.
func _view_factor() -> float:
	var own := _parent.scale.x
	if is_zero_approx(own):
		return 0.0
	return _parent.get_global_transform_with_canvas().get_scale().x / own
