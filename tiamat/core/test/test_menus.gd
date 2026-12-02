extends GutTest

## The core's menus: the project theme they draw with, the settings pages and
## their rebinding, the pause menu's questions, and that each fits the view.

const ContentFixture := preload("res://tiamat/core/test/content_fixture.gd")
const MenuFit := preload("res://tiamat/core/test/menu_fit.gd")
const TEST_DIRECTORY := "user://test_menus"

var _save_directory := ""
# A source of bonuses a test registers, which the next test does without.
var _source: _BonusSource
# The lines of the fixture page.
var _page_lines := PackedStringArray()
# The game's own aspect, which a test that sets another gives back.
var _aspect := Window.CONTENT_SCALE_ASPECT_IGNORE

func before_each() -> void:
	_aspect = get_tree().root.content_scale_aspect
	_save_directory = SaveManager.save_directory
	SaveManager.save_directory = TEST_DIRECTORY
	SaveManager.select_slot(SaveManager.active_slot)
	SaveManager.delete_save()

func after_each() -> void:
	get_tree().root.content_scale_aspect = _aspect
	MenuFit.show_view(get_tree())
	SaveManager.delete_save()
	SaveManager.save_directory = _save_directory
	SaveManager.select_slot(SaveManager.active_slot)
	GameSettings.reset_all()
	if _source != null:
		GameStats.unregister_source(_source)
		_source = null
	PauseMenu._pages.erase(&"fixture_page")
	PauseMenu._pages.erase(&"fixture_items")
	PauseMenu._pages.erase(&"fixture_skills")
	PauseMenu._pages.erase(&"fixture_creatures")
	_page_lines = PackedStringArray()
	InputLock.clear()
	var focus := get_viewport().gui_get_focus_owner()
	if focus != null:
		focus.release_focus()

func test_every_menu_draws_with_the_project_theme() -> void:
	var path := String(ProjectSettings.get_setting("gui/theme/custom", ""))
	assert_false(path.is_empty(), "the game sets its theme in project.godot")
	assert_true(load(path) is Theme)
	assert_eq(ThemeDB.get_project_theme().resource_path, path)

func test_a_menu_s_panel_hides_the_screen_behind_it() -> void:
	# The engine's own panels are see-through: a menu's text ran into the
	# title or the world behind it. The core's theme draws them whole.
	var theme := load("res://tiamat/core/ui/default_theme.tres") as Theme
	for type: StringName in [&"PanelContainer", &"Panel"]:
		var style := theme.get_stylebox(&"panel", type) as StyleBoxFlat
		assert_not_null(style, "%s has a panel of its own" % type)
		if style != null:
			assert_eq(style.bg_color.a, 1.0, "%s is opaque" % type)

func test_a_switch_that_is_on_lights_its_knob_not_its_row() -> void:
	# A button's box lights up while it is pressed; a settings row's switch
	# turned on lit its whole row too, which read as the row the focus is on.
	var theme := load("res://tiamat/core/ui/default_theme.tres") as Theme
	assert_same(theme.get_stylebox(&"pressed", &"CheckButton"), theme.get_stylebox(&"normal", &"Button"))
	assert_same(theme.get_stylebox(&"hover_pressed", &"CheckButton"), theme.get_stylebox(&"hover", &"Button"))
	assert_ne(theme.get_stylebox(&"pressed", &"Button"), theme.get_stylebox(&"normal", &"Button"), "a pressed button still shows it")

func test_a_menu_s_panel_keeps_its_words_off_its_edge() -> void:
	# A panel without room inside put a menu's buttons and lists flush with its
	# edge (Ember Depths' pause menu and shop): the project theme pads it.
	var theme := ThemeDB.get_project_theme()
	assert_not_null(theme)
	if theme == null:
		return
	for type: StringName in [&"PanelContainer", &"Panel"]:
		var style := theme.get_stylebox(&"panel", type)
		for side: Side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
			assert_gte(style.get_margin(side), 4.0, "%s keeps room inside on side %d" % [type, side])

