extends GutTest

## The core's menus work with the keys and a gamepad alone: from the control
## each opens on, the arrows reach every control it offers and never lead out
## of it (`MenuFit.find_unreachable()`).

const MenuFit := preload("res://tiamat/core/test/menu_fit.gd")

func after_each() -> void:
	InputLock.clear()
	var focus := get_viewport().gui_get_focus_owner()
	if focus != null:
		focus.release_focus()

func test_the_pause_menu_s_buttons_are_all_in_reach() -> void:
	var menu := (load("res://tiamat/core/ui/pause_menu.tscn") as PackedScene).instantiate() as PauseMenu
	add_child_autofree(menu)
	menu.open()
	await wait_process_frames(2)
	assert_eq(MenuFit.find_unreachable(menu), PackedStringArray())

func test_the_title_s_buttons_are_all_in_reach() -> void:
	var title := (load("res://tiamat/core/ui/title_screen.tscn") as PackedScene).instantiate() as GameTitleScreen
	add_child_autofree(title)
	title.achievements_button.visible = true
	title.quit_button.visible = true
	await wait_process_frames(2)
	assert_eq(MenuFit.find_unreachable(title), PackedStringArray())

func test_each_settings_page_is_worked_with_the_arrows() -> void:
	var menu := (load("res://tiamat/core/ui/settings_menu.tscn") as PackedScene).instantiate() as SettingsMenu
	add_child_autofree(menu)
	menu.open()
	for page: SettingsMenu.Page in [SettingsMenu.Page.MAIN, SettingsMenu.Page.ACCESSIBILITY, SettingsMenu.Page.CONTROLS]:
		menu.show_page(page)
		await wait_process_frames(2)
		assert_eq(MenuFit.find_unreachable(menu), PackedStringArray(), "page %s" % page)

func test_a_list_of_choices_and_a_story_told_are_worked_with_the_arrows() -> void:
	var host := Node.new()
	add_child_autofree(host)
	var choices: Array[ChoiceMenu.Choice] = [ChoiceMenu.Choice.new(&"a", "A", "The first."),
		ChoiceMenu.Choice.new(&"b", "B", "Locked.", false), ChoiceMenu.Choice.new(&"c", "C")]
	ChoiceMenu.ask(host, choices, "Pick", &"", "What to pick.")
	await wait_process_frames(2)
	var menu := ChoiceMenu.of(host)
	assert_eq(MenuFit.find_unreachable(menu), PackedStringArray(), "a list")
	menu.close()
	var lines := PackedStringArray()
	for line: int in 40:
		lines.append("Line %d of a long story." % line)
	ChoiceMenu.tell(host, "Story", lines)
	await wait_process_frames(2)
	assert_eq(MenuFit.find_unreachable(menu), PackedStringArray(), "a story")

func test_a_control_out_of_the_arrows_reach_or_beyond_the_menu_is_named() -> void:
	var behind := Button.new()
	behind.text = "Behind"
	add_child_autofree(behind)
	var menu := VBoxContainer.new()
	menu.position = Vector2(0, 100)
	add_child_autofree(menu)
	var first := Button.new()
	first.name = "First"
	first.text = "First"
	var second := Button.new()
	second.name = "Second"
	second.text = "Second"
	menu.add_child(first)
	menu.add_child(second)
	await wait_process_frames(1)
	# Up leads behind the menu; every other arrow keeps to the first.
	first.focus_neighbor_top = first.get_path_to(behind)
	first.focus_neighbor_left = NodePath(".")
	first.focus_neighbor_right = NodePath(".")
	first.focus_neighbor_bottom = NodePath(".")
	first.grab_focus()
	var problems := MenuFit.find_unreachable(menu)
	assert_eq(problems.size(), 2, str(problems))
	assert_string_contains(problems[0], "First leads the focus out to")
	assert_eq(problems[1], "Second cannot be reached with the arrows")
	second.disabled = true
	assert_eq(MenuFit.find_unreachable(menu).size(), 1, "a disabled button is passed over")
	# Down from behind leads into the menu and up back out: walked from
	# behind, that way out would be passed over as reached already.
	behind.focus_neighbor_bottom = behind.get_path_to(first)
	behind.grab_focus()
	assert_eq(MenuFit.find_unreachable(menu), PackedStringArray(["%s has its focus outside it, on %s" % [menu.name, behind.get_path()]]))

