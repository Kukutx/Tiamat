extends GutTest

## The platformer module wires itself into the core in every game that links
## it, with a jump on the space bar and the gamepad's lower face button, and
## interacting moved to its left one, clear of every control of the core.

func test_the_module_installs_itself() -> void:
	assert_has(GameModules.get_installed(), "PlatformerModule")

func test_the_module_jumps_on_the_lower_face_button_and_interacts_on_the_left_one() -> void:
	var controls := PlatformerModule.new().get_controls()
	var jump := controls.filter(func(control: ControlAction) -> bool: return control.action == SideViewPlayer.JUMP_ACTION)
	assert_eq(jump.size(), 1)
	assert_eq((jump[0] as ControlAction).key, KEY_SPACE)
	assert_eq((jump[0] as ControlAction).gamepad_button, JOY_BUTTON_A)
	assert_true((jump[0] as ControlAction).touch_button, "a phone jumps with a button")
	var resolved := GameControls.resolve([], controls)
	var interact := resolved.filter(func(control: ControlAction) -> bool: return control.action == &"interact")
	assert_eq((interact[0] as ControlAction).gamepad_button, JOY_BUTTON_X, "the module's interact replaces the core's")
	assert_eq((interact[0] as ControlAction).key, KEY_E, "on the same key")
	assert_eq(GameControls.find_problems([], controls), PackedStringArray(), "no control shares a key or a button")