func test_a_list_s_focus_ring_shows_whole_inside_its_scroll() -> void:
	# A ring drawn past its button's edge was cut by the scroll a list sits in:
	# the entry at the top of a shop's list showed only a line under it.
	var theme := ThemeDB.get_project_theme()
	var style: StyleBox = null
	if theme != null and theme.has_stylebox(&"focus", &"Button"):
		style = theme.get_stylebox(&"focus", &"Button")
	else:
		style = ThemeDB.get_default_theme().get_stylebox(&"focus", &"Button")
	var flat := style as StyleBoxFlat
	if flat != null:
		for side: Side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
			assert_eq(flat.get_expand_margin(side), 0.0, "the focus ring stays inside its button on side %d" % side)

func test_an_entry_s_words_keep_clear_of_its_focus_ring() -> void:
	# A tip's words touched the ring around it once the ring drew inside.
	var entry := MenuEntry.new()
	add_child_autofree(entry)
	entry.size = Vector2(200, 0)
	var label := entry.add_line("Move with the keys.")
	await wait_physics_frames(2)
	var ring := entry.get_theme_stylebox(&"focus", &"Button")
	var words := Rect2(label.global_position - entry.global_position, label.size)
	assert_gte(words.position.x, ring.get_margin(SIDE_LEFT), "clear on the left")
	assert_gte(words.position.y, ring.get_margin(SIDE_TOP), "clear above")
	var flat := ring as StyleBoxFlat
	if flat != null:
		assert_gt(words.position.x, float(flat.border_width_left), "inside the ring's line")

func test_the_music_and_sounds_buses_send_to_master() -> void:
	for bus: StringName in GameSettingsService.AUDIO_BUSES:
		var index := AudioServer.get_bus_index(bus)
		assert_gt(index, 0, "%s exists beside Master" % bus)
		assert_eq(AudioServer.get_bus_send(index), &"Master")

func test_the_settings_rows_names_start_in_line_with_the_switches_words() -> void:
	# "Music" stood at the panel's edge, the switches' words a button's margin
	# in from it, in every theme with a margin of its own.
	var menu := _settings()
	menu.open()
	await wait_physics_frames(2)
	var switch := menu.vsync_check
	var words_at := switch.global_position.x + switch.get_theme_stylebox(&"normal").get_margin(SIDE_LEFT)
	for row: Node in [menu.master_slider.get_parent(), menu.text_speed_select.get_parent()]:
		var label := row.get_child(0) as Label
		var name_at := label.global_position.x + label.get_theme_stylebox(&"normal").get_margin(SIDE_LEFT)
		assert_almost_eq(name_at, words_at, 0.5, "%s starts where the switches' words do" % label.text)

func test_the_settings_pages_open_from_the_main_page_and_lead_back() -> void:
	var menu := _settings()
	menu.open()
	assert_true(menu.main_page.visible)
	assert_eq(_focus(), menu.master_slider)
	menu.controls_button.pressed.emit()
	assert_true(menu.controls_page.visible)
	assert_false(menu.main_page.visible)
	assert_eq(menu.title_label.text, "Controls")
	assert_eq(_rows(menu).size(), GameSettings.bindings.get_rebindable_actions().size())
	menu.go_back()
	assert_true(menu.main_page.visible)
	assert_eq(menu.title_label.text, "Settings")
	assert_eq(_focus(), menu.controls_button, "back on the button that opened the page")
	watch_signals(menu)
	menu.go_back()
	assert_false(menu.visible)
	assert_signal_emit_count(menu, "closed", 1)

func test_a_page_opens_at_its_top_once_the_menu_is_laid_out() -> void:
	var menu := _settings()
	menu.open()
	await wait_process_frames(2)
	assert_eq(menu.pages.scroll_vertical, 0, "the first row shows")
	assert_eq(_focus(), menu.master_slider)
	menu.show_page(SettingsMenu.Page.CONTROLS)
	await wait_process_frames(2)
	assert_eq(menu.pages.scroll_vertical, 0)

