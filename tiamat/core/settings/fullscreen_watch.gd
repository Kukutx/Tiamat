class_name FullscreenWatch
extends Timer

## Looks at the game's window once a second and says whether it fills the
## screen (`looked`), for `GameSettings` to follow (`follow_window()`): a
## player may leave the full screen outside the game's settings, with a
## browser's Escape or a desktop's own button, and a browser that leaves it
## need not resize the page. The engine's own shortcut
## (`ui_toggle_fullscreen`, Alt+Enter) is followed the frame after, and goes no
## further: its Enter answers no menu and no talk. The look just after the game asked the window
## for a mode is skipped (`asked()`), while the window gets there.

signal looked(full: bool)

const LOOK_SECONDS := 1.0
## The engine's action for its full screen shortcut, and the project setting
## that turns the shortcut off.
const SHORTCUT := &"ui_toggle_fullscreen"
const SHORTCUT_SETTING := "display/window/size/enable_toggle_fullscreen_shortcut"

var _asked := false

## Whether a window in `mode` fills the screen.
static func is_full_screen(mode: DisplayServer.WindowMode) -> bool:
	return mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	wait_time = LOOK_SECONDS
	# A hit stop slows the game's time, not the player's.
	ignore_time_scale = true
	timeout.connect(look)
	start()

# The engine has asked the window for the mode by now, and passes the key on.
func _input(event: InputEvent) -> void:
	if event.is_action_pressed(SHORTCUT, false, true) and ProjectSettings.get_setting(SHORTCUT_SETTING, true):
		get_viewport().set_input_as_handled()
		_asked = false
		look.call_deferred()

## The game asked the window for a mode: the next look is skipped.
func asked() -> void:
	_asked = true

## Looks at the window now, unless the game just asked it for a mode.
func look() -> void:
	if _asked:
		_asked = false
		return
	looked.emit(is_full_screen(DisplayServer.window_get_mode()))
