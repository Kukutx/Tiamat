extends RefCounted

## Whether a menu fits the game's view and holds the focus, for the tests of
## every layer's menus.

const ScreenFit := preload("res://tiamat/core/test/screen_fit.gd")
## The languages a game speaks, by path, as a run's own script names no class.
const Locales := preload("res://tiamat/core/settings/game_locales.gd")

## How much longer than the English the text runs while `show_text()` has
## it longer: a third, as a translation into German or French often does.
const LONGER_TEXT := 0.3

## Has `tree` show the game in a view of `size`, one of the views it is laid
## out in (`ScreenFit.view_sizes()`), as a phone shows its own: the menus a
## test opens next lay out in it. A test that calls it gives the game's own
## back (`size` zero) once it is done.
static func show_view(tree: SceneTree, size := Vector2.ZERO) -> void:
	tree.root.content_scale_size = Vector2i(ScreenFit.base_size() if size == Vector2.ZERO else size)

## The visible controls under `root` that reach outside `view`, each with its
## rect; only the outermost one of a branch is named. What a ScrollContainer
## holds may scroll; the container itself must fit. What is hidden, or drawn
## wholly clear (`modulate` alpha 0, its own or a canvas item's above it: a
## picture waiting to fade in), is not seen; a control it holds below a plain
## `Node`, which passes neither on, is. A dialog is a window of its own
## (`find_window_overflow`).
static func find_overflow(root: Node, view: Rect2) -> PackedStringArray:
	var problems := PackedStringArray()
	_check(root, view.grow(0.5), problems)
	return problems

## Has the game show its text in `locale`, as when the player picks a
## language (`GameSettings.locale_changed`; their own choice stays as it is),
## and with each line a third longer (`LONGER_TEXT`), in brackets, where
## `longer`, as a translation that runs long would: Godot's
## pseudolocalization, its letters left as they are, so the game's font draws
## them all.
static func show_text(tree: SceneTree, locale: String, longer := false) -> void:
	ProjectSettings.set_setting("internationalization/pseudolocalization/expansion_ratio", LONGER_TEXT)
	ProjectSettings.set_setting("internationalization/pseudolocalization/replace_with_accents", false)
	TranslationServer.pseudolocalization_enabled = longer
	TranslationServer.reload_pseudolocalization()
	TranslationServer.set_locale(locale)
	var settings := tree.root.get_node_or_null("GameSettings")
	if settings != null:
		settings.emit_signal("locale_changed", locale)

## The visible controls under `menu` that reach outside the view
## (`find_overflow()`), in each view the game is laid out in
## (`ScreenFit.view_sizes()`): the view it shows, then each other, a phone's
## smaller one among them, then each again in English a third longer
## (`show_text()`), as a translation may have it; the menu is laid out a
## frame later, and each problem is named with the view and the text. The
## view and the language the game showed are back once it returns.
static func find_overflow_in_views(menu: Node) -> PackedStringArray:
	var tree := menu.get_tree()
	var problems := find_overflow(menu, menu.get_viewport().get_visible_rect())
	var shown := tree.root.content_scale_size
	var sizes := ScreenFit.view_sizes()
	for size: Vector2 in sizes.slice(1):
		await _lay_out(tree, size)
		for line: String in find_overflow(menu, menu.get_viewport().get_visible_rect()):
			problems.append("%s in the view %s" % [line, size])
	var locale := TranslationServer.get_locale()
	show_text(tree, Locales.SOURCE, true)
	for size: Vector2 in sizes:
		await _lay_out(tree, size)
		for line: String in find_overflow(menu, menu.get_viewport().get_visible_rect()):
			problems.append("%s in the view %s, with the text longer" % [line, size])
	show_text(tree, locale)
	tree.root.content_scale_size = shown
	await tree.process_frame
	await tree.process_frame
	return problems

# Shows the game in a view of `size` and waits for the containers, which sort
# their children on the frame after a change.
static func _lay_out(tree: SceneTree, size: Vector2) -> void:
	show_view(tree, size)
	await tree.process_frame
	await tree.process_frame

## Has the player use `thing` of the world (its `Interactable` child) and gives
## the open menu it added as a child of its own, or null: a thing that opens a
## menu adds one where the game holds none (`MenuLayer.find_or_add()`).
static func use_for_own_menu(thing: Node) -> MenuLayer:
	(thing.get_node("Interactable") as Interactable).interacted.emit(null)
	for child: Node in thing.get_children():
		if child is MenuLayer and (child as MenuLayer).is_open():
			return child as MenuLayer
	return null

## The dialog's rect when it reaches outside `view`, else "".
static func find_window_overflow(window: Window, view: Rect2) -> String:
	var rect := Rect2(Vector2(window.position), Vector2(window.size))
	return "" if view.grow(0.5).encloses(rect) else "%s %s" % [window.name, rect]

