class_name WrappedTooltip
extends RefCounted

## A control's tooltip that wraps its lines at `MAX_SHARE` of the view's
## width, where the engine's own runs on one line as wide as its text and,
## long, past the edge of a small view (a phone held sideways, a desktop
## window of a game made for one). It is the engine's tooltip label
## (`TooltipLabel` of the theme) otherwise: a control gives it from its own
## `_make_custom_tooltip()`, as a menu's list button does (`ListButton`):
##
##     func _make_custom_tooltip(for_text: String) -> Object:
##         return WrappedTooltip.make(self, for_text)

## The widest a tooltip grows, as a share of the view's width.
const MAX_SHARE := 0.6

## The tooltip of `owner` that reads `text`: as wide as its widest line, up to
## `MAX_SHARE` of the view's width, and as tall as its lines then wrap to, so
## the engine places it whole inside the view as it opens. None for no text:
## the engine asks a control resting under the pointer for its tooltip even
## when it has none, and shows whatever it is given.
static func make(owner: Control, text: String) -> Control:
	if text.strip_edges().is_empty():
		return null
	var label := Label.new()
	label.theme_type_variation = &"TooltipLabel"
	# Translated as the engine's tooltip is, once, so it is measured as shown.
	var mode := owner.tooltip_auto_translate_mode
	var translated := owner.can_auto_translate() if mode == Node.AUTO_TRANSLATE_MODE_INHERIT else mode == Node.AUTO_TRANSLATE_MODE_ALWAYS
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.text = owner.tr(text) if translated else text
	# Measured as it lays itself out, in the owner's theme: on one line, then
	# wrapped at its width.
	owner.add_child(label)
	var width := ceilf(minf(label.get_minimum_size().x, owner.get_viewport_rect().size.x * MAX_SHARE))
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size = Vector2(width, 0.0)
	var height := label.get_minimum_size().y
	owner.remove_child(label)
	# The size worked out here is the label's: it asks no more of the panel
	# the viewport opens for it, before it is laid out, and would end its last
	# line in an ellipsis rather than draw past it.
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.custom_minimum_size = Vector2(width, height)
	return label
