extends RefCounted

## Whether a game's screens, its HUD and its menus, keep to the edges of a
## view wider than the one they were laid out in, for the test of every
## game's screens (`test_screens_fit.gd`). A phone held sideways is about
## 20:9, and a game that keeps its height (`window/stretch/aspect`
## `keep_height` or `expand`) shows it a view that much wider: what sat at a
## corner must still sit at that corner, a line across the view must still
## reach both sides, and what sat in the middle must still sit in the
## middle. Anchors do this (a right corner's `anchor_left` and `anchor_right`
## at 1, the middle's at 0.5); offsets alone keep a control where it was.
## A tablet is about 4:3, and a game that keeps its width (`keep_width` or
## `expand`) shows it a view that much taller, where the same holds from top
## to bottom, except that any part may also keep to the middle, with the
## column of a menu it belongs to.
##
##     const ScreenFit := preload("res://tiamat/core/test/screen_fit.gd")
##     assert_eq(await ScreenFit.find_drift(self, HUD), PackedStringArray())

## How much wider than tall a phone held sideways shows the game.
const PHONE_ASPECT := 20.0 / 9.0
## How much wider than tall a tablet held sideways shows the game: the
## tallest shape a computer's or a tablet's screen commonly has.
const TABLET_ASPECT := 4.0 / 3.0
## How far, in pixels of the view, a part may drift from where it belongs.
const TOLERANCE := 1.0
## A line across the view keeps each side's gap under this share of its width.
const LINE_GAP := 0.05
## How far, in pixels of the view, two parts may overlap each way: a shared
## edge or a font's spare line is no overlap.
const OVERLAP := 2.0
## A part in the middle has gaps that differ by less than this share.
const MIDDLE_SKEW := 0.05

## Whether a wider screen shows the game a wider view, rather than bars
## beside it.
static func widens() -> bool:
	return _stretches(["keep_height", "expand"])

## Whether a taller screen (a tablet's 4:3, a laptop's 16:10) shows the game
## a taller view, rather than bars above and below it.
static func heightens() -> bool:
	return _stretches(["keep_width", "expand"])

static func _stretches(aspects: Array[String]) -> bool:
	var mode := String(ProjectSettings.get_setting("display/window/stretch/mode", "disabled"))
	return mode != "disabled" and String(ProjectSettings.get_setting("display/window/stretch/aspect", "keep")) in aspects

## The size the game's screens are laid out in (`window/size/viewport_*`).
static func base_size() -> Vector2:
	return Vector2(ProjectSettings.get_setting("display/window/size/viewport_width", 1152),
		ProjectSettings.get_setting("display/window/size/viewport_height", 648))

## Every size the game's screens are laid out in: its own (`base_size()`),
## then each it names for a kind of device, as a phone's
## (`window/size/viewport_width.mobile` and `viewport_height.mobile`; a side
## it leaves out keeps the game's own).
static func view_sizes() -> Array[Vector2]:
	var base := base_size()
	var sizes: Array[Vector2] = [base]
	for property: Dictionary in ProjectSettings.get_property_list():
		var name := String(property.name)
		for side: String in ["width", "height"]:
			var prefix := "display/window/size/viewport_%s." % side
			if not name.begins_with(prefix):
				continue
			var feature := name.trim_prefix(prefix)
			var size := Vector2(_side(base, "width", feature), _side(base, "height", feature))
			if not sizes.has(size):
				sizes.append(size)
	return sizes

## The size of the view the game shows a phone: the one it names for phones
## (`window/size/viewport_width.mobile` and `viewport_height.mobile`), else
## its own.
static func phone_size() -> Vector2:
	var base := base_size()
	return Vector2(_side(base, "width", "mobile"), _side(base, "height", "mobile"))

