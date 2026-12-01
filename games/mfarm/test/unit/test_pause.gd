extends GutTest

## MFarm's pause menu, the old game's paper with its tabs leaning by the right
## edge: the sheet each tab brings to the top, the volumes, back to the game,
## the old words, and that it fits each view the game is laid out in.

const PauseScene := preload("res://game/ui/pause.tscn")
const MenuFit := preload("res://tiamat/core/test/menu_fit.gd")

var _locale := ""

func before_each() -> void:
	_locale = TranslationServer.get_locale()

func after_each() -> void:
	TranslationServer.set_locale(_locale)
	GameSettings.reset_all()
	InputLock.clear()
	var focus := get_viewport().gui_get_focus_owner()
	if focus != null:
		focus.release_focus()

func _pause() -> MFarmPause:
	var menu := PauseScene.instantiate() as MFarmPause
	add_child_autofree(menu)
	return menu

func _focus() -> Control:
	return get_viewport().gui_get_focus_owner()

static func _middle(control: Control) -> Vector2:
	return control.position + control.size / 2

func test_the_hud_pauses_with_the_old_paper_menu() -> void:
	var hud := (load("res://game/ui/hud.tscn") as PackedScene).get_state()
	var found := false
	for node: int in hud.get_node_count():
		if hud.get_node_name(node) == &"PauseMenu":
			found = hud.get_node_instance(node) == PauseScene
	assert_true(found, "the gear and Esc open MFarm's own pause menu")

func test_the_settings_sheet_is_on_top_with_the_old_tabs_leaning_by_the_right_edge() -> void:
	var menu := _pause()
	menu.open()
	assert_true(menu.visible)
	assert_true(get_tree().paused, "the world stands still, as the old timeScale 0 did")
	assert_eq(menu.shown, MFarmPause.Sheet.SETTINGS, "设置 on top, as in the old menu")
	assert_eq(menu.paper.get_child(-1), menu.sheets[MFarmPause.Sheet.SETTINGS], "drawn on top")
	assert_eq(_focus(), menu.music_slider, "the keys and a gamepad start on the music")
	var tabs := menu.tabs
	assert_eq(tabs[MFarmPause.Sheet.REST].text, "Rest")
	assert_eq(tabs[MFarmPause.Sheet.SETTINGS].text, "Setup")
	assert_eq(tabs[MFarmPause.Sheet.SAVES].text, "Saves")
	assert_eq(_middle(tabs[MFarmPause.Sheet.SETTINGS]), Vector2(240, 105), "设置 stood 105 pixels down the paper")
	assert_eq(_middle(tabs[MFarmPause.Sheet.REST]), Vector2(240, 130), "休息 25 below it")
	assert_eq(_middle(tabs[MFarmPause.Sheet.SAVES]), Vector2(240, 80), "存档 25 above it")
	for tab: Button in tabs.values():
		assert_eq(tab.size, MFarmPause.TAB_SIZE, "the old tab's size, whatever its word")
		assert_almost_eq(tab.rotation_degrees, 20.0, 0.001, "the old tabs leaned")
	menu.close()

func test_a_tab_brings_its_sheet_to_the_top_and_it_stays_there() -> void:
	var menu := _pause()
	menu.open()
	menu.tabs[MFarmPause.Sheet.REST].pressed.emit()
	assert_eq(menu.shown, MFarmPause.Sheet.REST)
	assert_true(menu.contents[MFarmPause.Sheet.REST].visible)
	assert_false(menu.contents[MFarmPause.Sheet.SETTINGS].visible, "a sheet underneath shows nothing to press")
	assert_eq(_focus(), menu.resume_button, "返回游戏 first")
	assert_eq(menu.quit_button.visible, GameTitleBase.can_quit(), "a web page has no quit")
	menu.resume_button.pressed.emit()
	assert_false(menu.visible, "back to the game, which the old notes asked for")
	assert_false(get_tree().paused)
	menu.open()
	assert_eq(menu.shown, MFarmPause.Sheet.REST, "the sheet on top stays there")
	assert_eq(_focus(), menu.resume_button)
	menu.tabs[MFarmPause.Sheet.SAVES].pressed.emit()
	assert_eq(_focus(), menu.save_button)
	assert_eq(menu.load_button.disabled, not SaveManager.has_save())
	menu.tabs[MFarmPause.Sheet.REST].pressed.emit()
	menu.title_button.pressed.emit()
	assert_true(menu.confirm_title.visible, "it asks before leaving the game")
	menu.confirm_title.hide()
	menu.close()

