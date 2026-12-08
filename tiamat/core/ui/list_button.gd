class_name ListButton
extends Button

## A button for one entry of a menu's list (`MenuLayer.list_button()`): its
## text wraps at the menu's width, and its tooltip, which a mouse shows when it
## rests on it, wraps within the view (`WrappedTooltip`), so a long one (what a
## purchase still needs) reads whole in a small view.

func _make_custom_tooltip(for_text: String) -> Object:
	return WrappedTooltip.make(self, for_text)