func test_a_key_and_a_gamepad_button_are_rebound_on_the_controls_page() -> void:
	var menu := _settings()
	menu.open()
	menu.show_page(SettingsMenu.Page.CONTROLS)
	var key_button := _binding(menu, &"interact", 1)
	key_button.pressed.emit()
	assert_eq(key_button.text, "Press a key...")
	menu._input(_key(KEY_O))
	assert_eq(GameSettings.bindings.get_binding(&"interact"), {"key": int(KEY_O)})
	key_button = _binding(menu, &"interact", 1)
	assert_eq(key_button.text, "O")
	assert_eq(_focus(), key_button, "the rebound button keeps the focus")

	_binding(menu, &"interact", 2).pressed.emit()
	menu._input(_key(KEY_P))
	assert_eq(GameSettings.bindings.get_binding(&"interact"), {"key": int(KEY_O)}, "a key does not bind a gamepad button")
	_binding(menu, &"interact", 2).pressed.emit()
	menu._input(_pad(JOY_BUTTON_Y))
	assert_eq(GameSettings.bindings.get_gamepad_button(&"interact"), JOY_BUTTON_Y)
	assert_eq(_binding(menu, &"interact", 2).text, "Y")
	assert_true(_has_button_event(&"interact", JOY_BUTTON_Y))
	assert_false(_has_button_event(&"interact", GameSettings.bindings.get_control(&"interact").gamepad_button))

func test_a_mouse_button_is_bound_and_a_left_click_cancels() -> void:
	var menu := _settings()
	menu.open()
	menu.show_page(SettingsMenu.Page.CONTROLS)
	var bound := GameSettings.bindings.get_binding(&"interact")
	_binding(menu, &"interact", 1).pressed.emit()
	menu._input(_click(MOUSE_BUTTON_LEFT))
	assert_eq(GameSettings.bindings.get_binding(&"interact"), bound, "the left button stays the pointer's")
	assert_eq(_binding(menu, &"interact", 1).text, ControlBindings.binding_text(bound))
	_binding(menu, &"interact", 1).pressed.emit()
	assert_eq(menu.hint_label.text, SettingsMenu.KEY_REBIND_HINT)
	menu._input(_click(MOUSE_BUTTON_XBUTTON1))
	assert_eq(GameSettings.bindings.get_binding(&"interact"), {"mouse": int(MOUSE_BUTTON_XBUTTON1)})
	assert_eq(_binding(menu, &"interact", 1).text, "Mouse Back")
	assert_eq(InputPrompts.get_action_prompt(&"interact"), "Mouse Back")
	var pressed := InputEventMouseButton.new()
	pressed.button_index = MOUSE_BUTTON_XBUTTON1
	pressed.pressed = true
	assert_true(pressed.is_action_pressed(&"interact"), "the input map takes the mouse button")

func test_the_controls_page_follows_a_change_of_language() -> void:
	var menu := _settings()
	menu.open()
	menu.show_page(SettingsMenu.Page.CONTROLS)
	var label := _binding(menu, &"interact", 1).get_parent().get_child(0) as Label
	assert_eq(label.text, "Interact")
	GameSettings.set_locale("zh_CN")
	var translated := label.text
	var expected := TranslationServer.translate("Interact")
	GameSettings.set_locale(GameLocales.SOURCE)
	assert_eq(translated, expected)
	assert_ne(translated, "Interact")
	assert_eq(label.text, "Interact", "and back")

func test_each_group_of_controls_shows_under_its_heading() -> void:
	var menu := _settings()
	var heading := ""
	for child: Node in menu.controls_list.get_children():
		if child.has_meta(&"action"):
			assert_eq(GameSettings.bindings.get_control(child.get_meta(&"action")).group, heading, "%s under its group" % child.get_meta(&"action"))
		else:
			heading = (child as Label).text
			assert_ne(heading, "", "a heading names its group")

