extends GutTest

const ContentFixture := preload("res://tiamat/core/test/content_fixture.gd")
const HOSTILE_CREATURE_SCENE := preload("res://tiamat/modules/combat/combat/hostile_creature.tscn")

var _clock_snapshot: Dictionary
var _inventory_snapshot: Dictionary
var _vitals_snapshot: Dictionary
var _hotbar_snapshot: Dictionary
var _world_snapshot: Dictionary
var _reduced_motion := false
var _options: GameOptions

func before_each() -> void:
	_reduced_motion = GameSettings.reduced_motion
	_options = GameSettings.options
	# The player's choice of foe strength would change the creatures' health:
	# none keeps each kind's own.
	GameSettings.options = GameOptions.new()
	_clock_snapshot = WorldClock.to_save_data()
	_inventory_snapshot = InventoryState.to_save_data()
	_vitals_snapshot = Vitals.to_save_data()
	_hotbar_snapshot = Hotbar.to_save_data()
	_world_snapshot = WorldState.to_save_data()
	ContentFixture.use(self, _fixture_content())
	var settings := CombatSettings.new()
	settings.health_vital_id = &"fixture_hp"
	ContentFixture.use_settings(self, [settings])
	InventoryState.clear()
	WorldState.clear()
	Vitals.reset_new_game()

func after_each() -> void:
	# GUT frees the fixture content only after this method: restore the
	# services with the game's content, which their snapshots name.
	ContentRegistry.active = ContentDB
	WorldClock.load_save_data(_clock_snapshot)
	InventoryState.load_save_data(_inventory_snapshot)
	Vitals.load_save_data(_vitals_snapshot)
	Hotbar.load_save_data(_hotbar_snapshot)
	WorldState.load_save_data(_world_snapshot)
	GameSettings.reduced_motion = _reduced_motion
	GameSettings.options = _options
	# The creatures the test left go after this hook; their fight goes now.
	FightState.end_fight()
	# So do the broods and the rings of those it felled, which no later test
	# should meet.
	for young in _brood():
		young.free()
	for ring in _rings():
		ring.free()

func test_loaded_enemy_state_clamps_future_respawn_markers() -> void:
	WorldClock.set_time(10, 8 * 60)
	var enemy := _add_slime(&"")
	enemy.load_state_data({"health": 999, "defeated": true, "defeated_day": 999999, "pending_drop_quantity": 999999}, false)
	assert_true(enemy.is_defeated)
	assert_eq(enemy.defeated_day, 10)
	assert_eq(enemy.health.current, 0)
	assert_eq(enemy.drop.quantity, 999999)
	assert_eq(enemy.collision_layer, 0, "a creature loaded as defeated blocks nothing")
	assert_false(enemy.is_physics_processing())
	enemy.load_state_data({"health": 0, "defeated": false, "defeated_day": 999999, "pending_drop_quantity": -10}, false)
	assert_false(enemy.is_defeated)
	assert_eq(enemy.defeated_day, 0)
	assert_eq(enemy.health.current, enemy.data.max_health)
	assert_eq(enemy.drop.quantity, 0)
	assert_ne(enemy.collision_layer, 0, "and one loaded alive does")
	assert_true(enemy.is_physics_processing())

func test_creature_takes_damage_drops_loot_and_reports_its_defeat() -> void:
	var slime := HOSTILE_CREATURE_SCENE.instantiate() as HostileCreature
	slime.data = EnemyData.find(&"fixture_slime")
	slime.persistent_id = &""
	slime.global_position = Vector2(10000, 10000)
	add_child_autofree(slime)
	watch_signals(CombatEvents)

	assert_true(slime.take_damage(15))
	assert_eq(slime.health.current, 15)
	assert_true(slime.take_damage(15))
	assert_true(slime.is_defeated)
	assert_eq(InventoryState.get_quantity(&"fixture_gel"), 1)
	assert_signal_emit_count(CombatEvents, "enemy_defeated", 1)
	assert_signal_emitted_with_parameters(CombatEvents, "enemy_defeated", [&"fixture_slime", 20, Vector2(10000, 10000)])

func test_the_loot_stat_changes_what_a_creature_drops() -> void:
	var slime := HOSTILE_CREATURE_SCENE.instantiate() as HostileCreature
	slime.data = EnemyData.find(&"fixture_slime")
	slime.persistent_id = &""
	add_child_autofree(slime)
	assert_eq(slime.get_drop_quantity(), 1)
	var loot := _Loot.new()
	GameStats.register_source(loot)
	loot.multiplier = 3.0
	assert_eq(slime.get_drop_quantity(), 3)
	loot.multiplier = 1.5
	assert_between(slime.get_drop_quantity(), 1, 2, "half a gel more, by chance")
	loot.multiplier = 0.0001
	assert_eq(slime.get_drop_quantity(), 0, "next to nothing drops nothing")
	assert_true(slime.take_damage(30))
	assert_eq(InventoryState.get_quantity(&"fixture_gel"), 0)
	GameStats.unregister_source(loot)

func test_a_creature_chases_and_strikes_the_player_s_hurtbox() -> void:
	GameSettings.reduced_motion = true
	var player := CharacterBody2D.new()
	player.add_to_group(&"player")
	var target := PlayerHurtbox.new()
	player.add_child(target)
	player.global_position = Vector2(5000, 5000)
	add_child_autofree(player)
	var slime := _add_slime(&"")
	slime.global_position = player.global_position + Vector2(10, 0)
	watch_signals(CombatEvents)
	for frame in range(10):
		if not Vitals.is_full(&"fixture_hp"):
			break
		await get_tree().physics_frame
	assert_eq(slime.get_state(), HostileCreature.STATE_CHASE)
	assert_eq(Vitals.get_value(&"fixture_hp"), 100 - slime.data.contact_damage)
	assert_signal_emit_count(CombatEvents, "player_hurt", 1)
	assert_true(target.is_invincible(), "the next strike waits for the player's moment")
	assert_eq(FightState.get_hunter_count(), 1, "a creature that chases the player hunts them")
	slime.free()
	assert_eq(FightState.get_hunter_count(), 0, "one that leaves hunts no more")