## The texts of the screen `scene`, shown in a view of `size`, that a phone
## shows too small to read (`ReadableText.min_font_size()`), each named by
## its path from the screen with its size and the least it needs. What is
## hidden counts: a closed menu opens.
static func find_small_text(test: Node, scene: PackedScene, size: Vector2) -> PackedStringArray:
	var view := await _host(test, scene, size)
	var screen := view.get_child(0)
	var least := ReadableText.min_font_size(size)
	var problems := PackedStringArray()
	for node: Node in screen.find_children("*", "Control", true, false):
		var control := node as Control
		var drawn := ReadableText.font_size_of(control)
		if _has_text(control) and drawn < least:
			problems.append("%s: %d px, %d at least" % [screen.get_path_to(control), drawn, least])
	view.free()
	return problems

## The scenes under `folders` that are screens: a `CanvasLayer`, or a control
## stretched over the whole view, at their root. A `test` folder is passed by.
static func find_screens(folders: PackedStringArray) -> PackedStringArray:
	var found := PackedStringArray()
	for folder: String in folders:
		_find_scenes(folder, found)
	var screens := PackedStringArray()
	for path: String in found:
		var state := (load(path) as PackedScene).get_state()
		var kind := state.get_node_type(0)
		if kind == &"":
			continue
		if ClassDB.is_parent_class(kind, &"CanvasLayer") or (ClassDB.is_parent_class(kind, &"Control") and _fills_view(state)):
			screens.append(path)
	return screens

## The parts of the screen `scene` that drift from their side, or from the
## middle, when the view widens from `base` (the game's own, by default) to a
## phone's shape, or with `axis` `Vector2.AXIS_Y` grows from it to a
## tablet's height; each named with where it sat and where it went. A part is
## each control the screen's layer holds, seen as the box of what it draws; a
## control that fills the view (a menu's backdrop) or a layer of its own (a
## menu on its own `CanvasLayer`) is no part, the controls it holds are, named
## by their path from the screen.
##
## A part that shows must lie inside the view it was laid out in, and so
## must a line of text the screen hides itself until it is needed (an
## interact prompt, a toast); a closed menu is measured but not held to it,
## as it lays its rows out to fit only as it opens. A part with both gaps
## to the view's sides small (`LINE_GAP`) is a line
## across the view: it must reach as near both sides as before. One with its
## gaps alike (`MIDDLE_SKEW`) sits in the middle: it must keep its distance
## from the middle (a line in the middle may do either). Any other part keeps
## its gap to the nearer side. `test` hosts the views while they lay out.
static func find_drift(test: Node, scene: PackedScene, base := Vector2.ZERO, axis := Vector2.AXIS_X) -> PackedStringArray:
	if base == Vector2.ZERO:
		base = base_size()
	var wide := base
	wide[axis] = roundf(base.y * PHONE_ASPECT) if axis == Vector2.AXIS_X else roundf(base.x / TABLET_ASPECT)
	var shown := {}
	var waiting := {}
	var inner := {}
	var at_base := await _boxes(test, scene, base, shown, waiting, inner)
	var at_wide := await _boxes(test, scene, wide, {})
	var problems := _outside(base, at_base, shown, waiting, inner)
	for part: String in at_base:
		if not at_wide.has(part):
			continue
		var before: Rect2 = at_base[part]
		var after: Rect2 = at_wide[part]
		if (shown.has(part) or waiting.has(part)) and not _inside(before, base):
			continue
		# Longer than the view (a closed menu's rows), it has no side to keep
		# to before it lays itself out to fit.
		if before.size[axis] > base[axis] + TOLERANCE:
			continue
		var wanted := _places(before.position[axis], before.end[axis], after.size[axis], base[axis], wide[axis], axis == Vector2.AXIS_Y)
		var fits := false
		for place: Vector2 in wanted:
			if absf(after.position[axis] - place.x) <= TOLERANCE and absf(after.end[axis] - place.y) <= TOLERANCE:
				fits = true
		if not fits:
			problems.append("%s: %s in %s, %s in %s (wanted from %s %.0f to %.0f)" % [part, before, base, after, wide, "xy"[axis], wanted[0].x, wanted[0].y])
	return problems