## Why the focus is not where an open `menu` needs it, or "": a menu opens with
## a control of its own in focus, never a disabled button, so the keys and a
## gamepad work it at once and never reach the screen behind it.
static func find_focus_problem(menu: Node) -> String:
	var focus := menu.get_viewport().gui_get_focus_owner()
	if focus == null:
		return "%s has nothing in focus" % menu.name
	if focus != menu and not menu.is_ancestor_of(focus):
		return "%s lets the focus out to %s" % [menu.name, focus.get_path()]
	if focus is BaseButton and (focus as BaseButton).disabled:
		return "%s has its disabled %s in focus" % [menu.name, focus.name]
	return ""

## What keeps the keys and a gamepad from working all of an open `menu`, or
## nothing: each control of the menu the player can use (shown, taking the
## focus, a button not disabled) is reached by the arrows, one press after
## another, from the control in focus, and no arrow leads the focus out of
## the menu to the screen behind it; a focus outside the menu to start with
## is named alone. A control that takes an arrow for its own (a slider's
## value, a text box's caret) is left only by the others; a list lets an
## arrow go on past its first or last entry. A control in a list that scrolls
## is one the list follows the focus to (`ScrollContainer.follow_focus`), so
## an arrow never takes the focus out of sight.
static func find_unreachable(menu: Node) -> PackedStringArray:
	var start := menu.get_viewport().gui_get_focus_owner()
	if start == null:
		return PackedStringArray(["%s has nothing in focus" % menu.name])
	if start != menu and not menu.is_ancestor_of(start):
		return PackedStringArray(["%s has its focus outside it, on %s" % [menu.name, start.get_path()]])
	var problems := PackedStringArray()
	var reached: Dictionary[Control, bool] = {start: true}
	var queue: Array[Control] = [start]
	while not queue.is_empty():
		var at: Control = queue.pop_front()
		for side: Side in _arrow_sides(at):
			var next := at.find_valid_focus_neighbor(side)
			if next == null or reached.has(next):
				continue
			reached[next] = true
			if next != menu and not menu.is_ancestor_of(next):
				problems.append("%s leads the focus out to %s" % [menu.get_path_to(at), next.get_path()])
				continue
			queue.append(next)
	for node: Node in menu.find_children("*", "Control", true, false):
		var control := node as Control
		if not _usable(control):
			continue
		if not reached.has(control):
			problems.append("%s cannot be reached with the arrows" % menu.get_path_to(control))
		for scroll: ScrollContainer in _lists_of(control, menu):
			if not scroll.follow_focus:
				var list := String(menu.name) if scroll == menu else String(menu.get_path_to(scroll))
				problems.append("%s sits in %s, which does not follow the focus" % [menu.get_path_to(control), list])
	return problems

# Each list `control` scrolls in, the menu itself among them when it is one.
static func _lists_of(control: Control, menu: Node) -> Array[ScrollContainer]:
	var lists: Array[ScrollContainer] = []
	var at := control.get_parent()
	while at != null:
		if at is ScrollContainer:
			lists.append(at as ScrollContainer)
		if at == menu:
			break
		at = at.get_parent()
	return lists

# The sides an arrow leaves `control` by: all four, but those a slider, a
# scroll bar or a text box takes for its own.
static func _arrow_sides(control: Control) -> Array[Side]:
	if control is HSlider or control is HScrollBar or control is LineEdit or control is SpinBox:
		return [SIDE_TOP, SIDE_BOTTOM]
	if control is VSlider or control is VScrollBar:
		return [SIDE_LEFT, SIDE_RIGHT]
	if control is TextEdit:
		return []
	return [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]

# Whether the player can focus `control` and use it.
static func _usable(control: Control) -> bool:
	if not control.is_visible_in_tree() or control.focus_mode != Control.FOCUS_ALL:
		return false
	return not (control is BaseButton and (control as BaseButton).disabled)

static func _check(node: Node, view: Rect2, problems: PackedStringArray) -> void:
	if node is Window:
		return
	if node is Control and _seen(node as Control):
		var rect := (node as Control).get_global_rect()
		if not view.encloses(rect):
			problems.append("%s %s" % [node.name if not node.is_inside_tree() else String(node.get_path()), rect])
			return
		if node is ScrollContainer:
			return
	for child: Node in node.get_children():
		_check(child, view, problems)

# Whether `control` is drawn to be seen: it shows, and neither it nor a canvas
# item above it, up to the first node that is none, is drawn wholly clear.
static func _seen(control: Control) -> bool:
	if not control.is_visible_in_tree():
		return false
	var item: Node = control
	while item is CanvasItem:
		if (item as CanvasItem).modulate.a <= 0.0:
			return false
		item = item.get_parent()
	return true
