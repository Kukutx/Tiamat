extends GutTest

## A creature's shot (`Projectile`) and the creatures that shoot
## (`EnemyData.shot_speed`).

const ContentFixture := preload("res://tiamat/core/test/content_fixture.gd")
const HOSTILE_CREATURE_SCENE := preload("res://tiamat/modules/combat/combat/hostile_creature.tscn")

var _vitals_snapshot: Dictionary
var _world_snapshot: Dictionary
var _reduced_motion := false
var _settings: CombatSettings

func before_each() -> void:
	_vitals_snapshot = Vitals.to_save_data()
	_world_snapshot = WorldState.to_save_data()
	_reduced_motion = GameSettings.reduced_motion
	ContentFixture.use(self, [_wisp(), ContentFixture.vital(&"fixture_hp")])
	_settings = CombatSettings.new()
	_settings.health_vital_id = &"fixture_hp"
	ContentFixture.use_settings(self, [_settings])
	WorldState.clear()
	Vitals.reset_new_game()

func after_each() -> void:
	# GUT frees the fixture content only after this method: restore the
	# services with the game's content, which their snapshots name.
	ContentRegistry.active = ContentDB
	Vitals.load_save_data(_vitals_snapshot)
	WorldState.load_save_data(_world_snapshot)
	# The creatures the test left go after this hook; their fight goes now.
	FightState.end_fight()
	GameSettings.reduced_motion = _reduced_motion
	# So do the shots still flying and their bursts, which no later test
	# should meet.
	for child in get_children():
		if child is Projectile or child is BurstRing:
			child.free()

func test_a_shot_flies_to_the_player_hurts_them_and_is_gone() -> void:
	var player := _add_player(Vector2(6060, 6000))
	var shot := Projectile.fire(_add_spot(Vector2(6000, 6000)), player.global_position, 300.0, 200.0, Damage.new(7, FactionData.MONSTERS), Color.ORANGE)
	assert_eq(shot.global_position, Vector2(6000, 6000), "from where it was thrown")
	assert_true(await wait_until(func() -> bool: return not Vitals.is_full(&"fixture_hp"), 1.0), "it reaches the player")
	assert_eq(Vitals.get_value(&"fixture_hp"), 93)
	await get_tree().process_frame
	assert_false(is_instance_valid(shot), "and lands only once")

func test_a_shot_leaves_a_ring_where_it_lands_that_grows_and_fades() -> void:
	GameSettings.reduced_motion = false
	_settings.shot_burst_seconds = 0.3
	var player := _add_player(Vector2(6060, 6000))
	var shot := Projectile.fire(_add_spot(Vector2(6000, 6000)), player.global_position, 300.0, 200.0, Damage.new(7, FactionData.MONSTERS), Color.ORANGE)
	assert_true(await wait_until(func() -> bool: return not Vitals.is_full(&"fixture_hp"), 1.0))
	var bursts := _bursts()
	assert_eq(bursts.size(), 1, "one ring")
	var burst := bursts[0]
	assert_between(burst.global_position.x, 6040.0, 6060.0, "where it hit")
	assert_eq(burst.color, Color.ORANGE, "in its colour")
	await get_tree().create_timer(0.15).timeout
	assert_gt(burst.radius, Projectile.RADIUS * 1.5, "growing")
	assert_lt(burst.modulate.a, 1.0, "fading")
	await get_tree().create_timer(0.25).timeout
	assert_false(is_instance_valid(burst), "then gone")
	assert_false(is_instance_valid(shot))

func test_with_reduced_motion_a_shot_s_ring_only_fades_and_a_game_may_show_none() -> void:
	GameSettings.reduced_motion = true
	var burst := BurstRing.leave(_add_spot(Vector2(6000, 6000)), 5.0, Color.ORANGE, _settings.shot_burst_seconds, _settings.shot_burst_scale)
	await get_tree().create_timer(_settings.shot_burst_seconds * 0.5).timeout
	assert_eq(burst.radius, 5.0, "it does not grow")
	assert_lt(burst.modulate.a, 1.0, "it fades")
	assert_null(BurstRing.leave(_add_spot(Vector2(6000, 6000)), 5.0, Color.ORANGE, 0.0, _settings.shot_burst_scale), "none")

