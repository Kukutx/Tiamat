class_name DialogBack
extends RefCounted

## Has every dialog window of the game (an `AcceptDialog`: a question before
## a load, a quit, a sale) close at Back from any device. Godot's closes at
## Escape alone (it reads `ui_cancel` from a key), so a pad's back button left
## one open, and so did the corner button of the touch controls
## (`TouchControls.go_back()`, which presses `ui_cancel`), and Android's back
## button: a player without a keyboard could only answer it. Back cancels a
## dialog that asks (a `ConfirmationDialog`, as its Cancel button does) and
## closes one that tells, unless the dialog keeps open at Escape too
## (`dialog_close_on_escape` off).
##
## A finger that touches the screen beside a dialog that blocks the rest
## (`exclusive`, as a question is) takes the focus from it in the engine,
## and with it every key, pad button and Back after: Android's back button
## and the corner button then left it open. A dialog takes the focus back
## while it shows and no other window of its view holds it.

## The action that closes a dialog window.
const BACK_ACTION := &"ui_cancel"
## The meta of a dialog that closes at Back.
const WATCHED := &"closes_at_back"

## Has every dialog window in `tree`, and every one added to it later, close
## at Back (`adopt()`); with `on` false, stops (the dialogs adopted stay so).
static func watch(tree: SceneTree, on := true) -> void:
	if not on:
		if tree.node_added.is_connected(_on_node_added):
			tree.node_added.disconnect(_on_node_added)
		return
	if not tree.node_added.is_connected(_on_node_added):
		tree.node_added.connect(_on_node_added)
	for node: Node in tree.root.find_children("*", "AcceptDialog", true, false):
		adopt(node as AcceptDialog)

## Has `dialog` close at Back from any device, once.
static func adopt(dialog: AcceptDialog) -> void:
	if dialog.has_meta(WATCHED):
		return
	dialog.set_meta(WATCHED, true)
	dialog.window_input.connect(_on_dialog_input.bind(dialog))
	dialog.focus_exited.connect(_keep_focus.bind(dialog))

static func _on_node_added(node: Node) -> void:
	if node is AcceptDialog:
		adopt(node as AcceptDialog)

# Takes the focus back, once the event that took it is done, for `dialog`
# that blocks the rest of its view, while it shows and no other window of the
# view (a dialog over it) has the focus.
static func _keep_focus(dialog: AcceptDialog) -> void:
	await dialog.get_tree().process_frame
	if not is_instance_valid(dialog) or not dialog.visible or not dialog.exclusive or not dialog.is_inside_tree():
		return
	for window: Window in dialog.get_parent().get_viewport().get_embedded_subwindows():
		if window.has_focus():
			return
	dialog.grab_focus()

# A key is the engine's to read: it closes the dialog at Escape itself.
static func _on_dialog_input(event: InputEvent, dialog: AcceptDialog) -> void:
	if event is InputEventKey or not dialog.visible or not dialog.dialog_close_on_escape or not event.is_action_pressed(BACK_ACTION):
		return
	dialog.set_input_as_handled()
	var question := dialog as ConfirmationDialog
	if question != null:
		question.get_cancel_button().pressed.emit()
	else:
		dialog.hide()
