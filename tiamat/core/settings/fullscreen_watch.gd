class_name FullscreenWatch
extends Timer

## Looks at the game's window once a second and says whether it fills the
## screen (`looked`), for `GameSettings` to follow (`follow_window()`): a
## player may leave the full screen outside the game's settings, with a
## browser's Escape or a desktop's own button, and a browser that leaves it
## need not resize the page. The look just after the game asked the window
## for a mode is skipped (`asked()`), while the window gets there.

signal looked(full: bool)

const LOOK_SECONDS := 1.0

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

## The game asked the window for a mode: the next look is skipped.
func asked() -> void:
	_asked = true

## Looks at the window now, unless the game just asked it for a mode.
func look() -> void:
	if _asked:
		_asked = false
		return
	looked.emit(is_full_screen(DisplayServer.window_get_mode()))
