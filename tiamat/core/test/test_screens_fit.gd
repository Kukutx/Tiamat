extends GutTest

## Every screen of the game, its HUD and its menus, the core's and its
## modules' among them, keeps to the edges of a phone held sideways
## (`screen_fit.gd`), and of a tablet where the game's view grows taller
## there: in a game whose view widens on a wide screen, a corner's text stays
## in its corner, a line across the screen reaches both sides and a menu stays
## in the middle, and so, from top to bottom, on a tall one. A game that lays its screens out in a view of
## another size on some devices, a phone's smaller one so its text reads larger
## (`viewport_width.mobile`), is held to each of them. Every text on the
## screens reads on a phone (`ReadableText`), in the view the game shows one,
## no two parts of a screen lie over each other, and no part spills out of
## the panel that holds it. A HUD's line under the touch controls in play,
## or under the corner button a menu or a talk shows, draws back from them
## (`TouchClearance`), and no text or button of a menu lies under that
## corner button. All of that holds with the English a third longer too,
## as a translation into German or French often runs (`MenuFit.show_text()`).

const ScreenFit := preload("res://tiamat/core/test/screen_fit.gd")
const MenuFit := preload("res://tiamat/core/test/menu_fit.gd")

class FixtureMenu:
	extends MenuLayer

	func _init() -> void:
		super(&"fixture_menu")

func test_every_screen_keeps_to_the_edges_of_a_wide_phone() -> void:
	if not ScreenFit.widens():
		pass_test("the view keeps its shape on a wide screen")
		return
	var screens := ScreenFit.find_screens(["res://game", "res://tiamat"])
	assert_gt(screens.size(), 0, "the game has screens")
	var drift := PackedStringArray()
	for size: Vector2 in ScreenFit.view_sizes():
		for path: String in screens:
			for line: String in await ScreenFit.find_drift(self, load(path) as PackedScene, size):
				drift.append("%s at %s %s" % [path, size, line])
	assert_eq(drift, PackedStringArray())

func test_every_screen_keeps_to_the_edges_of_a_tablet() -> void:
	if not ScreenFit.heightens():
		pass_test("the view keeps its shape on a tall screen")
		return
	var drift := PackedStringArray()
	for size: Vector2 in ScreenFit.view_sizes():
		for path: String in ScreenFit.find_screens(["res://game", "res://tiamat"]):
			for line: String in await ScreenFit.find_drift(self, load(path) as PackedScene, size, Vector2.AXIS_Y):
				drift.append("%s at %s %s" % [path, size, line])
	assert_eq(drift, PackedStringArray())

func test_a_run_with_no_screen_shows_the_game_s_own_view() -> void:
	if DisplayServer.get_name() != "headless":
		pass_test("the run has a screen")
		return
	assert_eq(get_tree().root.get_visible_rect().size, ScreenFit.base_size(), "not a square a window of no size would make")

func test_every_screen_s_text_reads_on_a_phone() -> void:
	var screens := ScreenFit.find_screens(["res://game", "res://tiamat"])
	var small := PackedStringArray()
	for path: String in screens:
		for line: String in await ScreenFit.find_small_text(self, load(path) as PackedScene, ScreenFit.phone_size()):
			small.append("%s %s" % [path, line])
	assert_eq(small, PackedStringArray(), "in the view a phone shows, %s" % ScreenFit.phone_size())

func test_no_two_parts_of_a_screen_lie_over_each_other() -> void:
	var screens := ScreenFit.find_screens(["res://game", "res://tiamat"])
	var overlaps := PackedStringArray()
	for size: Vector2 in ScreenFit.view_sizes():
		for path: String in screens:
			for line: String in await ScreenFit.find_overlaps(self, load(path) as PackedScene, size):
				overlaps.append("%s at %s %s" % [path, size, line])
	assert_eq(overlaps, PackedStringArray())