## The parts of the screen `scene` (see `find_drift()`), laid out in a view
## of `size` under `test`, that reach outside it: a part that shows, or a
## line of text the screen hides until it is needed. The check
## `find_drift()` starts with, for a game whose view keeps its shape.
static func find_outside(test: Node, scene: PackedScene, size: Vector2) -> PackedStringArray:
	var shown := {}
	var waiting := {}
	var inner := {}
	var boxes := await _boxes(test, scene, size, shown, waiting, inner)
	return _outside(size, boxes, shown, waiting, inner)

# The parts among `boxes` that show or wait (`shown`, `waiting`), and the
# lines inside them (`inner`), that reach outside a view of `size`.
static func _outside(size: Vector2, boxes: Dictionary, shown: Dictionary, waiting: Dictionary, inner: Dictionary) -> PackedStringArray:
	var problems := PackedStringArray()
	# A line inside a part keeps to the part, which is measured too: it must
	# only lie inside the view.
	for line: String in inner:
		if not _inside(inner[line], size):
			problems.append("%s: %s reaches outside the view %s" % [line, inner[line], size])
	for part: String in boxes:
		if (shown.has(part) or waiting.has(part)) and not _inside(boxes[part], size):
			problems.append("%s: %s reaches outside the view %s" % [part, boxes[part], size])
	return problems

static func _inside(box: Rect2, size: Vector2) -> bool:
	return Rect2(Vector2.ZERO, size).grow(TOLERANCE).encloses(box)

# Where, from one side to the other along an axis, a part that sat from
# `start` to `end` in a view `base` long may sit in a view `wide` long, now
# `width` long itself; the likeliest first. With `column`, a part clear of
# both ends of the view may also keep its distance from the middle, as a
# menu's column stays together in the middle of a taller view; a part at an
# end (a line at the foot) keeps to that end.
static func _places(start: float, end: float, width: float, base: float, wide: float, column := false) -> Array[Vector2]:
	var left := start
	var right := base - end
	var line := left <= base * LINE_GAP and right <= base * LINE_GAP
	var middle := absf(left - right) <= base * MIDDLE_SKEW
	var places: Array[Vector2] = []
	if line:
		places.append(Vector2(left, wide - right))
	if middle:
		var centre := (start + end) / 2.0 + (wide - base) / 2.0
		places.append(Vector2(centre - width / 2.0, centre + width / 2.0))
	if places.is_empty():
		if left < right:
			places.append(Vector2(left, left + width))
		else:
			places.append(Vector2(wide - right - width, wide - right))
	if column and not middle and minf(left, right) > base * LINE_GAP:
		var centre := (start + end) / 2.0 + (wide - base) / 2.0
		places.append(Vector2(centre - width / 2.0, centre + width / 2.0))
	return places

# Part name -> the box of what each part of the screen draws, the screen
# shown in a view of `size`; the parts that show are added to `shown`, the
# lines of text hidden themselves alone, until they are needed, to `waiting`.
static func _boxes(test: Node, scene: PackedScene, size: Vector2, shown: Dictionary, waiting := {}, inner := {}) -> Dictionary:
	var view := await _host(test, scene, size)
	var screen := view.get_child(0)
	var boxes := {}
	_add_parts(screen, "", Rect2(Vector2.ZERO, size), boxes)
	for part: String in boxes:
		var node := screen.get_node(part)
		if _shows(node):
			shown[part] = true
		elif _waits(node):
			waiting[part] = true
	inner.merge(_waiting_lines(screen, boxes))
	# Gone at once: the test that measured it may end on this frame.
	view.free()
	return boxes

# A view of `size` under `test` that shows the screen `scene`, laid out.
static func _host(test: Node, scene: PackedScene, size: Vector2) -> SubViewport:
	var view := SubViewport.new()
	view.size = Vector2i(size)
	view.disable_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	test.add_child(view)
	view.add_child(scene.instantiate())
	await test.get_tree().process_frame
	await test.get_tree().process_frame
	return view

