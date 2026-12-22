extends GutTest

## The menu every core and module menu extends (`MenuLayer`): hidden until it
## shows, it pauses the world and holds the controls while shown, tells its
## opening and closing (`GameEvents`), and `ui_cancel` closes it. Its lists
## draw their entries' icons, and stand beside their words in a wide view
## (`MenuColumns`). A thing of the world takes the game's menu, or adds one of
## its own (`find_or_add()`). As it closes, what had the focus as it opened
## takes it back.

const MenuFit := preload("res://tiamat/core/test/menu_fit.gd")

# The core's menus whose panels grow with the view, the settings first.
const CORE_MENUS: Array[String] = [
	"res://tiamat/core/ui/settings_menu.tscn",
	"res://tiamat/core/ui/achievements_menu.tscn",
	"res://tiamat/core/ui/choice_menu.tscn",
	"res://tiamat/core/ui/pause_menu.tscn",
]

class FixtureMenu:
	extends MenuLayer

	func _init() -> void:
		super(&"fixture_menu")

func test_a_menu_holds_the_controls_while_it_shows() -> void:
	var menu := FixtureMenu.new()
	add_child_autofree(menu)
	assert_false(menu.visible)
	assert_eq(menu.process_mode, Node.PROCESS_MODE_ALWAYS)
	assert_eq(get_tree().get_first_node_in_group(&"fixture_menu"), menu)
	watch_signals(menu)
	watch_signals(GameEvents)
	menu.show_menu()
	menu.show_menu()
	assert_signal_emit_count(GameEvents, "menu_opened", 1, "a menu that shows already opens no more")
	assert_signal_emitted_with_parameters(GameEvents, "menu_opened", [&"fixture_menu"])
	assert_true(menu.is_open())
	assert_true(InputLock.is_locked())
	assert_true(get_tree().paused)
	menu.close()
	assert_false(menu.is_open())
	assert_false(InputLock.is_locked())
	assert_false(get_tree().paused)
	assert_signal_emit_count(menu, "closed", 1)
	assert_signal_emitted_with_parameters(GameEvents, "menu_closed", [&"fixture_menu"])
	menu.close()
	assert_signal_emit_count(menu, "closed", 1, "a closed menu does not close again")
	assert_signal_emit_count(GameEvents, "menu_closed", 1)

func test_cancel_closes_the_menu_and_leaving_the_tree_gives_the_controls_back() -> void:
	var menu := FixtureMenu.new()
	add_child(menu)
	menu.show_menu()
	var cancel := InputEventAction.new()
	cancel.action = &"ui_cancel"
	cancel.pressed = true
	menu._unhandled_input(cancel)
	assert_false(menu.is_open())
	menu.show_menu()
	menu.free()
	assert_false(InputLock.is_locked(), "a freed menu holds nothing")
	assert_false(get_tree().paused)

func test_a_button_disabled_with_the_focus_gives_it_on_while_the_menu_shows() -> void:
	var menu := FixtureMenu.new()
	add_child_autofree(menu)
	var list := VBoxContainer.new()
	menu.add_child(list)
	var buttons: Array[Button] = []
	for label: String in ["A", "B", "C"]:
		var button := Button.new()
		button.text = label
		list.add_child(button)
		buttons.append(button)
	var close := Button.new()
	menu.add_child(close)
	menu.show_menu()
	buttons[1].grab_focus()
	buttons[1].disabled = true
	await _frames(2)
	assert_true(buttons[2].has_focus(), "on to the next open button of its list")
	buttons[2].disabled = true
	await _frames(2)
	assert_true(buttons[0].has_focus(), "else the nearest open one before it")
	buttons[0].disabled = true
	await _frames(2)
	assert_true(close.has_focus(), "else the menu's first open control")
	menu.close()
	buttons[0].disabled = false
	buttons[0].grab_focus()
	buttons[0].disabled = true
	await _frames(2)
	assert_true(buttons[0].has_focus(), "a closed menu leaves the focus alone")

func test_a_list_the_focus_leaves_at_once_shows_from_its_top() -> void:
	# A list of locked buttons, taller than its scroll, and Close below it.
	var menu := FixtureMenu.new()
	add_child_autofree(menu)
	var scroll := ScrollContainer.new()
	scroll.follow_focus = true
	scroll.size = Vector2(200, 100)
	menu.add_child(scroll)
	var list := VBoxContainer.new()
	scroll.add_child(list)
	var buttons: Array[Button] = []
	for index: int in 8:
		var button := Button.new()
		button.text = "Locked %d" % index
		button.custom_minimum_size.y = 40
		button.disabled = true
		list.add_child(button)
		buttons.append(button)
	var close := Button.new()
	close.position = Vector2(0, 120)
	menu.add_child(close)
	menu.show_menu()
	await _frames(2)
	# The focus asked for (the upgrade last bought) is locked now: the list
	# scrolls to it, then it gives the focus on.
	MenuLayer.focus(buttons[5])
	await _frames(3)
	assert_true(close.has_focus(), "on to Close")
	assert_eq(scroll.scroll_vertical, 0, "the list it left shows from its top")
	menu.close()

