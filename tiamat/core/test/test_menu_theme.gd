extends GutTest

## What a menu takes from the game's theme: its quieter lines (the note under
## a choice, an achievement's description) the `font_color` of
## `MenuLayer.NOTE_LABEL`, and an entry's bar the `background` and `fill` of
## `MenuEntry.BAR_TYPE`, each where the theme names them and the core's own
## colours where it names none.

var _project_note: Variant = null
var _project_bar: Dictionary = {}

func before_each() -> void:
	# The game's own theme may name them; the test names them itself.
	var project := ThemeDB.get_project_theme()
	if project == null:
		return
	if project.has_color(&"font_color", MenuLayer.NOTE_LABEL):
		_project_note = project.get_color(&"font_color", MenuLayer.NOTE_LABEL)
		project.clear_color(&"font_color", MenuLayer.NOTE_LABEL)
	for style: StringName in [&"background", &"fill"]:
		if project.has_stylebox(style, MenuEntry.BAR_TYPE):
			_project_bar[style] = project.get_stylebox(style, MenuEntry.BAR_TYPE)
			project.clear_stylebox(style, MenuEntry.BAR_TYPE)

func after_each() -> void:
	var project := ThemeDB.get_project_theme()
	if project == null:
		return
	if _project_note != null:
		project.set_color(&"font_color", MenuLayer.NOTE_LABEL, _project_note)
	for style: StringName in _project_bar:
		project.set_stylebox(style, MenuEntry.BAR_TYPE, _project_bar[style])
	_project_note = null
	_project_bar.clear()

func test_a_quieter_line_takes_the_colour_the_theme_gives_it_or_the_core_s() -> void:
	var plain := Label.new()
	add_child_autofree(plain)
	MenuLayer.quieten(plain)
	assert_eq(plain.get_theme_color(&"font_color"), MenuLayer.NOTE_COLOR, "the core's where the theme names none")
	var host := _themed_host()
	host.theme.set_color(&"font_color", MenuLayer.NOTE_LABEL, Color.ORANGE)
	var themed := Label.new()
	host.add_child(themed)
	MenuLayer.quieten(themed)
	assert_eq(themed.theme_type_variation, MenuLayer.NOTE_LABEL)
	assert_eq(themed.get_theme_color(&"font_color"), Color.ORANGE, "the theme's where it names one")

func test_an_entry_s_bar_takes_the_styles_the_theme_gives_it_or_the_core_s() -> void:
	var plain := MenuEntry.new()
	add_child_autofree(plain)
	var bar := plain.add_bar(1.0, 4.0)
	assert_eq((bar.get_theme_stylebox(&"fill") as StyleBoxFlat).bg_color, MenuEntry.BAR_FILL, "the core's where the theme names none")
	assert_eq((bar.get_theme_stylebox(&"background") as StyleBoxFlat).bg_color, MenuEntry.BAR_BACK)
	var host := _themed_host()
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color.ORANGE
	host.theme.set_stylebox(&"fill", MenuEntry.BAR_TYPE, fill)
	var entry := MenuEntry.new()
	host.add_child(entry)
	var themed := entry.add_bar(1.0, 4.0)
	assert_eq(themed.theme_type_variation, MenuEntry.BAR_TYPE)
	assert_eq(themed.get_theme_stylebox(&"fill"), fill, "the theme's where it names one")

func test_the_core_s_theme_names_both_in_the_core_s_colours() -> void:
	# Read afresh: a game drawing with it as its own has it cleared meanwhile.
	var core := ResourceLoader.load("res://tiamat/core/ui/default_theme.tres", "", ResourceLoader.CACHE_MODE_IGNORE) as Theme
	assert_eq(core.get_color(&"font_color", MenuLayer.NOTE_LABEL), MenuLayer.NOTE_COLOR)
	assert_eq(core.get_type_variation_base(MenuLayer.NOTE_LABEL), &"Label")
	assert_eq((core.get_stylebox(&"fill", MenuEntry.BAR_TYPE) as StyleBoxFlat).bg_color, MenuEntry.BAR_FILL)
	assert_eq((core.get_stylebox(&"background", MenuEntry.BAR_TYPE) as StyleBoxFlat).bg_color, MenuEntry.BAR_BACK)
	assert_eq(core.get_type_variation_base(MenuEntry.BAR_TYPE), &"ProgressBar")

# A control with a theme of its own, in the tree, for a line or an entry under it.
func _themed_host() -> Control:
	var host := Control.new()
	host.theme = Theme.new()
	add_child_autofree(host)
	return host
