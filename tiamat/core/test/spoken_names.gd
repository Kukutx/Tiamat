extends RefCounted

## Whether a screen reader has a name for each control the player works, for
## the tests of every layer's screens and for the random play. A button is
## read by its text, and a slider, a list or a picture by nothing at all
## unless the game names it: by its `accessibility_name` (translated as a
## `text` is) or by the label beside it (`accessibility_labeled_by_nodes`).
## The rules are the engine's own (`Control`'s and each control's
## `_get_accessibility_name()`).

## The controls under `root` that a player works and a reader has no name for,
## each by its path: the shown ones, or, with `hidden`, those of a page not
## shown yet too, except a button, whose words may come as it shows.
static func find_unnamed(root: Node, hidden := false) -> PackedStringArray:
	var unnamed := PackedStringArray()
	for node: Node in root.find_children("*", "Control", true, false):
		var control := node as Control
		if not is_worked(control) or not name_of(control).is_empty():
			continue
		if control.is_visible_in_tree() or (hidden and (not control is Button or control is OptionButton)):
			unnamed.append("%s (%s)" % [root.get_path_to(control), control.get_class()])
	return unnamed

## Whether the player works `control`: a button of any kind, or what takes the
## focus. What only scrolls or holds text is none, and a row of tabs or
## a list that drops down is read by its entries.
static func is_worked(control: Control) -> bool:
	if control is BaseButton:
		return true
	if control is ScrollContainer or control is ScrollBar or control is RichTextLabel or control is TabBar or control is TabContainer or control.get_class() == "PopupMenuItems":
		return false
	return control.focus_mode == Control.FOCUS_ALL or control.focus_mode == Control.FOCUS_CLICK

## What a reader calls `control`, or "" for nothing. The item an
## `OptionButton` shows is its value, not its name: "English" alone does not
## say that it is the language.
static func name_of(control: Control) -> String:
	if not control.accessibility_name.strip_edges().is_empty():
		return control.accessibility_name
	if control is Button and not control is OptionButton:
		var button := control as Button
		if not button.text.strip_edges().is_empty():
			return button.text
		if not button.tooltip_text.is_empty():
			return button.tooltip_text
	if control is LineEdit and not (control as LineEdit).placeholder_text.is_empty():
		return (control as LineEdit).placeholder_text
	var words := PackedStringArray()
	for path: NodePath in control.accessibility_labeled_by_nodes:
		var label := control.get_node_or_null(path) as Label
		if label != null and not label.text.strip_edges().is_empty():
			words.append(label.text)
	return " ".join(words)
