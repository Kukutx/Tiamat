extends GutTest

## A creature noticing the player (`FightState.hunter_alerted`,
## `CombatEvents.enemy_alerted`, `AlertMark`): once as it begins to hunt them,
## not again while it keeps on, winding up its strikes included, and its mark
## pops up over it alone, above its tag however high that rose.

const ContentFixture := preload("res://tiamat/core/test/content_fixture.gd")
const HOSTILE_CREATURE_SCENE := preload("res://tiamat/modules/combat/combat/hostile_creature.tscn")
# How far below where it stands the mark's dot reaches, outline and all.
const MARK_BOTTOM := 7.1

var _settings: CombatSettings
var _reduced_motion := false

func before_each() -> void:
	_reduced_motion = GameSettings.reduced_motion
	_settings = CombatSettings.new()
	_settings.fight_calm_seconds = 0.0
	ContentFixture.use(self, _fixture_content())
	ContentFixture.use_settings(self, [_settings])
	FightState.end_fight()

func after_each() -> void:
	GameSettings.reduced_motion = _reduced_motion
	ContentRegistry.active = ContentDB
	# The creatures the test left go after this hook; their fight goes now.
	FightState.end_fight()

func test_a_hunter_is_alerted_once_as_it_begins_to_hunt() -> void:
	watch_signals(FightState)
	var hunter: Node = autofree(Node.new())
	FightState.set_hunting(hunter, true)
	FightState.set_hunting(hunter, true)
	assert_signal_emit_count(FightState, "hunter_alerted", 1, "a hunter that keeps on noticed the player once")
	assert_signal_emitted_with_parameters(FightState, "hunter_alerted", [hunter])
	FightState.set_hunting(hunter, false)
	FightState.set_hunting(hunter, true)
	assert_signal_emit_count(FightState, "hunter_alerted", 2, "one that gave up notices them again")

func test_a_creature_that_notices_the_player_shows_its_mark_and_tells_the_game() -> void:
	GameSettings.reduced_motion = true
	watch_signals(CombatEvents)
	var player := _add_player(Vector2(5000, 5000))
	var spotter := _add_creature(&"fixture_lurker", player.global_position + Vector2(60, 0))
	var sleeper := _add_creature(&"fixture_lurker", player.global_position + Vector2(600, 0))
	var mark := spotter.get_node("AlertMark") as AlertMark
	assert_false(mark.visible, "no mark before it notices anyone")
	for _frame in range(10):
		await get_tree().physics_frame
		if spotter.get_state() == HostileCreature.STATE_CHASE:
			break
	assert_eq(spotter.get_state(), HostileCreature.STATE_CHASE)
	assert_true(mark.visible, "the mark pops up over it")
	assert_eq(mark.scale, Vector2.ONE, "without the pop with reduced motion")
	assert_false((sleeper.get_node("AlertMark") as AlertMark).visible, "and over it alone")
	assert_signal_emit_count(CombatEvents, "enemy_alerted", 1)
	assert_eq(get_signal_parameters(CombatEvents, "enemy_alerted")[0], &"fixture_lurker", "for a game's sound of it")
	await get_tree().create_timer(mark.show_seconds + mark.fade_seconds + 0.2).timeout
	assert_false(mark.visible, "then it fades")

func test_a_game_sets_how_long_the_mark_stays() -> void:
	GameSettings.reduced_motion = false
	var mark := AlertMark.new()
	mark.show_seconds = 1.5
	mark.fade_seconds = 0.05
	add_child_autofree(mark)
	mark.pop()
	await get_tree().create_timer(0.9).timeout
	assert_true(mark.visible, "past the 0.6 seconds it stays by default")
	assert_eq(mark.scale, Vector2.ONE, "popped up to its size")
	await get_tree().create_timer(0.9).timeout
	assert_false(mark.visible, "gone once its own time is up")

func test_a_mark_rides_above_its_creature_s_tag_as_that_rises() -> void:
	GameSettings.reduced_motion = true
	var front := _add_creature(&"fixture_lurker", Vector2(5000, 5004))
	var behind := _add_creature(&"fixture_lurker", Vector2(5000, 5000))
	await wait_physics_frames(2)
	assert_gt(behind.tag.get_lift(), 0.0, "the tag behind rose above the other")
	var mark := behind.get_node("AlertMark") as AlertMark
	var home_y := (front.get_node("AlertMark") as AlertMark).position.y
	mark.pop()
	assert_almost_eq(mark.get_rise(), behind.tag.get_lift(), 0.01, "as high as its tag rose")
	assert_lt(mark.global_position.y + MARK_BOTTOM, behind.health_label.global_position.y, "clear above its tag")
	assert_true(mark.z_index > 0 and mark.z_as_relative, "drawn over the creatures' tags")
	front.global_position.x += 300.0
	await wait_physics_frames(2)
	assert_eq(mark.position.y, home_y, "and back down with it")
	front.global_position.x -= 300.0
	behind.tag.shown_elsewhere = true
	await wait_physics_frames(2)
	assert_eq(mark.position.y, home_y, "its own place while its tag hides")

func test_a_creature_winding_up_its_strikes_keeps_the_fight_and_notices_once() -> void:
	watch_signals(CombatEvents)
	var player := _add_player(Vector2(5000, 5000))
	var brute := _add_creature(&"fixture_brute", player.global_position + Vector2(20, 0))
	var wound_up := 0
	var was_winding := false
	for _frame in range(240):
		await get_tree().physics_frame
		var winding := brute.get_state() == HostileCreature.STATE_WINDUP
		if winding and not was_winding:
			wound_up += 1
		was_winding = winding
	assert_gt(wound_up, 1, "it wound up strike after strike")
	assert_true(FightState.is_fighting(), "and the fight went on through each")
	assert_signal_emit_count(CombatEvents, "fight_ended", 0)
	assert_signal_emit_count(CombatEvents, "enemy_alerted", 1, "it noticed the player once")

func _add_player(at: Vector2) -> CharacterBody2D:
	var player := CharacterBody2D.new()
	player.add_to_group(&"player")
	player.global_position = at
	add_child_autofree(player)
	return player

func _add_creature(kind: StringName, at: Vector2) -> HostileCreature:
	var creature := HOSTILE_CREATURE_SCENE.instantiate() as HostileCreature
	creature.data = EnemyData.find(kind)
	creature.global_position = at
	add_child_autofree(creature)
	return creature

# A creature that chases what comes within 110 pixels, and one that winds up a
# strike in reach every half second.
func _fixture_content() -> Array:
	var lurker := EnemyData.new()
	lurker.id = &"fixture_lurker"
	lurker.display_name = "Lurker"
	var brute := EnemyData.new()
	brute.id = &"fixture_brute"
	brute.attack_range = 40.0
	brute.windup_seconds = 0.3
	brute.attack_cooldown = 0.5
	return [lurker, brute]
