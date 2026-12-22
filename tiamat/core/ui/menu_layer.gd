class_name MenuLayer
extends CanvasLayer

## A menu over the world, which the core's and the modules' menus extend. It
## stays hidden until it shows (`show_menu()`), pauses the world and holds the
## player's controls while it shows (an `InputLock` lock named `menu_id`,
## given back when the menu leaves the tree), and `ui_cancel` closes it while
## the menu is on top (`InputLock.is_top()`). Its opening and closing are
## told as `GameEvents.menu_opened` and `menu_closed`, which the game's menu
## sounds play on (`GameAudio`). A menu is found by its id as a group:
## `get_tree().get_first_node_in_group(&"shop_menu")`; a thing of the world
## that opens one (a shop's stand) takes it with `find_or_add()`, so the game
## need not put the menu in its HUD.
##
## A menu passes its id to the constructor (`super(&"shop_menu")` in its
## `_init()`), opens with arguments of its own and then calls `show_menu()`.
##
## While it shows, a button of it that is disabled with the focus on it (a
## purchase made with it that the player can no longer afford) gives the
## focus on (`focus_past()`), and while it is on top with nothing in focus (a
## question over it just closed, a tap beside its buttons), the control of it
## that had the focus last takes it back, or its first open one: so a gamepad
## never rests on a button that does nothing, nor has nothing to move from.
## As it closes, the control outside it that had the focus as it opened (a
## minigame's button under the pause menu that opened as the player looked
## away) takes it back, where nothing else took it meanwhile.

## Emitted when the menu closes.
signal closed

## The meta of a list's button that names its entry (a recipe's id), so a list
## rebuilt after a press gives the focus back to the same entry
## (`focused_key()`, `focus_kept()`).
const FOCUS_KEY := &"focus_key"
## The widest and tallest an entry's icon draws in a list (`list_button()`,
## `refill_list()`): a smaller icon keeps its size, a larger one shrinks, so a
## large texture does not make the rows tall.
const LIST_ICON_SIZE := 24
## The theme type of a menu's quieter lines (the note under a choice, an
## achievement's description and progress), a variation of Label: a game's
## theme that gives it a `font_color` colours them (`quieten()`), as the core's
## theme does; one that declares it a variation of Label may style the rest of
## them too.
const NOTE_LABEL := &"NoteLabel"
## The colour of those lines where the game's theme names none for them.
const NOTE_COLOR := Color(0.78, 0.78, 0.84)

## The menu's name: its group and the reason of its lock.
var menu_id: StringName

# The control of the menu that had the focus last.
var _last_focus: Control
# The control outside the menu that had the focus as it opened.
var _focus_before: Control

func _init(id: StringName) -> void:
	menu_id = id
	add_to_group(id)
	# It works while the world it pauses stands still.
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false

## The menu `id` of the running game (the first of its group: one a game's
## HUD or location holds, with the game's own look), or else one of
## `scene_path` that `host` adds the first time it is wanted and keeps for the
## next: so a thing of the world that opens a menu (a shop's stand, a chest)
## works in any game that places it. Null when `host` is not in the tree.
static func find_or_add(host: Node, id: StringName, scene_path: String) -> MenuLayer:
	if not host.is_inside_tree():
		return null
	var menu := host.get_tree().get_first_node_in_group(id) as MenuLayer
	if menu != null:
		return menu
	menu = (load(scene_path) as PackedScene).instantiate() as MenuLayer
	host.add_child(menu)
	return menu

## A button for one entry of a menu's list (a recipe, an item to buy): its
## text wraps at the menu's width instead of widening the menu past the view,
## after `icon` (the item's, say), if any, and so does its tooltip within the
## view (`ListButton`).
static func list_button(text := "", icon: Texture2D = null) -> Button:
	var button := ListButton.new()
	button.text = text
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.icon = icon
	button.add_theme_constant_override(&"icon_max_width", LIST_ICON_SIZE)
	return button

## Draws `label` as a quieter line of a menu (`NOTE_LABEL`): in the
## `font_color` a theme gives that type, or in `NOTE_COLOR` where none does.
## Called once the label is in its menu, a theme the menu's scene gives counts
## as well as the game's.
static func quieten(label: Label) -> void:
	# Asked before the label takes the type, so only a theme that names the
	# type itself answers, not the colour every theme gives a Label.
	var colour := label.get_theme_color(&"font_color", NOTE_LABEL) if label.has_theme_color(&"font_color", NOTE_LABEL) else NOTE_COLOR
	label.theme_type_variation = NOTE_LABEL
	label.add_theme_color_override(&"font_color", colour)

