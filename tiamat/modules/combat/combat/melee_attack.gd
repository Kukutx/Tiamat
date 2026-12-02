class_name MeleeAttack
extends Area2D

## The player's melee attack: on `action`, swings the weapon selected in the
## hotbar (a tool whose action is `TOOL_ACTION`) at every hurtbox in this area
## (`Hurtbox`) of a faction hostile to `faction`. It hits for the weapon's
## `tool_power` changed by the `attack_damage` stat (`WeaponUse`, which a bow's
## `RangedAttack` beside it shares), lays the affliction the weapon's tags
## call for or, now and then, one the player's stats give a chance of
## (`WeaponUse.affliction_of()`, rolled once a swing), lands critical by the
## player's chance (`WeaponUse.rolls_critical()`, once a swing), pushes what it hits
## away by `knockback`, costs `cost` of the game's attack vital
## (`CombatSettings.attack_vital_id`) changed by the `attack_cost` stat and
## swings again only after `cooldown_seconds`, at once then while the player
## holds `action` (`repeat_while_held`). With no foe in reach the way the
## player faces, a swing first turns them to the nearest foe it can reach
## within `turn_degrees` of that way (`turn_to_foe()`). A swing draws its arc
## (`swing_scene`, a `SwingEffect`), is announced as
## `CombatEvents.attack_swung`, and a swing that lands shakes the screen a
## little (`shake_strength`, `GameCamera.shake_view()`) and holds the game a
## moment (`hit_stop_seconds`, `HitStop.hold()`). A child of the player,
## kept in front of it (`TopDownPlayer.reach_nodes`); its collision mask picks
## the hurtboxes it can reach.

## The tool action of weapons, which the combat module handles.
const TOOL_ACTION := &"attack"
const SWING_SCENE := preload("res://tiamat/modules/combat/combat/swing_effect.tscn")

## The input action that swings the weapon.
@export var action: StringName = &"attack"
## How much of the attack vital (`CombatSettings.attack_vital_id`) a swing
## costs (0: none).
@export_range(0, 100, 1) var cost := 2
## The faction the swing belongs to.
@export var faction: StringName = FactionData.PLAYER
## Seconds before the next swing.
@export_range(0.0, 3.0, 0.05) var cooldown_seconds := 0.35
## Whether holding `action` swings again each time the last swing cools down
## (`InputLock.is_player_holding()`), so a fight on a touchscreen needs no tap
## for every blow; off, each swing takes a press of its own.
@export var repeat_while_held := true
## How far round from the way the player faces a swing turns them to the
## nearest foe it can reach, when none stands in its reach that way
## (`turn_to_foe()`), in degrees: 180 all round, 0 never (a swing goes only
## the way they face). A phone's stick points the player only roughly, and
## this keeps a swing from missing a foe just off that way.
@export_range(0.0, 180.0, 1.0) var turn_degrees := 90.0
## How hard a swing pushes what it hits, in pixels a second.
@export_range(0.0, 600.0, 1.0) var knockback := 140.0
## The arc a swing draws where it reaches: a scene whose root is a
## `SwingEffect` (the module's own by default); none draws no arc.
@export var swing_scene: PackedScene = SWING_SCENE
## How far a swing that lands shakes the screen, in pixels (0: not at all;
## never with reduced motion, `GameCamera.shake()`).
@export_range(0.0, 12.0, 0.1) var shake_strength := 1.5
## How long a swing that lands shakes the screen.
@export_range(0.0, 1.0, 0.01) var shake_seconds := 0.1
## How long a swing that lands holds the game nearly still, in seconds of real
## time, so the blow has weight (`HitStop.hold()`); 0 never.
@export_range(0.0, 0.2, 0.01, "suffix:s") var hit_stop_seconds := 0.05

var _attack_busy := false
var _cooldown_left := 0.0
# Made at the first swing, of the scene the game set by then.
var _swings: NodePool
# The world's rolls of this attack's chances (`WeaponUse.rolls_of()`), made at
# the first swing.
var _rolls: GameRandomStream

func _ready() -> void:
	set_physics_process(false)

func _unhandled_input(event: InputEvent) -> void:
	if not InputLock.is_player_press(event, action):
		return
	if attack_selected_weapon():
		get_viewport().set_input_as_handled()

func _physics_process(delta: float) -> void:
	_cooldown_left = maxf(_cooldown_left - delta, 0.0)
	if _cooldown_left > 0.0:
		return
	if not (repeat_while_held and InputLock.is_player_holding(action) and attack_selected_weapon()):
		set_physics_process(false)

## Swings the weapon selected in the hotbar. False when no weapon is selected,
## the last swing is still cooling down or the swing could not be made.
func attack_selected_weapon() -> bool:
	if _attack_busy or is_cooling_down():
		return false
	var weapon := WeaponUse.selected(TOOL_ACTION)
	if weapon == null:
		return false
	_attack_busy = true
	var result := _attack(weapon)
	_attack_busy = false
	return result