func test_a_shot_touches_the_hurtboxes_on_the_layers_the_game_names() -> void:
	_settings.hurtbox_layers = 32
	var elsewhere := _add_actor(Vector2(6030, 6000), FactionData.MONSTERS)
	var foe := _add_actor(Vector2(6090, 6000), FactionData.MONSTERS, 32)
	watch_signals(Hurtbox.of(elsewhere))
	watch_signals(Hurtbox.of(foe))
	Projectile.fire(_add_spot(Vector2(6000, 6000)), foe.global_position, 300.0, 200.0, Damage.new(7, FactionData.PLAYER), Color.ORANGE)
	assert_true(await wait_until(func() -> bool: return get_signal_emit_count(Hurtbox.of(foe), "hurt") > 0, 1.0), "it hits the one on the game's layer")
	assert_signal_not_emitted(Hurtbox.of(elsewhere), "hurt", "and passes the one on another")

func test_a_shot_spares_its_own_side_and_fades_past_its_reach() -> void:
	var ally := _add_actor(Vector2(6030, 6000), FactionData.MONSTERS)
	watch_signals(Hurtbox.of(ally))
	_add_player(Vector2(6160, 6000))
	var shot := Projectile.fire(_add_spot(Vector2(6000, 6000)), Vector2(6160, 6000), 400.0, 100.0, Damage.new(7, FactionData.MONSTERS), Color.ORANGE)
	assert_true(await wait_until(_gone(shot), 1.0), "it fades once it flew its reach")
	assert_signal_not_emitted(Hurtbox.of(ally), "hurt", "its own side's are not hurt")
	assert_true(Vitals.is_full(&"fixture_hp"), "and the player beyond its reach is spared")

func test_a_wall_stops_a_shot() -> void:
	var wall := StaticBody2D.new()
	wall.add_child(_box(Vector2(8, 64)))
	wall.global_position = Vector2(6040, 6000)
	add_child_autofree(wall)
	_add_player(Vector2(6080, 6000))
	await get_tree().physics_frame
	var shot := Projectile.fire(_add_spot(Vector2(6000, 6000)), Vector2(6080, 6000), 300.0, 200.0, Damage.new(7, FactionData.MONSTERS), Color.ORANGE)
	assert_true(await wait_until(_gone(shot), 1.0))
	await wait_physics_frames(10)
	assert_true(Vitals.is_full(&"fixture_hp"), "the player behind the wall is spared")

func test_a_creature_that_shoots_hurts_from_afar() -> void:
	var player := _add_player(Vector2(7000, 7000))
	var wisp := _add_wisp(player.global_position + Vector2(80, 0))
	assert_true(await wait_until(func() -> bool: return not _shots().is_empty(), 1.0), "the player in its reach")
	assert_gt(wisp.global_position.distance_to(player.global_position), 50.0, "it shoots without closing in")
	assert_eq(_shots().size(), 1, "one at a time, its cooldown between")
	assert_true(await wait_until(func() -> bool: return not Vitals.is_full(&"fixture_hp"), 2.0), "the shot lands")
	assert_eq(Vitals.get_value(&"fixture_hp"), 100 - wisp.data.contact_damage)

func test_a_step_aside_dodges_a_shot() -> void:
	var player := _add_player(Vector2(7000, 7000))
	_add_wisp(player.global_position + Vector2(80, 0))
	assert_true(await wait_until(func() -> bool: return not _shots().is_empty(), 1.0))
	var shot := _shots()[0]
	player.global_position += Vector2(0, 40)
	assert_true(await wait_until(_gone(shot), 2.0))
	assert_true(Vitals.is_full(&"fixture_hp"), "it flies on where the player stood")

