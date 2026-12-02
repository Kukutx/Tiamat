extends GutTest

## Real-time hits (`Hurtbox`, `PlayerHurtbox`): which side's damage hurts, the
## invincibility after a hit, the knockback, the flash, and the player's, at
## the player's choice of how hard hits land on them.

const ContentFixture := preload("res://tiamat/core/test/content_fixture.gd")
const HP := &"fixture_hp"

var _vitals_snapshot: Dictionary
var _reduced_motion := false
var _options: GameOptions

func before_each() -> void:
	_vitals_snapshot = Vitals.to_save_data()
	_reduced_motion = GameSettings.reduced_motion
	_options = GameSettings.options
	GameSettings.options = GameOptions.new(CombatModule.new().get_options())
	ContentFixture.use(self, [ContentFixture.vital(HP)])
	var settings := CombatSettings.new()
	settings.health_vital_id = HP
	ContentFixture.use_settings(self, [settings])
	Vitals.reset_new_game()

func after_each() -> void:
	ContentRegistry.active = ContentDB
	Vitals.load_save_data(_vitals_snapshot)
	GameSettings.reduced_motion = _reduced_motion
	GameSettings.options = _options
	HitStop.release()

func test_only_damage_of_a_hostile_side_hurts() -> void:
	var hurtbox := _actor(FactionData.MONSTERS)
	watch_signals(hurtbox)
	assert_false(hurtbox.receive(Damage.new(5, FactionData.MONSTERS)), "a side never hurts itself")
	assert_false(hurtbox.receive(Damage.new(0, FactionData.PLAYER)), "no damage")
	assert_false(hurtbox.receive(null))
	var damage := Damage.new(5, FactionData.PLAYER)
	assert_true(hurtbox.receive(damage))
	assert_signal_emitted_with_parameters(hurtbox, "hurt", [damage])
	assert_eq(Hurtbox.of(hurtbox.get_parent()), hurtbox)
	assert_null(Hurtbox.of(hurtbox))
	hurtbox.enabled = false
	await wait_physics_frames(30)
	assert_false(hurtbox.receive(Damage.new(5, FactionData.PLAYER)), "a hurtbox that is off")

func test_no_hit_hurts_for_a_moment_after_one() -> void:
	var hurtbox := _actor(FactionData.MONSTERS)
	hurtbox.invincible_seconds = 0.05
	assert_true(hurtbox.receive(Damage.new(5, FactionData.PLAYER)))
	assert_true(hurtbox.is_invincible())
	assert_false(hurtbox.receive(Damage.new(5, FactionData.PLAYER)))
	await wait_physics_frames(6)
	assert_false(hurtbox.is_invincible())
	assert_true(hurtbox.receive(Damage.new(5, FactionData.PLAYER)))

func test_a_hit_pushes_the_actor_back_and_flashes_it() -> void:
	GameSettings.reduced_motion = false
	var hurtbox := _actor(FactionData.MONSTERS)
	var body := hurtbox.get_parent() as CharacterBody2D
	body.modulate = Color(0.5, 1.0, 1.0)
	assert_true(hurtbox.receive(Damage.new(1, FactionData.PLAYER, null, Vector2(120, 0))))
	assert_eq(body.modulate, hurtbox.flash_color)
	await wait_seconds(Hurtbox.KNOCKBACK_SECONDS + 0.1)
	assert_gt(body.position.x, 4.0, "pushed the way the hit went")
	assert_almost_eq(body.position.y, 0.0, 0.01)
	assert_eq(body.modulate, Color(0.5, 1.0, 1.0), "the flash fades back to how it looked")
	var steady := _actor(FactionData.MONSTERS)
	steady.knockback_scale = 0.0
	assert_true(steady.receive(Damage.new(1, FactionData.PLAYER, null, Vector2(120, 0))))
	await wait_seconds(Hurtbox.KNOCKBACK_SECONDS + 0.1)
	assert_eq((steady.get_parent() as Node2D).position, Vector2.ZERO, "nothing pushes it")

func test_a_game_sets_the_flash_and_reduced_motion_softens_it() -> void:
	GameSettings.reduced_motion = false
	var hurtbox := _actor(FactionData.MONSTERS)
	var body := hurtbox.get_parent() as CharacterBody2D
	hurtbox.flash_color = Color(1.8, 0.6, 0.6)
	hurtbox.flash_seconds = 0.4
	assert_true(hurtbox.receive(Damage.new(1, FactionData.PLAYER)))
	assert_eq(body.modulate, Color(1.8, 0.6, 0.6), "a red flash")
	await wait_seconds(0.2)
	assert_ne(body.modulate, Color.WHITE, "still fading back")
	await wait_seconds(0.3)
	assert_eq(body.modulate, Color.WHITE)
	GameSettings.reduced_motion = true
	hurtbox.set("_invincible_left", 0.0)
	assert_true(hurtbox.receive(Damage.new(1, FactionData.PLAYER)))
	assert_true(body.modulate.is_equal_approx(Color.WHITE.lerp(Color(1.8, 0.6, 0.6), Hurtbox.GENTLE_FLASH)), "only a hint of it")