func test_no_part_spills_out_of_its_panel() -> void:
	var screens := ScreenFit.find_screens(["res://game", "res://tiamat"])
	var spills := PackedStringArray()
	for size: Vector2 in ScreenFit.view_sizes():
		for path: String in screens:
			for line: String in await ScreenFit.find_spills(self, load(path) as PackedScene, size):
				spills.append("%s at %s %s" % [path, size, line])
	assert_eq(spills, PackedStringArray())

func test_every_screen_keeps_to_the_view_in_text_a_third_longer() -> void:
	var screens := ScreenFit.find_screens(["res://game", "res://tiamat"])
	var locale := TranslationServer.get_locale()
	MenuFit.show_text(get_tree(), MenuFit.Locales.SOURCE, true)
	var problems := PackedStringArray()
	for size: Vector2 in ScreenFit.view_sizes():
		for path: String in screens:
			var scene := load(path) as PackedScene
			var found := await ScreenFit.find_overlaps(self, scene, size)
			found.append_array(await ScreenFit.find_spills(self, scene, size))
			found.append_array(await ScreenFit.find_under_corner(self, scene, size))
			# Drift starts with what reaches outside the view: one or the other.
			if ScreenFit.widens():
				found.append_array(await ScreenFit.find_drift(self, scene, size))
			else:
				found.append_array(await ScreenFit.find_outside(self, scene, size))
			for line: String in found:
				problems.append("%s at %s %s" % [path, size, line])
	MenuFit.show_text(get_tree(), locale)
	assert_eq(problems, PackedStringArray())

func test_a_line_hidden_until_it_is_needed_is_held_to_the_view() -> void:
	var hud := CanvasLayer.new()
	var prompt := Label.new()
	prompt.name = "Prompt"
	prompt.visible = false
	prompt.anchor_left = 0.5
	prompt.anchor_right = 0.5
	prompt.offset_left = -100.0
	prompt.offset_right = 100.0
	# Laid out for a view 360 high: below one 270 high.
	prompt.offset_top = 316.0
	prompt.offset_bottom = 330.0
	hud.add_child(prompt)
	prompt.owner = hud
	var menu := Control.new()
	menu.name = "Menu"
	menu.visible = false
	menu.anchor_left = 0.5
	menu.anchor_right = 0.5
	menu.offset_left = -100.0
	menu.offset_right = 100.0
	hud.add_child(menu)
	menu.owner = hud
	var rows := Panel.new()
	rows.name = "Rows"
	# A closed menu's rows, before it lays them out to fit as it opens.
	rows.size = Vector2(200, 500)
	menu.add_child(rows)
	rows.owner = hud
	var scene := PackedScene.new()
	scene.pack(hud)
	hud.free()
	var drift := await ScreenFit.find_drift(self, scene, Vector2(480, 270))
	assert_eq(drift.size(), 1, str(drift))
	assert_string_starts_with(drift[0] if not drift.is_empty() else "", "Prompt:")
	assert_string_contains(drift[0] if not drift.is_empty() else "", "reaches outside the view")
	assert_eq(await ScreenFit.find_drift(self, scene, Vector2(640, 360)), PackedStringArray(), "inside the view it was laid out for")
	assert_eq(await ScreenFit.find_outside(self, scene, Vector2(480, 270)), drift, "the same in a view that keeps its shape")

func test_every_hud_line_under_the_touch_controls_draws_back_from_them() -> void:
	var screens := ScreenFit.find_screens(["res://game", "res://tiamat"])
	var buttons := TouchControlsService.game_touch_actions().size()
	var under := PackedStringArray()
	for path: String in screens:
		for line: String in await ScreenFit.find_under_touch(self, load(path) as PackedScene, ScreenFit.phone_size(), buttons):
			under.append("%s %s" % [path, line])
	assert_eq(under, PackedStringArray(), "in the view a phone shows, %s, with the game's %d buttons" % [ScreenFit.phone_size(), buttons])

