extends GutTest

## The player's melee attack (`MeleeAttack`): which item swings, what a swing
## costs, what it hits, when it lands critical, how soon it swings again and
## that it does so while its control is held, how it turns the player to a
## foe just off the way they face, the arc it draws and how hard a swing that lands shakes the screen and how long
## it holds the game.

const ContentFixture := preload("res://tiamat/core/test/content_fixture.gd")
## The vital a swing spends.
const STAMINA := &"fixture_stamina"
## A control of the test's own, held down as a player would.
const HOLD := &"fixture_swing"
## The lock a menu would take.
const MENU := &"fixture_menu"
## Where a player stands, away from the other tests' targets.
const FAR := Vector2(4000, 4000)

## A hurtbox that counts the damage it takes, and keeps each hit.
class Target extends Hurtbox:
	var taken := 0
	var hits: Array[Damage] = []

	func _init() -> void:
		hurt.connect(func(damage: Damage) -> void:
			taken += damage.amount
			hits.append(damage))

## A stat source that has `chance` percent of the player's attacks land
## critical.
class Keen extends RefCounted:
	var chance := 100.0

	func get_stat_multiplier(_stat: StringName) -> float:
		return 1.0

	func get_stat_bonus(stat: StringName) -> float:
		return chance if stat == WeaponUse.CRITICAL_CHANCE_STAT else 0.0

var _inventory_snapshot: Dictionary
var _vitals_snapshot: Dictionary
var _hotbar_snapshot: Dictionary
var _buff_snapshot: Dictionary
var _reduced_motion := false
var _settings: CombatSettings
var _keen := Keen.new()

func before_each() -> void:
	_reduced_motion = GameSettings.reduced_motion
	GameSettings.reduced_motion = true
	_inventory_snapshot = InventoryState.to_save_data()
	_vitals_snapshot = Vitals.to_save_data()
	_hotbar_snapshot = Hotbar.to_save_data()
	_buff_snapshot = BuffState.to_save_data()
	var burn := AfflictionData.new()
	burn.id = &"fixture_burn"
	burn.display_name = "Burn"
	burn.weapon_tag = "fixture_burns"
	ContentFixture.use(self, [_tool(&"fixture_sword", "Sword", MeleeAttack.TOOL_ACTION, 7), _tool(&"fixture_hoe", "Hoe", &"fixture_till", 1),
		ContentFixture.vital(STAMINA), burn])
	_settings = CombatSettings.new()
	_settings.attack_vital_id = STAMINA
	ContentFixture.use_settings(self, [_settings])
	InventoryState.clear()
	Vitals.reset_new_game()
	BuffState.clear()
	InventoryState.add_item_by_id(&"fixture_sword", 1)
	InventoryState.add_item_by_id(&"fixture_hoe", 1)
	Hotbar.set_slot_item(0, &"fixture_sword")
	Hotbar.set_slot_item(1, &"fixture_hoe")
	Hotbar.select_slot(0)

func after_each() -> void:
	# GUT frees the fixture content only after this hook.
	ContentRegistry.active = ContentDB
	# The game's own settings bound the snapshots, not the stand-ins'.
	ContentFixture.restore_definition()
	InventoryState.load_save_data(_inventory_snapshot)
	Vitals.load_save_data(_vitals_snapshot)
	Hotbar.load_save_data(_hotbar_snapshot)
	BuffState.load_save_data(_buff_snapshot)
	GameSettings.reduced_motion = _reduced_motion
	HitStop.release()
	GameStats.unregister_source(_keen)
	InputLock.unlock(MENU)
	if InputMap.has_action(HOLD):
		Input.action_release(HOLD)
		InputMap.erase_action(HOLD)

func test_a_swing_hits_the_hostile_hurtboxes_in_reach_for_the_weapon_s_power() -> void:
	var attack := _attack()
	var target := _target(FactionData.MONSTERS, Vector2(10, 0))
	var friend := _target(FactionData.PLAYER, Vector2(-10, 0))
	await get_tree().physics_frame
	await get_tree().physics_frame
	Vitals.set_value(STAMINA, 50)
	watch_signals(CombatEvents)
	assert_true(attack.attack_selected_weapon())
	assert_eq(target.taken, 7)
	assert_false(target.hits[0].critical, "no swing lands critical while nothing gives a chance")
	assert_eq(friend.taken, 0, "the swing's own side")
	assert_eq(Vitals.get_value(STAMINA), 50 - attack.get_cost())
	assert_signal_emitted_with_parameters(CombatEvents, "attack_swung", [&"fixture_sword"])