func test_escape_cancels_a_rebind() -> void:
	var menu := _settings()
	menu.open()
	menu.show_page(SettingsMenu.Page.CONTROLS)
	var bound := GameSettings.bindings.get_binding_text(&"interact")
	_binding(menu, &"interact", 1).pressed.emit()
	menu._input(_key(KEY_ESCAPE))
	assert_eq(_binding(menu, &"interact", 1).text, bound)
	assert_eq(GameSettings.bindings.get_binding_text(&"interact"), bound)
	assert_true(menu.visible, "Escape ends the rebind, not the menu")

func test_reset_all_asks_then_restores_every_setting_but_the_language() -> void:
	var menu := _settings()
	menu.open()
	var locales := GameLocales.supported()
	var language := locales[locales.size() - 1]
	GameSettings.set_master_volume(0.2)
	GameSettings.set_integer_scaling(true)
	GameSettings.set_pause_on_focus_loss(false)
	GameSettings.bind_control(&"interact", {"key": int(KEY_O)})
	GameSettings.bind_gamepad_button(&"interact", JOY_BUTTON_Y)
	GameSettings.set_locale(language)
	assert_eq(get_tree().root.content_scale_stretch, Window.CONTENT_SCALE_STRETCH_INTEGER)
	menu.reset_all_button.pressed.emit()
	assert_true(menu.confirm_reset.visible, "it asks first")
	assert_almost_eq(GameSettings.master_volume, 0.2, 0.001)
	# The dialog closes as its OK button confirms.
	menu.confirm_reset.hide()
	menu.confirm_reset.confirmed.emit()
	assert_eq(GameSettings.master_volume, 1.0)
	assert_eq(menu.master_slider.value, 100.0)
	assert_false(GameSettings.integer_scaling)
	assert_eq(get_tree().root.content_scale_stretch, Window.CONTENT_SCALE_STRETCH_FRACTIONAL)
	assert_true(GameSettings.pause_on_focus_loss)
	var interact := GameSettings.bindings.get_control(&"interact")
	assert_eq(GameSettings.bindings.get_binding(&"interact"), interact.get_default_binding())
	assert_eq(GameSettings.bindings.get_gamepad_button(&"interact"), interact.gamepad_button)
	assert_eq(GameSettings.locale, language, "the language stays")
	GameSettings.set_locale(GameLocales.SOURCE)

func test_a_game_without_weather_shows_no_weather_toggle() -> void:
	var definition := GameDefinition.new()
	var menu: SettingsMenu = ContentFixture.with_definition(definition, _settings)
	assert_false(menu.weather_effects_check.visible)
	menu.open()
	menu.show_page(SettingsMenu.Page.ACCESSIBILITY)
	assert_eq(_focus(), menu.reduced_motion_check)
	menu.close()
	definition.clear_weather_id = &"fixture_clear"
	var with_weather: SettingsMenu = ContentFixture.with_definition(definition, _settings)
	assert_true(with_weather.weather_effects_check.visible)

func test_the_pause_menu_opens_when_the_window_loses_focus() -> void:
	var menu := _pause()
	menu.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	assert_true(menu.visible)
	assert_true(get_tree().paused)
	menu.close()
	menu.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	assert_true(menu.visible, "a browser tells only that the page lost the focus")
	menu.close()
	InputLock.lock(&"fixture_dialogue", true)
	menu.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	assert_false(menu.visible, "a dialogue that pauses the world waits for the player as it is")
	InputLock.unlock(&"fixture_dialogue")
	GameSettings.set_pause_on_focus_loss(false)
	menu.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	assert_false(menu.visible)

func test_loading_from_the_pause_menu_asks_first() -> void:
	var menu := _pause()
	menu.open()
	menu.load_button.pressed.emit()
	assert_eq(menu.status_label.text, "No save available")
	assert_false(menu.confirm_load.visible)

	_write_usable_save()
	menu.load_button.pressed.emit()
	assert_true(menu.confirm_load.visible, "a load asks before it throws away the progress")
	assert_false(SaveManager.is_restoring())
	menu.confirm_load.hide()
	menu.confirm_load.canceled.emit()
	assert_eq(_focus(), menu.load_button)