## Whether the last swing still keeps the next one back.
func is_cooling_down() -> bool:
	return _cooldown_left > 0.0

## How hard `weapon` hits now (`WeaponUse.damage_of()`).
func get_attack_damage(weapon: ItemData) -> int:
	return WeaponUse.damage_of(weapon)

## What a swing costs now, of the attack vital.
func get_cost() -> int:
	return WeaponUse.cost_of(cost)

func _attack(weapon: ItemData) -> bool:
	if not WeaponUse.pay(weapon, cost):
		return false
	_cooldown_left = cooldown_seconds
	# Held, the next swing comes even with no cooldown, a frame on.
	set_physics_process(_cooldown_left > 0.0 or repeat_while_held)
	var foes := get_foes_in_reach()
	if foes.is_empty() and turn_to_foe():
		foes = get_foes_in_reach()
	WeaponUse.play_attack(get_parent())
	_show_swing()
	CombatEvents.attack_swung.emit(weapon.id)
	var hits := 0
	if _rolls == null:
		_rolls = WeaponUse.rolls_of(self)
	var affliction := WeaponUse.affliction_of(weapon, _rolls)
	var critical := WeaponUse.rolls_critical(_rolls)
	for hurtbox: Hurtbox in foes:
		var hit := Damage.new(get_attack_damage(weapon), faction, get_parent(), _push_toward(hurtbox))
		hit.affliction_id = affliction.id if affliction != null else &""
		if critical:
			WeaponUse.make_critical(hit)
		if hurtbox.receive(hit):
			hits += 1
	if hits > 0:
		GameCamera.shake_view(self, shake_strength, shake_seconds)
		HitStop.hold(self, hit_stop_seconds)
	return true

## The hurtboxes of the sides hostile to `faction` that a swing reaches now:
## on the layers of its collision mask, touching its shapes where they stand
## (`Hurtbox.foes_in()`).
func get_foes_in_reach() -> Array[Hurtbox]:
	var foes: Array[Hurtbox] = []
	if not is_inside_tree():
		return foes
	var space := get_world_2d().direct_space_state
	for child: Node in get_children():
		var shape := child as CollisionShape2D
		if shape == null or shape.disabled or shape.shape == null:
			continue
		for hurtbox: Hurtbox in Hurtbox.foes_in(space, shape.shape, shape.global_transform, collision_mask, faction):
			if not foes.has(hurtbox):
				foes.append(hurtbox)
	return foes

## Turns the player (a `TopDownPlayer`, this node's parent) to the nearest
## foe within `turn_degrees` of the way they face that a swing could reach
## turned that way, when none stands in its reach now; false when it did not
## turn them. The swing reaches as far from the player as it stands in front
## of them and its shapes reach round it.
func turn_to_foe() -> bool:
	var player := get_parent() as TopDownPlayer
	if player == null or turn_degrees <= 0.0 or not is_inside_tree() or not get_foes_in_reach().is_empty():
		return false
	var around := CircleShape2D.new()
	around.radius = position.length() + _get_extent()
	var from := player.global_position
	var way := Vector2.ZERO
	var nearest := INF
	for hurtbox: Hurtbox in Hurtbox.foes_in(get_world_2d().direct_space_state, around, Transform2D(0.0, from), collision_mask, faction):
		var to := hurtbox.global_position - from
		# Snapped, so a foe square to the side counts at 90 degrees.
		if to.is_zero_approx() or to.length() >= nearest or snappedf(absf(rad_to_deg(player.facing.angle_to(to))), 0.01) > turn_degrees:
			continue
		nearest = to.length()
		way = to
	if way == Vector2.ZERO:
		return false
	player.face(way)
	return true

# How far the swing's shapes reach round this node.
func _get_extent() -> float:
	var extent := 0.0
	for child: Node in get_children():
		var shape := child as CollisionShape2D
		if shape != null and not shape.disabled and shape.shape != null:
			extent = maxf(extent, shape.position.length() + shape.shape.get_rect().size.length() / 2.0)
	return extent

# The knockback of a hit on `hurtbox`: away from the swing's actor.
func _push_toward(hurtbox: Hurtbox) -> Vector2:
	var actor := get_parent() as Node2D
	var from := actor.global_position if actor != null else global_position
	var direction := (hurtbox.global_position - from).normalized()
	return (direction if not direction.is_zero_approx() else _swing_direction()) * knockback

# The way the swing goes: from the actor toward this area.
func _swing_direction() -> Vector2:
	return position.normalized() if not position.is_zero_approx() else Vector2.DOWN

func _show_swing() -> void:
	if swing_scene == null:
		return
	if _swings == null:
		_swings = NodePool.new(swing_scene, 2)
	var taken := _swings.take(self)
	var swing := taken as SwingEffect
	if swing == null:
		push_error("%s: the root of its swing_scene is not a SwingEffect" % get_path())
		taken.queue_free()
		swing_scene = null
		return
	swing.rotation = _swing_direction().angle()
	if not swing.finished.is_connected(_swings.give_back):
		swing.finished.connect(_swings.give_back)