func test_an_entry_scrolled_out_of_sight_is_reached_once_its_list_is_chained() -> void:
	var menu := VBoxContainer.new()
	add_child_autofree(menu)
	var scroll := ScrollContainer.new()
	scroll.name = "List"
	scroll.custom_minimum_size = Vector2(200, 100)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	menu.add_child(scroll)
	var rows := VBoxContainer.new()
	rows.name = "Rows"
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(rows)
	var entries: Array[Control] = []
	for index: int in 3:
		var words := Label.new()
		words.custom_minimum_size = Vector2(0, 60)
		rows.add_child(words)
		var entry := Button.new()
		entry.name = "Entry%d" % index
		entry.text = "Entry"
		rows.add_child(entry)
		entries.append(entry)
	var close := Button.new()
	close.name = "Close"
	close.text = "Close"
	menu.add_child(close)
	await wait_process_frames(2)
	entries[0].grab_focus()
	# A list that does not follow the focus: the engine's arrows pass over
	# what it scrolls out of sight.
	var unchained := MenuFit.find_unreachable(menu)
	var unreached := Array(unchained).filter(func(line: String) -> bool: return line.ends_with("cannot be reached with the arrows"))
	assert_false(unreached.is_empty(), "the Close under the list stands nearer than the entries out of sight: %s" % [unchained])
	var order := entries.duplicate()
	order.append(close)
	MenuLayer.chain_focus(order)
	var unfollowed := MenuFit.find_unreachable(menu)
	assert_eq(unfollowed.size(), 3, "reached, but in a list that leaves the focus out of sight: %s" % [unfollowed])
	assert_eq(unfollowed[0] if not unfollowed.is_empty() else "", "List/Rows/Entry0 sits in List, which does not follow the focus")
	scroll.follow_focus = true
	assert_eq(MenuFit.find_unreachable(menu), PackedStringArray(), "chained, down goes through every entry to Close")
	assert_eq(entries[0].focus_neighbor_top, NodePath(), "the first keeps the layout's way up")
	assert_eq(close.focus_neighbor_bottom, NodePath(), "and the last its way down")
	close.focus_neighbor_bottom = NodePath("../Entry0")
	MenuLayer.chain_focus(order)
	assert_eq(close.focus_neighbor_bottom, NodePath(), "a list chained again drops what its end led to before")
	var row: Array[Control] = [entries[0], entries[1]]
	MenuLayer.chain_focus(row, true)
	assert_eq(entries[0].get_node(entries[0].focus_neighbor_right), entries[1], "across, right goes on")
	assert_eq(entries[1].get_node(entries[1].focus_neighbor_left), entries[0], "and left back")

func test_a_control_in_a_list_within_a_list_needs_both_to_follow_the_focus() -> void:
	# The menu a list itself, the inner one following the focus.
	var menu := ScrollContainer.new()
	menu.name = "Menu"
	menu.custom_minimum_size = Vector2(200, 100)
	add_child_autofree(menu)
	var inner := ScrollContainer.new()
	inner.name = "Inner"
	inner.follow_focus = true
	inner.custom_minimum_size = Vector2(180, 80)
	menu.add_child(inner)
	var entry := Button.new()
	entry.name = "Entry"
	entry.text = "Entry"
	inner.add_child(entry)
	await wait_process_frames(2)
	entry.grab_focus()
	assert_eq(MenuFit.find_unreachable(menu), PackedStringArray(["Inner/Entry sits in Menu, which does not follow the focus"]))
	menu.follow_focus = true
	inner.follow_focus = false
	assert_eq(MenuFit.find_unreachable(menu), PackedStringArray(["Inner/Entry sits in Inner, which does not follow the focus"]))
	inner.follow_focus = true
	assert_eq(MenuFit.find_unreachable(menu), PackedStringArray(), "both follow it")
