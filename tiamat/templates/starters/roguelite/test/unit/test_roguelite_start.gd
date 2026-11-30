extends GutTest

## What the roguelite starter gives a new game, on the action starter's fight:
## the way into the cave by the start begins a run, the cave's altar offers a
## boon for it, which the HUD tells, a slime defeated there counts toward the
## run, and the way back ends it with a report the start tells. Extend these
## with the game's own tests.

const CREATURES := &"creatures_defeated"

var _world: Dictionary
var _vitals: Dictionary
var _reduced_motion := false

func before_each() -> void:
	_reduced_motion = GameSettings.reduced_motion
	GameSettings.reduced_motion = true
	_world = WorldState.to_save_data()
	_vitals = Vitals.to_save_data()
	WorldState.clear()
	Vitals.reset_new_game()

func after_each() -> void:
	RunState.end_run(RunService.OUTCOME_ABANDONED)
	WorldState.load_save_data(_world)
	Vitals.load_save_data(_vitals)
	GameSettings.reduced_motion = _reduced_motion
	# The slimes the test left go after this hook; their fight goes now.
	FightState.end_fight()

func test_the_way_into_the_cave_starts_a_run_and_the_way_back_ends_it() -> void:
	var start := _scene("start").instantiate()
	var way_in := start.get_node("CaveEntrance") as InteractivePortal
	assert_eq(way_in.target_location_id, &"cave", "the way in by the start")
	assert_true(GameRules.run_actions(way_in.actions))
	start.free()
	assert_true(RunState.is_active(), "starts a run")
	var cave := _scene("cave").instantiate()
	var way_back := cave.get_node("ToStart") as ScenePortal
	assert_eq(way_back.target_location_id, &"starting_point", "and the cave's way back")
	assert_true(GameRules.run_actions(way_back.actions))
	cave.free()
	assert_false(RunState.is_active(), "ends it")
	assert_eq(RunState.get_last_report().outcome, RunService.OUTCOME_RETURNED, "with the player back")

func test_the_cave_s_altar_offers_a_boon_for_the_run_which_the_hud_tells() -> void:
	RunState.start_run()
	var cave := _place("cave")
	var altar := cave.get_node("Altar") as BoonAltar
	var offer := altar.get_offer()
	assert_eq(offer.size(), 2, "two of the cave's boons")
	var outcome := {}
	(func() -> void: outcome["boon"] = await altar.choose()).call()
	assert_true(ChoiceMenu.of(altar).choose(offer[0].id), "the player takes one")
	assert_eq(outcome.get("boon"), offer[0].id)
	assert_eq(RunState.get_boons(), [offer[0].id] as Array[StringName], "for the run")
	await get_tree().process_frame
	var boons := cave.get_node("Player/HUD/Boons") as Label
	assert_true(boons.visible)
	assert_eq(boons.text, offer[0].display_name, "which the HUD tells")

func test_a_slime_defeated_in_the_cave_counts_in_the_report_the_start_tells() -> void:
	RunState.start_run()
	var cave := _place("cave")
	var slime := cave.get_node("WestSlime") as HostileCreature
	assert_true(slime.take_damage(slime.health.current), "the player defeats a slime")
	assert_eq(RunState.get_tally(CREATURES), 1, "which counts toward the run")
	assert_true(GameRules.run_actions((cave.get_node("ToStart") as ScenePortal).actions), "and leaves")
	cave.queue_free()
	await get_tree().process_frame
	var report := RunState.get_last_report()
	assert_eq(report.tallies.get(CREATURES), 1, "the run's report counts it")
	var start := _place("start")
	var summary := start.get_node("RunSummary") as RunSummary
	watch_signals(summary)
	for _i: int in 3:
		await get_tree().process_frame
	var menu := summary.get_menu()
	assert_not_null(menu, "the start tells the report")
	if menu == null:
		return
	assert_eq((menu.get_node("%Title") as Label).text, report.title)
	assert_true(menu.choose(menu.get_choice_ids()[0]))
	assert_signal_emitted(summary, "report_read")

func _scene(place: String) -> PackedScene:
	return load("res://game/world/%s.tscn" % place) as PackedScene

func _place(place: String) -> Node:
	var root := _scene(place).instantiate()
	add_child_autofree(root)
	return root