func test_a_creature_throws_a_fan_of_shots_that_a_step_aside_does_not_dodge() -> void:
	var player := _add_player(Vector2(7000, 7000))
	var wisp := _add_wisp(player.global_position + Vector2(80, 0))
	wisp.data.shot_count = 3
	wisp.data.shot_spread = 40.0
	assert_true(await wait_until(func() -> bool: return not _shots().is_empty(), 1.0))
	var shots := _shots()
	assert_eq(shots.size(), 3, "three at once")
	if shots.size() != 3:
		return
	var ways: Array[float] = []
	for shot: Projectile in shots:
		assert_almost_eq(shot.velocity.length(), 140.0, 0.01, "each at its kind's speed")
		assert_almost_eq(shot.damage.knockback.normalized(), shot.velocity.normalized(), Vector2.ONE * 0.001, "pushing the way it flies")
		ways.append(rad_to_deg(shot.velocity.angle_to(Vector2.LEFT)))
	ways.sort()
	assert_almost_eq(ways[0], -20.0, 0.01, "the fan as wide as its spread")
	assert_almost_eq(ways[1], 0.0, 0.01, "around the way to the player")
	assert_almost_eq(ways[2], 20.0, 0.01)
	# A step aside out of the middle shot's way, into an outer one's.
	player.global_position += Vector2(0, 80.0 * tan(deg_to_rad(20.0)))
	assert_true(await wait_until(func() -> bool: return not Vitals.is_full(&"fixture_hp"), 2.0), "an outer shot lands")
	assert_eq(Vitals.get_value(&"fixture_hp"), 100 - wisp.data.contact_damage)

func test_a_fan_of_shots_that_all_land_hurts_once() -> void:
	var player := _add_player(Vector2(7000, 7000))
	var wisp := _add_wisp(player.global_position + Vector2(80, 0))
	wisp.data.shot_count = 3
	wisp.data.shot_spread = 6.0
	assert_true(await wait_until(func() -> bool: return _shots().size() == 3, 1.0))
	var gone: Array[Callable] = []
	for shot: Projectile in _shots():
		gone.append(_gone(shot))
	assert_true(await wait_until(func() -> bool: return gone.all(func(is_gone: Callable) -> bool: return is_gone.call()), 2.0), "all three land")
	assert_eq(Vitals.get_value(&"fixture_hp"), 100 - wisp.data.contact_damage, "but hurt once")

func test_a_kind_spreads_its_shots_evenly_or_throws_one() -> void:
	var wisp := _wisp()
	assert_eq(wisp.shot_turns(), PackedFloat32Array([0.0]), "one shot, at the player")
	wisp.shot_count = 5
	wisp.shot_spread = 90.0
	var turns := wisp.shot_turns()
	assert_eq(turns.size(), 5)
	for index in turns.size():
		assert_almost_eq(turns[index], deg_to_rad(-45.0 + 22.5 * index), 0.0001)
	assert_eq(wisp.find_problems(ContentRegistry.active), PackedStringArray())
	wisp.shot_spread = 0.0
	assert_eq(wisp.find_problems(ContentRegistry.active), PackedStringArray(["throws 5 shots along one line (shot_spread 0)"]))

func test_a_creature_that_shoots_backs_away_from_a_player_who_comes_near() -> void:
	var player := _add_player(Vector2(7000, 7000))
	var wisp := _add_wisp(player.global_position + Vector2(20, 0))
	await wait_physics_frames(20)
	assert_gt(wisp.global_position.x, 7025.0, "it backs away")
	assert_eq(wisp.get_state(), HostileCreature.STATE_CHASE, "still after the player")

func test_a_creature_that_stands_its_ground_shoots_as_far_as_its_kind_says() -> void:
	var player := _add_player(Vector2(7000, 7000))
	var wisp := _add_wisp(player.global_position + Vector2(20, 0))
	wisp.data.keep_away = 0.0
	wisp.data.shot_reach = 2.0
	assert_true(await wait_until(func() -> bool: return not _shots().is_empty(), 1.0), "it shoots the player beside it")
	assert_eq(wisp.global_position, Vector2(7020, 7000), "it stands its ground")
	assert_eq(_shots()[0].reach, wisp.data.attack_range * 2.0, "its shot flies twice its reach")