func test_a_creature_strikes_the_player_its_body_touches_beyond_its_reach() -> void:
	GameSettings.reduced_motion = true
	# Its body and the player's meet 14 pixels apart, beyond this reach; with a
	# player as wide as a cart, 32.
	EnemyData.find(&"fixture_slime").attack_range = 10.0
	for radius: float in [6.0, 24.0]:
		Vitals.reset_new_game()
		var player := CharacterBody2D.new()
		player.add_to_group(&"player")
		player.collision_layer = 2
		var body := CollisionShape2D.new()
		var circle := CircleShape2D.new()
		circle.radius = radius
		body.shape = circle
		player.add_child(body)
		player.add_child(PlayerHurtbox.new())
		player.global_position = Vector2(5000, 5000)
		add_child_autofree(player)
		var slime := _add_slime(&"")
		slime.global_position = player.global_position + Vector2(radius + 18.0, 0)
		for frame in range(120):
			if not Vitals.is_full(&"fixture_hp"):
				break
			await get_tree().physics_frame
		assert_gt(slime.global_position.distance_to(player.global_position), 10.0, "the bodies keep it out of its attack range")
		assert_eq(Vitals.get_value(&"fixture_hp"), 100 - slime.data.contact_damage, "yet pushing against a player of radius %s, it strikes them" % radius)
		player.free()
		slime.free()

func test_a_creature_that_winds_up_strikes_only_if_the_player_stays_in_reach() -> void:
	var player := CharacterBody2D.new()
	player.add_to_group(&"player")
	player.add_child(PlayerHurtbox.new())
	player.global_position = Vector2(5000, 5000)
	add_child_autofree(player)
	var slime := _add_slime(&"")
	slime.data.windup_seconds = 0.3
	slime.global_position = player.global_position + Vector2(10, 0)
	assert_true(await wait_until(func() -> bool: return slime.get_state() == HostileCreature.STATE_WINDUP, 1.0), "the player in reach")
	assert_eq(slime.visual.modulate, slime.windup_color, "it glows")
	assert_true(Vitals.is_full(&"fixture_hp"), "nothing lands yet")
	player.global_position += Vector2(slime.data.attack_range * 2.0, 0)
	assert_true(await wait_until(func() -> bool: return slime.get_state() != HostileCreature.STATE_WINDUP, 1.0))
	assert_true(Vitals.is_full(&"fixture_hp"), "a step out of reach dodges it")
	assert_eq(slime.visual.modulate, Color.WHITE)
	slime.global_position = player.global_position + Vector2(10, 0)
	assert_true(await wait_until(func() -> bool: return slime.get_state() == HostileCreature.STATE_WINDUP, 3.0), "again once its cooldown is over")
	assert_true(slime.hurtbox.receive(Damage.new(1, FactionData.PLAYER)))
	assert_eq(slime.get_state(), HostileCreature.STATE_HURT, "a hit stuns it out of its windup")
	assert_eq(slime.visual.modulate, Color.WHITE)
	assert_true(await wait_until(func() -> bool: return not Vitals.is_full(&"fixture_hp"), 3.0), "one that stays in reach is struck")
	assert_eq(Vitals.get_value(&"fixture_hp"), 100 - slime.data.contact_damage)

func test_a_hit_stuns_the_creature_for_a_moment() -> void:
	var slime := _add_slime(&"")
	slime.global_position = Vector2(-5000, -5000)
	watch_signals(CombatEvents)
	assert_false(slime.hurtbox.receive(Damage.new(12, FactionData.MONSTERS)), "its own side")
	assert_true(slime.hurtbox.receive(Damage.new(12, FactionData.PLAYER, null, Vector2(100, 0))))
	assert_eq(slime.health.current, 18)
	assert_eq(slime.get_state(), HostileCreature.STATE_HURT)
	assert_signal_emitted_with_parameters(CombatEvents, "enemy_hurt", [&"fixture_slime", 12, Vector2(-5000, -5000), false])
	await wait_until(func() -> bool: return not slime.hurtbox.is_invincible(), 1.0)
	assert_true(slime.hurtbox.receive(Damage.new(1, FactionData.PLAYER)), "the next hit after its invincibility")
	await wait_seconds(slime.data.stun_seconds * 0.75)
	assert_eq(slime.get_state(), HostileCreature.STATE_HURT, "each hit stuns it from that hit")
	await wait_seconds(slime.data.stun_seconds * 0.5)
	assert_ne(slime.get_state(), HostileCreature.STATE_HURT)
	assert_true(slime.take_damage(17))
	assert_eq(slime.get_state(), HostileCreature.STATE_DEFEATED)
	assert_false(slime.hurtbox.enabled, "nothing hits a defeated creature")

func test_a_creature_the_player_hurts_from_afar_goes_after_them_for_a_while() -> void:
	var player := CharacterBody2D.new()
	player.add_to_group(&"player")
	player.add_child(PlayerHurtbox.new())
	player.global_position = Vector2(7000, -7000)
	add_child_autofree(player)
	var slime := _add_slime(&"")
	slime.data.provoked_seconds = 0.5
	var far := slime.data.chase_radius + 40.0
	slime.global_position = player.global_position + Vector2(far, 0)
	await wait_physics_frames(2)
	assert_eq(slime.get_state(), HostileCreature.STATE_IDLE, "too far to notice the player")
	assert_true(slime.hurtbox.receive(Damage.new(1, FactionData.PLAYER)))
	assert_true(await wait_until(func() -> bool: return slime.get_state() == HostileCreature.STATE_CHASE, 1.0), "hurt by them, it goes after them")
	await wait_physics_frames(5)
	assert_lt(slime.global_position.x, player.global_position.x + far, "toward them")
	assert_true(await wait_until(func() -> bool: return slime.get_state() == HostileCreature.STATE_IDLE, 1.5), "still out of its reach once that passes, it gives up")
	slime.data.provoked_seconds = 0.0
	assert_true(slime.hurtbox.receive(Damage.new(1, FactionData.PLAYER)))
	await wait_seconds(slime.data.stun_seconds + 0.1)
	assert_eq(slime.get_state(), HostileCreature.STATE_IDLE, "a kind that is never provoked leaves them be")

func test_a_creature_the_player_killed_comes_back_unprovoked() -> void:
	WorldClock.set_time(3, 8 * 60)
	var player := CharacterBody2D.new()
	player.add_to_group(&"player")
	player.add_child(PlayerHurtbox.new())
	player.global_position = Vector2(9000, -9000)
	add_child_autofree(player)
	var slime := _add_slime(&"")
	slime.global_position = player.global_position + Vector2(slime.data.chase_radius + 40.0, 0)
	assert_true(slime.hurtbox.receive(Damage.new(30, FactionData.PLAYER)), "a killing blow from afar")
	assert_true(slime.is_defeated)
	slime.provoke()
	for frame in range(120):
		if not slime.is_physics_processing():
			break
		await get_tree().physics_frame
	WorldClock.set_time(4, 8 * 60)
	assert_false(slime.is_defeated)
	await wait_physics_frames(3)
	assert_eq(slime.get_state(), HostileCreature.STATE_IDLE, "back, it does not go after a player still far")

