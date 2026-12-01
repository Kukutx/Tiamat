class_name ControlsLabel
extends Label

## A label whose text names controls by their actions in braces, as a hint's
## does (`InputPromptService.name_controls()`): "Hold {jump} to leap higher."
## reads "Hold Space to leap higher." at a keyboard and "按住【跳跃】能跳得更高。"
## on a phone in Chinese, and reads again as the player picks up another
## device, binds a control anew or changes the language. A sign in the world
## that tells how to play is one.
##
## Its text, as the scene gives it, is the source, which it translates itself
## before it names the controls (the label's own translation is off).

# The text as the scene gave it, in braces and in English.
var _source := ""

func _ready() -> void:
	_source = text
	auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	InputPrompts.input_method_changed.connect(_tell.unbind(1))
	GameSettings.controls_changed.connect(_tell)
	GameSettings.locale_changed.connect(_tell.unbind(1))
	_tell()

func _tell() -> void:
	text = InputPrompts.name_controls(TranslationServer.translate(_source))