func test_a_creature_that_keeps_far_away_backs_off_to_the_edge_of_its_reach() -> void:
	var player := _add_player(Vector2(7000, 7000))
	var wisp := _add_wisp(player.global_position + Vector2(70, 0))
	wisp.data.keep_away = 0.8
	await wait_physics_frames(60)
	var distance := wisp.global_position.distance_to(player.global_position)
	var keep := wisp.data.attack_range * wisp.data.keep_away
	assert_gte(distance, keep, "it backs off from a player nearer than it keeps them")
	assert_lte(distance, keep + wisp.data.attack_range * HostileCreature.KEEP_AWAY_BAND, "to the band past that")
	assert_eq(wisp.velocity, Vector2.ZERO, "and stands there")
	assert_eq(wisp.get_state(), HostileCreature.STATE_CHASE, "still after the player")

func test_a_larger_shot_hits_a_player_a_small_one_passes_by() -> void:
	# A player whose 12 pixel box stands 12 pixels off the shot's line, its
	# edge 6 off: a 3.5 pixel shot passes 2.5 clear, an 8 pixel one touches it.
	_add_player(Vector2(6060, 6012))
	var small := Projectile.fire(_add_spot(Vector2(6000, 6000)), Vector2(6120, 6000), 300.0, 200.0, Damage.new(7, FactionData.MONSTERS), Color.ORANGE)
	assert_eq(small.radius, Projectile.RADIUS, "a shot no one sized")
	assert_true(await wait_until(_gone(small), 1.0))
	assert_true(Vitals.is_full(&"fixture_hp"), "the small shot passes by")
	var large := Projectile.fire(_add_spot(Vector2(6000, 6000)), Vector2(6120, 6000), 300.0, 200.0, Damage.new(7, FactionData.MONSTERS), Color.ORANGE, 8.0)
	assert_eq(large.radius, 8.0)
	assert_true(await wait_until(func() -> bool: return not Vitals.is_full(&"fixture_hp"), 1.0), "the large one hits")

func test_a_large_shot_beside_a_thin_wall_spares_the_player_behind_it() -> void:
	# A wall from 5990 to 6200 along, 6008 to 6012 across, beside the shot's
	# line; the player's box, 6014 to 6026, behind it within the shot's edge.
	var wall := StaticBody2D.new()
	wall.add_child(_box(Vector2(210, 4)))
	wall.global_position = Vector2(6095, 6010)
	add_child_autofree(wall)
	_add_player(Vector2(6060, 6020))
	await get_tree().physics_frame
	var shot := Projectile.fire(_add_spot(Vector2(6000, 6000)), Vector2(6200, 6000), 300.0, 160.0, Damage.new(7, FactionData.MONSTERS), Color.ORANGE, 24.0)
	assert_true(await wait_until(_gone(shot), 1.0), "it flies on past them")
	await wait_physics_frames(2)
	assert_true(Vitals.is_full(&"fixture_hp"), "the player behind the wall is spared")

func test_a_large_shot_hits_a_player_it_meets_behind_a_wall_once_past_the_wall_s_end() -> void:
	# A wall from 5990 to 6049 along, 6008 to 6012 across: the shot's edge
	# meets the player's box, 6054 to 6066 and 6014 to 6026, while the wall
	# still stands between, and touches it still once past the wall's end.
	var wall := StaticBody2D.new()
	wall.add_child(_box(Vector2(59, 4)))
	wall.global_position = Vector2(6019.5, 6010)
	add_child_autofree(wall)
	_add_player(Vector2(6060, 6020))
	await get_tree().physics_frame
	var shot := Projectile.fire(_add_spot(Vector2(6000, 6000)), Vector2(6200, 6000), 300.0, 160.0, Damage.new(7, FactionData.MONSTERS), Color.ORANGE, 24.0)
	assert_true(await wait_until(func() -> bool: return not Vitals.is_full(&"fixture_hp"), 1.0), "it hits them")
	assert_eq(Vitals.get_value(&"fixture_hp"), 93, "once")
	assert_false(is_instance_valid(shot), "and is gone")