# Whether `control` shows text: a label's or a button's, or a field's, which
# the player types into.
static func _has_text(control: Control) -> bool:
	if control is Label:
		return not (control as Label).text.is_empty()
	if control is Button:
		return not (control as Button).text.is_empty()
	if control is RichTextLabel:
		return not (control as RichTextLabel).text.is_empty()
	return ReadableText.font_size_of(control) > 0

# Adds to `boxes` the parts among the children of `holder`, named from `path`.
static func _add_parts(holder: Node, path: String, whole: Rect2, boxes: Dictionary) -> void:
	for child: Node in holder.get_children():
		var part := path + String(child.name)
		if child is CanvasLayer:
			_add_parts(child, part + "/", whole, boxes)
		elif child is Control:
			var control := child as Control
			var own := control.get_global_rect()
			if own.position.is_equal_approx(whole.position) and own.size.is_equal_approx(whole.size):
				_add_parts(control, part + "/", whole, boxes)
				continue
			var box := _box(control)
			if box.has_area() or box.size.x > 0.0:
				boxes[part] = box

# Whether `node` shows, no control or layer above it hidden.
static func _shows(node: Node) -> bool:
	while node != null:
		if (node is CanvasItem and not (node as CanvasItem).visible) or (node is CanvasLayer and not (node as CanvasLayer).visible):
			return false
		node = node.get_parent()
	return true

# Whether `node` is a line of text the screen hides itself until it is
# needed: hidden alone, what holds it showing (not in a closed menu).
static func _waits(node: Node) -> bool:
	return (node is Label or node is RichTextLabel) and not (node as CanvasItem).visible and _shows(node.get_parent())

# Path -> box of each line of text the screen hides until it is needed
# (`_waits()`) that is held inside a part, not a part of its own (a box
# measures only what shows): named by its path from the screen.
static func _waiting_lines(screen: Node, parts: Dictionary) -> Dictionary:
	var lines := {}
	for node: Node in screen.find_children("*", "", true, false):
		var path := String(screen.get_path_to(node))
		if not parts.has(path) and _waits(node):
			lines[path] = (node as Control).get_global_rect()
	return lines

# The box around `control` and every control it holds and shows, in the view;
# what a control that clips its contents holds (the rows of a scroll) only as
# far as it shows them.
static func _box(control: Control) -> Rect2:
	var own := control.get_global_rect()
	var box := own
	var found := box.has_area()
	for child: Node in control.get_children():
		if child is Control and (child as Control).visible and not (child as Control).top_level:
			var inner := _box(child)
			if control.clip_contents:
				inner = inner.intersection(own)
			if inner.has_area():
				box = inner if not found else box.merge(inner)
				found = true
	return box if found else Rect2()

# The `side` of the view the game names for `feature`, or the game's own.
static func _side(base: Vector2, side: String, feature: String) -> float:
	var own := base.x if side == "width" else base.y
	return float(ProjectSettings.get_setting("display/window/size/viewport_%s.%s" % [side, feature], own))

static func _find_scenes(folder: String, found: PackedStringArray) -> void:
	for sub: String in DirAccess.get_directories_at(folder):
		if not sub.begins_with(".") and sub != "test":
			_find_scenes(folder.path_join(sub), found)
	for file: String in DirAccess.get_files_at(folder):
		if file.get_extension() == "tscn":
			found.append(folder.path_join(file))

# Whether the root of the scene `state` is anchored to the view's four sides.
static func _fills_view(state: SceneState) -> bool:
	var anchors := {}
	for index: int in state.get_node_property_count(0):
		anchors[state.get_node_property_name(0, index)] = state.get_node_property_value(0, index)
	return is_equal_approx(float(anchors.get(&"anchor_right", 0.0)), 1.0) and is_equal_approx(float(anchors.get(&"anchor_bottom", 0.0)), 1.0) \
		and is_zero_approx(float(anchors.get(&"anchor_left", 0.0))) and is_zero_approx(float(anchors.get(&"anchor_top", 0.0)))