func test_the_pause_menu_loads_the_player_s_own_save_before_an_autosave() -> void:
	var menu := _pause()
	menu.open()
	_write_usable_save(true)
	assert_eq(PauseMenu.get_load_kind(), GameSaveManager.SaveKind.AUTO, "with no save of their own, the autosave")
	menu.request_load()
	assert_eq(menu.confirm_load.dialog_text, "Unsaved progress will be lost. Load the autosave?", "the question names what loads")
	menu.confirm_load.hide()
	_write_usable_save()
	assert_eq(PauseMenu.get_load_kind(), GameSaveManager.SaveKind.MANUAL)
	menu.request_load()
	assert_eq(menu.confirm_load.dialog_text, "Unsaved progress will be lost. Load your last save?")
	menu.confirm_load.hide()

func test_quick_load_opens_the_pause_menu_and_asks() -> void:
	_write_usable_save()
	var menu := _pause()
	var quick_load := InputEventAction.new()
	quick_load.action = &"quick_load"
	quick_load.pressed = true
	menu._unhandled_input(quick_load)
	assert_true(menu.visible)
	assert_true(menu.confirm_load.visible)
	assert_false(SaveManager.is_restoring())

func test_the_pause_control_opens_and_closes_the_pause_menu_and_cancel_only_closes_it() -> void:
	var menu := _pause()
	menu._unhandled_input(_action(&"ui_cancel"))
	assert_false(menu.visible, "B or Esc as cancel leaves the world be")
	menu._unhandled_input(_action(&"pause"))
	assert_true(menu.visible)
	assert_true(get_tree().paused)
	menu._unhandled_input(_action(&"pause"))
	assert_false(menu.visible, "pause again resumes")
	menu._unhandled_input(_action(&"pause"))
	menu._unhandled_input(_action(&"ui_cancel"))
	assert_false(menu.visible, "and so does cancel")
	assert_true(GameSettings.bind_control(&"pause", {"key": int(KEY_P)}))
	var key := _key(KEY_P)
	assert_true(key.is_action_pressed(&"pause"), "the player rebinds the pause key")
	assert_false(_key(KEY_ESCAPE).is_action_pressed(&"pause"))

func test_the_pause_menu_opens_when_the_gamepad_in_use_disconnects() -> void:
	var menu := _pause()
	InputPrompts.call("_use_gamepad", 4)
	Input.joy_connection_changed.emit(4, false)
	assert_true(menu.visible, "the world waits for the player to take up a pad again")
	assert_false(InputPrompts.using_gamepad)
	menu.close()
	InputLock.lock(&"fixture_menu", true)
	InputPrompts.call("_use_gamepad", 4)
	Input.joy_connection_changed.emit(4, false)
	assert_false(menu.visible, "a menu on top already waits for the player")
	InputLock.unlock(&"fixture_menu")

func test_a_game_lays_out_its_own_pause_menu_and_the_core_adds_the_rest() -> void:
	var menu := PauseMenu.new()
	var layout := VBoxContainer.new()
	menu.add_child(layout)
	for node_name: String in ["Resume", "Save", "Load", "Settings", "ReturnTitle", "Quit", "Status"]:
		var control: Control = Label.new() if node_name == "Status" else Button.new()
		control.name = node_name
		layout.add_child(control)
		control.owner = menu
		control.unique_name_in_owner = true
	add_child_autofree(menu)
	assert_eq(menu.resume_button, layout.get_node(^"Resume"), "found by its name, wherever it is")
	assert_eq(menu.status_label, layout.get_node(^"Status"))
	assert_not_null(menu.settings_menu, "the core's settings menu")
	assert_eq(menu.confirm_title.dialog_text, "Unsaved progress will be lost. Return to the title screen?", "and its questions")
	menu.open()
	assert_eq(_focus(), menu.resume_button)
	menu.resume_button.pressed.emit()
	assert_false(menu.visible)