func test_no_menu_s_text_or_button_lies_under_the_corner_button() -> void:
	var screens := ScreenFit.find_screens(["res://game", "res://tiamat"])
	var under := PackedStringArray()
	for size: Vector2 in ScreenFit.view_sizes():
		for path: String in screens:
			for line: String in await ScreenFit.find_under_corner(self, load(path) as PackedScene, size):
				under.append("%s at %s %s" % [path, size, line])
	assert_eq(under, PackedStringArray())

func test_a_hud_line_under_the_touch_controls_is_found_unless_it_draws_back() -> void:
	var hud := CanvasLayer.new()
	var safe_area := HudSafeArea.new()
	hud.add_child(safe_area)
	safe_area.owner = hud
	# At the bottom right, under the buttons; in the middle, between the
	# controls; at the bottom left, over the stick but drawing back from it;
	# at the top right, under the corner button a menu or a talk shows.
	for line: Array in [["Corner", Vector2(1, 1), Rect2(-100, -40, 96, 16)], ["Middle", Vector2(0.5, 1), Rect2(-30, -30, 60, 16)],
			["Kept", Vector2(0, 1), Rect2(8, -50, 112, 16)], ["Time", Vector2(1, 0), Rect2(-100, 20, 96, 16)]]:
		var label := Label.new()
		label.name = line[0]
		label.text = "line"
		var anchor: Vector2 = line[1]
		var box: Rect2 = line[2]
		label.anchor_left = anchor.x
		label.anchor_right = anchor.x
		label.anchor_top = anchor.y
		label.anchor_bottom = anchor.y
		label.offset_left = box.position.x
		label.offset_top = box.position.y
		label.offset_right = box.end.x
		label.offset_bottom = box.end.y
		hud.add_child(label)
		label.owner = hud
		if label.name == &"Kept":
			var clearance := TouchClearance.new()
			label.add_child(clearance)
			clearance.owner = hud
	var scene := PackedScene.new()
	scene.pack(hud)
	hud.free()
	var under := await ScreenFit.find_under_touch(self, scene, Vector2(480, 270), 1)
	assert_eq(under.size(), 2, str(under))
	assert_string_starts_with(under[0] if not under.is_empty() else "", "Corner ")
	assert_string_starts_with(under[1] if under.size() > 1 else "", "Time ")
	assert_string_contains(under[1] if under.size() > 1 else "", "corner button a menu or a talk shows")
	var menu := CanvasLayer.new()
	var corner := Label.new()
	corner.text = "1.0.0"
	corner.position = Vector2(400, 240)
	corner.size = Vector2(72, 16)
	menu.add_child(corner)
	corner.owner = menu
	var title := PackedScene.new()
	title.pack(menu)
	menu.free()
	assert_eq(await ScreenFit.find_under_touch(self, title, Vector2(480, 270), 1), PackedStringArray(), "a screen out of play shows no controls")