func test_a_weapon_that_carries_an_affliction_s_tag_lays_it_with_each_hit() -> void:
	var attack := _attack()
	var target := _target(FactionData.MONSTERS, Vector2(10, 0))
	await get_tree().physics_frame
	await get_tree().physics_frame
	Vitals.set_value(STAMINA, 50)
	assert_true(attack.attack_selected_weapon())
	assert_false(target.is_afflicted(&"fixture_burn"), "a plain sword lays nothing")
	ItemData.find(&"fixture_sword").tags = PackedStringArray(["fixture_burns"])
	await wait_seconds(attack.cooldown_seconds + 0.05)
	await wait_until(func() -> bool: return not target.is_invincible(), 1.0)
	assert_true(attack.attack_selected_weapon())
	assert_true(target.is_afflicted(&"fixture_burn"), "one tagged for a burn burns")

func test_a_swing_lands_critical_on_all_it_hits_by_the_player_s_chance() -> void:
	var attack := _attack()
	var target := _target(FactionData.MONSTERS, Vector2(10, 0))
	var other := _target(FactionData.MONSTERS, Vector2(0, 10))
	await get_tree().physics_frame
	await get_tree().physics_frame
	Vitals.set_value(STAMINA, 50)
	GameStats.register_source(_keen)
	assert_true(attack.attack_selected_weapon())
	assert_eq(target.taken, 14, "twice the sword's 7")
	assert_eq(other.taken, 14, "one roll a swing, for all it hits")
	assert_true(target.hits[0].critical and other.hits[0].critical, "each hit told so")

func test_an_attack_lands_critical_by_the_chance_a_stat_gives() -> void:
	var rolls := GameRandom.stream("fixture_hits")
	var same := GameRandom.stream("fixture_hits")
	assert_false(WeaponUse.rolls_critical(rolls), "none while nothing gives a chance")
	assert_eq(rolls.randi(), same.randi(), "and nothing rolled, so a game's other chances fall on the same blows")
	GameStats.register_source(_keen)
	assert_true(WeaponUse.rolls_critical(rolls), "every attack from 100 on")
	_keen.chance = 50.0
	var landed := 0
	for roll: int in 400:
		landed += 1 if WeaponUse.rolls_critical(rolls) else 0
	assert_between(landed, 140, 260, "about one in two")

func test_a_game_sets_how_hard_a_critical_hit_lands() -> void:
	var hit := Damage.new(7)
	WeaponUse.make_critical(hit)
	assert_eq(hit.amount, 14, "twice as hard unless the game says otherwise")
	assert_true(hit.critical)
	_settings.critical_scale = 1.5
	var lighter := Damage.new(7)
	WeaponUse.make_critical(lighter)
	assert_eq(lighter.amount, 11, "half as hard again, rounded")
	_settings.critical_scale = 1.0
	var even := Damage.new(7)
	WeaponUse.make_critical(even)
	assert_eq(even.amount, 7, "never softer")

func test_a_swing_at_nothing_still_costs_and_draws_its_arc() -> void:
	var attack := _attack()
	attack.position = Vector2(0, -16)
	Vitals.set_value(STAMINA, 50)
	assert_true(attack.attack_selected_weapon())
	assert_eq(Vitals.get_value(STAMINA), 48)
	var swings := attack.get_children().filter(func(child: Node) -> bool: return child is SwingEffect)
	assert_eq(swings.size(), 1)
	assert_almost_eq((swings[0] as SwingEffect).rotation, Vector2.UP.angle(), 0.001, "turned the way the swing goes")
	await wait_seconds(SwingEffect.SECONDS + 0.1)
	assert_false(attack.get_children().any(func(child: Node) -> bool: return child is SwingEffect), "the arc is gone once it faded")
	assert_eq((attack.get("_swings") as NodePool).get_kept_count(), 1, "kept for the next swing")

