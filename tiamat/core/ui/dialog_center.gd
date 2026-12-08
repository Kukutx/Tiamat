class_name DialogCenter
extends RefCounted

## Keeps every dialog window of the game (an `AcceptDialog`: a question before
## a load, a quit, a sale) in the middle of its view while it shows, as the
## view changes shape: a window resized, a tablet turned, a phone's screen
## split. The engine places a dialog it embeds in the game's view once, as it
## opens (`popup_centered()`), and leaves it there: a view that narrowed cut
## it off at its side, one that grew left it off its middle, and a dialog
## that grew as its lines wrapped hung below the middle. A dialog the system
## shows as a window of its own is the system's to place.

## The meta of a dialog kept in the middle.
const WATCHED := &"keeps_to_middle"
## The meta of a dialog that shows: the view it follows.
const FOLLOWED := &"followed_view"

## Keeps every dialog window in `tree`, and every one added to it later, in
## the middle of its view (`adopt()`); with `on` false, stops watching for new
## ones (the dialogs adopted stay so).
static func watch(tree: SceneTree, on := true) -> void:
	if not on:
		if tree.node_added.is_connected(_on_node_added):
			tree.node_added.disconnect(_on_node_added)
		return
	if not tree.node_added.is_connected(_on_node_added):
		tree.node_added.connect(_on_node_added)
	for node: Node in tree.root.find_children("*", "AcceptDialog", true, false):
		adopt(node as AcceptDialog)

## Keeps `dialog` in the middle of its view while it shows, once.
static func adopt(dialog: AcceptDialog) -> void:
	if dialog.has_meta(WATCHED):
		return
	dialog.set_meta(WATCHED, true)
	dialog.visibility_changed.connect(_follow.bind(dialog))
	dialog.tree_exiting.connect(_stop.bind(dialog))
	_follow(dialog)

static func _on_node_added(node: Node) -> void:
	if node is AcceptDialog:
		adopt(node as AcceptDialog)

# Follows the view `dialog` is embedded in, and its own size, while it
# shows, and stops as it hides: a dialog whose lines wrap as it opens grows
# after the engine placed it, about its top.
static func _follow(dialog: AcceptDialog) -> void:
	if not dialog.visible or not dialog.is_inside_tree():
		_stop(dialog)
		return
	var view := _view_of(dialog)
	if view == null:
		return
	var center := _center.bind(dialog)
	if not view.size_changed.is_connected(center):
		view.size_changed.connect(center)
		dialog.size_changed.connect(center)
		dialog.set_meta(FOLLOWED, view)
	_center(dialog)

# Stops following the view `dialog` followed, as it hides or leaves the tree.
static func _stop(dialog: AcceptDialog) -> void:
	if not dialog.has_meta(FOLLOWED):
		return
	var view := dialog.get_meta(FOLLOWED) as Viewport
	dialog.remove_meta(FOLLOWED)
	var center := _center.bind(dialog)
	if dialog.size_changed.is_connected(center):
		dialog.size_changed.disconnect(center)
	if is_instance_valid(view) and view.size_changed.is_connected(center):
		view.size_changed.disconnect(center)

# Puts `dialog` in the middle of the view it is embedded in.
static func _center(dialog: AcceptDialog) -> void:
	var view := _view_of(dialog)
	if view == null or not dialog.visible:
		return
	var rect := view.get_visible_rect()
	dialog.position = Vector2i((rect.position + (rect.size - Vector2(dialog.size)) / 2.0).round())

# The view `dialog` is embedded in, or null where the system shows it as a
# window of its own.
static func _view_of(dialog: AcceptDialog) -> Viewport:
	if not dialog.is_inside_tree() or not dialog.is_embedded():
		return null
	var view := dialog.get_parent().get_viewport()
	while view != null and not view.gui_embed_subwindows:
		view = view.get_parent().get_viewport() if view.get_parent() != null else null
	return view
