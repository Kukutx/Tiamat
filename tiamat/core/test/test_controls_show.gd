extends GutTest

## The parts that show where a control is and what it holds, drawn in the
## game's theme on the menu they lie in: a switch's track while it is off, a
## slider's track and the part of it filled, a text box's box, a button's
## box. The engine draws them dark and see-through, which vanished on a dark
## panel (an off switch read as a dot, a text box as nothing, a button as
## its word alone); each stands at least
## `MIN_CONTRAST` from what it is drawn on, a contrast ratio as WCAG measures
## one. A theme that draws one with a texture is left to the eye.

const MIN_CONTRAST := 2.0

var _menu: SettingsMenu

func before_each() -> void:
	_menu = (load("res://tiamat/core/ui/settings_menu.tscn") as PackedScene).instantiate() as SettingsMenu
	add_child_autofree(_menu)

func test_a_switch_shows_its_track_while_it_is_off() -> void:
	var switch := _menu.vsync_check
	var row := _drawn_over(switch.get_theme_stylebox(&"normal"), _panel_colour())
	var icon := switch.get_theme_icon(&"unchecked").get_image()
	# The knob stands at the start of an off switch's track: its far end
	# shows the track alone.
	var track := _over(icon.get_pixel(icon.get_width() - icon.get_height() / 2, icon.get_height() / 2), row)
	assert_gte(contrast(track, row), MIN_CONTRAST, "an off switch's track %s on its row %s" % [track, row])

func test_a_slider_shows_its_track_and_how_far_it_is_filled() -> void:
	var slider := _menu.master_slider
	var panel := _panel_colour()
	var track := slider.get_theme_stylebox(&"slider") as StyleBoxFlat
	var filled := slider.get_theme_stylebox(&"grabber_area") as StyleBoxFlat
	if track == null or filled == null:
		pass_test("the theme draws its sliders with textures")
		return
	var empty := _drawn_over(track, panel)
	assert_gte(contrast(empty, panel), MIN_CONTRAST, "a slider's track %s on the panel %s" % [empty, panel])
	var full := _drawn_over(filled, empty)
	assert_gte(contrast(full, empty), MIN_CONTRAST, "a slider's filled part %s on its track %s" % [full, empty])

func test_a_text_box_shows_where_it_is() -> void:
	var box := LineEdit.new()
	_menu.master_slider.get_parent().add_sibling(box)
	var panel := _panel_colour()
	var style := box.get_theme_stylebox(&"normal") as StyleBoxFlat
	if style == null:
		pass_test("the theme draws its text boxes with a texture")
		return
	assert_gte(_shows_on(style, panel), MIN_CONTRAST, "a text box on the panel %s" % panel)

func test_a_button_shows_where_it_is() -> void:
	var button := Button.new()
	button.text = "Back"
	_menu.master_slider.get_parent().add_sibling(button)
	var panel := _panel_colour()
	var style := button.get_theme_stylebox(&"normal") as StyleBoxFlat
	if style == null:
		pass_test("the theme draws its buttons with a texture")
		return
	assert_gte(_shows_on(style, panel), MIN_CONTRAST, "a button on the panel %s" % panel)

func test_contrast_runs_from_one_for_a_colour_with_itself_to_twenty_one_for_black_and_white() -> void:
	assert_almost_eq(contrast(Color.DIM_GRAY, Color.DIM_GRAY), 1.0, 0.001)
	assert_almost_eq(contrast(Color.BLACK, Color.WHITE), 21.0, 0.001)
	assert_almost_eq(contrast(Color.WHITE, Color.BLACK), 21.0, 0.001)
	assert_almost_eq(_over(Color(1, 1, 1, 0.5), Color.BLACK).r, 0.5, 0.001, "half of white over black")

## The contrast ratio of two opaque colours, as WCAG measures it: 1 for a
## colour with itself up to 21 for black and white.
static func contrast(a: Color, b: Color) -> float:
	var lighter := maxf(_luminance(a), _luminance(b))
	var darker := minf(_luminance(a), _luminance(b))
	return (lighter + 0.05) / (darker + 0.05)

static func _luminance(colour: Color) -> float:
	var linear := colour.srgb_to_linear()
	return 0.2126 * linear.r + 0.7152 * linear.g + 0.0722 * linear.b

# `top` painted over the opaque `under`.
static func _over(top: Color, under: Color) -> Color:
	var mixed := under.lerp(top, top.a)
	mixed.a = 1.0
	return mixed

# What a style box's inside shows over `under`: `under` itself where it
# draws none, or a texture.
static func _drawn_over(style: StyleBox, under: Color) -> Color:
	var flat := style as StyleBoxFlat
	if flat == null or not flat.draw_center:
		return under
	return _over(flat.bg_color, under)

# How far a box drawn with `style` stands out from `under`: its inside or its
# edge, whichever stands out more.
static func _shows_on(style: StyleBoxFlat, under: Color) -> float:
	var best := contrast(_drawn_over(style, under), under)
	if style.border_width_left > 0 and style.border_width_right > 0:
		best = maxf(best, contrast(_over(style.border_color, under), under))
	return best

# The colour of the settings menu's panel, over black where it lets the
# screen show through.
func _panel_colour() -> Color:
	var panel := _menu.get_node("Dim/Panel") as Control
	return _drawn_over(panel.get_theme_stylebox(&"panel"), Color.BLACK)