func test_the_pause_menu_offers_each_page_with_anything_to_say() -> void:
	PauseMenu.add_page(&"fixture_page", "Fixture Page", 50, func() -> PackedStringArray: return _page_lines)
	var menu := _pause()
	menu.hidden_pages.assign(PauseMenu.get_page_ids().filter(func(id: StringName) -> bool: return id != &"fixture_page" and id != PauseMenu.BONUSES_PAGE))
	menu.open()
	assert_null(menu.get_page_button(&"fixture_page"), "a page with nothing to say")
	assert_eq(menu.get_page_button(PauseMenu.BONUSES_PAGE) != null, not GameStats.describe_current().is_empty())
	menu.close()
	_page_lines = PackedStringArray(["One", "Two"])
	_source = _BonusSource.new()
	GameStats.register_source(_source)
	menu.open()
	var page := menu.get_page_button(&"fixture_page")
	var bonuses := menu.get_page_button(PauseMenu.BONUSES_PAGE)
	assert_not_null(bonuses, "a boon, a perk or a buff changes the stats")
	assert_lt(page.get_index(), bonuses.get_index(), "in the pages' order")
	page.pressed.emit()
	var list := ChoiceMenu.of(menu)
	assert_true(list.visible)
	assert_gt(list.layer, menu.layer, "over the pause menu")
	assert_eq(list.get_body(), "One\nTwo")
	assert_true(menu.resume_button.disabled)
	menu._unhandled_input(_action(&"pause"))
	assert_true(menu.visible, "the pause control waits for the page to close")
	assert_true(list.choose(ChoiceMenu.OK_ID))
	assert_false(menu.resume_button.disabled)
	assert_eq(_focus(), page, "back where the player was")
	menu.show_page(PauseMenu.BONUSES_PAGE)
	assert_eq(list.get_body(), "\n".join(GameStats.describe_current()), "each stat's bonuses added up")
	assert_string_contains(list.get_body(), "+50%")
	menu.close()
	assert_false(list.visible, "the pause menu closes a page with it")
	menu.hidden_pages.append(&"fixture_page")
	menu.open()
	assert_null(menu.get_page_button(&"fixture_page"), "a game leaves out a page its own menu shows")

func test_the_pause_menu_fits_its_buttons_and_grows_with_its_pages() -> void:
	# The panel stood as tall as the menu with every page, an empty band under
	# the buttons of a game with none (the platformer's).
	var menu := _pause()
	menu.hidden_pages.assign(PauseMenu.get_page_ids())
	menu.open()
	await _layout()
	var panel := menu.get_node("Dim/Panel") as PanelContainer
	var middle := panel.get_rect().get_center().y
	assert_almost_eq(panel.size.y, panel.get_combined_minimum_size().y, 1.0, "no room left under the buttons")
	var short := panel.size.y
	menu.close()
	_page_lines = PackedStringArray(["One"])
	PauseMenu.add_page(&"fixture_items", "Pack", 10, func() -> PackedStringArray: return _page_lines)
	PauseMenu.add_page(&"fixture_skills", "Feats", 20, func() -> PackedStringArray: return _page_lines)
	PauseMenu.add_page(&"fixture_creatures", "Creatures", 30, func() -> PackedStringArray: return _page_lines)
	menu.hidden_pages.assign(PauseMenu.get_page_ids().filter(func(id: StringName) -> bool: return not id.begins_with("fixture_")))
	menu.open()
	await _layout()
	assert_gt(panel.size.y, short, "two rows of pages make it taller")
	assert_almost_eq(panel.size.y, panel.get_combined_minimum_size().y, 1.0)
	assert_almost_eq(panel.get_rect().get_center().y, middle, 1.0, "about the same middle")
	menu.close()

func test_quitting_from_the_pause_menu_asks_first() -> void:
	var menu := _pause()
	menu.open()
	assert_eq(menu.quit_button.visible, not OS.has_feature("web"))
	menu.quit_button.pressed.emit()
	assert_true(menu.confirm_quit.visible)
	menu.confirm_quit.hide()