func test_the_player_s_hurtbox_takes_the_player_s_health() -> void:
	GameSettings.reduced_motion = true
	var player := Node2D.new()
	var hurtbox := PlayerHurtbox.new()
	player.add_child(hurtbox)
	add_child_autofree(player)
	watch_signals(CombatEvents)
	assert_false(hurtbox.receive(Damage.new(10, FactionData.PLAYER)), "the player's own side")
	assert_true(hurtbox.receive(Damage.new(10, FactionData.MONSTERS)))
	assert_eq(Vitals.get_value(HP), 90)
	assert_signal_emitted_with_parameters(CombatEvents, "player_hurt", [10])
	assert_true(hurtbox.is_invincible(), "the player gets a moment after a hit")

func test_a_game_sets_how_hard_a_hit_on_the_player_shakes_the_screen() -> void:
	var followed := Node2D.new()
	var camera := GameCamera.new()
	followed.add_child(camera)
	add_child_autofree(followed)
	camera.make_current()
	var player := Node2D.new()
	var hurtbox := PlayerHurtbox.new()
	hurtbox.shake_strength = 0.0
	player.add_child(hurtbox)
	add_child_autofree(player)
	GameSettings.reduced_motion = false
	assert_true(hurtbox.receive(Damage.new(10, FactionData.MONSTERS)))
	assert_false(camera.is_shaking(), "a game that shakes nothing for a hit")
	hurtbox.shake_strength = 5.0
	GameSettings.reduced_motion = true
	hurtbox.set("_invincible_left", 0.0)
	assert_true(hurtbox.receive(Damage.new(10, FactionData.MONSTERS)))
	assert_false(camera.is_shaking(), "never with reduced motion")
	GameSettings.reduced_motion = false
	hurtbox.set("_invincible_left", 0.0)
	assert_true(hurtbox.receive(Damage.new(10, FactionData.MONSTERS)))
	assert_true(camera.is_shaking())
	assert_eq(Vitals.get_value(HP), 70)

func test_a_hit_on_the_player_holds_the_game_a_moment() -> void:
	var player := Node2D.new()
	var hurtbox := PlayerHurtbox.new()
	hurtbox.hit_stop_seconds = 0.0
	player.add_child(hurtbox)
	add_child_autofree(player)
	assert_true(hurtbox.receive(Damage.new(10, FactionData.MONSTERS)))
	assert_false(HitStop.is_holding(), "a game that holds nothing for a hit")
	hurtbox.hit_stop_seconds = 0.08
	hurtbox.set("_invincible_left", 0.0)
	assert_true(hurtbox.receive(Damage.new(10, FactionData.MONSTERS)))
	assert_true(HitStop.is_holding(), "a hit on the player holds the game")
	assert_almost_eq(Engine.time_scale, HitStop.SCALE, 0.0001)
	assert_eq(Vitals.get_value(HP), 80)

func test_the_player_chooses_how_hard_hits_land_on_them() -> void:
	GameSettings.reduced_motion = true
	assert_eq(GameSettings.get_option(PlayerHurtbox.DAMAGE_TAKEN_OPTION), "Standard", "the combat module offers the choice, standard at first")
	assert_eq(PlayerHurtbox.damage_taken(10), 10)
	GameSettings.options.set_value(PlayerHurtbox.DAMAGE_TAKEN_OPTION, "Light")
	assert_eq(PlayerHurtbox.damage_taken(10), 5)
	assert_eq(PlayerHurtbox.damage_taken(1), 1, "a hit that does any takes at least 1")
	assert_eq(PlayerHurtbox.damage_taken(0), 0)
	var player := Node2D.new()
	var hurtbox := PlayerHurtbox.new()
	player.add_child(hurtbox)
	add_child_autofree(player)
	watch_signals(CombatEvents)
	assert_true(hurtbox.receive(Damage.new(10, FactionData.MONSTERS)))
	assert_eq(Vitals.get_value(HP), 95, "read at the hit")
	assert_signal_emitted_with_parameters(CombatEvents, "player_hurt", [5])
	GameSettings.options.set_value(PlayerHurtbox.DAMAGE_TAKEN_OPTION, "Heavy")
	assert_eq(PlayerHurtbox.damage_taken(10), 15)
	assert_eq(PlayerHurtbox.damage_taken(3), 5, "rounded")
	var own := GameOption.new_choice(PlayerHurtbox.DAMAGE_TAKEN_OPTION, "Damage Taken", PackedStringArray(["Kind", "Cruel"]))
	GameSettings.options = GameOptions.new([own] as Array[GameOption])
	assert_eq(PlayerHurtbox.damage_taken(10), 10, "a game's choice of its own takes a hit whole")
	GameSettings.options = GameOptions.new()
	assert_eq(PlayerHurtbox.damage_taken(10), 10, "and so does a game without the option")