func test_a_creature_the_player_hurts_calls_those_of_its_side_nearby() -> void:
	var player := CharacterBody2D.new()
	player.add_to_group(&"player")
	player.add_child(PlayerHurtbox.new())
	player.global_position = Vector2(-7000, -7000)
	add_child_autofree(player)
	var hurt := _add_slime(&"")
	var near := _add_slime(&"")
	var far := _add_slime(&"")
	var away := hurt.data.chase_radius + 40.0
	hurt.global_position = player.global_position + Vector2(away, 0)
	near.global_position = hurt.global_position + Vector2(0, 30)
	far.global_position = hurt.global_position + Vector2(0, -90)
	hurt.data.call_radius = 60.0
	hurt.data.provoked_seconds = 0.3
	# Another kind of its side, provoked longer.
	near.data = hurt.data.duplicate()
	near.data.provoked_seconds = 0.8
	assert_true(hurt.hurtbox.receive(Damage.new(1, FactionData.PLAYER)))
	await wait_physics_frames(3)
	assert_eq(near.get_state(), HostileCreature.STATE_CHASE, "one of its side within its cry goes after the player")
	assert_eq(far.get_state(), HostileCreature.STATE_IDLE, "one beyond it does not hear")
	assert_true(await wait_until(func() -> bool: return hurt.get_state() == HostileCreature.STATE_IDLE, 1.0), "the one hurt gives up after its own time")
	assert_eq(near.get_state(), HostileCreature.STATE_CHASE, "the one it called goes on for its own kind's time")
	assert_true(await wait_until(func() -> bool: return near.get_state() == HostileCreature.STATE_IDLE, 1.5), "the player still far, it gives up in time")
	hurt.data.call_radius = 0.0
	await wait_until(func() -> bool: return not hurt.hurtbox.is_invincible(), 1.0)
	assert_true(hurt.hurtbox.receive(Damage.new(1, FactionData.PLAYER)))
	await wait_physics_frames(3)
	assert_eq(near.get_state(), HostileCreature.STATE_IDLE, "a kind that fights alone calls none")

func test_a_kind_that_charges_rushes_where_the_player_stood_and_strikes_them() -> void:
	GameSettings.reduced_motion = true
	var boar := _charger()
	var player := _add_body_player(Vector2(5000, 5000))
	var slime := _add_slime(&"")
	slime.global_position = player.global_position + Vector2(50, 0)
	assert_true(await wait_until(func() -> bool: return slime.get_state() == HostileCreature.STATE_WINDUP, 1.0), "within its range it winds up")
	assert_true(await wait_until(func() -> bool: return not Vitals.is_full(&"fixture_hp"), 1.5), "then rushes into the player who stayed")
	assert_eq(Vitals.get_value(&"fixture_hp"), 100 - boar.contact_damage, "and strikes them once")
	assert_lt(slime.global_position.x, 5050.0 - 20.0, "having rushed at them")
	assert_eq(FightState.get_hunter_count(), 1, "a charge hunts them")

func test_a_step_aside_dodges_a_charge_and_a_wall_stops_one() -> void:
	GameSettings.reduced_motion = true
	_charger()
	var player := _add_body_player(Vector2(5000, 5000))
	var slime := _add_slime(&"")
	slime.global_position = player.global_position + Vector2(50, 0)
	assert_true(await wait_until(func() -> bool: return slime.get_state() == HostileCreature.STATE_WINDUP, 1.0))
	player.global_position += Vector2(0, 40)
	assert_true(await wait_until(func() -> bool: return slime.global_position.x < 4970.0, 1.5), "it rushes on past where the player stood")
	assert_true(Vitals.is_full(&"fixture_hp"), "missing the player who stepped aside")
	player.global_position = Vector2(5000, 5000)
	slime.global_position = Vector2(5050, 5000)
	# One that senses the player through walls, so it charges at them behind one.
	slime.data.sight_mask = 0
	var wall := StaticBody2D.new()
	var shape := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = Vector2(4, 200)
	shape.shape = box
	wall.add_child(shape)
	wall.position = Vector2(5025, 5000)
	add_child_autofree(wall)
	assert_true(await wait_until(func() -> bool: return slime.get_state() == HostileCreature.STATE_WINDUP, 3.0), "it winds up again")
	assert_true(await wait_until(func() -> bool: return slime.get_state() == HostileCreature.STATE_CHASE, 1.5))
	assert_gt(slime.global_position.x, 5025.0, "a wall stops it")
	assert_true(Vitals.is_full(&"fixture_hp"), "and spares the player behind it")

func test_a_wall_met_aslant_ends_a_charge_before_it_slides_into_the_player() -> void:
	_charger()
	# The player stands below where a charge down and to the right meets
	# the wall, along the way it would slide on down the wall.
	var player := _add_body_player(Vector2(5012, 5036))
	var slime := _add_slime(&"")
	slime.set_physics_process(false)
	slime.global_position = Vector2(5000, 5000)
	var wall := StaticBody2D.new()
	var shape := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = Vector2(20, 200)
	shape.shape = box
	wall.add_child(shape)
	wall.position = Vector2(5030, 5000)
	add_child_autofree(wall)
	await wait_physics_frames(2)
	var charge := CreatureCharge.new(slime, CreatureStrike.new(slime))
	charge.aim(Vector2(5100, 5100))
	charge.begin()
	# One step of 60 pixels: 17 to the wall, the rest would slide 30 down it.
	var delta := get_physics_process_delta_time()
	assert_false(charge.run(delta, 60.0 / delta, player), "the wall ends it")
	assert_almost_eq(slime.global_position.y, 5012.0, 1.0, "where it met the wall")
	assert_true(Vitals.is_full(&"fixture_hp"), "sparing the player along the wall")