## Gives `control` the focus. In a list that scrolls to the focus (a
## `ScrollContainer` with `follow_focus`), the list then shows it once the
## menu has its size: a menu that just showed, or just built its list, is not
## laid out yet, and a list scrolled to the focus then sits off by a row, its
## top row out of sight. A control the list shows from its top opens the list
## at its top, and so does a list the focus leaves at once (a locked button,
## which gives it on to the menu's Close).
static func focus(control: Control) -> void:
	control.grab_focus()
	var scroll := _scroll_of(control)
	if scroll == null:
		return
	await control.get_tree().process_frame
	# The menu may have gone with its scene meanwhile (back to the title).
	if not is_instance_valid(control) or not is_instance_valid(scroll) or not control.is_inside_tree():
		return
	if not control.has_focus():
		var owner := control.get_viewport().gui_get_focus_owner()
		if owner == null or not scroll.is_ancestor_of(owner):
			scroll.scroll_vertical = 0
		return
	var content := scroll.get_child(0) as Control
	var top := control.get_global_rect().position.y - content.get_global_rect().position.y
	if top + control.size.y <= scroll.size.y:
		scroll.scroll_vertical = 0
	else:
		scroll.ensure_control_visible(control)

## What names the entry whose button has the focus in `menu`'s view (its
## `FOCUS_KEY` meta), or null: a menu reads it before it rebuilds its list.
static func focused_key(menu: Node) -> Variant:
	var owner := menu.get_viewport().gui_get_focus_owner() if menu.is_inside_tree() else null
	return owner.get_meta(FOCUS_KEY) if owner != null and owner.has_meta(FOCUS_KEY) else null

## Gives the focus, in a list just rebuilt, back to the button of `buttons`
## whose `FOCUS_KEY` meta is `key`, or, while that one is not open (disabled,
## or not shown: a row a menu hides), to the next that is, else the nearest
## open one before it; with no such button, to the first open one; with none,
## to `fallback`. So the player who crafts or buys stays on the entry they
## pressed, and a pad never lands on a button the player cannot see.
static func focus_kept(buttons: Array[Button], key: Variant, fallback: Control) -> void:
	var at := -1
	if key != null:
		for index: int in buttons.size():
			if buttons[index].has_meta(FOCUS_KEY) and buttons[index].get_meta(FOCUS_KEY) == key:
				at = index
				break
	var order: Array = range(buttons.size()) if at < 0 else range(at, buttons.size()) + range(at - 1, -1, -1)
	for index: int in order:
		if buttons[index].is_visible_in_tree() and not buttons[index].disabled:
			focus(buttons[index])
			return
	focus(fallback)

## Gives the focus on from `button`, a button of a list just disabled: to the
## next button of its list (its parent) that is open (shown, not disabled,
## taking the focus), else the nearest open one before it; with none, to
## `fallback`, if any.
static func focus_past(button: BaseButton, fallback: Control = null) -> void:
	var list := button.get_parent()
	var at := button.get_index()
	var order: Array = range(at + 1, list.get_child_count()) + range(at - 1, -1, -1)
	for index: int in order:
		var next := list.get_child(index) as BaseButton
		if next != null and next.is_visible_in_tree() and not next.disabled and next.focus_mode != Control.FOCUS_NONE:
			focus(next)
			return
	if fallback != null:
		focus(fallback)

## Has the arrows go through `controls` in their order: down from each to the
## next and up back, or right and left when `across`. The layout alone sends
## an arrow to the nearest control that way, which skips one where another
## stands nearer: an entry scrolled out of sight under a list's next button
## lost to the Close below the list, a button beside another under a wide list
## lost to the list. The ends keep the layout's way out; a list rebuilt is
## chained again.
static func chain_focus(controls: Array[Control], across := false) -> void:
	var before := SIDE_LEFT if across else SIDE_TOP
	var after := SIDE_RIGHT if across else SIDE_BOTTOM
	for index: int in controls.size():
		var control := controls[index]
		control.set_focus_neighbor(before, control.get_path_to(controls[index - 1]) if index > 0 else NodePath())
		control.set_focus_neighbor(after, control.get_path_to(controls[index + 1]) if index < controls.size() - 1 else NodePath())

## Fills `list` with `rows`, each {"text": what the entry reads, "key": what
## names it, its metadata, and an optional "icon" drawn before the text},
## keeping selected the entry whose key was, or, once it is gone, the entry
## now in its place: a list that changes as the player moves its items (a
## chest, a shipping bin) keeps their pick. An icon larger than
## `LIST_ICON_SIZE` makes the list draw its icons at that size, unless the
## list has a `fixed_icon_size` of its own.
static func refill_list(list: ItemList, rows: Array[Dictionary]) -> void:
	var selected := list.get_selected_items()
	var kept_index := int(selected[0]) if not selected.is_empty() else -1
	var kept_key: Variant = list.get_item_metadata(kept_index) if kept_index >= 0 else null
	list.clear()
	for row: Dictionary in rows:
		var icon := row.get("icon") as Texture2D
		if icon != null and list.fixed_icon_size == Vector2i.ZERO and maxi(icon.get_width(), icon.get_height()) > LIST_ICON_SIZE:
			list.fixed_icon_size = Vector2i(LIST_ICON_SIZE, LIST_ICON_SIZE)
		var index := list.add_item(String(row["text"]), icon)
		list.set_item_metadata(index, row["key"])
		if kept_key != null and row["key"] == kept_key:
			kept_index = index
	if kept_index >= 0 and list.item_count > 0:
		list.select(mini(kept_index, list.item_count - 1))
		list.ensure_current_is_visible()

