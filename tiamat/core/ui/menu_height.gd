class_name MenuHeight
extends Node

## Lets a menu's panel grow taller in a view taller than the one the scene
## lays it out in (a 4:3 tablet's, a 16:10 screen's, a game's whose view is
## taller than the core's), so its lists show more of their rows at once
## instead of the same few above empty screen. The panel grows by as much as
## the view is taller, about its middle, and no taller than its rows need
## unscrolled: a short list keeps the panel's height as the scene lays it out,
## and so does every panel in the view the scene lays it out in.
##
## A child of the menu's panel (the nearest `PanelContainer` above it, held
## by one height of anchors, as a panel in the middle of the screen is), whose
## lists are the `ScrollContainer`s under it that scroll up and down. It
## measures again as the view changes, as a list's rows change (a shop that
## fills its list as it opens) and as the panel's own lines do.

## The height of the view the core's menus are laid out in (480x270).
const CORE_VIEW_HEIGHT := 270.0

## Whether the panel also shrinks to what its rows need when they need less
## than the scene gives it, so a page of two lines shows in a small panel
## rather than at the top of a tall, empty one (`ChoiceMenu`'s). A menu
## whose rows come and go while it is open keeps the scene's height, so it
## stands still under the player's finger.
@export var shrinks := false
## The height of the view the scene lays the panel out in, or 0 for the
## game's own view (`display/window/size/viewport_height`, or the phone's).
## The core's menus are laid out in a view `CORE_VIEW_HEIGHT` high, and grow
## in a game whose view is taller (a port of an old game at 640x360, a
## portrait desktop pet), as they do on a tablet.
@export var laid_out_in := 0.0

var _panel: PanelContainer
# The panel's height as the scene lays it out.
var _height := 0.0
var _lists: Array[ScrollContainer] = []

func _ready() -> void:
	_panel = _find_panel()
	if _panel == null:
		push_warning("MenuHeight %s: no PanelContainer above it" % get_path())
		return
	if not is_equal_approx(_panel.anchor_top, _panel.anchor_bottom):
		push_warning("MenuHeight %s: its panel stretches with the view already" % get_path())
		_panel = null
		return
	_height = _panel.offset_bottom - _panel.offset_top
	for node: Node in _panel.find_children("*", "ScrollContainer", true, false):
		var list := node as ScrollContainer
		if list.vertical_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED:
			_lists.append(list)
			var rows := _rows_of(list)
			if rows != null:
				rows.minimum_size_changed.connect(_refit)
	_panel.minimum_size_changed.connect(_refit)
	get_viewport().size_changed.connect(_refit)
	_refit()

## Lays the panel out for a view `view_height` high, in a game laid out in a
## view `base_height` high.
func fit_to(view_height: float, base_height: float) -> void:
	if _panel == null:
		return
	var tallest := _height
	if base_height > 0.0 and view_height > base_height:
		tallest += view_height - base_height
	var height := _height
	if shrinks or tallest > _height:
		height = clampf(get_needed_height(), 0.0 if shrinks else _height, tallest)
	var middle := (_panel.offset_top + _panel.offset_bottom) / 2.0
	_panel.offset_top = middle - height / 2.0
	_panel.offset_bottom = middle + height / 2.0

## The height the panel needs to show every row of its lists unscrolled.
func get_needed_height() -> float:
	if _panel == null:
		return 0.0
	var needed := _panel.get_combined_minimum_size().y
	for list: ScrollContainer in _lists:
		var rows := _rows_of(list)
		if rows != null:
			needed += maxf(rows.get_combined_minimum_size().y - list.get_combined_minimum_size().y, 0.0)
	return needed

func _refit() -> void:
	_fit.call_deferred()

## The height of the view the scene lays the panel out in: `laid_out_in`, or
## the game's own view's.
func get_layout_height() -> float:
	if laid_out_in > 0.0 or not is_inside_tree():
		return laid_out_in
	return float(get_tree().root.content_scale_size.y)

func _fit() -> void:
	if not is_inside_tree():
		return
	fit_to(get_viewport().get_visible_rect().size.y, get_layout_height())

# The control a list scrolls, or null.
static func _rows_of(list: ScrollContainer) -> Control:
	for child: Node in list.get_children():
		if child is Control:
			return child as Control
	return null

# The menu's panel, the nearest `PanelContainer` above, or null.
func _find_panel() -> PanelContainer:
	var node := get_parent()
	while node != null and not node is PanelContainer:
		node = node.get_parent()
	return node as PanelContainer
