extends GutTest

## A creature's sight (`CreaturePursuit.sees()`, `EnemyData.sight_mask`):
## within its chase radius it notices the player only where no wall stands
## between them, keeps on a while once it lost sight of them chasing them, and
## a hit from the player's side sends it after them through anything; and it
## strikes or shoots at them only where it sees them (`CreatureStrike`).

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

func test_its_while_after_losing_sight_counts_from_then_though_it_was_provoked() -> void:
	var slime_data := EnemyData.find(&"fixture_slime")
	# It barely moves, so the wall goes up between them where they stand.
	slime_data.move_speed = 1.0
	slime_data.lose_sight_seconds = 0.5
	_add_player()
	var slime := _add_slime()
	assert_true(await wait_until(func() -> bool: return slime.get_state() == HostileCreature.STATE_CHASE, 0.5))
	slime.provoke(1.0)
	await wait_seconds(0.9)
	_add_wall(AT + (slime.global_position - AT) * 0.5)
	await wait_seconds(0.15)
	assert_eq(slime.get_state(), HostileCreature.STATE_CHASE, "it lost sight of them only just, as its provocation ended")
	assert_true(await wait_until(func() -> bool: return slime.get_state() == HostileCreature.STATE_IDLE, 1.0), "then it gives up")

func test_it_watches_for_the_player_as_it_winds_up() -> void:
	var slime_data := EnemyData.find(&"fixture_slime")
	slime_data.move_speed = 1.0
	slime_data.attack_range = 40.0
	slime_data.windup_seconds = 1.0
	slime_data.lose_sight_seconds = 0.6
	_add_player()
	var slime := _add_slime()
	slime.global_position = AT + Vector2(30, 0)
	assert_true(await wait_until(func() -> bool: return slime.get_state() == HostileCreature.STATE_WINDUP, 0.5))
	await wait_seconds(0.8)
	_add_wall(AT + Vector2(15, 0))
	assert_true(await wait_until(func() -> bool: return slime.get_state() != HostileCreature.STATE_WINDUP, 0.5))
	await wait_seconds(0.15)
	assert_eq(slime.get_state(), HostileCreature.STATE_CHASE, "it lost sight of them only late in its windup")
	assert_true(await wait_until(func() -> bool: return slime.get_state() == HostileCreature.STATE_IDLE, 1.0), "then it gives up")

func test_a_crowd_before_a_wall_does_not_let_it_see_through() -> void:
	_add_player()
	_add_wall(AT + NEAR * 0.5)
	# Actors on the layer the creature cannot see through, in a row before the
	# wall, each passed over in turn.
	for step: int in 6:
		var actor := CharacterBody2D.new()
		var body := CollisionShape2D.new()
		var circle := CircleShape2D.new()
		circle.radius = 1.0
		body.shape = circle
		actor.add_child(body)
		actor.position = AT + Vector2(34 + step * 2.5, 0)
		add_child_autofree(actor)
	await get_tree().physics_frame
	var slime := _add_slime()
	await wait_physics_frames(10)
	assert_eq(slime.get_state(), HostileCreature.STATE_IDLE, "the wall behind them still hides the player")

func test_out_of_sight_it_makes_for_where_it_last_saw_the_player() -> void:
	EnemyData.find(&"fixture_slime").lose_sight_seconds = 1.0
	var player := _add_player()
	var slime := _add_slime()
	assert_true(await wait_until(func() -> bool: return slime.get_state() == HostileCreature.STATE_CHASE, 0.5))
	var from := slime.global_position
	# The player slips round a corner: a wall hides where they went, not where
	# they were.
	var corner := _add_wall(AT + Vector2(15, 30))
	(corner.get_child(0).shape as RectangleShape2D).size = Vector2(70, 4)
	player.global_position = AT + Vector2(0, 80)
	await wait_seconds(0.5)
	assert_eq(slime.get_state(), HostileCreature.STATE_CHASE, "it looks for them")
	assert_lt(slime.global_position.x, from.x - 5.0, "toward where it saw them")
	assert_almost_eq(slime.global_position.y, from.y, 1.0, "not through the wall toward where they are")

func test_a_shooter_goes_to_look_for_the_player_it_lost_sight_of_near_it() -> void:
	var archer := EnemyData.find(&"fixture_slime")
	archer.shot_speed = 200.0
	archer.attack_range = 120.0
	archer.lose_sight_seconds = 3.0
	var player := _add_player()
	var slime := _add_slime()
	assert_true(await wait_until(func() -> bool: return slime.get_state() == HostileCreature.STATE_CHASE, 0.5))
	var from := slime.global_position
	# The player steps behind a wall, still within its reach, where it would
	# stand to shoot them if it saw them.
	var cover := _add_wall(AT + Vector2(35, 25))
	(cover.get_child(0).shape as RectangleShape2D).size = Vector2(60, 4)
	player.global_position = AT + Vector2(0, 45)
	await get_tree().physics_frame
	var shots: Array[Projectile] = []
	var count := func(node: Node) -> void:
		if node is Projectile:
			shots.append(node)
	get_tree().node_added.connect(count)
	await wait_seconds(0.5)
	assert_eq(slime.get_state(), HostileCreature.STATE_CHASE, "it looks for them")
	assert_lt(slime.global_position.x, from.x - 5.0, "toward where it saw them, not standing at the wall")
	assert_eq(shots.size(), 0, "it does not shoot into the wall")
	assert_true(await wait_until(func() -> bool: return not shots.is_empty(), 2.0), "round the wall, it sees them and shoots")
	get_tree().node_added.disconnect(count)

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

func test_a_creature_strikes_no_player_through_a_wall() -> void:
	EnemyData.find(&"fixture_slime").attack_range = 40.0
	_add_player()
	var wall := _add_wall(AT + Vector2(20, 0))
	await get_tree().physics_frame
	var slime := _add_slime()
	slime.provoke(10.0)
	watch_signals(CombatEvents)
	await wait_seconds(1.5)
	assert_lt(slime.global_position.distance_to(AT), 40.0, "it pressed up to the wall, within its reach")
	assert_signal_emit_count(CombatEvents, "player_hurt", 0, "no blow passes the wall")
	wall.free()
	assert_true(await wait_until(func() -> bool: return get_signal_emit_count(CombatEvents, "player_hurt") > 0, 1.5), "with the wall gone, it strikes")

func test_a_creature_spends_no_shot_on_a_wall() -> void:
	var archer := EnemyData.find(&"fixture_slime")
	archer.shot_speed = 200.0
	archer.attack_range = 120.0
	_add_player()
	var wall := _add_wall(AT + NEAR * 0.5)
	await get_tree().physics_frame
	var shots: Array[Projectile] = []
	var count := func(node: Node) -> void:
		if node is Projectile:
			shots.append(node)
	get_tree().node_added.connect(count)
	var slime := _add_slime()
	slime.provoke(10.0)
	await wait_seconds(0.5)
	assert_eq(shots.size(), 0, "it does not shoot into the wall")
	wall.free()
	assert_true(await wait_until(func() -> bool: return not shots.is_empty(), 1.0), "in sight, it shoots")
	get_tree().node_added.disconnect(count)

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