func test_a_creature_winding_up_a_charge_shows_the_lane_it_will_rush_along() -> void:
	_charger()
	var player := _add_body_player(Vector2(5000, 5000))
	var slime := _add_slime(&"")
	slime.global_position = player.global_position + Vector2(50, 0)
	assert_true(await wait_until(func() -> bool: return slime.get_state() == HostileCreature.STATE_WINDUP, 1.0))
	var lane := slime.get_node_or_null(^"ChargeLane") as ChargeLane
	assert_not_null(lane, "it lays a lane as it winds up")
	if lane == null:
		return
	assert_true(lane.visible)
	assert_almost_eq(Vector2.from_angle(lane.rotation), Vector2.LEFT, Vector2.ONE * 0.01, "toward the player")
	assert_almost_eq(lane.length, 90.0, 0.01, "as long as its charge")
	assert_almost_eq(lane.width, 12.0, 0.01, "as wide as its body sweeps: its height, rushing sideways")
	assert_eq(lane.color, CombatSettings.current().charge_lane_color)
	assert_eq(lane.get_index(), 0, "under its look")
	assert_true(await wait_until(func() -> bool: return slime.get_state() != HostileCreature.STATE_WINDUP, 1.0))
	assert_false(lane.visible, "taken up as it rushes")
	CombatSettings.current().charge_lane_color = Color.TRANSPARENT
	slime.global_position = player.global_position + Vector2(50, 0)
	assert_true(await wait_until(func() -> bool: return slime.get_state() == HostileCreature.STATE_WINDUP, 3.0))
	assert_false(lane.visible, "and none where the game shows none")

func test_a_lane_is_as_wide_as_the_body_sweeps_and_follows_a_push() -> void:
	_charger()
	var player := _add_body_player(Vector2(5000, 5000))
	var slime := _add_slime(&"")
	slime.data.stun_seconds = 0.0
	slime.data.windup_seconds = 0.5
	slime.global_position = player.global_position + Vector2(36, 36)
	assert_true(await wait_until(func() -> bool: return slime.get_state() == HostileCreature.STATE_WINDUP, 1.0))
	var lane := slime.get_node_or_null(^"ChargeLane") as ChargeLane
	assert_not_null(lane)
	if lane == null:
		return
	assert_almost_eq(lane.width, (16.0 + 12.0) * sqrt(0.5), 0.1, "a 16 by 12 body sweeps wider aslant")
	# A hit that does not stun it pushes it aside as it winds up.
	slime.global_position += Vector2(0, -60)
	await wait_physics_frames(2)
	assert_eq(slime.get_state(), HostileCreature.STATE_WINDUP, "still winding up")
	var way := (Vector2(5000, 5000) - slime.global_position).normalized()
	assert_almost_eq(Vector2.from_angle(lane.rotation), way, Vector2.ONE * 0.05, "the lane turns to where it will rush now")
	slime.global_position = Vector2(5000, 5000)
	await wait_physics_frames(2)
	assert_false(lane.visible, "none from the very spot it eyed")
	slime.global_position = Vector2(5000, 5040)
	await wait_physics_frames(2)
	assert_true(lane.visible, "and again once pushed off it")

func test_a_creature_that_strikes_in_place_lays_no_lane() -> void:
	var player := _add_body_player(Vector2(5000, 5000))
	var slime := _add_slime(&"")
	slime.data.windup_seconds = 0.3
	slime.global_position = player.global_position + Vector2(15, 0)
	assert_true(await wait_until(func() -> bool: return slime.get_state() == HostileCreature.STATE_WINDUP, 1.0))
	assert_null(slime.get_node_or_null(^"ChargeLane"))

func test_a_kind_that_charges_and_shoots_is_a_problem() -> void:
	var boar := _charger()
	boar.shot_speed = 120.0
	assert_eq(boar.find_problems(ContentRegistry.active), PackedStringArray(["both charges and shoots"]))

func test_a_kind_that_shrugs_hits_off_presses_on_mid_strike() -> void:
	var player := CharacterBody2D.new()
	player.add_to_group(&"player")
	player.add_child(PlayerHurtbox.new())
	player.global_position = Vector2(-7000, 7000)
	add_child_autofree(player)
	var slime := _add_slime(&"")
	slime.data.stun_seconds = 0.0
	slime.data.windup_seconds = 0.3
	slime.global_position = player.global_position + Vector2(10, 0)
	assert_true(await wait_until(func() -> bool: return slime.get_state() == HostileCreature.STATE_WINDUP, 1.0))
	assert_true(slime.hurtbox.receive(Damage.new(5, FactionData.PLAYER)))
	assert_eq(slime.health.current, 25, "the hit lands")
	assert_eq(slime.get_state(), HostileCreature.STATE_WINDUP, "yet it winds up on")
	assert_true(await wait_until(func() -> bool: return not Vitals.is_full(&"fixture_hp"), 1.0), "and strikes")

func test_a_defeated_creature_rests_until_it_comes_back() -> void:
	WorldClock.set_time(3, 8 * 60)
	var slime := _add_slime(&"")
	slime.global_position = Vector2(10000, 10000)
	assert_true(slime.is_physics_processing())
	assert_true(slime.take_damage(30))
	# Its death plays out, then nothing of it runs.
	for frame in range(120):
		if not slime.is_physics_processing():
			break
		await get_tree().physics_frame
	assert_false(slime.is_physics_processing())
	WorldClock.set_time(4, 8 * 60)
	assert_false(slime.is_defeated)
	assert_true(slime.is_physics_processing())

func test_a_creature_stands_on_its_scene_s_layers_and_comes_back_on_them() -> void:
	WorldClock.set_time(3, 8 * 60)
	var slime := HOSTILE_CREATURE_SCENE.instantiate() as HostileCreature
	slime.data = EnemyData.find(&"fixture_slime")
	# A game whose creatures stand on a layer of their own and meet only walls.
	slime.collision_layer = 32
	slime.collision_mask = 1
	add_child_autofree(slime)
	slime.global_position = Vector2(10000, 10000)
	assert_eq([slime.collision_layer, slime.collision_mask], [32, 1], "its scene's layers")
	assert_true(slime.take_damage(30))
	assert_eq([slime.collision_layer, slime.collision_mask], [0, 0], "fallen, nothing meets it")
	WorldClock.set_time(4, 8 * 60)
	assert_false(slime.is_defeated)
	assert_eq([slime.collision_layer, slime.collision_mask], [32, 1], "back, on its scene's layers again")

