extends GutTest

## The names prompts give a gamepad's buttons (`InputPromptService`): as its
## maker prints them, told from the pad's name, in characters the game's font
## draws; the engine's menu actions named from the input map; the gamepad in
## use leaving takes the prompts back to the keyboard; on touch a control is
## named as its button reads, a direction as the stick pushed its way; a
## control's prompt is a module's, the movement or its actions'; and one
## signal tells whatever names a control that it may read otherwise.

var _using_gamepad := false
var _style := InputPromptService.GamepadStyle.XBOX

func before_each() -> void:
	_using_gamepad = InputPrompts.using_gamepad
	_style = InputPrompts.gamepad_style

func after_each() -> void:
	InputPrompts.call("_set_using_touch", false)
	InputPrompts.using_gamepad = _using_gamepad
	InputPrompts.gamepad_style = _style
	InputPrompts.set("_gamepad_device", -1)

func test_a_pads_name_tells_its_style() -> void:
	assert_eq(InputPromptService.style_of("Xbox Series Controller"), InputPromptService.GamepadStyle.XBOX)
	assert_eq(InputPromptService.style_of("PS5 Controller"), InputPromptService.GamepadStyle.PLAYSTATION)
	assert_eq(InputPromptService.style_of("Sony DualSense Wireless Controller"), InputPromptService.GamepadStyle.PLAYSTATION)
	assert_eq(InputPromptService.style_of("Nintendo Switch Pro Controller"), InputPromptService.GamepadStyle.NINTENDO)
	assert_eq(InputPromptService.style_of("Joy-Con (L/R)"), InputPromptService.GamepadStyle.NINTENDO)
	assert_eq(InputPromptService.style_of(""), InputPromptService.GamepadStyle.XBOX, "a pad of no known maker reads as an Xbox pad")

func test_the_buttons_are_named_as_the_pad_in_use_prints_them() -> void:
	InputPrompts.using_gamepad = true
	# A module or the game may move interacting off the lower face button.
	var interact := GameSettings.bindings.get_gamepad_button(&"interact")
	assert_ne(interact, JOY_BUTTON_INVALID)
	InputPrompts.call("_set_gamepad_style", InputPromptService.GamepadStyle.XBOX)
	assert_eq(InputPrompts.get_action_prompt(&"interact"), InputPromptService.gamepad_button_name(interact, InputPromptService.GamepadStyle.XBOX), "a control's prompt names its button")
	assert_eq(InputPromptService.gamepad_button_name(JOY_BUTTON_A, InputPromptService.GamepadStyle.XBOX), "A")
	assert_eq(InputPrompts.get_action_prompt(&"pause"), "Start")
	assert_eq(InputPromptService.gamepad_button_name(JOY_BUTTON_LEFT_STICK, InputPromptService.GamepadStyle.XBOX), "LS", "a stick pressed in, as an Xbox pad prints it")
	watch_signals(InputPrompts)
	InputPrompts.call("_set_gamepad_style", InputPromptService.GamepadStyle.PLAYSTATION)
	assert_signal_emitted(InputPrompts, "input_method_changed", "prompts on screen show the new names")
	assert_eq(InputPrompts.get_action_prompt(&"interact"), InputPromptService.gamepad_button_name(interact, InputPromptService.GamepadStyle.PLAYSTATION))
	assert_eq(InputPromptService.gamepad_button_name(JOY_BUTTON_A, InputPromptService.GamepadStyle.PLAYSTATION), "×")
	assert_eq(InputPromptService.gamepad_button_name(JOY_BUTTON_X, InputPromptService.GamepadStyle.PLAYSTATION), "□")
	assert_eq(InputPrompts.get_action_prompt(&"pause"), "Options")
	assert_eq(InputPromptService.gamepad_button_name(JOY_BUTTON_RIGHT_STICK, InputPromptService.GamepadStyle.PLAYSTATION), "R3")
	assert_eq(InputPromptService.gamepad_axis_name(JOY_AXIS_TRIGGER_LEFT, InputPromptService.GamepadStyle.PLAYSTATION), "L2")
	InputPrompts.call("_set_gamepad_style", InputPromptService.GamepadStyle.NINTENDO)
	assert_eq(InputPrompts.get_action_prompt(&"interact"), InputPromptService.gamepad_button_name(interact, InputPromptService.GamepadStyle.NINTENDO))
	assert_eq(InputPromptService.gamepad_button_name(JOY_BUTTON_A, InputPromptService.GamepadStyle.NINTENDO), "B", "the bottom button")
	assert_eq(InputPromptService.gamepad_button_name(JOY_BUTTON_X, InputPromptService.GamepadStyle.NINTENDO), "Y", "the left one")
	assert_eq(InputPromptService.gamepad_axis_name(JOY_AXIS_TRIGGER_RIGHT, InputPromptService.GamepadStyle.NINTENDO), "ZR")
	assert_eq(InputPromptService.gamepad_button_name(JOY_BUTTON_LEFT_STICK, InputPromptService.GamepadStyle.NINTENDO), "LS")
	assert_eq(InputPromptService.gamepad_button_name(JOY_BUTTON_DPAD_UP, InputPromptService.GamepadStyle.NINTENDO), "D-Pad ↑", "a button every pad names alike")