## Changes how hard hits land on the player, as armour or a boon would.
class _Armour:
	extends RefCounted

	func get_stat_multiplier(stat: StringName) -> float:
		return 0.5 if stat == PlayerHurtbox.INCOMING_DAMAGE_STAT else 1.0

	func get_stat_bonus(stat: StringName) -> float:
		return 1.0 if stat == PlayerHurtbox.INCOMING_DAMAGE_STAT else 0.0

func test_armour_or_a_boon_changes_how_hard_hits_land() -> void:
	var armour := _Armour.new()
	GameStats.register_source(armour)
	var halved := PlayerHurtbox.damage_taken(9)
	GameSettings.options.set_value(PlayerHurtbox.DAMAGE_TAKEN_OPTION, "Heavy")
	var heavy := PlayerHurtbox.damage_taken(10)
	GameStats.unregister_source(armour)
	assert_eq(halved, 5, "(9 + 1) x 0.5")
	assert_eq(heavy, 8, "after the player's choice: (15 + 1) x 0.5")
	assert_eq(PlayerHurtbox.damage_taken(10), 15, "without the armour")

func test_a_hit_staggers_the_player_while_it_pushes_them() -> void:
	GameSettings.reduced_motion = true
	var player := TopDownPlayer.new()
	var hurtbox := PlayerHurtbox.new()
	player.add_child(hurtbox)
	add_child_autofree(player)
	assert_true(hurtbox.receive(Damage.new(1, FactionData.MONSTERS, null, Vector2(0, 90))))
	assert_true(player.is_staggered(), "walking does not cancel the push")
	await wait_seconds(Hurtbox.KNOCKBACK_SECONDS + 0.1)
	assert_false(player.is_staggered())
	assert_gt(player.position.y, 2.0, "pushed the way the hit went")

func test_a_player_without_health_takes_no_more_hits() -> void:
	var player := Node2D.new()
	var hurtbox := PlayerHurtbox.new()
	player.add_child(hurtbox)
	add_child_autofree(player)
	watch_signals(CombatEvents)
	# Loaded, not drained: no defeat takes the player home.
	Vitals.load_save_data({String(HP): {"value": 0}})
	assert_false(hurtbox.receive(Damage.new(10, FactionData.MONSTERS)))
	assert_false(hurtbox.is_invincible(), "nothing of a hit starts")
	assert_signal_not_emitted(CombatEvents, "player_hurt")

func test_turning_a_hurtbox_off_stops_its_push() -> void:
	var hurtbox := _actor(FactionData.MONSTERS)
	assert_true(hurtbox.receive(Damage.new(1, FactionData.PLAYER, null, Vector2(300, 0))))
	hurtbox.enabled = false
	assert_eq(hurtbox.get_knockback_left(), 0.0)
	await wait_seconds(Hurtbox.KNOCKBACK_SECONDS + 0.1)
	assert_eq((hurtbox.get_parent() as Node2D).position, Vector2.ZERO)

# A body of `faction` with a hurtbox, at the origin.
func test_the_foes_a_shape_touches_are_every_hostile_hurtbox_that_is_on() -> void:
	var at := Vector2(-6000, -6000)
	var foes: Array[Hurtbox] = []
	for index in 40:
		foes.append(_placed(FactionData.MONSTERS, at))
	_placed(FactionData.PLAYER, at)
	_placed(FactionData.MONSTERS, at).enabled = false
	_placed(FactionData.MONSTERS, at + Vector2(200, 0))
	await get_tree().physics_frame
	await get_tree().physics_frame
	var space := get_viewport().world_2d.direct_space_state
	var circle := CircleShape2D.new()
	var found := Hurtbox.foes_in(space, circle, Transform2D(0.0, at), 1, FactionData.PLAYER, 0)
	assert_eq(found.size(), 40, "every one, past the first room asked for")
	assert_true(found.all(func(hurtbox: Hurtbox) -> bool: return foes.has(hurtbox)), "none of the player's side, off or out of touch")
	assert_lte(Hurtbox.foes_in(space, circle, Transform2D(0.0, at), 1, FactionData.PLAYER, 32).size(), 32, "a limit keeps to it")

# A hurtbox of `faction` on its own, at `at`.
func _placed(faction: StringName, at: Vector2) -> Hurtbox:
	var hurtbox := Hurtbox.new()
	hurtbox.faction = faction
	hurtbox.position = at
	var shape := CollisionShape2D.new()
	shape.shape = CircleShape2D.new()
	hurtbox.add_child(shape)
	add_child_autofree(hurtbox)
	return hurtbox

func _actor(faction: StringName) -> Hurtbox:
	var body := CharacterBody2D.new()
	var shape := CollisionShape2D.new()
	shape.shape = CircleShape2D.new()
	body.add_child(shape)
	var hurtbox := Hurtbox.new()
	hurtbox.faction = faction
	body.add_child(hurtbox)
	add_child_autofree(body)
	return hurtbox