func test_a_creature_leaves_a_ring_where_it_falls_as_large_as_it_and_in_its_colour() -> void:
	GameSettings.reduced_motion = false
	var settings := CombatSettings.current()
	settings.defeat_burst_seconds = 0.3
	var fallen := _add_slime(&"")
	fallen.load_state_data({"health": 0, "defeated": true, "defeated_day": WorldClock.day}, false)
	var slime := _add_slime(&"")
	slime.global_position = Vector2(10000, 10000)
	assert_eq(_rings().size(), 0, "none for one standing or one that loads fallen")
	slime.take_damage(30)
	var rings := _rings()
	assert_eq(rings.size(), 1, "one where it fell")
	if rings.size() != 1:
		return
	var ring := rings[0]
	assert_eq(ring.global_position, Vector2(10000, 10000))
	assert_eq(ring.color, slime.data.fallback_color, "in its colour")
	var size := slime.data.collision_size.length() * 0.5
	assert_almost_eq(ring.radius, size, 0.01, "as large as it stands")
	await get_tree().create_timer(0.15).timeout
	assert_gt(ring.radius, size * 1.2, "growing")
	assert_lt(ring.modulate.a, 1.0, "fading")
	await get_tree().create_timer(0.25).timeout
	assert_false(is_instance_valid(ring), "then gone")

func test_an_elite_s_ring_is_larger_and_tinted_and_a_game_may_show_none() -> void:
	var elite := _elite(&"fixture_hulking", "Hulking %s")
	elite.size_scale = 1.25
	elite.tint = Color(1, 0.5, 0.5)
	var slime := HOSTILE_CREATURE_SCENE.instantiate() as HostileCreature
	slime.data = EnemyData.find(&"fixture_slime")
	slime.elite = elite
	add_child_autofree(slime)
	slime.take_damage(slime.health.current)
	var rings := _rings()
	assert_eq(rings.size(), 1)
	if rings.size() != 1:
		return
	var ring := rings[0]
	assert_almost_eq(ring.radius, slime.data.collision_size.length() * 0.5 * 1.25, 0.01)
	assert_eq(ring.color, slime.data.fallback_color * Color(1, 0.5, 0.5))
	ring.free()
	CombatSettings.current().defeat_burst_seconds = 0.0
	var plain := _add_slime(&"")
	plain.take_damage(30)
	assert_true(plain.is_defeated)
	assert_eq(_rings().size(), 0, "none where the game shows none")

func test_a_kind_that_breaks_up_leaves_its_brood_round_where_it_fell_for_good() -> void:
	WorldClock.set_time(3, 8 * 60)
	var player := CharacterBody2D.new()
	player.add_to_group(&"player")
	player.add_child(PlayerHurtbox.new())
	player.global_position = Vector2(7000, -7000)
	add_child_autofree(player)
	var king := HOSTILE_CREATURE_SCENE.instantiate() as HostileCreature
	king.data = EnemyData.find(&"fixture_king")
	king.persistent_id = &""
	king.position = player.global_position + Vector2(king.data.chase_radius + 60.0, 0)
	add_child_autofree(king)
	# Where each young one comes into the world, before a physics frame that
	# may come first moves it after the player.
	var placed := {}
	var note := func(node: Node) -> void:
		if node is HostileCreature:
			placed[node] = (node as HostileCreature).global_position
	get_tree().node_added.connect(note)
	assert_true(king.take_damage(30))
	assert_eq(_brood().size(), 0, "it breaks up once the frame's queries are done")
	await get_tree().process_frame
	get_tree().node_added.disconnect(note)
	var brood := _brood()
	assert_eq(brood.size(), 3, "into as many as its kind says")
	if brood.size() != 3:
		return
	for young: HostileCreature in brood:
		assert_eq(young.data.id, &"fixture_slime")
		assert_almost_eq((placed.get(young, Vector2.INF) as Vector2).distance_to(king.global_position), Vector2(24, 18).length() * 0.5, 0.01, "round where it fell")
		assert_eq(young.persistent_id, &"", "not saved")
	var chasing := func() -> bool: return brood.all(func(young: HostileCreature) -> bool: return young.get_state() == HostileCreature.STATE_CHASE)
	assert_true(await wait_until(chasing, 1.0), "they go after the player at once, far as they are")
	assert_true(brood[0].take_damage(30))
	await get_tree().process_frame
	assert_eq(_brood().size(), 3, "a slime breaks into nothing")
	WorldClock.set_time(5, 8 * 60)
	assert_false(king.is_defeated, "its parent comes back")
	assert_true(brood[0].is_defeated, "one of its brood does not")

func test_a_brood_goes_after_a_far_player_even_of_a_kind_no_hit_provokes() -> void:
	EnemyData.find(&"fixture_slime").provoked_seconds = 0.0
	var player := CharacterBody2D.new()
	player.add_to_group(&"player")
	player.add_child(PlayerHurtbox.new())
	player.global_position = Vector2(-7000, 7000)
	add_child_autofree(player)
	var king := HOSTILE_CREATURE_SCENE.instantiate() as HostileCreature
	king.data = EnemyData.find(&"fixture_king")
	king.persistent_id = &""
	king.position = player.global_position + Vector2(king.data.chase_radius + 60.0, 0)
	add_child_autofree(king)
	assert_true(king.take_damage(30))
	await get_tree().process_frame
	var brood := _brood()
	assert_eq(brood.size(), 3)
	var chasing := func() -> bool: return brood.all(func(young: HostileCreature) -> bool: return young.get_state() == HostileCreature.STATE_CHASE)
	assert_true(await wait_until(chasing, 1.0), "for a while of their own, far as the player is")

func test_a_kind_that_breaks_into_an_unknown_kind_or_into_itself_is_a_problem() -> void:
	var king := EnemyData.find(&"fixture_king")
	var slime := EnemyData.find(&"fixture_slime")
	assert_eq(king.find_problems(ContentRegistry.active), PackedStringArray())
	king.split_into_id = &"fixture_missing"
	assert_eq(king.find_problems(ContentRegistry.active), PackedStringArray(["breaks into unknown enemy 'fixture_missing'"]))
	king.split_into_id = slime.id
	slime.split_into_id = king.id
	assert_eq(king.find_problems(ContentRegistry.active), PackedStringArray(["breaks into 'fixture_slime', whose brood in the end is of its kind again, without end"]))
	slime.split_into_id = slime.id
	assert_eq(slime.find_problems(ContentRegistry.active), PackedStringArray(["breaks into 'fixture_slime', whose brood in the end is of its kind again, without end"]))