func test_a_game_sets_the_arc_a_swing_draws_and_how_hard_a_landed_one_shakes() -> void:
	GameSettings.reduced_motion = false
	var followed := Node2D.new()
	var camera := GameCamera.new()
	followed.add_child(camera)
	add_child_autofree(followed)
	camera.make_current()
	var red := SwingEffect.new()
	red.color = Color.RED
	red.radius = 20.0
	red.arc_degrees = 90.0
	red.seconds = 0.05
	var scene := PackedScene.new()
	assert_eq(scene.pack(red), OK)
	red.free()
	var attack := _attack()
	attack.swing_scene = scene
	attack.shake_strength = 0.0
	attack.cooldown_seconds = 0.0
	var target := _target(FactionData.MONSTERS, Vector2(10, 0))
	await get_tree().physics_frame
	await get_tree().physics_frame
	Vitals.set_value(STAMINA, 50)
	assert_true(attack.attack_selected_weapon())
	assert_eq(target.taken, 7)
	var swings := _swings_of(attack)
	assert_eq(swings.size(), 1)
	assert_eq(swings[0].color, Color.RED, "the game's own arc")
	assert_eq(swings[0].radius, 20.0)
	assert_eq(swings[0].arc_degrees, 90.0)
	assert_false(camera.is_shaking(), "a game that shakes nothing for a swing")
	await wait_seconds(0.15)
	assert_eq(_swings_of(attack).size(), 0, "faded in its own seconds")

	attack.shake_strength = 2.0
	await wait_until(func() -> bool: return not target.is_invincible(), 1.0)
	assert_true(attack.attack_selected_weapon())
	assert_eq(target.taken, 14)
	assert_true(camera.is_shaking(), "a swing that lands shakes the screen")

	attack.swing_scene = null
	assert_true(attack.attack_selected_weapon())
	assert_eq(_swings_of(attack).size(), 1, "no new arc without a scene; the last one still fades")