## The pairs of parts (see `find_drift()`) of the screen `scene`, shown in a
## view of `size`, that both show and overlap by more than `OVERLAP` each way:
## two lines of a HUD laid over each other, whose texts run into each other as
## soon as one grows (the money, a message), or a corner label under a menu.
## A part hidden until it is needed (a closed menu) is left out.
static func find_overlaps(test: Node, scene: PackedScene, size: Vector2) -> PackedStringArray:
	var shown := {}
	var boxes := await _boxes(test, scene, size, shown)
	var parts: Array = boxes.keys().filter(func(part: String) -> bool: return shown.has(part))
	var problems := PackedStringArray()
	for first: int in parts.size():
		for second: int in range(first + 1, parts.size()):
			var a: Rect2 = boxes[parts[first]]
			var b: Rect2 = boxes[parts[second]]
			var cut := a.intersection(b)
			if cut.size.x > OVERLAP and cut.size.y > OVERLAP:
				problems.append("%s %s overlaps %s %s" % [parts[first], a, parts[second], b])
	return problems

## The parts of the HUD `scene` (a screen that holds a `HudSafeArea`, drawn
## in play), shown in a view of `size`, that lie under the touch controls in
## play (`TouchLayout.place()`, the stick and the game's
## buttons, `buttons` of them) and hold no `TouchClearance` to draw back from
## them: a line whose text a thumb covers, or whose slot a tap meant for a
## button lands on. A part that shows counts, and a line the HUD hides until
## it is needed (an interact prompt); a menu, which hides the stick and the
## buttons as it opens, does not. Those parts count under the corner button
## a menu or a talk shows at the top too (the time, a clock's dial, a count
## that shows once it has one), which the HUD still shows beside it. Each
## named with its box and the control's.
static func find_under_touch(test: Node, scene: PackedScene, size: Vector2, buttons: int) -> PackedStringArray:
	var view := await _host(test, scene, size)
	var screen := view.get_child(0)
	var problems := PackedStringArray()
	if screen.find_children("*", "", true, false).any(func(node: Node) -> bool: return node is HudSafeArea):
		var whole := Rect2(Vector2.ZERO, size)
		var controls := TouchLayout.place(size, whole, buttons)
		# The corner button pauses at the edge, where no HUD line goes.
		controls.remove_at(1)
		var back := TouchLayout.place(size, whole, 0, false)[1]
		var boxes := {}
		_add_parts(screen, "", whole, boxes)
		var lines := _waiting_lines(screen, boxes)
		boxes.merge(lines)
		for part: String in boxes:
			var node := screen.get_node(part)
			var box: Rect2 = boxes[part]
			if not (_shows(node) or _waits(node)) or _keeps_clear(node) or _moved_clear(node, box, screen):
				continue
			var under := _first_under(box, controls)
			if under.has_area():
				problems.append("%s %s lies under the touch control at %s" % [part, box, under])
			elif _first_under(box, [back]).has_area():
				problems.append("%s %s lies under the corner button a menu or a talk shows at %s" % [part, box, back])
	view.free()
	return problems