func test_a_creature_s_kind_sizes_its_shots_and_their_streak() -> void:
	var player := _add_player(Vector2(7000, 7000))
	var wisp := _add_wisp(player.global_position + Vector2(80, 0))
	wisp.data.shot_radius = 6.0
	wisp.data.shot_trail = 10.0
	assert_true(await wait_until(func() -> bool: return not _shots().is_empty(), 1.0))
	assert_eq(_shots()[0].radius, 6.0, "the kind's size")
	assert_eq(_shots()[0].trail, 10.0, "and streak")

func test_a_game_s_own_scene_draws_a_shot_turned_the_way_it_flies() -> void:
	var shot := Projectile.fire(_add_spot(Vector2(6000, 6000)), Vector2(6000, 6100), 60.0, 200.0, Damage.new(7, FactionData.MONSTERS), Color.ORANGE)
	assert_null(shot.look, "a ball unless a shooter says")
	shot.show_look(_scene(Sprite2D.new()))
	assert_true(shot.look is Sprite2D, "the game's scene")
	assert_eq(shot.look.get_parent(), shot, "flying with it")
	assert_almost_eq(shot.look.rotation, PI / 2.0, 0.001, "turned the way it flies")
	assert_true(Projectile.can_look(_scene(Node2D.new())))
	assert_false(Projectile.can_look(_scene(Control.new())), "a scene whose root is not a Node2D cannot")
	var ball := Projectile.fire(_add_spot(Vector2(6000, 6000)), Vector2(6100, 6000), 60.0, 200.0, Damage.new(7, FactionData.MONSTERS), Color.ORANGE)
	ball.show_look(_scene(Control.new()))
	assert_push_warning("is not a Node2D")
	assert_null(ball.look, "it flies as a ball")
	var was := shot.look
	shot.show_look(_scene(Control.new()))
	assert_null(shot.look, "a scene it cannot draw with takes its last look off: a ball again")
	assert_true(was.is_queued_for_deletion(), "its last look is gone")

func test_a_creature_s_kind_draws_its_shots_with_its_scene() -> void:
	var path := "user://test_projectile/shot_look.tscn"
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	assert_eq(ResourceSaver.save(_scene(Sprite2D.new()), path), OK)
	var player := _add_player(Vector2(7000, 7000))
	var wisp := _add_wisp(player.global_position + Vector2(80, 0))
	wisp.data.shot_scene_path = path
	assert_eq(wisp.data.find_problems(ContentRegistry.active), PackedStringArray())
	assert_true(await wait_until(func() -> bool: return not _shots().is_empty(), 1.0))
	assert_true(_shots()[0].look is Sprite2D, "the kind's scene")
	wisp.data.shot_scene_path = "user://test_projectile/no_such_look.tscn"
	assert_eq(wisp.data.find_problems(ContentRegistry.active), PackedStringArray(["references missing shot scene 'user://test_projectile/no_such_look.tscn'"]))
	var not_drawn := path.get_base_dir().path_join("shot_look_control.tscn")
	assert_eq(ResourceSaver.save(_scene(Control.new()), not_drawn), OK)
	wisp.data.shot_scene_path = not_drawn
	assert_eq(wisp.data.find_problems(ContentRegistry.active), PackedStringArray(["shot scene '%s' has no Node2D root" % not_drawn]))
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(not_drawn)