func test_the_core_menus_and_their_questions_fit_the_view() -> void:
	# The menus fit the game's own view, its base size, whatever more a window
	# of another shape shows of a game whose aspect expands; and each view the
	# game names for a kind of device, as a phone's smaller one.
	get_tree().root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	await get_tree().process_frame
	assert_eq(get_viewport().get_visible_rect().size, MenuFit.ScreenFit.base_size(), "the tests see the game's own view")
	for size: Vector2 in MenuFit.ScreenFit.view_sizes():
		MenuFit.show_view(get_tree(), size)
		await get_tree().process_frame
		await _assert_core_menus_fit(get_viewport().get_visible_rect())

func _assert_core_menus_fit(view: Rect2) -> void:
	var title := (load("res://tiamat/core/ui/title_screen.tscn") as PackedScene).instantiate() as GameTitleScreen
	add_child_autofree(title)
	# Every button the title may show, the achievements among them.
	title.achievements_button.visible = true
	await _layout()
	assert_eq(MenuFit.find_overflow(title, view), PackedStringArray(), "the title screen in %s" % view.size)
	for dialog: Window in [title.confirm_new_game, title.confirm_delete]:
		await _assert_window_fits(dialog, view)
	title.queue_free()

	# Every button the menu may show: the tips and the achievements beside the
	# settings, and four pages (as the items, the skills, the creatures met and
	# the bonuses).
	_page_lines = PackedStringArray(["One"])
	PauseMenu.add_page(&"fixture_items", "Pack", 10, func() -> PackedStringArray: return _page_lines)
	PauseMenu.add_page(&"fixture_skills", "Feats", 20, func() -> PackedStringArray: return _page_lines)
	PauseMenu.add_page(&"fixture_creatures", "Creatures", 30, func() -> PackedStringArray: return _page_lines)
	if _source == null:
		_source = _BonusSource.new()
		GameStats.register_source(_source)
	var pause := _pause()
	pause.hidden_pages.assign(PauseMenu.get_page_ids().filter(func(id: StringName) -> bool: return not [&"fixture_items", &"fixture_skills", &"fixture_creatures", PauseMenu.BONUSES_PAGE].has(id)))
	pause.open()
	assert_eq(pause.pages_row.get_children().filter(func(child: Node) -> bool: return child is Button).size(), 4)
	assert_eq((pause.pages_row as GridContainer).columns, 2, "four pages in two rows of two")
	pause.tips_button.visible = true
	pause.achievements_button.visible = true
	await _layout()
	assert_eq(MenuFit.find_overflow(pause, view), PackedStringArray(), "the pause menu in %s" % view.size)
	for dialog: Window in [pause.confirm_load, pause.confirm_title, pause.confirm_quit]:
		await _assert_window_fits(dialog, view)
	pause.settings_button.pressed.emit()
	var settings := pause.settings_menu
	for page: SettingsMenu.Page in SettingsMenu.Page.values():
		settings.show_page(page)
		await _layout()
		assert_eq(MenuFit.find_overflow(settings, view), PackedStringArray(), "settings page %s in %s" % [SettingsMenu.Page.keys()[page], view.size])
	await _assert_window_fits(settings.confirm_reset, view)
	pause.close()
	pause.queue_free()
	await get_tree().process_frame

func _assert_window_fits(window: Window, view: Rect2) -> void:
	(window as Window).call("popup_centered")
	await _layout()
	assert_eq(MenuFit.find_window_overflow(window, view), "")
	window.hide()

func _layout() -> void:
	# Containers sort their children on the frame after a change.
	await get_tree().process_frame
	await get_tree().process_frame

func _settings() -> SettingsMenu:
	var menu := (load("res://tiamat/core/ui/settings_menu.tscn") as PackedScene).instantiate() as SettingsMenu
	add_child_autofree(menu)
	return menu

