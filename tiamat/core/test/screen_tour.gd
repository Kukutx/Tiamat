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
## itself: the picture shows where it starts). `--use` then uses each thing of
## the first place the player can use, one at a time, and saves what one opens
## that takes the player's controls (a shop, a chest, a talk) as
## `<--name>-use-<thing>.png` (see `_tour_uses()`). `--places` then travels
## to each other place of the game and saves it as
## `<--name>-place-<location>.png`, with `--use` using its things as well
## (`<--name>-<location>-use-<thing>.png`; see `_tour_places()`). `--touch` plays on a
## touchscreen, so the touch controls show, and lays the screens
## out in the game's view for a phone where it names one
## (`window/size/viewport_width.mobile`); `--pad=<xbox|playstation|nintendo>`
## plays on that gamepad, so the prompts name its buttons; `--locale=<locale>` shows the game
## in that language. The arguments follow `--` on Godot's command line. Like
## a smoke, it shows the game with the default settings, whatever the
## player's own file says (the touch controls' size and side, a key bound
## anew), keeps its saves and settings apart and deletes them, and the
## player's stay as they were. `--size=<W>x<H>` sets the window's size.
## While it waits in a place it measures what each frame costs there, and
## prints it (`_play_for()`): a place that costs more than its share shows in
## the run's output.

const FrameCostProbe := preload("res://tiamat/core/test/frame_cost_probe.gd")
# The locations' kind (`WorldLocationData`), loaded once the game runs: a
# script run with `-s` is compiled before the game's classes are known.
const LOCATIONS := "res://tiamat/core/world/world_location_data.gd"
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
	var first := _location()
	await _play_for(float(_options.get("seconds", "3")), String(first.get("id")) if first != null else _scene_name())
	_save(out.path_join("%s-play.png" % prefix))
	if get_nodes_in_group(PAUSE_MENU).is_empty():
		print("The game has no pause menu to show.")
	else:
		await _tour_pause(out, prefix)
	if _options.has("use"):
		await _tour_uses(out, prefix)
	if _options.has("places"):
		await _tour_places(out, prefix, first)

# The pause menu, and with `--pages` its pages.
func _tour_pause(out: String, prefix: String) -> void:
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

# Each thing of the place the player can use (an `Interactable`: an area
# with `interact()`), used as the player uses it, one at a time in the
# order of the scene. Where a use takes the player's controls (a menu, a
# talk: an `InputLock` lock), the screen is saved as
# `<prefix>-use-<thing>.png` and what it opened is closed again
# (`_give_back_controls()`), choosing nothing. A way to another place
# (one that names a `target_location_id`) is left unused, so the tour stays
# in the place, and the tour ends where a use takes the player elsewhere all
# the same (a bed that ends the day at home).
func _tour_uses(out: String, prefix: String) -> void:
	for menu: Node in get_nodes_in_group(PAUSE_MENU):
		menu.call("close")
	await create_timer(0.3).timeout
	var place := current_scene
	var input_lock := root.get_node("InputLock")
	if place == null or bool(input_lock.call("is_locked")):
		_fail("The player's controls were held before the tour used anything.")
		return
	var names: Dictionary[String, bool] = {}
	# A thing an earlier use took away (a pick-up) is gone by its turn.
	for found: Variant in place.find_children("*", "Area2D", true, false):
		if not is_instance_valid(found):
			continue
		var thing := found as Node
		if not thing.has_method("interact") or not thing.has_signal("interacted") or _leads_elsewhere(thing):
			continue
		if not thing.is_inside_tree() or not bool(thing.get("enabled")):
			continue
		var name := _thing_name(thing, names)
		_use(thing)
		await create_timer(0.6).timeout
		if not await _settled():
			_fail("What using %s began did not end: the tour ends there." % name)
			return
		if not is_instance_valid(place) or current_scene != place:
			print("Using %s took the player elsewhere: the tour ends there." % name)
			return
		if not bool(input_lock.call("is_locked")):
			continue
		_save(out.path_join("%s-use-%s.png" % [prefix, name]))
		if not await _give_back_controls(input_lock):
			_fail("What %s opened did not close: the tour ends there." % name)
			return