func test_the_d_pad_and_the_sticks_are_named_in_the_player_s_language() -> void:
	var locale := TranslationServer.get_locale()
	TranslationServer.set_locale("zh_CN")
	assert_eq(InputPromptService.gamepad_button_name(JOY_BUTTON_DPAD_LEFT), "十字键 ←")
	assert_eq(InputPromptService.gamepad_axis_name(JOY_AXIS_LEFT_Y), "左摇杆")
	assert_eq(InputPromptService.gamepad_axis_name(JOY_AXIS_RIGHT_X, InputPromptService.GamepadStyle.PLAYSTATION), "右摇杆")
	assert_eq(InputPromptService.gamepad_button_name(JOY_BUTTON_A), "A", "a letter a pad prints stays")
	TranslationServer.set_locale(locale)
	assert_eq(InputPromptService.gamepad_button_name(JOY_BUTTON_DPAD_LEFT), "D-Pad ←")
	assert_eq(InputPromptService.gamepad_axis_name(JOY_AXIS_LEFT_Y), "Left Stick")

func test_the_engine_s_menu_actions_are_named_from_the_input_map() -> void:
	assert_eq(InputPrompts.get_action_prompt(&"ui_cancel"), ControlBindings.key_text(KEY_ESCAPE), "the key on a keyboard")
	InputPrompts.using_gamepad = true
	InputPrompts.call("_set_gamepad_style", InputPromptService.GamepadStyle.PLAYSTATION)
	assert_eq(InputPrompts.get_action_prompt(&"ui_cancel"), "○", "the pad's back button")
	assert_eq(InputPrompts.get_action_prompt(&"ui_accept"), "×")
	InputPrompts.call("_set_using_touch", true)
	assert_eq(InputPrompts.get_action_prompt(&"ui_cancel"), "×", "the close button over a menu")
	assert_eq(InputPrompts.get_action_prompt(&"ui_accept"), "", "what is tapped itself")
	InputPrompts.call("_set_using_touch", false)

func test_on_touch_a_control_is_named_as_its_button_reads() -> void:
	var others := GameSettings.bindings.get_controls().filter(func(each: ControlAction) -> bool: return not InputPromptService.MOVE_ACTIONS.has(each.action))
	var control: ControlAction = others[0]
	var short_name := control.short_name
	control.short_name = "Probe"
	InputPrompts.call("_set_using_touch", true)
	assert_eq(InputPrompts.get_action_prompt(control.action), "Probe", "the button's short name")
	control.short_name = ""
	assert_eq(InputPrompts.get_action_prompt(control.action), GameSettings.bindings.get_label(control.action), "its name, without one")
	control.short_name = short_name
	assert_eq(InputPrompts.get_action_prompt(&"move_up"), tr("Stick") + " ↑", "a direction with no button of its own, as the stick pushed its way")