func test_a_menu_gone_with_its_scene_as_it_takes_the_focus_is_left_alone() -> void:
	var scroll := ScrollContainer.new()
	scroll.follow_focus = true
	var button := Button.new()
	scroll.add_child(button)
	add_child_autofree(scroll)
	MenuLayer.focus(button)
	# Out of the tree but not freed yet, as a scene being replaced is; an
	# error printed here fails the run.
	remove_child(scroll)
	await wait_process_frames(2)
	assert_false(button.has_focus())

func test_a_menu_on_top_with_nothing_in_focus_takes_it_back() -> void:
	var menu := FixtureMenu.new()
	add_child_autofree(menu)
	var list := VBoxContainer.new()
	menu.add_child(list)
	var first := Button.new()
	var second := Button.new()
	list.add_child(first)
	list.add_child(second)
	var question := ConfirmationDialog.new()
	menu.add_child(question)
	menu.show_menu()
	second.grab_focus()
	await _frames(2)
	get_viewport().gui_release_focus()
	await _frames(2)
	assert_true(second.has_focus(), "the control that had it last takes it back")
	question.popup_centered()
	get_viewport().gui_release_focus()
	await _frames(2)
	assert_null(get_viewport().gui_get_focus_owner(), "a question over the menu keeps it meanwhile")
	question.hide()
	await _frames(2)
	assert_true(second.has_focus(), "the question gone, the menu takes it back")
	second.visible = false
	get_viewport().gui_release_focus()
	await _frames(2)
	assert_true(first.has_focus(), "else its first open control")
	InputLock.lock(&"fixture_over", true)
	get_viewport().gui_release_focus()
	await _frames(2)
	assert_null(get_viewport().gui_get_focus_owner(), "a menu not on top leaves the focus alone")
	InputLock.unlock(&"fixture_over")
	menu.close()

func test_a_menu_gives_the_focus_back_to_what_had_it_as_it_opened() -> void:
	# A minigame's buttons under the menu, the first in focus.
	var under := VBoxContainer.new()
	add_child_autofree(under)
	var held := Button.new()
	var other := Button.new()
	under.add_child(held)
	under.add_child(other)
	held.grab_focus()
	var menu := FixtureMenu.new()
	add_child_autofree(menu)
	var button := Button.new()
	menu.add_child(button)
	menu.show_menu()
	button.grab_focus()
	await _frames(2)
	menu.close()
	assert_true(held.has_focus(), "the control that had the focus as the menu opened takes it back")
	menu.show_menu()
	button.grab_focus()
	other.grab_focus()
	menu.close()
	assert_true(other.has_focus(), "one that took it meanwhile keeps it")
	menu.show_menu()
	button.grab_focus()
	other.disabled = true
	menu.close()
	assert_null(get_viewport().gui_get_focus_owner(), "a button disabled meanwhile takes nothing back")

func test_the_fit_names_what_reaches_outside_but_not_what_scrolls_or_is_clear() -> void:
	var host := Control.new()
	add_child_autofree(host)
	var view := Rect2(0, 0, 100, 100)
	var inside := Control.new()
	inside.position = Vector2(10, 10)
	inside.size = Vector2(20, 20)
	host.add_child(inside)
	var out := Control.new()
	out.name = "Out"
	out.position = Vector2(90, 10)
	out.size = Vector2(20, 20)
	host.add_child(out)
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(10, 40)
	scroll.size = Vector2(50, 50)
	host.add_child(scroll)
	var rows := Control.new()
	rows.custom_minimum_size = Vector2(40, 400)
	scroll.add_child(rows)
	var waiting := Control.new()
	waiting.name = "Waiting"
	waiting.position = Vector2(-50, 0)
	waiting.size = Vector2(20, 20)
	waiting.modulate.a = 0.0
	host.add_child(waiting)
	await _frames(2)
	var problems := MenuFit.find_overflow(host, view)
	assert_eq(problems.size(), 1, "only the part out of the view: %s" % [problems])
	assert_string_contains(problems[0], "Out")
	var apart := Node.new()
	waiting.add_child(apart)
	var drawn := Control.new()
	drawn.name = "Drawn"
	drawn.position = Vector2(0, 120)
	drawn.size = Vector2(20, 20)
	apart.add_child(drawn)
	var hidden := Control.new()
	hidden.visible = false
	hidden.position = Vector2(200, 0)
	host.add_child(hidden)
	var shown := Node.new()
	hidden.add_child(shown)
	var below := Control.new()
	below.name = "Below"
	below.position = Vector2(0, 150)
	below.size = Vector2(20, 20)
	shown.add_child(below)
	problems = MenuFit.find_overflow(host, view)
	assert_eq(problems.size(), 3, "a control below a plain node draws on its own: %s" % [problems])
	assert_string_contains(", ".join(problems), "Drawn")
	assert_string_contains(", ".join(problems), "Below")
	waiting.modulate.a = 0.5
	problems = MenuFit.find_overflow(host, view)
	assert_eq(problems.size(), 3, "a picture that fades in is seen, as the outermost of its branch: %s" % [problems])
	assert_string_contains(", ".join(problems), "Waiting")