## The texts and buttons of the menus of the screen `scene`, shown in a view
## of `size`, that the corner button covers: it shows at the top right while
## a menu is open (`TouchControls.back_action()`), so a tab, a title or a
## button there lies under the thumb that goes back. A line counts by the
## text it draws (a title across the panel, its words in the middle, does
## not; a rich text that aligns a paragraph itself or reads right to left,
## by all its width), a button by all of it, which a tap there would press. A closed menu
## counts, as it opens; its panel's frame does not, nor what a list scrolls
## out of sight, nor a dialog window, which opens in the middle of the view.
## Each named with its box and the button's.
static func find_under_corner(test: Node, scene: PackedScene, size: Vector2) -> PackedStringArray:
	var view := await _host(test, scene, size)
	var screen := view.get_child(0)
	if _open_closed_layers(screen):
		await test.get_tree().process_frame
		await test.get_tree().process_frame
	var back := TouchLayout.place(size, Rect2(Vector2.ZERO, size), 0, false)[1]
	var problems := PackedStringArray()
	for node: Node in screen.find_children("*", "Control", true, false):
		var control := node as Control
		if not (_has_text(control) or control is BaseButton) or not _in_menu(control, screen) or not _shows_once_open(control, screen):
			continue
		var box := _shown_box(control)
		if _first_under(box, [back]).has_area():
			problems.append("%s %s lies under the corner button a menu shows at %s" % [screen.get_path_to(control), box, back])
	view.free()
	return problems

# Whether `control` belongs to a menu of `screen` (`MenuLayer`), which the
# corner button shows over, and not to a dialog window of it.
static func _in_menu(control: Control, screen: Node) -> bool:
	var node: Node = control
	while node != null:
		if node is MenuLayer:
			return true
		if node == screen or node is Window:
			return false
		node = node.get_parent()
	return false

# The part of `control` that shows: a line's text where it draws it, else
# its box; cut to each control above it that clips what it holds (a list's
# scroll).
static func _shown_box(control: Control) -> Rect2:
	var box := control.get_global_rect()
	if control is Label:
		box = control.get_global_transform() * ReadableText.text_rect(control as Label)
	elif control is RichTextLabel:
		box = control.get_global_transform() * _rich_text_rect(control as RichTextLabel)
	var holder := control.get_parent() as Control
	while holder != null:
		if holder.clip_contents:
			box = box.intersection(holder.get_global_rect())
		holder = holder.get_parent() as Control
	return box

# Where `text` draws its lines, in its own coordinates: as wide as its
# widest line and placed by its alignment, or across all its width where its
# BBCode aligns a paragraph itself ([center], [right], [fill], [p align=]),
# whose place it does not tell, or it reads right to left, which turns its
# alignment; an empty rect while it shows none.
static func _rich_text_rect(text: RichTextLabel) -> Rect2:
	if text.get_parsed_text().strip_edges().is_empty():
		return Rect2()
	var box := text.get_theme_stylebox(&"normal")
	var room := text.size - box.get_minimum_size()
	var size := Vector2(minf(text.get_content_width(), room.x), minf(text.get_content_height(), room.y))
	var left := box.get_margin(SIDE_LEFT)
	var source := text.text.to_lower()
	var aligns_itself := text.bbcode_enabled and ["[center", "[right", "[fill", "[p "].any(func(tag: String) -> bool: return source.contains(tag))
	if aligns_itself or _reads_right_to_left(text):
		size.x = room.x
	else:
		match text.horizontal_alignment:
			HORIZONTAL_ALIGNMENT_CENTER:
				left += (room.x - size.x) / 2.0
			HORIZONTAL_ALIGNMENT_RIGHT:
				left += room.x - size.x
	var top := box.get_margin(SIDE_TOP)
	match text.vertical_alignment:
		VERTICAL_ALIGNMENT_CENTER:
			top += (room.y - size.y) / 2.0
		VERTICAL_ALIGNMENT_BOTTOM:
			top += room.y - size.y
	return Rect2(left, top, size.x, size.y)

# Whether `text` lays its lines out right to left: by its own direction, by
# the layout's where it takes that, or, where it finds its own (the
# default), by any right-to-left letter of its text.
static func _reads_right_to_left(text: RichTextLabel) -> bool:
	match text.text_direction:
		Control.TEXT_DIRECTION_RTL:
			return true
		Control.TEXT_DIRECTION_LTR:
			return false
		Control.TEXT_DIRECTION_INHERITED:
			return text.is_layout_rtl()
	return RegEx.create_from_string("[\\x{0590}-\\x{08FF}\\x{FB1D}-\\x{FDFF}\\x{FE70}-\\x{FEFF}]").search(text.get_parsed_text()) != null

