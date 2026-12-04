class_name FocusSkip
extends Node

## The focus moves past a disabled button. An arrow, the d-pad, the stick or
## Tab that would take it from a button onto a disabled one (a choice still
## locked, a battle's command with no target) takes it on the same way to the
## next control that is open, as though the disabled ones were not there;
## with none that way, the focus stays where it was, as at the end of a list.
## The engine moves the focus onto a disabled button, where a press does
## nothing, and a menu that then gives it on (`MenuLayer.focus_past()`) gives
## it to the button after, so a player pressing up through a list with a
## locked row went back down and never reached the rows above it.
##
## It acts before the engine moves the focus (in its `_input()`, once the
## game's nodes have read the press, before the controls do), and only from a
## button, which never takes a direction for itself as a slider or a list
## does. A button disabled with the focus on
## it is the menu's to give on (`MenuLayer`).
##
## `InputPrompts` keeps one (`InputPromptService.focus_skip`).

## The steps the engine moves the focus by, and the side each takes it to: a
## `Side`, or -1 for the next in the focus order (Tab), -2 for the one before.
const SIDES: Dictionary[StringName, int] = {
	&"ui_up": SIDE_TOP,
	&"ui_down": SIDE_BOTTOM,
	&"ui_left": SIDE_LEFT,
	&"ui_right": SIDE_RIGHT,
	&"ui_focus_next": -1,
	&"ui_focus_prev": -2,
}
## The most controls a step goes past.
const MAX_SKIPPED := 64

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

func _input(event: InputEvent) -> void:
	# A click is never a step of the focus, though a control bound to a mouse
	# button may lend it to a direction (`ControlBindings`).
	if event is InputEventMouse:
		return
	var from := get_viewport().gui_get_focus_owner() as BaseButton
	if from == null:
		return
	for action: StringName in SIDES:
		# As the engine reads a step of the focus: a key as it goes down or
		# repeats, with no other key held with it; a stick once a flick.
		if ControlAction.is_press(event, action, true) and event.is_action(action, true):
			var next := _neighbor(from, SIDES[action])
			if next is BaseButton and (next as BaseButton).disabled:
				get_viewport().set_input_as_handled()
				var open := past(from, SIDES[action])
				if open != null:
					open.grab_focus()
			return

## The control the focus goes to from `from` toward `side` (a `Side`; -1 the
## next in the focus order, -2 the one before) past the disabled buttons on
## the way, or null where none is open that way.
static func past(from: Control, side: int) -> Control:
	var seen: Array[Control] = [from]
	var at := _neighbor(from, side)
	while at != null and not seen.has(at) and seen.size() <= MAX_SKIPPED:
		if not (at is BaseButton and (at as BaseButton).disabled):
			return at
		seen.append(at)
		at = _neighbor(at, side)
	return null

# The control the engine moves the focus to from `control` toward `side`.
static func _neighbor(control: Control, side: int) -> Control:
	match side:
		-1:
			return control.find_next_valid_focus()
		-2:
			return control.find_prev_valid_focus()
	return control.find_valid_focus_neighbor(side as Side)
