extends GutTest

## A dialog window keeps to the middle of the view while it shows, as the
## view changes shape (`DialogCenter`): a view made narrower than the one it
## opened in leaves it whole, and a taller one keeps it in the middle. One
## that hides, or leaves the tree while it shows, stops following the view.

var _shape := Vector2i.ZERO

func before_each() -> void:
	_shape = get_tree().root.content_scale_size

func after_each() -> void:
	get_tree().root.content_scale_size = _shape
	await wait_process_frames(1)

func test_a_dialog_keeps_to_the_middle_as_the_view_changes() -> void:
	var base := Vector2i(get_tree().root.get_visible_rect().size)
	get_tree().root.content_scale_size = Vector2i(base.x * 3 / 2, base.y)
	await wait_process_frames(1)
	var dialog := await _open()
	assert_eq(_off_middle(dialog), Vector2.ZERO, "it opens in the middle")
	for shape: Vector2i in [base, Vector2i(base.x, base.y * 4 / 3), Vector2i(base.x * 3 / 2, base.y)]:
		get_tree().root.content_scale_size = shape
		await wait_process_frames(1)
		assert_eq(_off_middle(dialog), Vector2.ZERO, "in the middle of a view of %s" % shape)
		assert_true(get_tree().root.get_visible_rect().encloses(Rect2(dialog.position, dialog.size)), "whole in a view of %s" % shape)

func test_a_dialog_stops_following_the_view_as_it_hides_or_leaves() -> void:
	var view := get_tree().root
	var followers := view.size_changed.get_connections().size()
	var dialog := await _open()
	assert_eq(view.size_changed.get_connections().size(), followers + 1, "a dialog that shows follows the view")
	dialog.hide()
	assert_eq(view.size_changed.get_connections().size(), followers, "one that hides stops")
	dialog.popup_centered()
	await wait_process_frames(1)
	assert_eq(view.size_changed.get_connections().size(), followers + 1, "and follows again as it shows again")
	remove_child(dialog)
	assert_eq(view.size_changed.get_connections().size(), followers, "one taken out of the tree while it shows stops")
	view.content_scale_size = Vector2i(view.get_visible_rect().size) + Vector2i(0, 40)
	await wait_process_frames(1)

# A question of a few lines, as wide as part of the view, shown as a menu
# pops one up: its lines wrap as it opens, so it grows after the engine
# placed it.
func _open() -> ConfirmationDialog:
	var dialog := ConfirmationDialog.new()
	dialog.dialog_text = "Fixture question that runs long enough to wrap onto a few lines of the dialog"
	dialog.dialog_autowrap = true
	add_child_autofree(dialog)
	dialog.popup_centered(Vector2i(int(get_tree().root.get_visible_rect().size.x * 0.6), 0))
	await wait_process_frames(1)
	return dialog

# How far the middle of `dialog` sits from the middle of the view, rounded
# to whole pixels as a window's position is.
func _off_middle(dialog: Window) -> Vector2:
	var view := get_tree().root.get_visible_rect()
	var off := Vector2(dialog.position) + Vector2(dialog.size) / 2.0 - view.get_center()
	return Vector2(absf(off.x), absf(off.y)).snappedf(1.0) if off.length() > 1.0 else Vector2.ZERO
