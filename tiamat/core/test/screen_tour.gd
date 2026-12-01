extends "res://tiamat/core/test/runtime_smoke.gd"

## Shows a game as a player sees it, for `node tools/screenshot.js`: starts a
## new game, waits `--seconds=<n>` (3) after the player's place arrives, saves
## a picture of play as `<--out>/<--name>-play.png`, pauses and saves the
## pause menu as `<--name>-pause.png` (where the game has one: a desktop
## pet's has none), each of the whole window. `--pages` also saves the
## settings' main page as `<--name>-settings.png`, each of their own pages
## (accessibility, the controls) as `<--name>-settings-<page>.png`, and each
## page the pause menu offers (`PauseMenu.add_page()`) as
## `<--name>-page-<id>.png`, and
## `--title` the game's main scene (its title screen) as `<--name>-title.png`
## before the game starts (a main scene with no title screen starts the game
## itself: the picture shows where it starts). `--touch` plays on a
## touchscreen, so the touch controls show, and lays the screens
## out in the game's view for a phone where it names one
## (`window/size/viewport_width.mobile`); `--pad=<xbox|playstation|nintendo>`
## plays on that gamepad, so the prompts name its buttons; `--locale=<locale>` shows the game
## in that language. The arguments follow `--` on Godot's command line. Like
## a smoke, it shows the game with the default settings, whatever the
## player's own file says (the touch controls' size and side, a key bound
## anew), keeps its saves and settings apart and deletes them, and the
## player's stay as they were. `--size=<W>x<H>` sets the window's size.

const PHONE_WIDTH := "display/window/size/viewport_width.mobile"
const PHONE_HEIGHT := "display/window/size/viewport_height.mobile"
# The pause menu's group (`PauseMenu.MENU_ID`), and how often pause is
# pressed to open it.
const PAUSE_MENU := &"pause_menu"
const PAUSE_PRESSES := 3
# The settings' own pages past their main page, each opened by the button of
# its name on the main page (`<page>_button`) and shown by its own
# (`<page>_page`).
const SETTINGS_PAGES: Array[String] = ["accessibility", "controls"]

var _options := {}

func _init() -> void:
	smoke_name = "Screen tour"
	save_directory = "user://screen_tour"
	for argument: String in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=", true, 1)
		_options[parts[0]] = parts[1] if parts.size() > 1 else "true"

func _run() -> void:
	var out := String(_options.get("out", ""))
	if out.is_empty():
		_fail("No --out=<directory> to save the pictures in.")
		return
	var prefix := String(_options.get("name", "screen"))
	# A window the size asked for, whatever the player's settings made of it
	# as the game started (full screen), before the defaults took over.
	if _options.has("size"):
		var size := String(_options["size"]).split("x")
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_size(Vector2i(int(size[0]), int(size[1])))
	if _options.has("locale"):
		# As the player's choice shows it, without writing it to their settings.
		var settings := root.get_node("GameSettings")
		settings.set("locale", _options["locale"])
		TranslationServer.set_locale(_options["locale"])
		settings.emit_signal("locale_changed", _options["locale"])
	if _options.has("touch"):
		if ProjectSettings.has_setting(PHONE_WIDTH) and ProjectSettings.has_setting(PHONE_HEIGHT):
			root.content_scale_size = Vector2i(int(ProjectSettings.get_setting(PHONE_WIDTH)), int(ProjectSettings.get_setting(PHONE_HEIGHT)))
		root.get_node("InputPrompts").call("_set_using_touch", true)
	if _options.has("pad"):
		var prompts := root.get_node("InputPrompts")
		# The styles as the service names them, read from it: a tour names no
		# class of the game.
		var styles: Dictionary = prompts.get_script().get_script_constant_map().get("GamepadStyle", {})
		var style := String(_options["pad"]).to_upper()
		if not styles.has(style):
			_fail("No gamepad style '%s'." % _options["pad"])
			return
		prompts.call("_set_gamepad_style", styles[style])
		prompts.call("_set_using_gamepad", true)
	var main_scene := String(ProjectSettings.get_setting("application/run/main_scene", ""))
	if _options.has("title") and not await _show_title(main_scene, out.path_join("%s-title.png" % prefix)):
		return
	# A main scene with no title screen starts the game itself, and has left
	# for the game's first place by now: the tour plays that game.
	var started := _options.has("title") and (current_scene == null or current_scene.scene_file_path != main_scene)
	if not started and not bool(root.get_node("GameSession").call("start_new_game")):
		_fail("The game did not start.")
		return
	# The game's first place, with or without a player in it (a desktop
	# pet's desk has none).
	var arrived := false
	for _frame: int in 600:
		await process_frame
		if current_scene != null and not root.get_node("WorldTravel").is_traveling():
			arrived = true
			break
	_check(arrived, "The game did not arrive in its first place: the pictures show what it shows instead.")
	await create_timer(float(_options.get("seconds", "3"))).timeout
	_save(out.path_join("%s-play.png" % prefix))
	if get_nodes_in_group(PAUSE_MENU).is_empty():
		print("The game has no pause menu to show.")
		return
	# A press the game takes for something else first (skipping an opening
	# comic) is pressed again.
	for _press: int in PAUSE_PRESSES:
		var pause := InputEventAction.new()
		pause.action = &"pause"
		pause.pressed = true
		Input.parse_input_event(pause)
		await create_timer(0.5).timeout
		if _is_paused():
			break
	_check(_is_paused(), "The pause menu did not open: its picture shows what the game shows instead.")
	_save(out.path_join("%s-pause.png" % prefix))
	if _options.has("pages") and _is_paused():
		await _tour_pages(out, prefix)

