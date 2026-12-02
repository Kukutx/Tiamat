extends GutTest

## Where the touch controls sit (`TouchLayout`) and what their buttons show
## (`TouchControlsService`): in a view from a tablet's to a wide phone's, in
## all of it or the least of it a notch leaves clear, at each size the player
## picks and with the stick on either side, no two controls touch and each
## lies in the clear part; a tablet's taller view shows more of the game, its
## controls as large as a 16:9 phone's; a tap between two buttons presses the nearer one;
## and a button shows its control's short name (`ControlAction.short_name`)
## where it has one, in the player's language.

## Views as tall as a game's: a tablet's 4:3, 16:9 and a wide phone's 20:9.
const VIEWS: Array[Vector2] = [Vector2(360, 270), Vector2(480, 270), Vector2(600, 270)]

var _touch_size: GameSettingsService.TouchSize
var _interact: ControlAction
var _short_name := ""
var _in_reach := false

func before_each() -> void:
	_touch_size = GameSettings.touch_size
	_interact = GameSettings.bindings.get_control(&"interact")
	_short_name = _interact.short_name
	# Shown at all times, as a game whose interact shows only in reach of
	# something to use would not.
	_in_reach = _interact.touch_button_in_reach
	_interact.touch_button_in_reach = false

func after_each() -> void:
	GameSettings.touch_size = _touch_size
	_interact.short_name = _short_name
	_interact.touch_button_in_reach = _in_reach
	TouchControls._game_actions_known = false
	InputPrompts.call("_set_using_touch", false)
	TouchControls._process(0.0)

func test_no_two_controls_touch_in_any_view_at_any_size_on_either_side() -> void:
	var problems := PackedStringArray()
	for view: Vector2 in VIEWS:
		# The whole view, and the least of it the controls keep to (a strip
		# a notch cuts off at either side, `TouchControls.safe_rect()`).
		var narrowest := view.x * 0.6
		for clear: Rect2 in [Rect2(Vector2.ZERO, view), Rect2(view.x - narrowest, 0, narrowest, view.y), Rect2(0, 0, narrowest, view.y)]:
			for touch_size: int in GameSettingsService.TouchSize.size():
				GameSettings.touch_size = touch_size as GameSettingsService.TouchSize
				for stick_right: bool in [false, true]:
					for buttons: int in TouchLayout.MAX_BUTTONS + 1:
						var places := TouchLayout.place(view, clear, buttons, true, GameSettings.get_touch_scale(), stick_right)
						var where := "%s in %s, size %d, stick %s, %d buttons" % [view, clear, touch_size, "right" if stick_right else "left", buttons]
						problems.append_array(_clashes(places, clear, where))
	assert_eq(problems, PackedStringArray(), "\n".join(problems))

func test_a_tablet_s_taller_view_shows_more_of_the_game_not_larger_controls() -> void:
	var phone := TouchLayout.place(Vector2(480, 270), Rect2(0, 0, 480, 270), 2)
	var tablet := TouchLayout.place(Vector2(480, 360), Rect2(0, 0, 480, 360), 2)
	for index: int in phone.size():
		assert_almost_eq(tablet[index].size, phone[index].size, Vector2.ONE * 0.01, "control %d as large as on a 16:9 phone as wide" % index)
	assert_almost_eq(360.0 - tablet[0].end.y, 270.0 - phone[0].end.y, 0.01, "the stick as far from the bottom")
	assert_eq(TouchLayout.get_unit(Vector2(600, 270)), 270.0, "a wider phone's sizes against its height")
	assert_eq(TouchLayout.get_unit(Vector2(270, 480)), 480.0, "and so does a view held upright")

func test_a_tap_between_two_buttons_presses_the_nearer() -> void:
	var view := VIEWS[1]
	var places := TouchLayout.place(view, Rect2(Vector2.ZERO, view), 2)
	var buttons: Array[TouchButton] = []
	for place: Rect2 in places.slice(2):
		var button := TouchButton.new()
		button.position = place.position
		button.size = place.size
		button.radius = place.size.x * 0.5
		buttons.append(autofree(button))
	var first := buttons[0]
	var second := buttons[1]
	# At either end of where both buttons reach, on the line between their
	# centers: where the second's reach begins, nearer the first's edge, and
	# where the first's ends, nearer the second's.
	var toward_second := first.get_center().direction_to(second.get_center())
	var apart := first.get_center().distance_to(second.get_center())
	var by_first := first.get_center() + toward_second * (apart - second.radius * TouchButton.REACH + 0.5)
	var by_second := first.get_center() + toward_second * (first.radius * TouchButton.REACH - 0.5)
	for point: Vector2 in [by_first, by_second]:
		assert_true(first.reaches(point) and second.reaches(point), "both buttons reach %s" % point)
	assert_eq(TouchButton.nearest(buttons, by_first), first, "a tap by the first button presses it")
	assert_eq(TouchButton.nearest(buttons, by_second), second, "a tap by the second button presses it")
	second.visible = false
	assert_eq(TouchButton.nearest(buttons, by_second), first, "a hidden button presses nothing")
	assert_null(TouchButton.nearest(buttons, Vector2(-100, -100)), "a tap far from both presses neither")

func test_a_button_shows_its_control_s_short_name_in_the_player_s_language() -> void:
	_interact.short_name = ""
	add_child_autofree((load("res://tiamat/core/ui/pause_menu.tscn") as PackedScene).instantiate())
	InputPrompts.call("_set_using_touch", true)
	TouchControls._game_actions_known = false
	TouchControls._process(0.0)
	var button := TouchControls.get_node("Button_interact") as TouchButton
	assert_eq(button.label, GameSettings.bindings.get_label(&"interact"), "the button shows the control's name")
	_interact.short_name = "Probe"
	GameSettings.locale_changed.emit(GameSettings.locale)
	assert_eq(button.label, "Probe", "or its short name where it has one, named anew as the language changes")
	assert_eq(GameSettings.bindings.get_button_label(&"interact"), "Probe")

# What is wrong with the controls placed at `places` (the stick, the corner
# button, then the buttons) in the clear part `clear` of a view: one beyond
# it, or two whose circles meet.
static func _clashes(places: Array[Rect2], clear: Rect2, where: String) -> PackedStringArray:
	var problems := PackedStringArray()
	for index: int in places.size():
		if not clear.encloses(places[index]):
			problems.append("%s: control %d %s lies beyond the clear part" % [where, index, places[index]])
		for other: int in range(index + 1, places.size()):
			var a := places[index]
			var b := places[other]
			var apart := a.get_center().distance_to(b.get_center())
			if apart < (a.size.x + b.size.x) * 0.5:
				problems.append("%s: controls %d and %d meet (%s, %s)" % [where, index, other, a, b])
	return problems
