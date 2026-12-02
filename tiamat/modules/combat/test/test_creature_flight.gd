extends GutTest

## A creature that runs from the player once hurt (`EnemyData.flee_below`,
## `CreatureFlight`), and turns on them once cornered.

const ContentFixture := preload("res://tiamat/core/test/content_fixture.gd")
const HOSTILE_CREATURE_SCENE := preload("res://tiamat/modules/combat/combat/hostile_creature.tscn")
## Where the player stands, away from the other tests' creatures.
const AT := Vector2(-6000, 6000)
## Where the profile a defeat counts in (`Bestiary`) is kept meanwhile.
const PROFILE_PATH := "user://test_creature_flight/profile.json"

var _vitals_snapshot: Dictionary
var _reduced_motion := false
var _profile_path: String
var _profile: Dictionary

func before_each() -> void:
	_profile_path = GameProfile.profile_path
	_profile = GameProfile.to_save_data()
	GameProfile.profile_path = PROFILE_PATH
	_reduced_motion = GameSettings.reduced_motion
	GameSettings.reduced_motion = true
	_vitals_snapshot = Vitals.to_save_data()
	var hare := EnemyData.new()
	hare.id = &"fixture_hare"
	hare.display_name = "Hare"
	hare.max_health = 20
	hare.flee_below = 0.5
	hare.knockback = 0.0
	ContentFixture.use(self, [hare, ContentFixture.vital(&"fixture_hp")])
	var settings := CombatSettings.new()
	settings.health_vital_id = &"fixture_hp"
	ContentFixture.use_settings(self, [settings])
	Vitals.reset_new_game()

