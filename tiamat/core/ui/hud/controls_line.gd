class_name ControlsLine
extends HudLine

## The controls the player has at hand, named as they press them on the device
## in use, each with what it does: "WASD move · E use", a name that is a word
## of the language in its marks ("【左摇杆 / 十字键】移动 · A 使用"). A control is an action
## (`interact`), `move`, actions pressed as one (`quick_save/quick_load`) or a
## prompt a module names (`InputPrompts.get_prompt()`); one the player cannot
## press right now is left out. On a touchscreen the line has nothing to tell,
## as the `TouchControls` show the controls.

## Control -> what it does, in the order shown.
@export var hints: Dictionary[StringName, String] = {
	&"move": "move",
	&"interact": "use",
	&"quick_save": "save",
	&"quick_load": "load",
}

func _watch() -> void:
	watch(InputPrompts.prompts_changed)

func _get_parts() -> PackedStringArray:
	var parts := PackedStringArray()
	# On touch the buttons on the screen name themselves.
	if InputPrompts.using_touch:
		return parts
	for control: StringName in hints:
		var prompt := InputPrompts.get_prompt(control)
		if not prompt.is_empty():
			parts.append(GameText.close_cjk_spaces("%s %s" % [GameText.control(prompt), tr(hints[control])]))
	return parts
