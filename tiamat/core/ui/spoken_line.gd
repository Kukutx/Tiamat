class_name SpokenLine
extends Label

## Words for a screen reader alone: nothing of it shows, and a reader speaks
## what `say()` gives it once it is done with what it speaks (a polite live
## region). For words the screen shows in a way no reader follows: a line that
## types out letter by letter (a conversation's) is spoken as its first few
## letters, so its balloon says the whole line here as it begins.
##
## Words a Label shows at once need none: the label itself is a live region
## (`accessibility_live`), as `StatusLine` is.

func _init() -> void:
	accessibility_live = AccessibilityServer.LIVE_POLITE
	# The words come translated.
	auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Drawn wholly clear, not hidden: a reader passes over what is hidden.
	modulate.a = 0.0
	# Its words, however many, take no room.
	clip_text = true
	text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS

## Has a screen reader speak `words` (already translated). The words it spoke
## last, said again, are not spoken twice in a row.
func say(words: String) -> void:
	text = words