func test_the_games_font_draws_every_buttons_name() -> void:
	var label := Label.new()
	add_child_autofree(label)
	var font := label.get_theme_font(&"font")
	for style: int in InputPromptService.GamepadStyle.values():
		for button: int in range(JOY_BUTTON_SDL_MAX):
			var label_text := InputPromptService.gamepad_button_name(button as JoyButton, style as InputPromptService.GamepadStyle)
			for index: int in label_text.length():
				var code := label_text.unicode_at(index)
				assert_true(code <= 0x20 or font.has_char(code), "%s of %s" % [label_text[index], label_text])

func test_a_control_s_prompt_is_a_module_s_the_movement_or_its_actions() -> void:
	var interact := InputPrompts.get_action_prompt(&"interact")
	assert_eq(InputPrompts.get_prompt(&"interact"), interact)
	assert_eq(InputPrompts.get_prompt(&"move"), InputPrompts.get_move_prompt())
	assert_eq(InputPrompts.get_prompt(&"interact/pause"), "%s/%s" % [interact, InputPrompts.get_action_prompt(&"pause")], "actions pressed as one")
	assert_eq(InputPrompts.get_prompt(&"interact/fixture_no_control"), interact, "an action the game has not is left out")
	assert_eq(InputPrompts.get_prompt(&"fixture_no_control"), "")
	var prompt := func() -> String: return "fixture keys"
	InputPrompts.register_prompt(&"fixture_prompt", prompt)
	assert_eq(InputPrompts.get_prompt(&"fixture_prompt"), "fixture keys")
	InputPrompts.unregister_prompt(&"fixture_prompt", func() -> String: return "other keys")
	assert_eq(InputPrompts.get_prompt(&"fixture_prompt"), "fixture keys", "only its own registration takes it back")
	InputPrompts.unregister_prompt(&"fixture_prompt", prompt)
	assert_eq(InputPrompts.get_prompt(&"fixture_prompt"), "")

func test_one_signal_tells_that_a_control_may_read_otherwise() -> void:
	InputPrompts.using_gamepad = false
	watch_signals(InputPrompts)
	InputPrompts.call("_set_using_gamepad", true)
	assert_signal_emit_count(InputPrompts, "prompts_changed", 1, "another device")
	var other := InputPromptService.GamepadStyle.NINTENDO if InputPrompts.gamepad_style != InputPromptService.GamepadStyle.NINTENDO else InputPromptService.GamepadStyle.PLAYSTATION
	InputPrompts.call("_set_gamepad_style", other)
	assert_signal_emit_count(InputPrompts, "prompts_changed", 2, "another kind of pad in use")
	InputPrompts.call("_set_using_gamepad", false)
	InputPrompts.call("_set_gamepad_style", InputPromptService.GamepadStyle.XBOX)
	assert_signal_emit_count(InputPrompts, "prompts_changed", 3, "another kind of pad, not in use, changes no name")
	GameSettings.controls_changed.emit()
	assert_signal_emit_count(InputPrompts, "prompts_changed", 4, "a control bound anew")
	GameSettings.locale_changed.emit(TranslationServer.get_locale())
	assert_signal_emit_count(InputPrompts, "prompts_changed", 5, "another language")
	var prompt := func() -> String: return "fixture keys"
	InputPrompts.register_prompt(&"fixture_prompt", prompt)
	InputPrompts.unregister_prompt(&"fixture_prompt", prompt)
	assert_signal_emit_count(InputPrompts, "prompts_changed", 7, "a module's prompt named and taken back")

func test_the_pad_in_use_leaving_takes_the_prompts_to_the_keyboard() -> void:
	InputPrompts.call("_use_gamepad", 7)
	assert_true(InputPrompts.using_gamepad)
	watch_signals(InputPrompts)
	Input.joy_connection_changed.emit(3, false)
	assert_true(InputPrompts.using_gamepad, "another pad leaving changes nothing")
	assert_signal_not_emitted(InputPrompts, "gamepad_disconnected")
	Input.joy_connection_changed.emit(7, false)
	assert_false(InputPrompts.using_gamepad)
	assert_signal_emitted(InputPrompts, "gamepad_disconnected")
