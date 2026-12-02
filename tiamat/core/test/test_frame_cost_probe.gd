extends GutTest

## The probe the runtime smokes time a place's frames with
## (`frame_cost_probe.gd`): it times the work every node does in a frame,
## whatever the tree order, paused or not, and leaves out what waits on the
## frame's signals.

const FrameCostProbe := preload("res://tiamat/core/test/frame_cost_probe.gd")

# A node that works for `usec` microseconds each frame.
class Busy extends Node:
	var usec := 0

	func _process(_delta: float) -> void:
		var until := Time.get_ticks_usec() + usec
		while Time.get_ticks_usec() < until:
			pass

const PAUSE := &"test_frame_cost_probe"

func after_each() -> void:
	InputLock.unlock(PAUSE)

func test_it_times_the_work_of_every_node_in_a_frame() -> void:
	var probe: Node = FrameCostProbe.new()
	add_child_autofree(probe)
	# Added after the probe, so later in the tree: the probe runs first still.
	var busy := Busy.new()
	busy.usec = 2000
	add_child_autofree(busy)
	for _frame: int in 5:
		await get_tree().process_frame
	assert_gte(probe.get("process_ms").size(), 4, "a frame timed each frame")
	assert_gt(float(probe.call(&"mean_process_ms")), 1.5, "the busy node's two milliseconds are in each frame's cost")
	assert_string_contains(String(probe.call(&"describe")), "process ")

func test_it_leaves_out_what_waits_on_the_frame() -> void:
	var probe: Node = FrameCostProbe.new()
	add_child_autofree(probe)
	for _frame: int in 5:
		await get_tree().process_frame
		# Work here waits on the frame's signal, as a smoke's own steps do.
		var until := Time.get_ticks_usec() + 2000
		while Time.get_ticks_usec() < until:
			pass
	assert_lt(float(probe.call(&"mean_process_ms")), 1.5, "the work after the frame's signal is not the game's")

func test_a_paused_game_s_frames_are_timed_too() -> void:
	var probe: Node = FrameCostProbe.new()
	add_child_autofree(probe)
	var menu := Busy.new()
	menu.usec = 2000
	menu.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child_autofree(menu)
	InputLock.lock(PAUSE, true)
	for _frame: int in 5:
		await get_tree().process_frame
	assert_true(get_tree().paused, "the game was paused while the probe timed it")
	InputLock.unlock(PAUSE)
	assert_gt(float(probe.call(&"mean_process_ms")), 1.5, "a menu open over a paused game works each frame, and the probe times it")