func test_a_list_rebuilt_gives_the_focus_back_to_the_entry_pressed() -> void:
	var box := VBoxContainer.new()
	add_child_autofree(box)
	var buttons: Array[Button] = []
	for key: StringName in [&"a", &"b", &"c", &"d"]:
		var button := Button.new()
		button.set_meta(MenuLayer.FOCUS_KEY, key)
		box.add_child(button)
		buttons.append(button)
	# Beside the list, so a list hidden whole leaves it shown.
	var fallback := Button.new()
	add_child_autofree(fallback)
	MenuLayer.focus_kept(buttons, &"c", fallback)
	assert_eq(_focus(), buttons[2])
	assert_eq(MenuLayer.focused_key(box), &"c", "what a menu reads before it rebuilds")
	buttons[2].disabled = true
	MenuLayer.focus_kept(buttons, &"c", fallback)
	assert_eq(_focus(), buttons[3], "the next open one, when it is disabled")
	buttons[3].disabled = true
	MenuLayer.focus_kept(buttons, &"c", fallback)
	assert_eq(_focus(), buttons[1], "else the nearest before it")
	MenuLayer.focus_kept(buttons, null, fallback)
	assert_eq(_focus(), buttons[0], "with no key, the first open one")
	MenuLayer.focus_kept(buttons, &"gone", fallback)
	assert_eq(_focus(), buttons[0], "and with a key no button has")
	buttons[0].hide()
	MenuLayer.focus_kept(buttons, null, fallback)
	assert_eq(_focus(), buttons[1], "a button the menu hides is not open")
	box.hide()
	MenuLayer.focus_kept(buttons, &"b", fallback)
	assert_eq(_focus(), fallback, "nor one in a row the menu hides: the fallback beside it, which shows")
	box.show()
	for button: Button in buttons:
		button.disabled = true
	MenuLayer.focus_kept(buttons, &"b", fallback)
	assert_eq(_focus(), fallback, "with none open, the fallback")
	assert_null(MenuLayer.focused_key(box), "which names no entry")

func _pause() -> PauseMenu:
	var menu := (load("res://tiamat/core/ui/pause_menu.tscn") as PackedScene).instantiate() as PauseMenu
	add_child_autofree(menu)
	return menu

func _focus() -> Control:
	return get_viewport().gui_get_focus_owner()

# The rows of the controls page, one per rebindable control.
static func _rows(menu: SettingsMenu) -> Array[Node]:
	return menu.controls_list.get_children().filter(func(child: Node) -> bool: return child.has_meta(&"action"))

static func _binding(menu: SettingsMenu, action: StringName, column: int) -> Button:
	for row: Node in _rows(menu):
		if row.get_meta(&"action") == action:
			return row.get_child(column) as Button
	return null

static func _action(action: StringName) -> InputEventAction:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	return event

static func _click(button: MouseButton) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = true
	return event

static func _key(key: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = true
	return event

static func _pad(button: JoyButton) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = true
	return event

static func _has_button_event(action: StringName, button: JoyButton) -> bool:
	for event: InputEvent in InputMap.action_get_events(action):
		if event is InputEventJoypadButton and (event as InputEventJoypadButton).button_index == button:
			return true
	return false

# A save of this build the slot can load, its own or its autosave: every
# section, the clock, and the game's start location.
func _write_usable_save(autosave := false) -> void:
	var data := {
		"version": GameSaveManager.SAVE_VERSION,
		"saved_at_unix_msec": Time.get_unix_time_from_system() * 1000.0,
	}
	for section: SaveSection in SaveManager.get("_sections"):
		data[String(section.id)] = {}
	data["place"] = {"location_id": String(GameDefinition.current().start_location_id)}
	data["clock"] = {"day": 1, "minute_of_day": 6 * 60}
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TEST_DIRECTORY))
	var file := FileAccess.open(String(SaveManager.get_slot_paths(SaveManager.active_slot, autosave)["save"]), FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
	assert_true(SaveManager.has_save(), "the fixture save is one this build can load")

# Half again of every stat.
class _BonusSource:
	extends RefCounted

	func get_stat_multiplier(_stat: StringName) -> float:
		return 1.5

	func get_stat_bonus(_stat: StringName) -> float:
		return 0.0