# The first of `controls` that covers more than a sliver of `box`; an empty
# rect where none does.
static func _first_under(box: Rect2, controls: Array[Rect2]) -> Rect2:
	for control: Rect2 in controls:
		var cut := box.intersection(control)
		if cut.size.x > OVERLAP and cut.size.y > OVERLAP:
			return control
	return Rect2()

# Whether `node`, or a control it holds, has a `TouchClearance`.
static func _keeps_clear(node: Node) -> bool:
	return node.find_children("*", "", true, false).any(func(child: Node) -> bool: return child is TouchClearance)

# Whether a control that holds `node`, below `screen`, has a `TouchClearance`
# and holds `box`, `node`'s box in the view, within its own: the clearance
# measures and moves that control alone, so a line that hangs out of it is not
# kept clear by it.
static func _moved_clear(node: Node, box: Rect2, screen: Node) -> bool:
	var holder := node.get_parent()
	while holder != null and holder != screen:
		var clears := holder.get_children().any(func(child: Node) -> bool: return child is TouchClearance)
		if clears and holder is Control and (holder as Control).get_global_rect().grow(OVERLAP).encloses(box):
			return true
		holder = holder.get_parent()
	return false

## The parts of the screen `scene`, shown in a view of `size`, that spill out
## of the panel holding them (a `Panel` or `PanelContainer`): a menu whose
## rows take more room than its panel gives, so its last row (its buttons)
## hangs past the panel's edge over what lies behind. A closed menu counts, as
## it opens: shown, so its containers give each line its width, and a line
## that wraps (a title) takes the height it needs at that width, not one word
## to a line; a part the menu hides itself, and what a list scrolls (inside a
## control that clips what it holds), are left out. Each spill is named once,
## by the outermost part that spills.
static func find_spills(test: Node, scene: PackedScene, size: Vector2) -> PackedStringArray:
	var view := await _host(test, scene, size)
	var screen := view.get_child(0)
	if _open_closed_layers(screen):
		await test.get_tree().process_frame
		await test.get_tree().process_frame
	var problems := PackedStringArray()
	for node: Node in screen.find_children("*", "Control", true, false):
		var panel := node as Control
		if (panel is Panel or panel is PanelContainer) and _shows_once_open(panel, screen):
			_add_spills(screen, panel, panel, panel.get_global_rect().grow(OVERLAP), problems)
	view.free()
	return problems

# Shows each hidden layer of `screen`, itself among them (a closed menu), as
# it shows once it opens; true when it showed one.
static func _open_closed_layers(screen: Node) -> bool:
	var layers := screen.find_children("*", "CanvasLayer", true, false)
	layers.append(screen)
	var opened := false
	for node: Node in layers:
		var layer := node as CanvasLayer
		if layer != null and not layer.visible:
			layer.visible = true
			opened = true
	return opened

# Adds to `problems` each part under `holder` that reaches past `edge`, the
# box of `panel`, without looking inside one that spills or clips.
static func _add_spills(screen: Node, panel: Control, holder: Control, edge: Rect2, problems: PackedStringArray) -> void:
	for child: Node in holder.get_children():
		var inner := child as Control
		if inner == null or inner.top_level or not inner.visible:
			continue
		var box := inner.get_global_rect()
		if box.has_area() and not edge.encloses(box):
			problems.append("%s %s spills out of %s %s" % [screen.get_path_to(inner), box, screen.get_path_to(panel), panel.get_global_rect()])
		elif not inner.clip_contents:
			_add_spills(screen, panel, inner, edge, problems)

# Whether `node` shows once its menu opens: nothing between it and `screen`
# hidden but a layer, which a menu is until it opens.
static func _shows_once_open(node: Node, screen: Node) -> bool:
	while node != null and node != screen:
		if node is CanvasItem and not (node as CanvasItem).visible:
			return false
		node = node.get_parent()
	return true