func test_the_sliders_turn_the_music_and_the_sounds_and_the_rest_is_a_press_away() -> void:
	GameSettings.set_music_volume(0.6)
	var master := GameSettings.master_volume
	var menu := _pause()
	menu.open()
	assert_almost_eq(menu.music_slider.value, 0.6, 0.001, "it shows the volume as it is")
	menu.music_slider.value = 0.25
	assert_almost_eq(GameSettings.music_volume, 0.25, 0.001)
	assert_almost_eq(GameSettings.master_volume, master, 0.001, "the music alone, as its words say")
	menu.sounds_slider.value = 0.5
	assert_almost_eq(GameSettings.sounds_volume, 0.5, 0.001)
	menu.settings_button.pressed.emit()
	assert_true(menu.settings_menu.visible, "更多设置 opens the rest of the settings")
	assert_true(menu.tabs[MFarmPause.Sheet.REST].disabled, "the paper holds while they are open")
	assert_false(menu.music_slider.editable)
	GameSettings.set_music_volume(0.8)
	menu.settings_menu.close()
	assert_false(menu.tabs[MFarmPause.Sheet.REST].disabled)
	assert_true(menu.music_slider.editable)
	assert_almost_eq(menu.music_slider.value, 0.8, 0.001, "a change made there shows here")
	assert_eq(_focus(), menu.settings_button)
	menu.close()

func test_the_slider_the_keys_or_a_gamepad_are_on_shows_the_old_frame() -> void:
	var menu := _pause()
	menu.open()
	var music := menu.music_slider.get_node("Focus") as Control
	var sounds := menu.sounds_slider.get_node("Focus") as Control
	assert_true(music.visible, "a slider draws no focus of its own: the frame shows where the player is")
	assert_false(sounds.visible)
	menu.sounds_slider.grab_focus()
	assert_false(music.visible, "the frame follows the focus")
	assert_true(sounds.visible)
	menu.sounds_slider.release_focus()
	menu.sounds_slider.grab_focus(true)
	assert_false(sounds.visible, "a click's focus shows no frame, as a button's shows none")
	menu.close()

func test_a_click_on_the_slider_in_focus_takes_its_frame_away() -> void:
	var menu := _pause()
	menu.open()
	var frame := menu.music_slider.get_node("Focus") as Control
	assert_true(frame.visible)
	var hidden := _hide_layers_over(menu)
	var middle := menu.music_slider.get_global_transform_with_canvas() * (menu.music_slider.size / 2)
	for pressed: bool in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		click.pressed = pressed
		click.position = get_tree().root.get_final_transform() * middle
		click.global_position = click.position
		get_viewport().push_input(click)
	await wait_process_frames(2)
	for layer: CanvasLayer in hidden:
		layer.visible = true
	assert_eq(_focus(), menu.music_slider, "the click leaves the focus where it was")
	assert_false(menu.music_slider.has_focus(true), "and hides it, as a click does")
	assert_false(frame.visible, "so the frame goes")
	menu.close()

# The layers drawn over `menu` (the test runner's), hidden so a click reaches
# it; the caller shows them again.
func _hide_layers_over(menu: CanvasLayer) -> Array[CanvasLayer]:
	var hidden: Array[CanvasLayer] = []
	for node: Node in get_tree().root.find_children("*", "CanvasLayer", true, false):
		var layer := node as CanvasLayer
		if layer != menu and layer.layer >= menu.layer and layer.visible:
			layer.visible = false
			hidden.append(layer)
	return hidden

func test_the_old_words_in_chinese() -> void:
	TranslationServer.set_locale("zh_CN")
	var menu := _pause()
	var words := PackedStringArray()
	for button: Button in menu.tabs.values() + [menu.resume_button, menu.title_button, menu.quit_button, menu.save_button, menu.load_button, menu.settings_button]:
		words.append(menu.tr(button.text))
	assert_eq(words, PackedStringArray(["存档", "休息", "设置", "返回游戏", "返回标题", "退出游戏", "保存游戏", "读取游戏", "更多设置"]))
	var labels := menu.contents[MFarmPause.Sheet.SETTINGS].find_children("*", "Label", false, false)
	assert_eq(labels.map(func(label: Label) -> String: return menu.tr(label.text)), ["背景音乐", "音效"])

func test_the_menu_fits_each_view() -> void:
	var menu := _pause()
	menu.open()
	for sheet: MFarmPause.Sheet in MFarmPause.Sheet.values():
		(menu.tabs[sheet] as Button).pressed.emit()
		await get_tree().process_frame
		assert_eq(MenuFit.find_unreachable(menu), PackedStringArray(), MFarmPause.Sheet.keys()[sheet])
		assert_eq(await MenuFit.find_overflow_in_views(menu), PackedStringArray(), MFarmPause.Sheet.keys()[sheet])
	menu.close()
