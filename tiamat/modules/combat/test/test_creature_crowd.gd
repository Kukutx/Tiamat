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

func test_creatures_on_one_spot_under_different_parents_part_too() -> void:
	_add_player()
	# Each the first of its parent's children, so their places among their
	# siblings are the same.
	var first := _add_slime(AT + Vector2(120, 0), _add_parent())
	var second := _add_slime(AT + Vector2(120, 0), _add_parent())
	assert_true(await wait_until(func() -> bool: return first.get_state() == HostileCreature.STATE_CHASE, 0.5))
	await wait_seconds(1.0)
	assert_lt(first.global_position.x, AT.x + 105.0, "one comes on")
	assert_lt(second.global_position.x, AT.x + 105.0, "and so does the other")
	assert_gt(first.global_position.distance_to(second.global_position), 12.0, "side by side")

func test_a_wider_spacing_keeps_them_further_apart() -> void:
	EnemyData.find(&"fixture_slime").spacing = 2.0
	_add_player()
	# One behind the other, their bodies apart but within twice their sizes.
	var first := _add_slime(AT + Vector2(120, 0))
	var second := _add_slime(AT + Vector2(148, 0))
	assert_true(await wait_until(func() -> bool: return first.get_state() == HostileCreature.STATE_CHASE, 0.5))
	await wait_seconds(1.0)
	assert_gt(first.global_position.distance_to(second.global_position), 29.5, "the one behind falls back")

func test_a_kind_with_no_spacing_walks_over_the_others() -> void:
	EnemyData.find(&"fixture_slime").spacing = 0.0
	_add_player()
	var first := _add_slime(AT + Vector2(120, 0))
	var second := _add_slime(AT + Vector2(120, 0))
	assert_true(await wait_until(func() -> bool: return first.get_state() == HostileCreature.STATE_CHASE, 0.5))
	await wait_seconds(1.0)
	assert_lt(first.global_position.x, AT.x + 100.0, "they come on")
	assert_lt(first.global_position.distance_to(second.global_position), 1.0, "one over the other, as a swarm")

func test_a_creature_keeps_from_the_nearest_though_more_stand_further_off() -> void:
	# With no player about, they stand where they are put.
	var first := _add_slime(AT)
	# A ring of them round it, near enough to be looked over, out of its room.
	for i in CreatureCrowd.MOST * 2:
		_add_slime(AT + Vector2.from_angle(TAU * i / (CreatureCrowd.MOST * 2)) * 19.0)
	# And, put down last, one well within it, below.
	_add_slime(AT + Vector2(0, 10))
	await wait_physics_frames(2)
	var away := await _push_on(first)
	assert_almost_eq(away.y, -0.375, 0.01, "it is pushed up, off the near one")
	assert_almost_eq(away.x, 0.0, 0.01, "and by nothing else")

func test_a_creature_keeps_from_only_the_nearest_of_those_it_stands_among() -> void:
	var first := _add_slime(AT)
	# More than it keeps from, each within its room, each further off, all
	# to its right but the furthest, to its left.
	for i in CreatureCrowd.MOST:
		_add_slime(AT + Vector2(i + 1, 0))
	_add_slime(AT + Vector2(-(CreatureCrowd.MOST + 1), 0))
	await wait_physics_frames(2)
	var away := await _push_on(first)
	# 16 px apart is its room: the eight nearest push it left, the furthest
	# would push it back.
	var expected := 0.0
	for i in CreatureCrowd.MOST:
		expected -= 1.0 - (i + 1) / 16.0
	assert_almost_eq(away.x, expected, 0.01, "pushed by the nearest it keeps from, not the one past them")

func test_a_creature_alone_walks_straight_at_the_player() -> void:
	_add_player()
	var slime := _add_slime(AT + Vector2(120, 0))
	assert_true(await wait_until(func() -> bool: return slime.get_state() == HostileCreature.STATE_CHASE, 0.5))
	await wait_seconds(0.5)
	assert_almost_eq(slime.global_position.y, AT.y, 0.5, "nothing turns it aside")

# How the creatures round `creature` push it, at the first look of a crowd of
# its own.
func _push_on(creature: HostileCreature) -> Vector2:
	var crowd := CreatureCrowd.new(creature)
	var away := Vector2.ZERO
	for i in CreatureCrowd.LOOK_EVERY:
		away = crowd.push()
		if not away.is_zero_approx():
			break
		await wait_physics_frames(1)
	return away

func _add_player() -> CharacterBody2D:
	var player := CharacterBody2D.new()
	player.add_to_group(&"player")
	player.add_child(PlayerHurtbox.new())
	player.global_position = AT
	add_child_autofree(player)
	return player

func _add_parent() -> Node2D:
	var parent := Node2D.new()
	add_child_autofree(parent)
	return parent

# A slime `at` that place, under `parent` or the test.
func _add_slime(at: Vector2, parent: Node = null) -> HostileCreature:
	var slime := HOSTILE_CREATURE_SCENE.instantiate() as HostileCreature
	slime.data = EnemyData.find(&"fixture_slime")
	if parent == null:
		add_child_autofree(slime)
	else:
		parent.add_child(slime)
	slime.global_position = at
	return slime
