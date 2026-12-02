extends GutTest

## How creatures keep out of each other's way (`CreatureCrowd`,
## `EnemyData.spacing`): their bodies pass through each other, but walking or
## standing they move apart from those they would stand on, and a kind with no
## spacing walks over them.

const ContentFixture := preload("res://tiamat/core/test/content_fixture.gd")
const HOSTILE_CREATURE_SCENE := preload("res://tiamat/modules/combat/combat/hostile_creature.tscn")
## Where the player stands, away from the other tests' creatures.
const AT := Vector2(6000, -6000)

var _vitals_snapshot: Dictionary
var _reduced_motion := false

func before_each() -> void:
	_reduced_motion = GameSettings.reduced_motion
	GameSettings.reduced_motion = true
	_vitals_snapshot = Vitals.to_save_data()
	var slime := EnemyData.new()
	slime.id = &"fixture_slime"
	slime.display_name = "Slime"
	slime.chase_radius = 200.0
	ContentFixture.use(self, [slime, ContentFixture.vital(&"fixture_hp")])
	var settings := CombatSettings.new()
	settings.health_vital_id = &"fixture_hp"
	ContentFixture.use_settings(self, [settings])
	Vitals.reset_new_game()

func after_each() -> void:
	# GUT frees the fixture content only after this hook.
	ContentRegistry.active = ContentDB
	# The game's own settings bound the snapshot, not the stand-ins'.
	ContentFixture.restore_definition()
	Vitals.load_save_data(_vitals_snapshot)
	GameSettings.reduced_motion = _reduced_motion
	# The creatures the test left go after this hook; their fight goes now.
	FightState.end_fight()

func test_creatures_coming_from_one_spot_fan_out() -> void:
	_add_player()
	var first := _add_slime(AT + Vector2(120, 0))
	var second := _add_slime(AT + Vector2(120, 0))
	assert_true(await wait_until(func() -> bool: return first.get_state() == HostileCreature.STATE_CHASE, 0.5))
	await wait_seconds(1.0)
	assert_lt(first.global_position.x, AT.x + 100.0, "they come on")
	assert_gt(first.global_position.distance_to(second.global_position), 12.0, "side by side, not one on the other")

func test_creatures_standing_on_one_spot_by_the_player_step_apart() -> void:
	# Their blows do not push the player away from where they stand.
	EnemyData.find(&"fixture_slime").knockback = 0.0
	_add_player()
	var first := _add_slime(AT + Vector2(8, 0))
	var second := _add_slime(AT + Vector2(8, 0))
	assert_true(await wait_until(func() -> bool: return first.get_state() == HostileCreature.STATE_CHASE, 0.5))
	await wait_seconds(1.5)
	assert_gt(first.global_position.distance_to(second.global_position), 12.0, "round the player, not one on the other")
	assert_lt(first.global_position.distance_to(AT), 30.0, "still at the player")
	assert_lt(second.global_position.distance_to(AT), 30.0, "still at the player")

func test_a_kind_with_no_spacing_walks_over_the_others() -> void:
	EnemyData.find(&"fixture_slime").spacing = 0.0
	_add_player()
	var first := _add_slime(AT + Vector2(120, 0))
	var second := _add_slime(AT + Vector2(120, 0))
	assert_true(await wait_until(func() -> bool: return first.get_state() == HostileCreature.STATE_CHASE, 0.5))
	await wait_seconds(1.0)
	assert_lt(first.global_position.x, AT.x + 100.0, "they come on")
	assert_lt(first.global_position.distance_to(second.global_position), 1.0, "one over the other, as a swarm")

func test_a_creature_alone_walks_straight_at_the_player() -> void:
	_add_player()
	var slime := _add_slime(AT + Vector2(120, 0))
	assert_true(await wait_until(func() -> bool: return slime.get_state() == HostileCreature.STATE_CHASE, 0.5))
	await wait_seconds(0.5)
	assert_almost_eq(slime.global_position.y, AT.y, 0.5, "nothing turns it aside")

func _add_player() -> CharacterBody2D:
	var player := CharacterBody2D.new()
	player.add_to_group(&"player")
	player.add_child(PlayerHurtbox.new())
	player.global_position = AT
	add_child_autofree(player)
	return player

func _add_slime(at: Vector2) -> HostileCreature:
	var slime := HOSTILE_CREATURE_SCENE.instantiate() as HostileCreature
	slime.data = EnemyData.find(&"fixture_slime")
	add_child_autofree(slime)
	slime.global_position = at
	return slime