func test_a_thing_of_the_world_takes_the_games_menu_or_adds_one_of_its_own() -> void:
	var host := Node2D.new()
	assert_null(MenuLayer.find_or_add(host, ChoiceMenu.MENU_ID, ChoiceMenu.SCENE_PATH), "a host out of the tree adds none")
	add_child_autofree(host)
	assert_null(get_tree().get_first_node_in_group(ChoiceMenu.MENU_ID), "no menu of the kind is left over")
	var added := MenuLayer.find_or_add(host, ChoiceMenu.MENU_ID, ChoiceMenu.SCENE_PATH)
	assert_true(added is ChoiceMenu)
	assert_eq(added.get_parent(), host, "with none in the game, the host adds its own")
	assert_false(added.is_open(), "which waits hidden until the host opens it")
	assert_eq(MenuLayer.find_or_add(host, ChoiceMenu.MENU_ID, ChoiceMenu.SCENE_PATH), added, "and is kept for the next time")
	var games := FixtureMenu.new()
	add_child_autofree(games)
	assert_eq(MenuLayer.find_or_add(host, &"fixture_menu", ChoiceMenu.SCENE_PATH), games, "the game's own comes first")
	assert_eq(host.get_child_count(), 1, "and the host adds no other")

func test_a_list_draws_each_rows_icon_and_shrinks_one_too_large() -> void:
	var small := _texture(16)
	var list := ItemList.new()
	autofree(list)
	var rows: Array[Dictionary] = [{"text": "Small", "key": &"fixture_small", "icon": small}, {"text": "Bare", "key": &"fixture_bare"}]
	MenuLayer.refill_list(list, rows)
	assert_eq(list.get_item_icon(0), small)
	assert_null(list.get_item_icon(1), "a row without an icon draws none")
	assert_eq(list.fixed_icon_size, Vector2i.ZERO, "an icon that fits keeps its size")
	var large: Array[Dictionary] = [{"text": "Large", "key": &"fixture_large", "icon": _texture(64)}]
	MenuLayer.refill_list(list, large)
	assert_eq(list.fixed_icon_size, Vector2i(MenuLayer.LIST_ICON_SIZE, MenuLayer.LIST_ICON_SIZE), "a larger one draws at the list's size")
	var fixed := ItemList.new()
	autofree(fixed)
	fixed.fixed_icon_size = Vector2i(40, 40)
	MenuLayer.refill_list(fixed, large)
	assert_eq(fixed.fixed_icon_size, Vector2i(40, 40), "a list with an icon size of its own keeps it")
	var button := MenuLayer.list_button("Buy Small", small)
	autofree(button)
	assert_eq([button.text, button.icon], ["Buy Small", small])
	assert_eq(button.get_theme_constant(&"icon_max_width"), MenuLayer.LIST_ICON_SIZE)

static func _texture(side: int) -> Texture2D:
	var texture := GradientTexture2D.new()
	texture.width = side
	texture.height = side
	return texture

