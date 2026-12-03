extends GutTest

const ContentFixture := preload("res://tiamat/core/test/content_fixture.gd")
const MenuFit := preload("res://tiamat/core/test/menu_fit.gd")
const REEL := &"fixture_reel"

func before_each() -> void:
	var definition := MiniGameDefinition.new()
	definition.id = REEL
	definition.scene = load("res://tiamat/modules/lifesim/fishing/fishing_reel_minigame.tscn") as PackedScene
	ContentFixture.use(self, [definition])

func after_each() -> void:
	# GUT frees the fixture content only after this hook.
	ContentRegistry.active = ContentDB
	MiniGameHost.cancel()
	InputLock.clear()

func _active_reel() -> FishingReelMiniGame:
	return MiniGameHost.get("_active") as FishingReelMiniGame

func test_hitting_the_zone_wins_with_the_attempts_left() -> void:
	var outcome := {}
	var runner := func() -> void:
		outcome["result"] = await MiniGameHost.run(REEL, {"difficulty": 1, "seed": 4})
	runner.call()
	var reel := _active_reel()
	assert_not_null(reel)
	reel.marker = reel.zone_start + reel.zone_width * 0.5
	assert_true(reel.press())
	await get_tree().process_frame
	var result := outcome.get("result") as MiniGameResult
	assert_not_null(result)
	assert_true(result.success)
	assert_eq(result.score, 3)

func test_the_reel_fits_each_view_in_longer_text_too() -> void:
	(func() -> void: await MiniGameHost.run(REEL, {"difficulty": 1, "seed": 4})).call()
	var reel := _active_reel()
	assert_not_null(reel)
	await get_tree().process_frame
	assert_eq(await MenuFit.find_overflow_in_views(reel), PackedStringArray())

func test_misses_use_up_attempts_and_lose() -> void:
	var outcome := {}
	var runner := func() -> void:
		outcome["result"] = await MiniGameHost.run(REEL, {"difficulty": 10, "attempts": 2, "seed": 1})
	runner.call()
	var reel := _active_reel()
	reel.marker = 0.0 if reel.zone_start > 0.05 else 1.0
	assert_false(reel.press())
	assert_true(MiniGameHost.is_running())
	assert_false(reel.press())
	await get_tree().process_frame
	var result := outcome.get("result") as MiniGameResult
	assert_false(result.success)
	assert_false(result.cancelled)

func test_harder_fish_get_a_smaller_faster_zone() -> void:
	var easy := FishingReelMiniGame.new()
	var hard := FishingReelMiniGame.new()
	easy.setup({"difficulty": 1})
	hard.setup({"difficulty": 9})
	assert_gt(easy.zone_width, hard.zone_width)
	assert_lt(easy.marker_speed, hard.marker_speed)
	var buffed := FishingReelMiniGame.new()
	buffed.setup({"difficulty": 9, "zone_scale": 1.5})
	assert_gt(buffed.zone_width, hard.zone_width)
	for reel: FishingReelMiniGame in [easy, hard, buffed]:
		reel.free()

func test_a_game_tunes_the_reel_in_its_definition() -> void:
	var reel := FishingReelMiniGame.new()
	reel.setup({"difficulty": 1})
	assert_almost_eq(reel.zone_width, 0.34, 0.0001, "a definition that tunes nothing plays the curve the reel always had")
	assert_almost_eq(reel.marker_speed, 0.6, 0.0001)
	assert_eq(reel.attempts_left, 3)
	var curve := {"zone_width": 0.5, "zone_shrink": 0.05, "narrowest_zone": 0.2, "marker_speed": 1.0, "marker_speedup": 0.2, "attempts": 5}
	var tuned := FishingReelMiniGame.new()
	tuned.setup(curve.merged({"difficulty": 5}))
	assert_almost_eq(tuned.zone_width, 0.3, 0.0001, "half the bar, a twentieth less each level")
	assert_almost_eq(tuned.marker_speed, 1.8, 0.0001)
	assert_eq(tuned.attempts_left, 5)
	var hardest := FishingReelMiniGame.new()
	hardest.setup(curve.merged({"difficulty": 10}))
	assert_almost_eq(hardest.zone_width, 0.2, 0.0001, "no narrower than the game's narrowest")
	assert_eq(reel.find_settings_problems(curve, ContentRegistry.active), PackedStringArray())
	assert_eq(reel.find_settings_problems({}, ContentRegistry.active), PackedStringArray(), "the reel's own curve")
	assert_eq(reel.get_best_possible_score(curve, ContentRegistry.active), 5, "a win at the first press keeps every try")
	assert_eq(reel.get_best_possible_score({}, ContentRegistry.active), 3)
	for reels: FishingReelMiniGame in [reel, tuned, hardest]:
		reels.free()