func after_each() -> void:
	# GUT frees the fixture content only after this hook.
	ContentRegistry.active = ContentDB
	Vitals.load_save_data(_vitals_snapshot)
	GameProfile.load_save_data(_profile)
	GameProfile.profile_path = _profile_path
	for path: String in [PROFILE_PATH, PROFILE_PATH + ".tmp"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	GameSettings.reduced_motion = _reduced_motion
	# The creatures the test left go after this hook; their fight goes now.
	FightState.end_fight()

func test_a_creature_whole_enough_comes_on_and_strikes() -> void:
	_add_player()
	var hare := _add_hare(AT + Vector2(40, 0))
	hare.take_damage(9)
	assert_false(hare.flight.is_fleeing(), "above half its health it holds")
	await wait_seconds(1.0)
	assert_lt(hare.global_position.distance_to(AT), 30.0, "it comes on")
	assert_lt(Vitals.get_value(&"fixture_hp"), 100, "and strikes")

func test_a_creature_hurt_to_its_kind_s_share_runs_and_strikes_no_more() -> void:
	_add_player()
	var hare := _add_hare(AT + Vector2(12, 0))
	hare.take_damage(10)
	assert_true(hare.flight.is_fleeing(), "at half its health it flees")
	await wait_seconds(1.0)
	assert_gt(hare.global_position.x, AT.x + 30.0, "straight away from the player")
	assert_almost_eq(hare.global_position.y, AT.y, 0.5)
	assert_eq(Vitals.get_value(&"fixture_hp"), 100, "striking no more")
	assert_eq(hare.get_state(), HostileCreature.STATE_CHASE, "still after them, as a fight")

func test_a_creature_hurt_to_its_share_as_it_winds_up_strikes_no_more() -> void:
	EnemyData.find(&"fixture_hare").windup_seconds = 0.5
	_add_player()
	var hare := _add_hare(AT + Vector2(12, 0))
	assert_true(await wait_until(func() -> bool: return hare.get_state() == HostileCreature.STATE_WINDUP, 1.0), "it winds up a strike")
	hare.take_damage(10)
	assert_eq(hare.get_state(), HostileCreature.STATE_CHASE, "it lets the strike go")
	await wait_seconds(1.0)
	assert_eq(Vitals.get_value(&"fixture_hp"), 100, "and strikes no more")
	assert_gt(hare.global_position.x, AT.x + 20.0, "running from the player")

func test_a_creature_that_rages_there_rages_rather_than_runs() -> void:
	EnemyData.find(&"fixture_hare").enrage_below = 0.5
	_add_player()
	var hare := _add_hare(AT + Vector2(40, 0))
	hare.take_damage(10)
	assert_true(hare.rage.is_raging())
	assert_false(hare.flight.is_fleeing(), "its rage wins")
	await wait_seconds(1.0)
	assert_lt(hare.global_position.distance_to(AT), 30.0, "it comes on")

func test_a_creature_back_whole_from_its_defeat_no_longer_flees() -> void:
	var hare := _add_hare(AT + Vector2(40, 0))
	hare.take_damage(10)
	assert_true(hare.flight.is_fleeing())
	hare.take_damage(10)
	assert_false(hare.flight.is_fleeing(), "a fallen creature flees no more")
	hare.load_state_data({}, false)
	assert_false(hare.flight.is_fleeing(), "nor one back whole")

func test_a_creature_backed_against_a_wall_turns_on_the_player() -> void:
	_add_player()
	var hare := _add_hare(AT + Vector2(12, 0))
	_add_wall(AT + Vector2(24, 0))
	hare.take_damage(10)
	await wait_seconds(0.3)
	assert_false(hare.flight.is_cornered(), "up against the wall a moment, it is not cornered yet")
	assert_eq(Vitals.get_value(&"fixture_hp"), 100, "nor strikes")
	await wait_seconds(0.6)
	assert_true(hare.flight.is_cornered(), "getting no farther away, it is")
	assert_lt(Vitals.get_value(&"fixture_hp"), 100, "and strikes the player in its reach")

func test_a_cornered_creature_runs_again_once_it_can_get_away() -> void:
	EnemyData.find(&"fixture_hare").attack_cooldown = 0.1
	var player := _add_player()
	var hare := _add_hare(AT + Vector2(12, 0))
	_add_wall(AT + Vector2(24, 0))
	hare.take_damage(10)
	assert_true(await wait_until(func() -> bool: return hare.flight.is_cornered(), 1.5), "backed against the wall")
	# The player steps round below it, so it can get away up along the wall.
	player.global_position = hare.global_position + Vector2(-8, 12)
	var hp := Vitals.get_value(&"fixture_hp")
	await wait_seconds(0.5)
	assert_false(hare.flight.is_cornered(), "it is cornered no more")
	assert_lt(hare.global_position.y, AT.y - 10.0, "it gets away along the wall")
	assert_eq(Vitals.get_value(&"fixture_hp"), hp, "striking no more")

func test_a_cornered_creature_hit_as_it_winds_up_strikes_on() -> void:
	EnemyData.find(&"fixture_hare").windup_seconds = 0.4
	_add_player()
	var hare := _add_hare(AT + Vector2(12, 0))
	_add_wall(AT + Vector2(24, 0))
	hare.take_damage(10)
	assert_true(await wait_until(func() -> bool: return hare.get_state() == HostileCreature.STATE_WINDUP, 1.5), "cornered, it winds up")
	hare.take_damage(1)
	assert_eq(hare.get_state(), HostileCreature.STATE_WINDUP, "and a hit does not make it let go")
	await wait_seconds(0.5)
	assert_lt(Vitals.get_value(&"fixture_hp"), 100, "it strikes")

func test_a_creature_that_stops_fleeing_is_cornered_no_more() -> void:
	_add_player()
	var hare := _add_hare(AT + Vector2(12, 0))
	_add_wall(AT + Vector2(24, 0))
	hare.take_damage(10)
	assert_true(await wait_until(func() -> bool: return hare.flight.is_cornered(), 1.5))
	hare.load_state_data({}, false)
	assert_false(hare.flight.is_cornered(), "back whole, it is not cornered")
	hare.take_damage(10)
	assert_false(hare.flight.is_cornered(), "nor at once when it flees again")

func test_a_creature_loaded_whole_and_hurt_again_starts_its_flight_uncornered() -> void:
	_add_player()
	var hare := _add_hare(AT + Vector2(12, 0))
	_add_wall(AT + Vector2(24, 0))
	hare.take_damage(10)
	assert_true(await wait_until(func() -> bool: return hare.flight.is_cornered(), 1.5))
	# Nothing asks after its flight between the load and the hit.
	hare.load_state_data({}, false)
	hare.take_damage(10)
	assert_false(hare.flight.is_cornered(), "its flight starts uncornered")

func _add_wall(at: Vector2) -> void:
	var wall := StaticBody2D.new()
	var shape := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = Vector2(4, 200)
	shape.shape = box
	wall.add_child(shape)
	wall.position = at
	add_child_autofree(wall)

func _add_player() -> CharacterBody2D:
	var player := CharacterBody2D.new()
	player.add_to_group(&"player")
	player.add_child(PlayerHurtbox.new())
	player.global_position = AT
	add_child_autofree(player)
	return player

func _add_hare(at: Vector2) -> HostileCreature:
	var hare := HOSTILE_CREATURE_SCENE.instantiate() as HostileCreature
	hare.data = EnemyData.find(&"fixture_hare")
	add_child_autofree(hare)
	hare.global_position = at
	hare.provoke()
	return hare