func test_a_streak_grows_out_of_where_the_shot_was_thrown() -> void:
	var shot := Projectile.fire(_add_spot(Vector2(6000, 6000)), Vector2(6200, 6000), 60.0, 200.0, Damage.new(7, FactionData.MONSTERS), Color.ORANGE)
	assert_eq(shot.trail, 0.0, "a ball alone unless a shooter says")
	shot.trail = -3.0
	assert_eq(shot.trail, 0.0, "never a streak ahead of it")
	shot.trail = 12.0
	assert_eq(shot.get_trail_shown(), 0.0, "none behind the one who threw it")
	await wait_physics_frames(9)
	assert_between(shot.get_trail_shown(), 0.5, 11.0, "growing")
	assert_almost_eq(shot.get_trail_tip(), Vector2(6000.0 - shot.global_position.x, 0.0), Vector2.ONE * 0.01, "its tip where it was thrown")
	await wait_physics_frames(20)
	assert_eq(shot.get_trail_shown(), 12.0, "then its whole length")
	assert_almost_eq(shot.get_trail_tip(), Vector2(-Projectile.RADIUS - 12.0, 0.0), Vector2.ONE * 0.01, "behind its ball")

func test_a_creature_that_keeps_so_far_away_it_cannot_reach_is_a_problem() -> void:
	var wisp := _wisp()
	wisp.keep_away = 0.9
	assert_eq(wisp.find_problems(ContentRegistry.active), PackedStringArray(["keeps so far away that it stands out of its reach (keep_away 0.9)"]))
	wisp.keep_away = 0.85
	assert_eq(wisp.find_problems(ContentRegistry.active), PackedStringArray(), "its edge is fine")

# On the games' layers: the player's 2, the creatures' 3.
func _add_player(at: Vector2) -> CharacterBody2D:
	var player := _add_actor(at, FactionData.PLAYER, 2, PlayerHurtbox.new())
	player.add_to_group(&"player")
	return player

func _add_actor(at: Vector2, faction: StringName, layer := 4, hurtbox := Hurtbox.new()) -> CharacterBody2D:
	var actor := CharacterBody2D.new()
	actor.collision_layer = layer
	hurtbox.collision_layer = layer
	hurtbox.faction = faction
	hurtbox.add_child(_box(Vector2(12, 12)))
	actor.add_child(hurtbox)
	actor.global_position = at
	add_child_autofree(actor)
	return actor

func _add_spot(at: Vector2) -> Node2D:
	var spot := Node2D.new()
	spot.global_position = at
	add_child_autofree(spot)
	return spot

func _add_wisp(at: Vector2) -> HostileCreature:
	var wisp := HOSTILE_CREATURE_SCENE.instantiate() as HostileCreature
	wisp.data = EnemyData.find(&"fixture_wisp")
	wisp.global_position = at
	add_child_autofree(wisp)
	return wisp

func _shots() -> Array[Projectile]:
	var shots: Array[Projectile] = []
	for child in get_children():
		if child is Projectile and not (child as Projectile).is_spent():
			shots.append(child)
	return shots

func _bursts() -> Array[BurstRing]:
	var bursts: Array[BurstRing] = []
	for child in get_children():
		if child is BurstRing:
			bursts.append(child)
	return bursts

# Whether `shot` is gone, without holding on to it.
func _gone(shot: Projectile) -> Callable:
	var held: WeakRef = weakref(shot)
	return func() -> bool: return held.get_ref() == null

# A scene whose root is `root`, which it frees.
func _scene(root: Node) -> PackedScene:
	var scene := PackedScene.new()
	scene.pack(root)
	root.free()
	return scene

func _box(size: Vector2) -> CollisionShape2D:
	var shape := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = size
	shape.shape = box
	return shape

# A creature that shoots from afar for 11 and keeps its distance.
func _wisp() -> EnemyData:
	var wisp := EnemyData.new()
	wisp.id = &"fixture_wisp"
	wisp.display_name = "Wisp"
	wisp.max_health = 20
	wisp.chase_radius = 200.0
	wisp.attack_range = 96.0
	wisp.contact_damage = 11
	wisp.attack_cooldown = 1.6
	wisp.shot_speed = 140.0
	return wisp