## Sets the name at the start of each row under `root` (a row: a box whose
## first part is a `Label`, as "Music" before its slider) in by as much as
## `switch`, a button of the same menu, sets in its words, so the names of
## the rows and the words of the switches between them start in one line in
## whatever theme the game draws with.
static func line_up_names(root: Node, switch: Button) -> void:
	var inset := switch.get_theme_stylebox(&"normal").get_margin(SIDE_LEFT)
	for row: Node in root.find_children("*", "BoxContainer", true, false):
		var label: Label = row.get_child(0) as Label if row.get_child_count() > 0 else null
		if label == null or (row as BoxContainer).vertical:
			continue
		var room := StyleBoxEmpty.new()
		room.content_margin_left = inset
		label.add_theme_stylebox_override(&"normal", room)

# The nearest list around `control` that scrolls to the focus, or null.
static func _scroll_of(control: Control) -> ScrollContainer:
	var node := control.get_parent()
	while node != null:
		if node is ScrollContainer and (node as ScrollContainer).follow_focus:
			return node as ScrollContainer
		node = node.get_parent()
	return null

## Whether the menu shows.
func is_open() -> bool:
	return visible

## Shows the menu over the paused world, holding the player's controls.
func show_menu() -> void:
	var opened := not visible
	if opened:
		var owner := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
		_focus_before = owner if owner != null and not is_ancestor_of(owner) else null
	visible = true
	InputLock.lock(menu_id, true, self)
	# Each frame, whatever the menu does in its own: one that extends it may
	# have a `_process()` of its own.
	if is_inside_tree() and not get_tree().process_frame.is_connected(_keep_focus_open):
		get_tree().process_frame.connect(_keep_focus_open)
	if opened:
		GameEvents.menu_opened.emit(menu_id)

## Hides the menu and gives the controls back.
func close() -> void:
	if not visible:
		return
	visible = false
	InputLock.unlock(menu_id)
	if is_inside_tree() and get_tree().process_frame.is_connected(_keep_focus_open):
		get_tree().process_frame.disconnect(_keep_focus_open)
	_give_focus_back()
	GameEvents.menu_closed.emit(menu_id)
	closed.emit()

# Gives the focus back to the control outside the menu that had it as the
# menu opened, where nothing outside the menu took it meanwhile and that
# control can still take it (it shows, and is no disabled button): what the
# menu opened over is played with the same keys and pad again.
func _give_focus_back() -> void:
	var before := _focus_before
	_focus_before = null
	if not is_inside_tree() or not is_instance_valid(before) or not before.is_inside_tree() or not _is_open_control(before):
		return
	var owner := get_viewport().gui_get_focus_owner()
	if owner == null or is_ancestor_of(owner):
		focus(before)

# Each frame the menu shows: gives the focus on from a button of the menu
# disabled with the focus on it (`focus_past()`), to the menu's first open
# control where its list has none; and, on top with nothing in focus and no
# dialog window over it, back to the control that had it last, or the first
# open one.
func _keep_focus_open() -> void:
	if not visible or not is_inside_tree():
		return
	var viewport := get_viewport()
	var focus_owner := viewport.gui_get_focus_owner()
	if focus_owner != null:
		if not is_ancestor_of(focus_owner):
			return
		if _is_open_control(focus_owner):
			_last_focus = focus_owner
		elif focus_owner is BaseButton and (focus_owner as BaseButton).disabled:
			focus_past(focus_owner as BaseButton, _first_open_control())
		return
	if not InputLock.is_top(self) or not viewport.get_embedded_subwindows().is_empty():
		return
	var back := _last_focus if is_instance_valid(_last_focus) and is_ancestor_of(_last_focus) and _is_open_control(_last_focus) else _first_open_control()
	if back != null:
		focus(back)

# The first control of the menu the player can focus and use, or null.
func _first_open_control() -> Control:
	for node: Node in find_children("*", "Control", true, false):
		if _is_open_control(node as Control):
			return node as Control
	return null

# Whether the menu may give `control` the focus: it shows, takes the focus,
# and is neither a disabled button nor a text field, which would raise a
# phone's keyboard the player put away.
static func _is_open_control(control: Control) -> bool:
	if control is LineEdit or control is TextEdit:
		return false
	return control.is_visible_in_tree() and control.focus_mode == Control.FOCUS_ALL and not (control is BaseButton and (control as BaseButton).disabled)

func _unhandled_input(event: InputEvent) -> void:
	if visible and InputLock.is_top(self) and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()