func test_a_list_stands_beside_its_words_in_a_wide_view_and_above_them_in_a_narrow_one() -> void:
	var panel := PanelContainer.new()
	panel.offset_left = -130.0
	panel.offset_right = 130.0
	var box := BoxContainer.new()
	box.vertical = true
	var words := Label.new()
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.max_lines_visible = 2
	var columns := MenuColumns.new()
	box.add_child(ScrollContainer.new())
	box.add_child(words)
	box.add_child(columns)
	panel.add_child(box)
	add_child_autofree(panel)
	columns.fit_to(480.0)
	assert_true(columns.is_side_by_side(), "a view 480 wide holds both")
	assert_false(box.vertical)
	assert_eq([panel.offset_left, panel.offset_right], [-230.0, 230.0], "the panel widens")
	assert_eq(words.max_lines_visible, columns.wide_lines, "and the words run longer")
	columns.fit_to(360.0)
	assert_false(columns.is_side_by_side(), "a view 360 wide does not")
	assert_true(box.vertical)
	assert_eq([panel.offset_left, panel.offset_right], [-130.0, 130.0], "the panel keeps the scene's width")
	assert_eq(words.max_lines_visible, 2)

func test_a_panel_grows_with_a_taller_view_up_to_what_its_rows_need() -> void:
	var panel := PanelContainer.new()
	panel.offset_top = -50.0
	panel.offset_bottom = 50.0
	var list := ScrollContainer.new()
	var rows := VBoxContainer.new()
	var row := Control.new()
	row.custom_minimum_size = Vector2(10, 300)
	rows.add_child(row)
	list.add_child(rows)
	panel.add_child(list)
	var height := MenuHeight.new()
	panel.add_child(height)
	add_child_autofree(panel)
	await get_tree().process_frame
	assert_eq(height.get_layout_height(), float(get_tree().root.content_scale_size.y), "a panel is laid out in the game's own view unless it says otherwise")
	height.fit_to(270.0, 270.0)
	assert_eq([panel.offset_top, panel.offset_bottom], [-50.0, 50.0], "the game's own view keeps the scene's height")
	height.fit_to(360.0, 270.0)
	assert_eq([panel.offset_top, panel.offset_bottom], [-95.0, 95.0], "a view 90 taller, a panel 90 taller about its middle")
	assert_gt(height.get_needed_height(), 300.0, "all the rows and the panel's edges")
	height.fit_to(1000.0, 270.0)
	assert_almost_eq(panel.offset_bottom - panel.offset_top, height.get_needed_height(), 0.01, "no taller than its rows need")
	row.custom_minimum_size = Vector2(10, 20)
	height.fit_to(1000.0, 270.0)
	assert_eq([panel.offset_top, panel.offset_bottom], [-50.0, 50.0], "a short list keeps the scene's height")
	height.shrinks = true
	height.fit_to(270.0, 270.0)
	assert_almost_eq(panel.offset_bottom - panel.offset_top, height.get_needed_height(), 0.01, "unless its panel shrinks to what its rows need")
	assert_lt(panel.offset_bottom - panel.offset_top, 100.0)
	assert_almost_eq(panel.offset_top + panel.offset_bottom, 0.0, 0.01, "about its middle")
	row.custom_minimum_size = Vector2(10, 300)
	height.fit_to(270.0, 270.0)
	assert_eq([panel.offset_top, panel.offset_bottom], [-50.0, 50.0], "and no taller than the scene's in the game's own view")

func test_a_core_menu_is_laid_out_in_the_core_s_view_and_grows_in_a_taller_game_s() -> void:
	for path: String in CORE_MENUS:
		var menu := (load(path) as PackedScene).instantiate()
		var menu_height := menu.get_node("Dim/Panel/MenuHeight") as MenuHeight
		var menu_panel := menu.get_node("Dim/Panel") as Control
		assert_eq(menu_height.laid_out_in, MenuHeight.CORE_VIEW_HEIGHT, "%s is laid out in the core's view" % path)
		assert_lte(menu_panel.offset_bottom - menu_panel.offset_top, MenuHeight.CORE_VIEW_HEIGHT, "%s fits in it" % path)
		menu.free()
	var settings := (load(CORE_MENUS[0]) as PackedScene).instantiate()
	add_child_autofree(settings)
	await get_tree().process_frame
	var height := settings.get_node("Dim/Panel/MenuHeight") as MenuHeight
	var panel := settings.get_node("Dim/Panel") as Control
	assert_eq(height.get_layout_height(), MenuHeight.CORE_VIEW_HEIGHT)
	height.fit_to(MenuHeight.CORE_VIEW_HEIGHT, height.get_layout_height())
	var laid_out := panel.offset_bottom - panel.offset_top
	# A game laid out in a 640x360 view, as a port of an old game may be.
	height.fit_to(360.0, height.get_layout_height())
	assert_gt(panel.offset_bottom - panel.offset_top, laid_out, "the settings show more of their rows in the taller game's own view")

func _frames(count: int) -> void:
	for _frame: int in count:
		await get_tree().process_frame