func test_a_menu_s_button_under_the_corner_button_is_found() -> void:
	var hud := CanvasLayer.new()
	# The HUD's time at the top right draws back itself (`TouchClearance`).
	_add_at(hud, Label.new(), "Time", Rect2(400, 8, 72, 20), hud)
	var menu := FixtureMenu.new()
	menu.name = "Menu"
	hud.add_child(menu)
	menu.owner = hud
	# A tab at the top right, under the corner button; a title across the
	# panel, its word in the middle; a rich text's short line at its left,
	# and ones its BBCode sets at the right, that reads right to left, and
	# whose letters do; a row a clipping list holds out of sight there; a
	# dialog window's line, laid out in the window.
	_add_at(menu, Button.new(), "Tab", Rect2(420, 8, 52, 28), hud)
	_add_at(menu, Label.new(), "Title", Rect2(20, 12, 440, 24), hud).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_add_at(menu, RichTextLabel.new(), "Note", Rect2(20, 8, 440, 24), hud)
	(_add_at(menu, RichTextLabel.new(), "Sign", Rect2(20, 8, 440, 24), hud) as RichTextLabel).text = "[right]Shop[/right]"
	(_add_at(menu, RichTextLabel.new(), "Aside", Rect2(20, 8, 440, 24), hud) as RichTextLabel).text = "[p align=right]Shop[/p]"
	(_add_at(menu, RichTextLabel.new(), "Backward", Rect2(20, 8, 440, 24), hud) as RichTextLabel).text_direction = Control.TEXT_DIRECTION_RTL
	(_add_at(menu, RichTextLabel.new(), "Letters", Rect2(20, 8, 440, 24), hud) as RichTextLabel).text = "\u05d7\u05e0\u05d5\u05ea"
	var list := _add_at(menu, Control.new(), "List", Rect2(300, 60, 160, 100), hud)
	list.clip_contents = true
	_add_at(list, Button.new(), "Row", Rect2(120, -52, 40, 28), hud)
	var window := Window.new()
	window.name = "Dialog"
	window.visible = false
	menu.add_child(window)
	window.owner = hud
	_add_at(window, Label.new(), "Line", Rect2(420, 8, 52, 28), hud)
	var scene := PackedScene.new()
	scene.pack(hud)
	hud.free()
	var under := await ScreenFit.find_under_corner(self, scene, Vector2(480, 270))
	var found: Array[String] = []
	for line: String in under:
		found.append(line.get_slice(" ", 0))
	assert_eq(found, ["Menu/Tab", "Menu/Sign", "Menu/Aside", "Menu/Backward", "Menu/Letters"] as Array[String], str(under))

# Adds `control` to `holder` as `name`, at `box`, with a word of text if
# it shows one; owned by `owner`.
func _add_at(holder: Node, control: Control, name: String, box: Rect2, owner: Node) -> Control:
	control.name = name
	if control is Label:
		(control as Label).text = "Shop"
	elif control is RichTextLabel:
		(control as RichTextLabel).bbcode_enabled = true
		(control as RichTextLabel).text = "Shop"
	elif control is Button:
		(control as Button).text = "Tab"
	control.position = box.position
	control.size = box.size
	holder.add_child(control)
	control.owner = owner
	return control

func test_the_rows_a_scroll_keeps_out_of_sight_lie_inside_the_view() -> void:
	assert_eq(await ScreenFit.find_outside(self, _hud_with_rows(true), Vector2(480, 270)), PackedStringArray())
	var outside := await ScreenFit.find_outside(self, _hud_with_rows(false), Vector2(480, 270))
	assert_eq(outside.size(), 1, str(outside))
	assert_string_starts_with(outside[0] if not outside.is_empty() else "", "Scroll: ")

# A HUD with a scroll 100 high in the view's top left that holds rows 600
# high, which it clips, as a scroll does, or shows in full.
func _hud_with_rows(clips: bool) -> PackedScene:
	var hud := CanvasLayer.new()
	var scroll := ScrollContainer.new()
	scroll.name = "Scroll"
	scroll.position = Vector2(20, 20)
	scroll.size = Vector2(200, 100)
	scroll.clip_contents = clips
	hud.add_child(scroll)
	scroll.owner = hud
	var rows := Control.new()
	rows.name = "Rows"
	rows.custom_minimum_size = Vector2(180, 600)
	scroll.add_child(rows)
	rows.owner = hud
	var scene := PackedScene.new()
	scene.pack(hud)
	hud.free()
	return scene

