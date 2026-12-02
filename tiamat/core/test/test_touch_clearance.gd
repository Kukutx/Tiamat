extends GutTest

## A HUD line at the top of the view kept clear of the touch controls
## (`TouchClearance`): the corner button a menu or a talk shows sits at the top
## right, over the end of the time there; the line draws back from it, never
## rises out of the view, and a line that shrinks to fit settles in the room
## left instead of measuring itself again each frame.

const LOCK := &"test_touch_clearance"

var _hud: CanvasLayer

func before_each() -> void:
	InputPrompts.call("_set_using_touch", false)
	TouchControls._process(0.0)
	_hud = CanvasLayer.new()
	add_child_autofree(_hud)

func after_each() -> void:
	InputLock.unlock(LOCK)
	InputPrompts.call("_set_using_touch", false)
	TouchControls._process(0.0)

func test_a_line_at_the_top_right_draws_back_from_the_corner_button() -> void:
	var line := _top_line("Spring 1  08:06 · Clear")
	var laid_out := line.get_global_rect()
	_open_something()
	var corner := _corner()
	assert_true(corner.intersects(laid_out), "the corner button sits on the line's end")
	var rect := line.get_global_rect()
	assert_almost_eq(rect.end.x, corner.position.x, 0.5, "its right side draws back to the button")
	assert_eq(rect.position.y, laid_out.position.y, "at the same height")
	InputLock.unlock(LOCK)
	TouchControls._process(0.0)
	assert_eq(line.get_global_rect(), laid_out, "the button gone, the line goes back")

func test_a_line_at_the_top_with_no_room_left_draws_back_rather_than_rise_out_of_the_view() -> void:
	var line := _top_line("")
	line.clip_text = false
	# Wider than it is laid out, it grows to the left, as the time does.
	line.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	var clearance := line.get_child(0) as TouchClearance
	_open_something()
	var corner := _corner()
	# From the top of the view down to the button's bottom: above the button
	# there is no room for it, whatever the game's view.
	line.offset_top = 0.0
	line.offset_bottom = corner.end.y
	clearance.refresh()
	var room := corner.position.x - line.get_global_rect().position.x
	line.text = "W".repeat(200)
	await get_tree().process_frame
	assert_gt(line.get_global_rect().size.x, room, "the text needs more room than the button leaves")
	assert_eq(clearance.get_risen(), 0.0, "rising above the button would take it out of the view")
	assert_gte(line.get_global_rect().position.y, 0.0)
	assert_almost_eq(line.get_global_rect().end.x, corner.position.x, 0.5, "it draws back instead")

func test_a_line_that_shrinks_to_fit_settles_in_the_room_left() -> void:
	var line := HudLine.new()
	line.shrinks_to_fit = true
	line.add_theme_font_size_override(&"font_size", 16)
	_lay_out_at_the_top(line)
	line.text = "W".repeat(40)
	_open_something()
	for _frame: int in 3:
		await get_tree().process_frame
	var sizes: Array[Vector2] = []
	line.resized.connect(func() -> void: sizes.append(line.size))
	for _frame: int in 5:
		await get_tree().process_frame
	assert_eq(sizes, [] as Array[Vector2], "once drawn back it stays, its text shrunk to the room")
	assert_almost_eq(line.get_global_rect().end.x, _corner().position.x, 0.5)

# A line along the top of the view, right-aligned as the time is, kept clear
# of the touch controls.
func _top_line(text: String) -> Label:
	var line := Label.new()
	line.text = text
	line.clip_text = true
	_lay_out_at_the_top(line)
	return line

func _lay_out_at_the_top(line: Label) -> void:
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	line.anchor_left = 0.5
	line.anchor_right = 1.0
	line.offset_left = 0.0
	line.offset_right = 0.0
	line.offset_top = 6.0
	line.offset_bottom = 30.0
	_hud.add_child(line)
	line.add_child(TouchClearance.new())

# Opens something over play (a lock, as a menu or a talk takes), so the
# touch controls show only the corner button, which goes back.
func _open_something() -> void:
	InputPrompts.call("_set_using_touch", true)
	InputLock.lock(LOCK)
	TouchControls._process(0.0)
	assert_eq(TouchControls.back_action(), &"ui_cancel")

func _corner() -> Rect2:
	return (TouchControls.get_node("Back") as Control).get_global_rect()