func test_a_summoner_calls_its_kind_as_it_chases_never_more_than_its_most_at_once() -> void:
	var king := _summoner()
	assert_true(await wait_until(func() -> bool: return king.get_state() == HostileCreature.STATE_CHASE, 1.0))
	assert_true(await wait_until(func() -> bool: return _summoned().size() == 2, 1.0), "its count after a while of the chase")
	var called := _summoned()
	if called.size() != 2:
		return
	for one: HostileCreature in called:
		assert_eq(one.data.id, &"fixture_slime")
		assert_eq(one.persistent_id, &"", "not saved")
		assert_false(one.spoils)
		assert_almost_eq(one.global_position.distance_to(king.global_position), (Vector2(24, 18).length() + Vector2(16, 12).length()) * 0.5, 2.0, "beside it")
	assert_eq(_rings().size(), 2, "each marked where it comes")
	assert_true(await wait_until(func() -> bool: return _summoned().size() == 3, 1.0), "then one more, as many as it may")
	await wait_seconds(0.8)
	assert_eq(_summoned().size(), 3, "and no more while they stand")
	assert_true(called[0].take_damage(30))
	assert_true(await wait_until(func() -> bool: return _summoned().size() == 4, 1.0), "one fell, so it calls another")
	assert_eq(_summoned().filter(func(one: HostileCreature) -> bool: return not one.is_defeated).size(), 3)

func test_one_called_to_a_side_drops_nothing_and_is_worth_no_experience() -> void:
	_summoner()
	assert_true(await wait_until(func() -> bool: return not _summoned().is_empty(), 2.0))
	var one := _summoned()[0] if not _summoned().is_empty() else null
	if one == null:
		return
	watch_signals(CombatEvents)
	assert_true(one.take_damage(30))
	await get_tree().process_frame
	assert_eq(InventoryState.get_quantity(&"fixture_gel"), 0, "no drop")
	assert_signal_emitted_with_parameters(CombatEvents, "enemy_defeated", [&"fixture_slime", 0, one.global_position])

func test_the_brood_of_one_called_to_a_side_drops_nothing_either() -> void:
	EnemyData.find(&"fixture_slime").split_into_id = &"fixture_king"
	EnemyData.find(&"fixture_king").max_health = 10
	_summoner()
	assert_true(await wait_until(func() -> bool: return not _summoned().is_empty(), 2.0))
	var one := _summoned()[0] if not _summoned().is_empty() else null
	if one == null:
		return
	var before := _brood().size()
	assert_true(one.take_damage(30))
	await get_tree().process_frame
	var hatched := _brood().slice(before)
	assert_false(hatched.is_empty(), "it breaks up")
	for young: HostileCreature in hatched:
		assert_false(young.spoils, "and its brood drops nothing")

func test_a_kind_that_summons_an_unknown_kind_or_one_that_summons_is_a_problem() -> void:
	var king := EnemyData.find(&"fixture_king")
	var slime := EnemyData.find(&"fixture_slime")
	king.summon_id = &"fixture_missing"
	assert_eq(king.find_problems(ContentRegistry.active), PackedStringArray(["summons unknown enemy 'fixture_missing'"]))
	king.summon_id = slime.id
	assert_eq(king.find_problems(ContentRegistry.active), PackedStringArray())
	slime.summon_id = king.id
	assert_eq(king.find_problems(ContentRegistry.active), PackedStringArray(["summons 'fixture_slime', which summons in turn"]))
	slime.summon_id = slime.id
	assert_eq(slime.find_problems(ContentRegistry.active), PackedStringArray(["summons 'fixture_slime', which summons in turn"]))
	slime.summon_id = &""
	king.split_into_id = &""
	slime.split_into_id = king.id
	assert_eq(king.find_problems(ContentRegistry.active), PackedStringArray(["summons 'fixture_slime', whose kind in the end calls or hatches its own again, without end"]), "one it calls breaks into its own kind")
	assert_eq(slime.find_problems(ContentRegistry.active), PackedStringArray(), "the slime alone ends")

func test_a_creature_hurt_to_its_kind_s_share_rages_faster_and_fiercer() -> void:
	GameSettings.reduced_motion = false
	var kind := EnemyData.find(&"fixture_slime")
	kind.enrage_below = 0.5
	kind.enrage_speed_scale = 1.5
	kind.enrage_cooldown_scale = 0.5
	kind.enrage_tint = Color(1, 0.5, 0.5)
	var player := _add_body_player(Vector2(10000, 10000))
	var slime := _add_slime(&"")
	slime.global_position = player.global_position + Vector2(80, 0)
	slime.provoke()
	await wait_physics_frames(2)
	assert_almost_eq(slime.velocity.length(), kind.move_speed, 0.01, "calm, at its kind's pace")
	assert_almost_eq(CreatureStrike.new(slime).get_cooldown(), kind.attack_cooldown, 0.001)
	var calm := slime.fallback.color
	watch_signals(CombatEvents)
	slime.take_damage(14)
	assert_false(slime.rage.is_raging(), "above half its health it keeps calm")
	slime.take_damage(1)
	assert_true(slime.rage.is_raging(), "at half it rages")
	assert_signal_emitted_with_parameters(CombatEvents, "enemy_enraged", [&"fixture_slime", slime.global_position])
	assert_eq(slime.fallback.color, calm * Color(1, 0.5, 0.5), "drawn in its rage")
	var rings := _rings()
	assert_eq(rings.size(), 1, "a ring bursts from it")
	if rings.size() == 1:
		assert_eq(rings[0].color, Color(1, 0.5, 0.5))
	await wait_physics_frames(2)
	assert_almost_eq(slime.velocity.length(), kind.move_speed * 1.5, 0.01, "faster")
	assert_almost_eq(CreatureStrike.new(slime).get_cooldown(), kind.attack_cooldown * 0.5, 0.001, "striking again sooner")
	slime.take_damage(5)
	assert_signal_emit_count(CombatEvents, "enemy_enraged", 1, "it begins to rage once")
	assert_eq(_rings().size(), 1)