func test_a_hidden_line_inside_a_part_is_held_too() -> void:
	# Below its holder, under the stick.
	var under := await ScreenFit.find_under_touch(self, _hud_with_tip(Vector2(0, 80)), Vector2(480, 270), 1)
	assert_eq(under.size(), 1, str(under))
	assert_string_starts_with(under[0] if not under.is_empty() else "", "Holder/Tip ")
	# Below the view.
	var drift := await ScreenFit.find_drift(self, _hud_with_tip(Vector2(0, 160)), Vector2(480, 270))
	assert_eq(drift.size(), 1, str(drift))
	assert_string_starts_with(drift[0] if not drift.is_empty() else "", "Holder/Tip: ")
	assert_eq(await ScreenFit.find_drift(self, _hud_with_tip(Vector2(0, 20)), Vector2(480, 270)), PackedStringArray(), "inside the view")
	# A holder that draws back moves what lies within it, not what hangs out.
	under = await ScreenFit.find_under_touch(self, _hud_with_tip(Vector2(0, 80), true), Vector2(480, 270), 1)
	assert_eq(under.size(), 1, str(under))
	assert_string_starts_with(under[0] if not under.is_empty() else "", "Holder/Tip ", "a tip below a holder that draws back")
	assert_eq(await ScreenFit.find_under_touch(self, _hud_with_tip(Vector2(0, 2), true, Vector2(8, 200)), Vector2(480, 270), 1), PackedStringArray(), "a tip within it")

# A HUD with a line held at `holder_at` (at the left, above the stick), which
# draws back from the touch controls with `clears`, and a hidden tip under it
# at `tip_at` from the line.
func _hud_with_tip(tip_at: Vector2, clears := false, holder_at := Vector2(8, 140)) -> PackedScene:
	var hud := CanvasLayer.new()
	var safe_area := HudSafeArea.new()
	hud.add_child(safe_area)
	safe_area.owner = hud
	var holder := Control.new()
	holder.name = "Holder"
	holder.position = holder_at
	holder.size = Vector2(120, 20)
	hud.add_child(holder)
	holder.owner = hud
	if clears:
		var clearance := TouchClearance.new()
		holder.add_child(clearance)
		clearance.owner = hud
	var line := Label.new()
	line.text = "line"
	line.size = Vector2(120, 16)
	holder.add_child(line)
	line.owner = hud
	var tip := Label.new()
	tip.name = "Tip"
	tip.text = "tip"
	tip.visible = false
	tip.position = tip_at
	tip.size = Vector2(100, 16)
	holder.add_child(tip)
	tip.owner = hud
	var scene := PackedScene.new()
	scene.pack(hud)
	hud.free()
	return scene

func test_a_part_that_spills_out_of_its_panel_is_found() -> void:
	var screen := CanvasLayer.new()
	var panel := Panel.new()
	panel.name = "Panel"
	panel.position = Vector2(40, 40)
	panel.size = Vector2(200, 100)
	screen.add_child(panel)
	panel.owner = screen
	for spot: Vector2 in [Vector2(10, 10), Vector2(10, 90)]:
		var row := Button.new()
		row.text = "row"
		row.position = spot
		row.size = Vector2(120, 30)
		panel.add_child(row)
		row.owner = screen
	var packed := PackedScene.new()
	packed.pack(screen)
	screen.free()
	var spills := await ScreenFit.find_spills(self, packed, Vector2(480, 270))
	assert_eq(spills.size(), 1, "the second row hangs below the panel")
	assert_string_contains(spills[0], "spills out of Panel")

func test_parts_that_lie_over_each_other_are_found() -> void:
	var screen := CanvasLayer.new()
	for spot: Vector2 in [Vector2(10, 10), Vector2(100, 12), Vector2(10, 40)]:
		var label := Label.new()
		label.text = "line"
		label.position = spot
		label.size = Vector2(120, 16)
		screen.add_child(label)
		label.owner = screen
	var packed := PackedScene.new()
	packed.pack(screen)
	screen.free()
	var overlaps := await ScreenFit.find_overlaps(self, packed, Vector2(480, 270))
	assert_eq(overlaps.size(), 1, "the first two overlap, the third keeps its own row")
	assert_string_contains(overlaps[0], "overlaps")

