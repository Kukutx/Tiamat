extends GutTest

func after_each() -> void:
	HitStop.release()
	Engine.time_scale = 1.0
	InputLock.unlock(&"fixture_menu")

func test_a_hold_slows_the_game_a_moment_of_real_time_then_lets_go() -> void:
	assert_false(HitStop.hold(self, 0.0), "no time, no hold")
	assert_eq(Engine.time_scale, 1.0)
	assert_true(HitStop.hold(self, 0.05))
	assert_true(HitStop.is_holding())
	assert_almost_eq(Engine.time_scale, HitStop.SCALE, 0.0001)
	await _real_seconds(0.15)
	assert_false(HitStop.is_holding(), "real time ends it, however slow the game runs")
	assert_eq(Engine.time_scale, 1.0)

func test_a_longer_hold_during_one_lasts_to_its_own_end() -> void:
	assert_true(HitStop.hold(self, 0.05))
	assert_true(HitStop.hold(self, 0.3))
	assert_true(HitStop.hold(self, 0.02), "a shorter one changes nothing")
	await _real_seconds(0.15)
	assert_true(HitStop.is_holding(), "the first one's end does not let go")
	assert_almost_eq(Engine.time_scale, HitStop.SCALE, 0.0001, "nor slows it twice")
	await _real_seconds(0.3)
	assert_false(HitStop.is_holding())
	assert_eq(Engine.time_scale, 1.0)

func test_the_game_runs_on_at_its_own_speed_and_a_paused_one_holds_nothing() -> void:
	Engine.time_scale = 0.5
	assert_true(HitStop.hold(self, 0.05))
	assert_almost_eq(Engine.time_scale, 0.5 * HitStop.SCALE, 0.0001)
	HitStop.release()
	assert_eq(Engine.time_scale, 0.5, "the speed it ran at before")
	Engine.time_scale = 1.0
	InputLock.lock(&"fixture_menu", true)
	assert_true(get_tree().paused)
	assert_false(HitStop.hold(self, 0.05))
	assert_eq(Engine.time_scale, 1.0)

# Waits `seconds` of real time, whatever the game's speed.
func _real_seconds(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout
