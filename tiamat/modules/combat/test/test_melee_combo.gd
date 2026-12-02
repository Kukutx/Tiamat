extends GutTest

## A melee attack's combo (`MeleeAttack.combo_swings`): swings in a row count
## up to a finisher that hits, pushes and draws its arc harder, and a combo
## starts over once its time passes, on the game's time.

const ContentFixture := preload("res://tiamat/core/test/content_fixture.gd")
## A control of the test's own, held down as a player would.
const HOLD := &"fixture_combo_swing"
## Where the swings land, away from the other tests' targets.
const FAR := Vector2(-4000, 4000)

## A hurtbox that keeps each hit it takes.
class Target extends Hurtbox:
	var hits: Array[Damage] = []

	func _init() -> void:
		invincible_seconds = 0.0
		hurt.connect(func(damage: Damage) -> void: hits.append(damage))

var _inventory_snapshot: Dictionary
var _hotbar_snapshot: Dictionary
var _reduced_motion := false

func before_each() -> void:
	_reduced_motion = GameSettings.reduced_motion
	GameSettings.reduced_motion = true
	_inventory_snapshot = InventoryState.to_save_data()
	_hotbar_snapshot = Hotbar.to_save_data()
	var sword := ItemData.new()
	sword.id = &"fixture_sword"
	sword.display_name = "Sword"
	sword.kind = ItemData.Kind.TOOL
	sword.tool_action = MeleeAttack.TOOL_ACTION
	sword.tool_power = 7
	sword.max_stack = 1
	ContentFixture.use(self, [sword])
	ContentFixture.use_settings(self, [CombatSettings.new()])
	InventoryState.clear()
	InventoryState.add_item_by_id(&"fixture_sword", 1)
	Hotbar.set_slot_item(0, &"fixture_sword")
	Hotbar.select_slot(0)

func after_each() -> void:
	# GUT frees the fixture content only after this hook.
	ContentRegistry.active = ContentDB
	# The game's own settings bound the snapshots, not the stand-ins'.
	ContentFixture.restore_definition()
	InventoryState.load_save_data(_inventory_snapshot)
	Hotbar.load_save_data(_hotbar_snapshot)
	GameSettings.reduced_motion = _reduced_motion
	HitStop.release()
	if InputMap.has_action(HOLD):
		Input.action_release(HOLD)
		InputMap.erase_action(HOLD)

func test_the_last_swing_of_a_combo_hits_and_pushes_harder() -> void:
	var attack := _attack()
	var target := _target()
	await get_tree().physics_frame
	await get_tree().physics_frame
	for swing in 4:
		assert_true(attack.attack_selected_weapon())
	assert_eq(target.hits.map(func(hit: Damage) -> int: return hit.amount), [7, 7, 11, 7], "the third half as hard again, rounded, then a combo over")
	assert_almost_eq(target.hits[2].knockback.length(), attack.knockback * 1.5, 0.01, "and pushes as much harder")
	assert_almost_eq(target.hits[1].knockback.length(), attack.knockback, 0.01)
	assert_eq(attack.get_combo_step(), 1)
	assert_false(attack.is_finisher())

func test_a_finisher_draws_a_larger_arc() -> void:
	var attack := _attack()
	var scales: Array[float] = []
	for swing in 3:
		assert_true(attack.attack_selected_weapon())
		scales.append((attack.get_children().filter(func(child: Node) -> bool: return child is SwingEffect).back() as SwingEffect).scale.x)
	assert_true(attack.is_finisher())
	assert_eq(attack.get_combo_step(), 3)
	assert_eq(scales, [1.0, 1.0, 1.5] as Array[float])

func test_a_combo_starts_over_once_its_time_passes_or_with_none() -> void:
	var attack := _attack()
	attack.combo_seconds = 0.05
	assert_true(attack.attack_selected_weapon())
	assert_true(attack.attack_selected_weapon())
	assert_eq(attack.get_combo_step(), 2)
	await wait_seconds(0.15)
	assert_true(attack.attack_selected_weapon())
	assert_eq(attack.get_combo_step(), 1, "too late to carry it on")
	attack.combo_swings = 0
	for swing in 3:
		assert_true(attack.attack_selected_weapon())
		assert_false(attack.is_finisher(), "no combo, every swing alike")
	assert_eq(attack.get_combo_step(), 1)

func test_a_hit_stop_holds_a_combo_s_time_as_it_holds_the_cooldown() -> void:
	var attack := _attack()
	attack.cooldown_seconds = 0.1
	attack.combo_seconds = 0.05
	assert_true(attack.attack_selected_weapon())
	HitStop.hold(attack, 0.3)
	assert_true(await wait_until(func() -> bool: return not HitStop.is_holding(), 2.0))
	assert_true(await wait_until(func() -> bool: return not attack.is_cooling_down(), 1.0))
	assert_true(attack.attack_selected_weapon())
	assert_eq(attack.get_combo_step(), 2, "the stop slowed the combo's time too")

func test_a_held_swing_with_no_cooldown_or_window_still_makes_combos() -> void:
	var attack := _attack()
	attack.combo_seconds = 0.0
	attack.repeat_while_held = true
	attack.action = HOLD
	InputMap.add_action(HOLD)
	Input.action_press(HOLD)
	var steps: Array[int] = []
	var note := func(_weapon_id: StringName) -> void: steps.append(attack.get_combo_step())
	CombatEvents.attack_swung.connect(note)
	assert_true(attack.attack_selected_weapon())
	await wait_physics_frames(6)
	CombatEvents.attack_swung.disconnect(note)
	assert_eq(steps.slice(0, 4), [1, 2, 3, 1] as Array[int], "a swing each frame, each carrying the combo on")

# A free attack with no cooldown, swinging toward `FAR`.
func _attack() -> MeleeAttack:
	var attack := MeleeAttack.new()
	attack.cost = 0
	attack.cooldown_seconds = 0.0
	attack.repeat_while_held = false
	attack.hit_stop_seconds = 0.0
	attack.position = FAR - Vector2(10, 0)
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 20.0
	shape.shape = circle
	attack.add_child(shape)
	add_child_autofree(attack)
	return attack

func _target() -> Target:
	var target := Target.new()
	target.faction = FactionData.MONSTERS
	target.position = FAR
	var shape := CollisionShape2D.new()
	shape.shape = CircleShape2D.new()
	target.add_child(shape)
	add_child_autofree(target)
	return target