func test_a_creature_shows_its_name_and_health_while_it_stands_or_while_it_hunts() -> void:
	var slime := _add_slime(&"")
	assert_true(slime.health_label.visible, "over a creature standing by")
	assert_eq(slime.health_label.text, "Slime 30/30")
	CombatSettings.current().tags_while_hunting = true
	slime.tag.refresh()
	assert_false(slime.health_label.visible, "a game may show them only while it hunts the player")
	_add_body_player(slime.global_position + Vector2(40, 0))
	for _frame in range(10):
		await get_tree().physics_frame
		if slime.is_hunting():
			break
	assert_true(slime.is_hunting())
	assert_true(slime.health_label.visible, "as it hunts them")
	slime.tag.shown_elsewhere = true
	assert_false(slime.health_label.visible, "not while the HUD shows them")
	slime.tag.shown_elsewhere = false
	assert_true(slime.health_label.visible)
	slime.take_damage(30)
	assert_false(slime.health_label.visible, "nor once it falls")

func test_a_creature_that_loads_hurt_rages_quietly_and_comes_back_calm() -> void:
	WorldClock.set_time(3, 8 * 60)
	var kind := EnemyData.find(&"fixture_slime")
	kind.enrage_below = 0.5
	var slime := _add_slime(&"")
	var calm := slime.fallback.color
	watch_signals(CombatEvents)
	slime.load_state_data({"health": 10, "defeated": false}, false)
	assert_true(slime.rage.is_raging(), "a third of its health left")
	assert_eq(slime.fallback.color, calm * kind.enrage_tint)
	assert_signal_not_emitted(CombatEvents, "enemy_enraged", "no hit set it raging")
	assert_eq(_rings().size(), 0)
	slime.take_damage(10)
	assert_false(slime.rage.is_raging(), "one that fell rages no more")
	WorldClock.set_time(4, 8 * 60)
	assert_false(slime.is_defeated)
	assert_false(slime.rage.is_raging())
	assert_eq(slime.fallback.color, calm, "back whole and calm")
	kind.enrage_below = 0.0
	slime.take_damage(29)
	assert_false(slime.rage.is_raging(), "a kind with no share never rages")

func test_a_creature_that_came_back_while_away_loads_alive() -> void:
	WorldClock.set_time(5, 8 * 60)
	WorldState.set_value(&"enemy:fixture_back_slime", {"health": 0, "defeated": true, "defeated_day": 4})
	var slime := _add_slime(&"fixture_back_slime")
	assert_false(slime.is_defeated)
	assert_eq(slime.health.current, slime.data.max_health)
	assert_ne(slime.collision_layer, 0, "it blocks again")
	assert_true(slime.hurtbox.enabled, "and can be hit")
	assert_true(slime.is_physics_processing(), "and moves")
	assert_true(slime.fallback.visible or slime.visual.visible)

func test_the_killing_blow_pushes_nothing() -> void:
	var slime := _add_slime(&"")
	slime.global_position = Vector2(-8000, 8000)
	assert_true(slime.hurtbox.receive(Damage.new(30, FactionData.PLAYER, null, Vector2(400, 0))))
	assert_true(slime.is_defeated)
	await wait_seconds(Hurtbox.KNOCKBACK_SECONDS + 0.1)
	assert_eq(slime.global_position, Vector2(-8000, 8000), "a defeated creature stays where it fell")

func test_loot_the_bag_cannot_hold_waits_where_the_creature_fell() -> void:
	# The pile lies in the place the player is in.
	var place := Node2D.new()
	get_tree().root.add_child(place)
	autofree(place)
	var scene_before := get_tree().current_scene
	get_tree().current_scene = place
	var slots := InventoryState.max_slots
	InventoryState.max_slots = 1
	var gel := ItemData.find(&"fixture_gel")
	InventoryState.add_item(gel, gel.max_stack)
	var slime := _add_slime(&"fixture_full_bag_slime")
	slime.global_position = Vector2(300, 40)
	assert_true(slime.take_damage(30))
	assert_eq(slime.drop.quantity, 1, "the full bag left its gel")
	var saved := WorldState.get_value(&"enemy:fixture_full_bag_slime", {}) as Dictionary
	assert_eq(int(saved.get("pending_drop_quantity", 0)), 1, "and it saves with the creature")
	await get_tree().process_frame
	var piles := place.get_children().filter(func(child: Node) -> bool: return child is WorldItemPickup)
	get_tree().current_scene = scene_before
	InventoryState.max_slots = slots
	assert_eq(piles.size(), 1, "the gel lies where it fell")
	if not piles.is_empty():
		assert_eq((piles[0] as WorldItemPickup).global_position, Vector2(300, 40))
		assert_false((piles[0] as WorldItemPickup).counts_as_forage)

func test_pending_ground_loot_is_saved_with_the_creature() -> void:
	var enemy := _add_slime(&"fixture_pending_slime")
	await get_tree().process_frame
	enemy.load_state_data({
		"health": 0,
		"defeated": true,
		"defeated_day": WorldClock.day,
		"pending_drop_quantity": 3,
	})
	assert_eq(enemy.drop.quantity, 3)
	var enemy_saved := WorldState.get_value(&"enemy:fixture_pending_slime", {}) as Dictionary
	assert_eq(int(enemy_saved.get("pending_drop_quantity", 0)), 3)

func test_the_player_chooses_how_strong_the_creatures_are() -> void:
	GameSettings.options = GameOptions.new(CombatModule.new().get_options())
	assert_eq(GameSettings.get_option(HostileCreature.STRENGTH_OPTION), "Standard", "the module offers the choice, standard at first")
	GameSettings.options.set_value(HostileCreature.STRENGTH_OPTION, "Strong")
	var strong := _add_slime(&"")
	assert_eq(strong.health.maximum, 45, "half again its kind's 30")
	assert_eq(strong.health.current, 45)
	GameSettings.options.set_value(HostileCreature.STRENGTH_OPTION, "Weak")
	assert_eq(_add_slime(&"").health.maximum, 23, "three quarters of 30, rounded")
	GameSettings.options = GameOptions.new()
	assert_eq(_add_slime(&"").health.maximum, 30, "a game without the option keeps its kinds' health")

func test_an_item_tells_which_creature_drops_it() -> void:
	assert_eq(ItemSources.gather().get_ways(&"fixture_gel"), PackedStringArray(["Dropped by Slime"]))

