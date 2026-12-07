extends GutTest

## A tooltip that wraps within the view (`WrappedTooltip`), as a menu's list
## button gives it (`ListButton`, `MenuLayer.list_button()`): where the
## engine's own runs on one line past the edge of a small view, it is at most
## `WrappedTooltip.MAX_SHARE` of the view wide, as tall as its lines wrap to,
## and its panel opens at the size it keeps.

# Two paragraphs, the first far wider than any view on one line.
const LONG_TEXT := "A paddock for twice the herd, with a trough that fills itself each morning and a gate the wind cannot open, built by the carpenter over three days of fine weather.\nWood x30 · Stone x20 · Iron Bar x5 · Gold Bar x2"

func test_a_list_buttons_long_tooltip_wraps_whole_within_its_share_of_the_view() -> void:
	var owner := MenuLayer.list_button("Expand the paddock")
	assert_true(owner is ListButton)
	add_child_autofree(owner)
	var tooltip := owner._make_custom_tooltip(LONG_TEXT) as Label
	var view := get_viewport().get_visible_rect()
	assert_eq(tooltip.custom_minimum_size.x, ceilf(view.size.x * WrappedTooltip.MAX_SHARE), "no wider than its share of the view")
	# As the viewport shows a control's own tooltip: in a panel that wraps it,
	# sized to what it holds as it opens.
	var panel := PopupPanel.new()
	panel.wrap_controls = true
	tooltip.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.add_child(tooltip)
	owner.add_child(panel)
	var opening := Vector2i(panel.get_contents_minimum_size())
	assert_lte(opening.x, int(view.size.x), "it opens inside the view")
	panel.popup(Rect2i(Vector2i.ZERO, opening))
	await wait_physics_frames(3)
	assert_gt(tooltip.get_line_count(), 2, "the long text wraps")
	assert_eq(tooltip.get_visible_line_count(), tooltip.get_line_count(), "every line it wraps to shows")
	assert_eq(panel.size, opening, "and the panel keeps the size it opened at")
	panel.hide()

func test_a_short_tooltip_keeps_one_line_as_wide_as_its_text() -> void:
	var owner := Button.new()
	add_child_autofree(owner)
	var tooltip := WrappedTooltip.make(owner, "Bag")
	var plain := Label.new()
	plain.theme_type_variation = &"TooltipLabel"
	plain.text = "Bag"
	owner.add_child(plain)
	assert_eq(tooltip.custom_minimum_size, plain.get_minimum_size().ceil(), "as large as the engine's own label, on one line")
	assert_true(tooltip.get_parent() == null, "measured, it is the viewport's to place")
	tooltip.free()

func test_a_list_button_with_no_tooltip_shows_none() -> void:
	# The engine asks the control under a resting pointer for its tooltip
	# whether it has one or not, and shows any it is given.
	var button := MenuLayer.list_button("Buy")
	add_child_autofree(button)
	assert_null(button._make_custom_tooltip(""), "no tooltip text, no tooltip")
	assert_null(WrappedTooltip.make(button, "  "))
