extends GutTest

## A creature's sight (`CreaturePursuit.sees()`, `EnemyData.sight_mask`):
## within its chase radius it notices the player only where no wall stands
## between them, keeps on a while once it lost sight of them chasing them, and
## a hit from the player's side sends it after them through anything.

const ContentFixture := preload("res://tiamat/core/test/content_fixture.gd")
const HOSTILE_CREATURE_SCENE := preload("res://tiamat/modules/combat/combat/hostile_creature.tscn")
## Where the player stands, away from the other tests' creatures.
const AT := Vector2(-6000, -6000)
## How far from the player the creature stands: within its chase radius.
const NEAR := Vector2(60, 0)

var _vitals_snapshot: Dictionary
var _reduced_motion := false

func before_each() -> void:
	_reduced_motion = GameSettings.reduced_motion
	GameSettings.reduced_motion = true
	_vitals_snapshot = Vitals.to_save_data()
	var slime := EnemyData.new()
	slime.id = &"fixture_slime"
	slime.display_name = "Slime"
	slime.chase_radius = 110.0
	slime.lose_sight_seconds = 0.3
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

func test_a_creature_does_not_notice_the_player_behind_a_wall() -> void:
	_add_player()
	var wall := _add_wall(AT + NEAR * 0.5)
	await get_tree().physics_frame
	var slime := _add_slime()
	await wait_physics_frames(10)
	assert_eq(slime.get_state(), HostileCreature.STATE_IDLE, "the wall hides the player")
	wall.free()
	assert_true(await wait_until(func() -> bool: return slime.get_state() == HostileCreature.STATE_CHASE, 0.5), "in sight, it goes after them")

func test_a_creature_keeps_after_the_player_it_lost_sight_of_a_while() -> void:
	_add_player()
	var slime := _add_slime()
	assert_true(await wait_until(func() -> bool: return slime.get_state() == HostileCreature.STATE_CHASE, 0.5))
	_add_wall(slime.global_position - NEAR * 0.3)
	await wait_seconds(0.15)
	assert_eq(slime.get_state(), HostileCreature.STATE_CHASE, "round the corner, it keeps on")
	assert_true(await wait_until(func() -> bool: return slime.get_state() == HostileCreature.STATE_IDLE, 1.0), "then it gives up")
	await wait_physics_frames(5)
	assert_eq(slime.get_state(), HostileCreature.STATE_IDLE, "and does not take up the chase again unseen")

func test_a_kind_without_a_sight_mask_senses_the_player_through_walls() -> void:
	EnemyData.find(&"fixture_slime").sight_mask = 0
	_add_player()
	_add_wall(AT + NEAR * 0.5)
	await get_tree().physics_frame
	var slime := _add_slime()
	assert_true(await wait_until(func() -> bool: return slime.get_state() == HostileCreature.STATE_CHASE, 0.5))

func test_a_hit_from_the_player_s_side_sends_it_after_them_unseen() -> void:
	_add_player()
	_add_wall(AT + NEAR * 0.5)
	await get_tree().physics_frame
	var slime := _add_slime()
	await wait_physics_frames(5)
	assert_eq(slime.get_state(), HostileCreature.STATE_IDLE)
	assert_true(slime.hurtbox.receive(Damage.new(1, FactionData.PLAYER)))
	assert_true(await wait_until(func() -> bool: return slime.get_state() == HostileCreature.STATE_CHASE, 1.0), "provoked, it goes after them behind the wall")

func _add_player() -> CharacterBody2D:
	var player := CharacterBody2D.new()
	player.add_to_group(&"player")
	player.add_child(PlayerHurtbox.new())
	player.global_position = AT
	add_child_autofree(player)
	return player

# A wall across the way from the player to the creature, on the games' wall
# layer.
func _add_wall(at: Vector2) -> StaticBody2D:
	var wall := StaticBody2D.new()
	var shape := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = Vector2(4, 200)
	shape.shape = box
	wall.add_child(shape)
	wall.position = at
	add_child_autofree(wall)
	return wall

func _add_slime() -> HostileCreature:
	var slime := HOSTILE_CREATURE_SCENE.instantiate() as HostileCreature
	slime.data = EnemyData.find(&"fixture_slime")
	add_child_autofree(slime)
	slime.global_position = AT + NEAR
	return slime
