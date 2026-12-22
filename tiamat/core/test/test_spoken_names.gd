extends GutTest

## A screen reader has a name for every control the player works on the
## game's screens, the core's and its modules' among them
## (`spoken_names.gd`), and speaks what the game says as it says it.

const ScreenFit := preload("res://tiamat/core/test/screen_fit.gd")
const SpokenNames := preload("res://tiamat/core/test/spoken_names.gd")

func test_every_control_of_every_screen_has_a_name() -> void:
	var unnamed := PackedStringArray()
	for path: String in ScreenFit.find_screens(["res://game", "res://tiamat"]):
		var screen := (load(path) as PackedScene).instantiate()
		add_child(screen)
		await wait_process_frames(2)
		for line: String in SpokenNames.find_unnamed(screen, true):
			unnamed.append("%s %s" % [path, line])
		screen.free()
	assert_eq(unnamed, PackedStringArray())

func test_a_wordless_control_has_a_name_once_the_game_gives_it_one() -> void:
	var row: HBoxContainer = add_child_autofree(HBoxContainer.new())
	var label := Label.new()
	label.text = "Loudness"
	row.add_child(label)
	var slider := HSlider.new()
	slider.name = "Slider"
	row.add_child(slider)
	var select := OptionButton.new()
	select.name = "Select"
	select.add_item("English")
	row.add_child(select)
	var picture := TextureButton.new()
	picture.name = "Picture"
	picture.tooltip_text = "Bag"
	picture.focus_mode = Control.FOCUS_NONE
	row.add_child(picture)
	var words := Button.new()
	words.text = "Close"
	row.add_child(words)
	assert_eq(SpokenNames.find_unnamed(row), PackedStringArray(["Slider (HSlider)", "Select (OptionButton)", "Picture (TextureButton)"]))
	slider.accessibility_labeled_by_nodes = [slider.get_path_to(label)]
	select.accessibility_name = "Language"
	picture.accessibility_name = "Bag"
	assert_eq(SpokenNames.find_unnamed(row), PackedStringArray())
	assert_eq(SpokenNames.name_of(slider), "Loudness")
	label.text = ""
	assert_eq(SpokenNames.find_unnamed(row), PackedStringArray(["Slider (HSlider)"]), "a label with no words names nothing")

func test_a_page_not_shown_yet_is_held_to_it_too() -> void:
	var page: VBoxContainer = add_child_autofree(VBoxContainer.new())
	page.hide()
	var slider := HSlider.new()
	slider.name = "Slider"
	page.add_child(slider)
	# A button gets its words as its page shows.
	page.add_child(Button.new())
	assert_eq(SpokenNames.find_unnamed(page), PackedStringArray())
	assert_eq(SpokenNames.find_unnamed(page, true), PackedStringArray(["Slider (HSlider)"]))

func test_an_entry_of_a_list_is_read_by_its_lines() -> void:
	var entry: MenuEntry = add_child_autofree(MenuEntry.new())
	assert_eq(SpokenNames.name_of(entry), "")
	entry.add_line("First Harvest")
	entry.add_line("Harvest a crop.")
	assert_eq(SpokenNames.name_of(entry), "First Harvest Harvest a crop.")
	assert_eq(SpokenNames.name_of(entry.add_bar(1.0, 4.0)), "First Harvest", "the bar is of what the entry names")

func test_a_control_s_buttons_are_read_with_the_control_s_name() -> void:
	var menu := (load("res://tiamat/core/ui/settings_menu.tscn") as PackedScene).instantiate()
	add_child_autofree(menu)
	await wait_process_frames(1)
	var rows := menu.find_child("List", true, false).get_children().filter(func(row: Node) -> bool: return row.has_meta(&"action"))
	assert_gt(rows.size(), 0)
	for row: Node in rows:
		var action: StringName = row.get_meta(&"action")
		for button: Node in row.get_children().filter(func(child: Node) -> bool: return child is Button):
			assert_eq((button as Button).accessibility_name, GameSettings.bindings.get_label(action))

func test_the_messages_of_the_game_are_spoken_as_they_show() -> void:
	var line: StatusLine = add_child_autofree(StatusLine.new())
	assert_eq(line.accessibility_live, AccessibilityServer.LIVE_POLITE)

func test_a_spoken_line_shows_nothing_and_takes_no_room() -> void:
	var line: SpokenLine = add_child_autofree(SpokenLine.new())
	line.say("Wren: a line of a conversation, as long as it may be")
	assert_eq(line.text, "Wren: a line of a conversation, as long as it may be")
	assert_eq(line.accessibility_live, AccessibilityServer.LIVE_POLITE)
	assert_true(line.is_visible_in_tree(), "a reader passes over what is hidden")
	assert_eq(line.modulate.a, 0.0)
	assert_lt(line.get_minimum_size().x, 2.0)
	assert_eq(line.mouse_filter, Control.MOUSE_FILTER_IGNORE)
