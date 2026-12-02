extends Node

## Times the game's own work each frame, for the runtime smokes
## (`runtime_smoke.gd`) and the screenshot tour (`screen_tour.gd`): from the
## first of a frame's process callbacks to the last, and the same for its
## physics steps. It runs before every other node (the lowest priority) and
## its `_End` child after them all (the highest), paused or not, so what it
## times is the nodes' work alone: not the drawing, which a window without a
## graphics card does slowly, nor what waits on the frame's signals (the
## smoke itself). Add it to the tree for as long as it should time, then read
## `describe()`.

const FIRST := -2147483648
const LAST := 2147483647

# Milliseconds of each frame's process callbacks, and of each physics step's.
var process_ms := PackedFloat64Array()
var physics_ms := PackedFloat64Array()
var _process_began := -1
var _physics_began := -1


func _init() -> void:
	# A paused game (a menu open) still has work a frame: the menu's.
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = FIRST
	process_physics_priority = FIRST
	add_child(_End.new())


func _process(_delta: float) -> void:
	_process_began = Time.get_ticks_usec()


func _physics_process(_delta: float) -> void:
	_physics_began = Time.get_ticks_usec()


# The average of the frames' process callbacks while it timed, in
# milliseconds (0 before a frame).
func mean_process_ms() -> float:
	return _mean(process_ms)


# The average of the physics steps' callbacks while it timed, in milliseconds
# (0 before a step).
func mean_physics_ms() -> float:
	return _mean(physics_ms)


# What the frames cost while it timed, for one line of the run's output.
func describe() -> String:
	return "process %.2f ms (worst %.2f), physics %.2f ms (worst %.2f), over %d frames" % [
		_mean(process_ms), _worst(process_ms), _mean(physics_ms), _worst(physics_ms), process_ms.size()]


func _ended_process() -> void:
	if _process_began >= 0:
		process_ms.append((Time.get_ticks_usec() - _process_began) / 1000.0)
	_process_began = -1


func _ended_physics() -> void:
	if _physics_began >= 0:
		physics_ms.append((Time.get_ticks_usec() - _physics_began) / 1000.0)
	_physics_began = -1


static func _mean(values: PackedFloat64Array) -> float:
	var total := 0.0
	for value: float in values:
		total += value
	return total / maxf(values.size(), 1.0)


static func _worst(values: PackedFloat64Array) -> float:
	var worst := 0.0
	for value: float in values:
		worst = maxf(worst, value)
	return worst


# Runs after every other node, and tells the probe a step has ended.
class _End extends Node:
	func _init() -> void:
		process_priority = LAST
		process_physics_priority = LAST

	func _process(_delta: float) -> void:
		get_parent().call(&"_ended_process")

	func _physics_process(_delta: float) -> void:
		get_parent().call(&"_ended_physics")
