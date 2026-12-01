extends GutTest

## A label that names controls in braces (`ControlsLabel`,
## `InputPromptService.name_controls()`): each as the device in use performs
## it, anew when the player picks up another device, in the player's
## language, and on touch a direction with no button of its own as the stick
## pushed its way.

var _locale: String
var _using_gamepad := false

func before_each() -> void:
	_locale = TranslationServer.get_locale()
	_using_gamepad = InputPrompts.using_gamepad
	TranslationServer.set_locale("en")
	InputPrompts.using_gamepad = false

func after_each() -> void:
	InputPrompts.call("_set_using_touch", false)
	InputPrompts.using_gamepad = _using_gamepad
	TranslationServer.set_locale(_locale)

func test_a_label_names_its_controls_as_the_device_in_use_performs_them() -> void:
	var label := ControlsLabel.new()
	label.text = "Hold {move_down} and press {interact}."
	add_child_autofree(label)
	var keys := "Hold %s and press %s." % [InputPrompts.get_action_prompt(&"move_down"), InputPrompts.get_action_prompt(&"interact")]
	assert_eq(label.text, keys, "the keys at a keyboard")
	assert_eq(label.auto_translate_mode, Node.AUTO_TRANSLATE_MODE_DISABLED, "it translates its text itself, before it names the controls")
	InputPrompts.call("_set_using_gamepad", true)
	assert_eq(label.text, "Hold %s and press %s." % [InputPrompts.get_action_prompt(&"move_down"), InputPrompts.get_action_prompt(&"interact")], "the pad's buttons, anew")
	InputPrompts.call("_set_using_touch", true)
	assert_eq(label.text, "Hold %s and press %s." % [tr("Stick") + " ↓", InputPrompts.get_action_prompt(&"interact")], "on touch, a direction as the stick pushed its way")
	InputPrompts.call("_set_using_touch", false)
	InputPrompts.call("_set_using_gamepad", false)
	assert_eq(label.text, keys, "back at the keyboard")

func test_a_text_names_its_controls_in_the_player_s_language() -> void:
	TranslationServer.set_locale("zh_CN")
	InputPrompts.call("_set_using_touch", true)
	var told := InputPrompts.name_controls("按住 {move_down} 再按 {interact}，就能穿过木板落下。")
	assert_true(told.begins_with("按住【摇杆 ↓】再按【"), "a stick's way and a button's name in their marks: %s" % told)
	assert_true(told.ends_with("】，就能穿过木板落下。"))
	assert_eq(InputPrompts.name_controls("用 {move} 移动"), "用【摇杆】移动", "the movement")
	assert_eq(InputPromptService.controls_in("{jump} {move} {jump}"), PackedStringArray(["jump", "move"]), "each control once, in order")
	var label := ControlsLabel.new()
	label.text = "Stick"
	add_child_autofree(label)
	assert_eq(label.text, "摇杆", "a label translates its text as it names its controls")