# The settings' main page and each page the pause menu offers, each shown
# over the menu, saved, and closed again. The menu's classes are named only
# as the game runs: this script compiles before the game's own.
func _tour_pages(out: String, prefix: String) -> void:
	var menu: Node
	for node: Node in get_nodes_in_group(PAUSE_MENU):
		if bool(node.get("visible")):
			menu = node
	var settings: Node = menu.get("settings_menu")
	if settings != null:
		(menu.get("settings_button") as Button).pressed.emit()
		await create_timer(0.5).timeout
		if not _check_open(settings, "The settings closed before their picture was taken."):
			return
		_save(out.path_join("%s-settings.png" % prefix))
		for page_name: String in SETTINGS_PAGES:
			(settings.get("%s_button" % page_name) as Button).pressed.emit()
			await create_timer(0.3).timeout
			if not _check_open(settings, "The settings closed before their %s page was shown." % page_name):
				return
			var shown := settings.get("%s_page" % page_name) as Control
			if shown == null or not shown.is_visible_in_tree():
				_fail("The settings' %s page did not show: its picture would show another." % page_name)
				return
			_save(out.path_join("%s-settings-%s.png" % [prefix, page_name]))
		settings.call("close")
		await create_timer(0.3).timeout
	for id: StringName in menu.call("get_page_ids"):
		if not _check_open(menu, "The pause menu closed before its pages were shown."):
			return
		var page: Node = menu.call("show_page", id)
		if page == null:
			continue
		await create_timer(0.5).timeout
		if not _check_open(page, "Page %s closed before its picture was taken." % id):
			return
		_save(out.path_join("%s-page-%s.png" % [prefix, id]))
		page.call("choose", page.get("OK_ID"))
		await create_timer(0.3).timeout
		if is_instance_valid(page) and bool(page.get("visible")):
			_fail("Page %s did not close with OK." % id)
			return

# Whether `menu` still shows after a wait; the tour fails with `failure`
# where it does not.
func _check_open(menu: Node, failure: String) -> bool:
	var open := is_instance_valid(menu) and bool(menu.get("visible"))
	_check(open, failure)
	return open

# The game's main scene as the player first sees it, saved once it has shown
# for a moment (a title fades in) and whatever it began has ended (a main
# scene that starts the game itself has arrived in its first place); false
# when it does not show.
func _show_title(main_scene: String, path: String) -> bool:
	if main_scene.is_empty() or change_scene_to_file(main_scene) != OK:
		_fail("The game has no main scene to show.")
		return false
	for _frame: int in 300:
		await process_frame
		if current_scene != null:
			break
	if current_scene == null:
		_fail("The main scene %s did not show." % main_scene)
		return false
	await create_timer(1.5).timeout
	for _frame: int in 600:
		if not _is_changing():
			break
		await process_frame
	_check(not _is_changing(), "The main scene's own start did not end: its picture shows it under way.")
	_save(path)
	return true

# Whether the game is on its way somewhere: a session starting or loading, a
# travel, or a change of scene covering the screen.
func _is_changing() -> bool:
	return bool(root.get_node("GameSession").call("is_changing")) \
		or bool(root.get_node("WorldTravel").call("is_traveling")) \
		or bool(root.get_node("Transition").call("is_covering"))

func _is_paused() -> bool:
	for menu: Node in get_nodes_in_group(PAUSE_MENU):
		if bool(menu.get("visible")):
			return true
	return false

func _save(path: String) -> void:
	var saved := _picture().save_png(path)
	_check(saved == OK, "Could not save %s (%d)." % [path, saved])
	if saved == OK:
		print("Saved %s" % path)

# The whole window as the player sees it: where the game's view keeps its
# shape (`window/stretch/aspect`), black bars around the view.
func _picture() -> Image:
	var view := root.get_texture().get_image()
	var window := DisplayServer.window_get_size()
	if view.get_width() > window.x or view.get_height() > window.y or view.get_size() == window:
		return view
	var picture := Image.create_empty(window.x, window.y, false, view.get_format())
	picture.fill(Color.BLACK)
	picture.blit_rect(view, Rect2i(Vector2i.ZERO, view.get_size()), (window - view.get_size()) / 2)
	return picture