func test_an_elite_form_makes_a_creature_stronger_larger_and_worth_more() -> void:
	var elite := _elite(&"fixture_hulking", "Hulking %s")
	elite.health_scale = 1.5
	elite.size_scale = 1.25
	elite.tint = Color(1, 0.5, 0.5)
	elite.xp_scale = 2.0
	elite.extra_drops = 2
	var plain := _add_slime(&"")
	var slime := HOSTILE_CREATURE_SCENE.instantiate() as HostileCreature
	slime.data = EnemyData.find(&"fixture_slime")
	slime.elite = elite
	slime.global_position = Vector2(10000, 10000)
	add_child_autofree(slime)
	assert_eq(slime.health.maximum, 45, "half again its kind's 30")
	assert_eq(slime.get_display_name(), "Hulking Slime")
	assert_eq(slime.health_label.text, "Hulking Slime 45/45")
	assert_eq(plain.health_label.text, "Slime 30/30")
	assert_eq(slime.visual.scale, plain.visual.scale * 1.25)
	assert_eq((slime.body_shape.shape as RectangleShape2D).size, (plain.body_shape.shape as RectangleShape2D).size * 1.25)
	assert_eq(slime.fallback.color, plain.fallback.color * Color(1, 0.5, 0.5))
	watch_signals(CombatEvents)
	slime.take_damage(45)
	assert_eq(InventoryState.get_quantity(&"fixture_gel"), 3, "its gel and two more")
	assert_signal_emitted_with_parameters(CombatEvents, "enemy_defeated", [&"fixture_slime", 40, Vector2(10000, 10000)])
	assert_signal_emitted_with_parameters(CombatEvents, "elite_defeated", [&"fixture_hulking", &"fixture_slime", Vector2(10000, 10000)])
	plain.take_damage(30)
	assert_signal_emit_count(CombatEvents, "elite_defeated", 1, "a plain creature is no elite")

func test_a_place_rolls_an_elite_whose_condition_holds_by_chance() -> void:
	var swift := _elite(&"fixture_swift", "Swift %s")
	var locked := _elite(&"fixture_locked", "Locked %s")
	locked.condition = "FALSE"
	ContentFixture.use(self, _fixture_content() + [swift, locked])
	var rolls := GameRandom.stream("fixture elites")
	var rolled := 0
	for attempt: int in 200:
		var elite := EliteData.roll(rolls, 0.5)
		if elite != null:
			rolled += 1
			assert_eq(elite.id, &"fixture_swift", "never one whose condition does not hold")
	assert_between(rolled, 60, 140, "about half")
	assert_null(EliteData.roll(rolls, 0.0))
	var unlucky := GameRandom.stream("fixture same")
	var lucky := GameRandom.stream("fixture same")
	EliteData.roll(unlucky, 0.0)
	EliteData.roll(lucky, 1.0)
	assert_eq(unlucky.randf(), lucky.randf(), "what follows does not hang on the roll")
	assert_eq(swift.find_problems(ContentRegistry.active), PackedStringArray())
	swift.display_name = "Swift"
	assert_eq(swift.find_problems(ContentRegistry.active), PackedStringArray(["display name 'Swift' needs one %s for its creature's name"]))

func _elite(id: StringName, display_name: String) -> EliteData:
	var elite := EliteData.new()
	elite.id = id
	elite.display_name = display_name
	return elite

func _brood() -> Array[HostileCreature]:
	var brood: Array[HostileCreature] = []
	for child in get_children():
		if child is HostileCreature and (child as HostileCreature).is_brood:
			brood.append(child)
	return brood

# A king near the player that calls two slimes after each half second of the
# chase, never more than three standing; it fights no one itself.
func _summoner() -> HostileCreature:
	var data := EnemyData.find(&"fixture_king")
	data.summon_id = &"fixture_slime"
	data.summon_every = 0.5
	data.summon_count = 2
	data.summon_most = 3
	data.contact_damage = 0
	data.split_into_id = &""
	var player := _add_body_player(Vector2(-6000, -6000))
	var king := HOSTILE_CREATURE_SCENE.instantiate() as HostileCreature
	king.data = data
	king.persistent_id = &""
	king.position = player.global_position + Vector2(80, 0)
	add_child_autofree(king)
	return king

# The creatures summoned so far, standing or fallen.
func _summoned() -> Array[HostileCreature]:
	var called: Array[HostileCreature] = []
	for young in _brood():
		if not young.spoils:
			called.append(young)
	return called

# The slime made a kind that charges from 60 pixels away, 90 pixels on.
func _charger() -> EnemyData:
	var boar := EnemyData.find(&"fixture_slime")
	boar.attack_range = 60.0
	boar.windup_seconds = 0.2
	boar.charge_speed = 240.0
	boar.charge_reach = 1.5
	return boar

# A player with a body of `radius` at `at`, which a creature runs into.
func _add_body_player(at: Vector2, radius := 6.0) -> CharacterBody2D:
	var player := CharacterBody2D.new()
	player.add_to_group(&"player")
	player.collision_layer = 2
	var body := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = radius
	body.shape = circle
	player.add_child(body)
	player.add_child(PlayerHurtbox.new())
	player.global_position = at
	add_child_autofree(player)
	return player

func _rings() -> Array[BurstRing]:
	var rings: Array[BurstRing] = []
	for child in get_children():
		if child is BurstRing:
			rings.append(child)
	return rings

func _add_slime(persistent_id: StringName) -> HostileCreature:
	var enemy := HOSTILE_CREATURE_SCENE.instantiate() as HostileCreature
	enemy.data = EnemyData.find(&"fixture_slime")
	enemy.persistent_id = persistent_id
	add_child_autofree(enemy)
	return enemy

# A slime with 30 health that drops one gel and is worth 20 combat
# experience, a king that breaks into three of them, and the player's health.
func _fixture_content() -> Array:
	var gel := ItemData.new()
	gel.id = &"fixture_gel"
	gel.display_name = "Gel"
	var slime := EnemyData.new()
	slime.id = &"fixture_slime"
	slime.display_name = "Slime"
	slime.max_health = 30
	slime.drop_item_id = gel.id
	slime.drop_quantity = 1
	slime.respawn_days = 1
	slime.combat_xp = 20
	# A creature that breaks into three slimes where it falls.
	var king := EnemyData.new()
	king.id = &"fixture_king"
	king.display_name = "King"
	king.max_health = 30
	king.collision_size = Vector2(24, 18)
	king.split_into_id = slime.id
	king.split_count = 3
	return [gel, slime, king, ContentFixture.vital(&"fixture_hp")]

class _Loot:
	extends RefCounted
	var multiplier := 1.0

	func get_stat_multiplier(stat: StringName) -> float:
		return multiplier if stat == PlayerHurtbox.LOOT_STAT else 1.0

	func get_stat_bonus(_stat: StringName) -> float:
		return 0.0