func test_small_print_is_found() -> void:
	var screen := Control.new()
	screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	var small := Label.new()
	small.name = "Small"
	small.text = "1.0.0"
	small.add_theme_font_size_override(&"font_size", 6)
	screen.add_child(small)
	small.owner = screen
	var empty := Label.new()
	empty.name = "Empty"
	empty.add_theme_font_size_override(&"font_size", 6)
	screen.add_child(empty)
	empty.owner = screen
	var scene := PackedScene.new()
	scene.pack(screen)
	screen.free()
	assert_eq(await ScreenFit.find_small_text(self, scene, Vector2(480, 270)), PackedStringArray(["Small: 6 px, 8 at least"]))
	assert_eq(await ScreenFit.find_small_text(self, scene, Vector2(240, 135)), PackedStringArray(), "a view half as high needs half the size")

func test_the_views_are_the_game_s_own_then_each_a_device_names() -> void:
	var base := ScreenFit.base_size()
	var sizes := ScreenFit.view_sizes()
	assert_eq(sizes[0], base, "the game's own first")
	var named := "display/window/size/viewport_width.test_device"
	ProjectSettings.set_setting(named, base.x + 100.0)
	var more := ScreenFit.view_sizes()
	ProjectSettings.set_setting(named, null)
	assert_eq(more.size(), sizes.size() + 1, str(more))
	assert_has(more, Vector2(base.x + 100.0, base.y), "a device's, its other side the game's own")
	assert_eq(ScreenFit.view_sizes(), sizes, "and none once it names none")

func test_a_control_held_by_its_offsets_alone_drifts() -> void:
	var hud := CanvasLayer.new()
	var corner := Label.new()
	corner.name = "Corner"
	corner.text = "9:00"
	corner.position = Vector2(400, 4)
	corner.size = Vector2(72, 16)
	hud.add_child(corner)
	corner.owner = hud
	var anchored := Label.new()
	anchored.name = "Anchored"
	anchored.text = "9:00"
	anchored.anchor_left = 1.0
	anchored.anchor_right = 1.0
	anchored.offset_left = -80.0
	anchored.offset_right = -8.0
	anchored.offset_top = 24.0
	anchored.offset_bottom = 40.0
	hud.add_child(anchored)
	anchored.owner = hud
	var scene := PackedScene.new()
	scene.pack(hud)
	hud.free()
	var drift := await ScreenFit.find_drift(self, scene, Vector2(480, 270))
	assert_eq(drift.size(), 1, str(drift))
	assert_string_starts_with(drift[0] if not drift.is_empty() else "", "Corner:")

func test_a_line_at_the_foot_of_a_tablet_drifts_unless_the_foot_holds_it() -> void:
	var hud := CanvasLayer.new()
	# Each at the foot of the view: held by the foot, by its offsets alone,
	# and by the middle (as a menu's column is, though it is no column).
	for anchor: float in [1.0, 0.0, 0.5]:
		var line := Label.new()
		line.name = {1.0: "Anchored", 0.0: "Foot", 0.5: "Middle"}[anchor]
		line.text = "Saved"
		line.anchor_top = anchor
		line.anchor_bottom = anchor
		line.offset_left = {1.0: 100.0, 0.0: 8.0, 0.5: 160.0}[anchor]
		line.offset_right = line.offset_left + 72.0
		line.offset_top = 250.0 - 270.0 * anchor
		line.offset_bottom = line.offset_top + 16.0
		hud.add_child(line)
		line.owner = hud
	var scene := PackedScene.new()
	scene.pack(hud)
	hud.free()
	assert_eq(await ScreenFit.find_drift(self, scene, Vector2(480, 270)), PackedStringArray(), "each keeps to the left on a wide phone")
	var drift := await ScreenFit.find_drift(self, scene, Vector2(480, 270), Vector2.AXIS_Y)
	drift.sort()
	assert_eq(drift.size(), 2, str(drift))
	assert_string_starts_with(drift[0] if drift.size() > 0 else "", "Foot:")
	assert_string_contains(drift[0] if drift.size() > 0 else "", "wanted from y 340 to", "as far from the foot as before")
	assert_string_starts_with(drift[1] if drift.size() > 1 else "", "Middle:", "a line at the foot keeps to it though the middle holds it")
