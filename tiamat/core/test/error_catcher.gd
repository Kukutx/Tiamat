extends Logger

## What the engine prints as an error or a warning while a smoke runs
## (`runtime_smoke.gd`): its own, a script's, and the game's push_error() and
## push_warning(), each as one line, kept until the smoke takes them, so the
## smoke fails on one itself, when it happens, with what it was doing then.
## What the smoke reports itself (a line that begins with its name) it
## leaves out. The engine tells a logger from any thread, so it keeps them
## under a lock.
##
##     var catcher := ErrorCatcher.new("Farm1 smoke")
##     OS.add_logger(catcher)
##     ...
##     var printed := catcher.take()

var _own := ""
var _mutex := Mutex.new()
var _caught := PackedStringArray()

## `own`: the name the smoke reports itself by.
func _init(own: String) -> void:
	_own = own + ":"

func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
	var message := rationale if not rationale.is_empty() else code
	if message.begins_with(_own):
		return
	var kind := "ERROR"
	if error_type == ERROR_TYPE_WARNING:
		kind = "WARNING"
	elif error_type == ERROR_TYPE_SCRIPT:
		kind = "SCRIPT ERROR"
	_mutex.lock()
	_caught.append("%s: %s (%s:%d, %s)" % [kind, message, file, line, function])
	_mutex.unlock()

## What it caught since it was last asked, oldest first.
func take() -> PackedStringArray:
	_mutex.lock()
	var caught := _caught
	_caught = PackedStringArray()
	_mutex.unlock()
	return caught