func test_a_swing_that_lands_holds_the_game_a_moment() -> void:
	var attack := _attack()
	attack.cooldown_seconds = 0.0
	attack.hit_stop_seconds = 0.0
	var target := _target(FactionData.MONSTERS, Vector2(10, 0))
	await get_tree().physics_frame
	await get_tree().physics_frame
	Vitals.set_value(STAMINA, 50)
	assert_true(attack.attack_selected_weapon())
	assert_eq(target.taken, 7)
	assert_false(HitStop.is_holding(), "a game that holds nothing for a swing")
	attack.hit_stop_seconds = 0.05
	await wait_until(func() -> bool: return not target.is_invincible(), 1.0)
	assert_true(attack.attack_selected_weapon())
	assert_eq(target.taken, 14)
	assert_true(HitStop.is_holding(), "a swing that lands holds the game")
	assert_almost_eq(Engine.time_scale, HitStop.SCALE, 0.0001)
	HitStop.release()
	target.position = Vector2(500, 0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	assert_true(attack.attack_selected_weapon())
	assert_eq(target.taken, 14, "out of reach")
	assert_false(HitStop.is_holding(), "a swing at nothing holds nothing")

func test_a_swing_with_no_foe_ahead_turns_the_player_to_the_nearest_it_reaches() -> void:
	var attack := _add_player(Vector2.RIGHT)
	var player := attack.get_parent() as TopDownPlayer
	var friend := _target(FactionData.PLAYER, FAR + Vector2(30, 0))
	var near := _target(FactionData.MONSTERS, FAR + Vector2(0, -30))
	var farther := _target(FactionData.MONSTERS, FAR + Vector2(0, 38))
	await get_tree().physics_frame
	await get_tree().physics_frame
	assert_true(attack.get_foes_in_reach().is_empty(), "only a friend stands the way the player faces")
	assert_true(attack.attack_selected_weapon())
	assert_true(player.facing.is_equal_approx(Vector2.UP), "turned to the nearest foe")
	assert_eq(near.taken, 7, "and hit it")
	assert_eq(farther.taken, 0)
	assert_eq(friend.taken, 0)

func test_a_swing_turns_no_further_than_its_turn_degrees() -> void:
	var attack := _add_player(Vector2.RIGHT)
	var player := attack.get_parent() as TopDownPlayer
	attack.cooldown_seconds = 0.0
	var behind := _target(FactionData.MONSTERS, FAR + Vector2(-30, 0))
	await get_tree().physics_frame
	await get_tree().physics_frame
	assert_false(attack.turn_to_foe(), "a foe behind is past 90 degrees")
	assert_true(attack.attack_selected_weapon())
	assert_eq(behind.taken, 0, "the swing goes the way the player faces")
	assert_true(player.facing.is_equal_approx(Vector2.RIGHT))
	attack.turn_degrees = 0.0
	player.face(Vector2.UP)
	assert_false(attack.turn_to_foe(), "0 never turns")
	attack.turn_degrees = 180.0
	assert_true(attack.turn_to_foe(), "180 turns all round")
	assert_true(player.facing.is_equal_approx(Vector2.LEFT))
	assert_eq(attack.get_foes_in_reach(), [behind] as Array[Hurtbox])

func test_a_swing_turns_only_to_a_foe_it_would_reach() -> void:
	var attack := _add_player(Vector2.RIGHT)
	var player := attack.get_parent() as TopDownPlayer
	var beyond := _target(FactionData.MONSTERS, FAR + Vector2(0, -50))
	await get_tree().physics_frame
	await get_tree().physics_frame
	assert_false(attack.turn_to_foe(), "a foe just past the swing's reach")
	assert_true(player.facing.is_equal_approx(Vector2.RIGHT), "turned back")
	(beyond.get_child(0) as CollisionShape2D).shape = _circle(1.0)
	beyond.position = FAR + Vector2(0, -42)
	var large := _target(FactionData.MONSTERS, FAR + Vector2(0, 50))
	(large.get_child(0) as CollisionShape2D).shape = _circle(20.0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	assert_true(attack.turn_to_foe(), "the nearest it reaches, past a nearer one it does not")
	assert_true(player.facing.is_equal_approx(Vector2.DOWN))

func test_a_foe_in_reach_ahead_keeps_the_swing_that_way() -> void:
	var attack := _add_player(Vector2.RIGHT)
	var player := attack.get_parent() as TopDownPlayer
	var ahead := _target(FactionData.MONSTERS, FAR + Vector2(34, 0))
	var nearer := _target(FactionData.MONSTERS, FAR + Vector2(0, -31))
	await get_tree().physics_frame
	await get_tree().physics_frame
	assert_true(attack.attack_selected_weapon())
	assert_true(player.facing.is_equal_approx(Vector2.RIGHT), "no turn while a foe stands in reach")
	assert_eq(ahead.taken, 7)
	assert_eq(nearer.taken, 0, "out of the swing's reach the way the player faces")

func test_the_next_swing_waits_for_the_cooldown() -> void:
	var attack := _attack()
	attack.cooldown_seconds = 0.05
	Vitals.set_value(STAMINA, 50)
	assert_true(attack.attack_selected_weapon())
	assert_true(attack.is_cooling_down())
	assert_false(attack.attack_selected_weapon())
	assert_eq(Vitals.get_value(STAMINA), 48, "a swing that waits costs nothing")
	await wait_physics_frames(6)
	assert_true(attack.attack_selected_weapon())

func test_holding_the_control_swings_again_as_each_swing_cools_down() -> void:
	var attack := _held_attack()
	watch_signals(CombatEvents)
	assert_true(attack.attack_selected_weapon(), "the press swings")
	await wait_physics_frames(8)
	var swung: int = get_signal_emit_count(CombatEvents, "attack_swung")
	assert_gt(swung, 2, "and holding it swings again each time it cools down")
	Input.action_release(HOLD)
	await wait_physics_frames(8)
	swung = get_signal_emit_count(CombatEvents, "attack_swung") - swung
	assert_lt(swung, 2, "let go, it stops")
	assert_false(attack.is_physics_processing(), "and waits for the next press")

func test_holding_the_control_swings_again_with_no_cooldown_too() -> void:
	var attack := _held_attack()
	attack.cooldown_seconds = 0.0
	watch_signals(CombatEvents)
	assert_true(attack.attack_selected_weapon())
	await wait_physics_frames(4)
	assert_gt(get_signal_emit_count(CombatEvents, "attack_swung"), 2, "held, it swings again a frame on")
	Input.action_release(HOLD)
	await wait_physics_frames(2)
	assert_false(attack.is_physics_processing(), "let go, it waits for the next press")
	attack.repeat_while_held = false
	Input.action_press(HOLD)
	var swung: int = get_signal_emit_count(CombatEvents, "attack_swung")
	assert_true(attack.attack_selected_weapon())
	assert_false(attack.is_physics_processing(), "with repeating off and no cooldown, nothing waits")
	await wait_physics_frames(4)
	assert_eq(get_signal_emit_count(CombatEvents, "attack_swung") - swung, 1, "one swing a press")

func test_a_held_control_swings_once_with_repeating_off_or_a_menu_open() -> void:
	var attack := _held_attack()
	attack.repeat_while_held = false
	watch_signals(CombatEvents)
	assert_true(attack.attack_selected_weapon())
	await wait_physics_frames(8)
	assert_signal_emit_count(CombatEvents, "attack_swung", 1, "off, each swing takes a press")
	attack.repeat_while_held = true
	assert_true(attack.attack_selected_weapon())
	InputLock.lock(MENU)
	await wait_physics_frames(8)
	assert_signal_emit_count(CombatEvents, "attack_swung", 2, "and none while a menu holds the controls")

func test_only_a_weapon_swings_and_only_with_the_vital_for_it() -> void:
	var attack := _attack()
	Hotbar.select_slot(1)
	assert_false(attack.attack_selected_weapon(), "a hoe is no weapon")
	Hotbar.select_slot(0)
	Vitals.set_value(STAMINA, 1)
	watch_signals(GameEvents)
	assert_false(attack.attack_selected_weapon())
	assert_signal_emitted_with_parameters(GameEvents, "toast_requested", ["Not enough Stamina"])
	assert_eq(Vitals.get_value(STAMINA), 1)

func test_a_swing_does_not_start_another_while_it_runs() -> void:
	var attack := _attack()
	Vitals.set_value(STAMINA, 50)
	var observed := {"entered": false, "inner_result": true}
	var listener := func(_vital_id: StringName, _current: int, _maximum: int) -> void:
		if bool(observed["entered"]):
			return
		observed["entered"] = true
		observed["inner_result"] = attack.attack_selected_weapon()
	Vitals.changed.connect(listener)
	assert_true(attack.attack_selected_weapon())
	Vitals.changed.disconnect(listener)
	assert_true(bool(observed["entered"]))
	assert_false(bool(observed["inner_result"]))
	assert_eq(Vitals.get_value(STAMINA), 50 - attack.get_cost())

func _swings_of(attack: MeleeAttack) -> Array[SwingEffect]:
	var swings: Array[SwingEffect] = []
	for child: Node in attack.get_children():
		if child is SwingEffect:
			swings.append(child)
	return swings

func _target(faction: StringName, at: Vector2) -> Target:
	var target := Target.new()
	target.faction = faction
	target.position = at
	var shape := CollisionShape2D.new()
	shape.shape = CircleShape2D.new()
	target.add_child(shape)
	add_child_autofree(target)
	return target

# An attack swung by a player (`TopDownPlayer`) at `FAR` facing `facing`,
# which keeps it `reach` in front of them.
func _add_player(facing: Vector2) -> MeleeAttack:
	var player := TopDownPlayer.new()
	player.global_position = FAR
	var attack := MeleeAttack.new()
	attack.name = "MeleeAttack"
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 20.0
	shape.shape = circle
	attack.add_child(shape)
	player.add_child(attack)
	player.reach_nodes = [NodePath("MeleeAttack")] as Array[NodePath]
	add_child_autofree(player)
	player.face(facing)
	Vitals.set_value(STAMINA, 50)
	return attack

# An attack on `HOLD`, which the player holds down, cooling down in three
# physics frames.
func _held_attack() -> MeleeAttack:
	InputMap.add_action(HOLD)
	Input.action_press(HOLD)
	Vitals.set_value(STAMINA, 100)
	var attack := _attack()
	attack.action = HOLD
	attack.cooldown_seconds = 0.05
	return attack

static func _circle(radius: float) -> CircleShape2D:
	var circle := CircleShape2D.new()
	circle.radius = radius
	return circle

func _attack() -> MeleeAttack:
	var attack := MeleeAttack.new()
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 32.0
	shape.shape = circle
	attack.add_child(shape)
	add_child_autofree(attack)
	return attack

static func _tool(id: StringName, display_name: String, action: StringName, power: int) -> ItemData:
	var item := ItemData.new()
	item.id = id
	item.display_name = display_name
	item.kind = ItemData.Kind.TOOL
	item.tool_action = action
	item.tool_power = power
	item.max_stack = 1
	return item
