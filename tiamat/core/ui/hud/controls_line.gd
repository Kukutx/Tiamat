class_name ControlsLine
extends HudLine

## The controls the player has at hand, named as they press them on the device
## in use, each with what it does: "WASD move · E use", a name that is a word
## of the language in its marks ("【左摇杆 / 十字键】移动 · A 使用"). A control is an action
## (`interact`), `move`, actions pressed as one (`quick_save/quick_load`) or a
## prompt a module names (`InputPrompts.get_prompt()`); one the player cannot
## press right now is left out. On a touchscreen the line has nothing to tell,
## as the `TouchControls` show the controls. A line that stretches across its
## place (anchored to both sides, out of a container) is held to its width: a
## control past it is left out, the last first, so a long translation or a
## narrow view tells fewer controls rather than run off the screen.

## Control -> what it does, in the order shown.
@export var hints: Dictionary[StringName, String] = {
	&"move": "move",
	&"interact": "use",
	&"quick_save": "save",
	&"quick_load": "load",
}

func _ready() -> void:
	# Its width is its place's, not its text's, so a text too long for it
	# is cut rather than widen it past the screen.
	if stretches():
		clip_text = true
		text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	super()

func _watch() -> void:
	watch(InputPrompts.prompts_changed)
	watch(resized)

func _get_parts() -> PackedStringArray:
	var parts := PackedStringArray()
	# On touch the buttons on the screen name themselves.
	if InputPrompts.using_touch:
		return parts
	for control: StringName in hints:
		var prompt := InputPrompts.get_prompt(control)
		if not prompt.is_empty():
			parts.append(GameText.close_cjk_spaces("%s %s" % [GameText.control(prompt), tr(hints[control])]))
	if stretches() and size.x > 0.0:
		var font := get_theme_font(&"font")
		var font_size := get_theme_font_size(&"font_size")
		while parts.size() > 1 and font.get_string_size(separator.join(parts), HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size).x > size.x:
			parts.remove_at(parts.size() - 1)
	return parts

## Whether the line takes its width from its place, anchored to both sides
## out of a container, rather than from its text: so held to it.
func stretches() -> bool:
	return not get_parent() is Container and not is_equal_approx(anchor_left, anchor_right)