func test_a_reel_curve_that_cannot_play_is_a_content_problem() -> void:
	var reel := FishingReelMiniGame.new()
	assert_eq(reel.find_settings_problems({"marker_speed": "fast"}, ContentRegistry.active),
		PackedStringArray(["sets marker_speed to fast, which is not a number"]))
	assert_eq(reel.find_settings_problems({"zone_width": 0.1, "narrowest_zone": 0.2}, ContentRegistry.active),
		PackedStringArray(["gives a catch zone from 0.2 to 0.1 of the bar, but it must be above 0, at most 0.9"]))
	assert_eq(reel.find_settings_problems({"zone_width": 0.95}, ContentRegistry.active).size(), 1, "wider than the bar keeps")
	assert_eq(reel.find_settings_problems({"zone_shrink": -0.01}, ContentRegistry.active),
		PackedStringArray(["makes a harder fish easier to reel in"]))
	assert_eq(reel.find_settings_problems({"marker_speed": 0, "attempts": 0}, ContentRegistry.active),
		PackedStringArray(["gives the marker no speed", "gives no try at the zone"]))
	var definition := MiniGameDefinition.new()
	definition.id = &"fixture_hard_reel"
	definition.scene = load("res://tiamat/modules/lifesim/fishing/fishing_reel_minigame.tscn") as PackedScene
	definition.score_name = "Tries left"
	definition.score_goals = PackedInt32Array([1, 2, 4])
	definition.settings = {"attempts": 3}
	assert_true("asks for a score of 4, but 3 is the most it can give" in definition.find_problems(ContentRegistry.active))
	reel.free()

func test_marker_bounces_inside_the_bar() -> void:
	var reel := FishingReelMiniGame.new()
	reel.setup({"difficulty": 5})
	for step: int in 200:
		reel.advance(0.037)
		assert_between(reel.marker, 0.0, 1.0)
	reel.free()

func test_a_fast_marker_bounces_off_every_end_it_reaches_in_a_frame() -> void:
	var reel := FishingReelMiniGame.new()
	reel.setup({"difficulty": 1})
	reel.marker = 0.9
	reel.advance(0.2 / reel.marker_speed)
	assert_almost_eq(reel.marker, 0.9, 0.0001, "off the far end, as before")
	reel.advance(0.2 / reel.marker_speed)
	assert_almost_eq(reel.marker, 0.7, 0.0001, "on its way back")
	reel.marker = 0.0
	reel.marker_speed = 150.0
	reel.advance(1.0 / 60.0)
	assert_almost_eq(reel.marker, 0.5, 0.0001, "two and a half bars in a frame: there and back, then halfway out")
	reel.advance(1.0 / 60.0)
	assert_almost_eq(reel.marker, 1.0, 0.0001)
	reel.advance(1.0 / 60.0)
	assert_almost_eq(reel.marker, 0.5, 0.0001, "it does not stick to the ends, where no zone lies")
	reel.free()

func test_a_game_colors_its_reel() -> void:
	var reel := FishingReelMiniGame.new()
	reel.bar_color = Color.NAVY_BLUE
	reel.zone_color = Color.GOLD
	reel.marker_color = Color.WHITE
	reel.setup({})
	assert_eq((reel.get("_zone_rect") as ColorRect).color, Color.GOLD)
	assert_eq((reel.get("_marker_rect") as ColorRect).color, Color.WHITE)
	assert_eq(((reel.get("_zone_rect") as ColorRect).get_parent() as ColorRect).color, Color.NAVY_BLUE)
	reel.free()

func test_a_touchscreen_reels_with_an_interact_button() -> void:
	var reel := FishingReelMiniGame.new()
	assert_eq(reel.get_touch_actions(), [&"interact"] as Array[StringName], "the reel reads interact, which a phone has no key for")
	assert_false(reel.uses_touch_stick())
	reel.free()