# Each place of the game but the first (its locations, `WorldLocationData`, in
# the order of their ids), travelled to as a portal takes the player there, at
# its default spawn point: saved `--seconds` after the player arrives as
# `<prefix>-place-<location>.png`, and with `--use` its things used as the
# first place's are (`_tour_uses()`). `first` is where the game began (its
# picture is the play one), left out even when a use took the player away. A
# place the game does not let the player travel to, or a travel that does not
# end, fails the tour.
func _tour_places(out: String, prefix: String, first: Resource) -> void:
	for menu: Node in get_nodes_in_group(PAUSE_MENU):
		menu.call("close")
	await create_timer(0.3).timeout
	var travel := root.get_node("WorldTravel")
	for place: Resource in load(LOCATIONS).call(&"find_all"):
		var id := String(place.get("id"))
		if place == first:
			continue
		if not bool(travel.call("can_travel_to", StringName(id))) or not bool(travel.call("travel_to", StringName(id))):
			_fail("The tour could not travel to %s." % id)
			return
		if not await _settled():
			_fail("The travel to %s did not end: the tour ends there." % id)
			return
		await _play_for(float(_options.get("seconds", "3")), id)
		_save(out.path_join("%s-place-%s.png" % [prefix, id.validate_filename()]))
		if _options.has("use"):
			await _tour_uses(out, "%s-%s" % [prefix, id.validate_filename()])

# Lets the game play for `seconds` and prints what its frames cost in `where`
# (`frame_cost_probe.gd`): the time of its nodes' own work each frame and
# each physics step, on average and at worst.
func _play_for(seconds: float, where: String) -> void:
	var probe: Node = FrameCostProbe.new()
	root.add_child(probe)
	await create_timer(seconds).timeout
	print("Frame cost in %s: %s." % [where, probe.call(&"describe")])
	probe.queue_free()

# The location the game shows (`WorldLocationData.find_current()`), or null.
func _location() -> Resource:
	return load(LOCATIONS).call(&"find_current", self)

# The name of the scene the game shows, for a place that is no location.
func _scene_name() -> String:
	return String(current_scene.name) if current_scene != null else "no scene"

# Whether `node`, or the node it belongs to (a portal's `Interactable`), leads
# to another place.
func _leads_elsewhere(node: Node) -> bool:
	return "target_location_id" in node or "target_location_id" in node.get_parent()

# The name of `thing` in a picture's name: its own, or the node's it belongs
# to where it is named for its kind (`Interactable`), as a file name, made
# unique among `names` with a number.
func _thing_name(thing: Node, names: Dictionary[String, bool]) -> String:
	var named := thing.get_parent() if String(thing.name).begins_with("Interactable") else thing
	var base := String(named.name).to_snake_case().validate_filename()
	var name := base
	var number := 2
	while names.has(name):
		name = "%s_%d" % [base, number]
		number += 1
	names[name] = true
	return name

# Whether whatever a use began (a fade, a night passing) has ended, given
# 600 frames. The place it ends in may be another one, or `place` freed.
func _settled() -> bool:
	for _frame: int in 600:
		if not _is_changing():
			return true
		await process_frame
	return not _is_changing()

# Closes what holds the player's controls, the latest first: what took the
# lock on top, a menu by its `close()`, a service of the game (an autoload: a
# fishing cast) as the player's back button does (`ui_cancel`), anything else
# (a talk's balloon, whose choices may come back round for ever) taken away,
# which gives its lock back as leaving the place does. False when the
# controls are still held.
func _give_back_controls(input_lock: Node) -> bool:
	for _step: int in 10:
		if not bool(input_lock.call("is_locked")):
			return true
		var holder := _lock_holder(input_lock)
		if holder == null:
			return false
		if holder.has_method("close"):
			holder.call("close")
		elif ProjectSettings.has_setting("autoload/%s" % holder.name):
			_press(&"ui_cancel")
		else:
			holder.queue_free()
		await create_timer(0.3).timeout
	return not bool(input_lock.call("is_locked"))

# Presses and lets go of `action`, as the player does.
func _press(action: StringName) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = pressed
		Input.parse_input_event(event)

# The node that took the lock on top (`InputLock.is_top()`), or null.
func _lock_holder(input_lock: Node) -> Node:
	for node: Node in root.find_children("*", "", true, false):
		if bool(input_lock.call("is_top", node)):
			return node
	return null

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
