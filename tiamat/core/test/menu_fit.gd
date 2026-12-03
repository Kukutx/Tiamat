extends RefCounted

## Whether a menu fits the game's view and holds the focus, for the tests of
## every layer's menus.

const ScreenFit := preload("res://tiamat/core/test/screen_fit.gd")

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

## The visible controls under `menu` that reach outside the view
## (`find_overflow()`), in each view the game is laid out in
## (`ScreenFit.view_sizes()`): the view it shows, then each other, a phone's
## smaller one among them, the menu laid out in it a frame later, named with
## the view. The view the game showed is back once it returns.
static func find_overflow_in_views(menu: Node) -> PackedStringArray:
	var tree := menu.get_tree()
	var problems := find_overflow(menu, menu.get_viewport().get_visible_rect())
	var shown := tree.root.content_scale_size
	var sizes := ScreenFit.view_sizes()
	for size: Vector2 in sizes.slice(1):
		show_view(tree, size)
		# Containers sort their children on the frame after a change.
		await tree.process_frame
		await tree.process_frame
		for line: String in find_overflow(menu, menu.get_viewport().get_visible_rect()):
			problems.append("%s in the view %s" % [line, size])
	if sizes.size() > 1:
		tree.root.content_scale_size = shown
		await tree.process_frame
		await tree.process_frame
	return problems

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
## arrow go on past its first or last entry.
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
		if _usable(control) and not reached.has(control):
			problems.append("%s cannot be reached with the arrows" % menu.get_path_to(control))
	return problems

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
