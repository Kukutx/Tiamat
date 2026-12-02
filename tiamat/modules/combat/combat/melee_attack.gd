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
## within `turn_degrees` of that way (`turn_to_foe()`). Swings in a row make a
## combo of `combo_swings`, whose last, its finisher, hits and pushes
## `finisher_scale` times as hard (`get_combo_step()`, `is_finisher()`). A
## swing draws its arc
## (`swing_scene`, a `SwingEffect`), is announced as
## `CombatEvents.attack_swung`, and a swing that lands shakes the screen a
## little (`shake_strength`, `GameCamera.shake_view()`) and holds the game a
## moment (`hit_stop_seconds`, `HitStop.hold()`). A child of the player,
## kept in front of it (`TopDownPlayer.reach_nodes`); its collision mask picks
## the hurtboxes it can reach.

## The tool action of weapons, which the combat module handles.
const TOOL_ACTION := &"attack"
const SWING_SCENE := preload("res://tiamat/modules/combat/combat/swing_effect.tscn")
## Physics ticks a combo waits beyond its swing's cooldown and `combo_seconds`.
const COMBO_SPARE_TICKS := 2.0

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
## How many swings in a row make a combo, the last its finisher, which hits
## and pushes `finisher_scale` times as hard and draws its arc, shakes the
## screen and holds the game as much more (0 or 1: no combo, every swing
## alike). Holding the control swings a whole combo.
@export_range(0, 8, 1) var combo_swings := 3
## How long after a swing cools down the next still carries its combo on, in
## seconds; any later, it starts a combo over.
@export_range(0.0, 2.0, 0.05, "suffix:s") var combo_seconds := 0.4
## How much harder a combo's finisher hits and pushes, and how much larger
## its arc, its shake and its hold are.
@export_range(1.0, 4.0, 0.05) var finisher_scale := 1.5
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
var _combo_step := 0
# Counts down how long the combo of the last swing waits for the next, on
# the game's time as the cooldown does (slowed by a hit stop, held by a
# pause).
var _combo_timer: SceneTreeTimer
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
	_combo_step = _next_combo_step()
	# A frame or two to spare, so a swing held on with no cooldown or window
	# still carries the combo on.
	var window := cooldown_seconds + combo_seconds + COMBO_SPARE_TICKS / float(Engine.physics_ticks_per_second)
	_combo_timer = get_tree().create_timer(window, false, true) if is_inside_tree() else null
	var weight := finisher_scale if is_finisher() else 1.0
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
		var hit := Damage.new(roundi(get_attack_damage(weapon) * weight), faction, get_parent(), _push_toward(hurtbox) * weight)
		hit.affliction_id = affliction.id if affliction != null else &""
		if critical:
			WeaponUse.make_critical(hit)
		if hurtbox.receive(hit):
			hits += 1
	if hits > 0:
		GameCamera.shake_view(self, shake_strength * weight, shake_seconds)
		HitStop.hold(self, hit_stop_seconds * weight)
	return true

## Which swing of its combo the last one was: 1 for the first, up to
## `combo_swings` for its finisher; 0 before any.
func get_combo_step() -> int:
	return _combo_step

## Whether the last swing was its combo's finisher (`combo_swings`).
func is_finisher() -> bool:
	return combo_swings >= 2 and _combo_step == combo_swings

# The step of a swing now: on from the last within its combo's time, else
# the first of another.
func _next_combo_step() -> int:
	if combo_swings < 2 or _combo_step <= 0 or _combo_step >= combo_swings or _combo_timer == null or _combo_timer.time_left <= 0.0:
		return 1
	return _combo_step + 1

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
		for hurtbox: Hurtbox in Hurtbox.foes_in(space, shape.shape, shape.global_transform, collision_mask, faction, 0):
			if not foes.has(hurtbox):
				foes.append(hurtbox)
	return foes

## Turns the player (a `TopDownPlayer`, this node's parent) to the nearest
## foe within `turn_degrees` of the way they face that a swing could reach
## turned that way, when none stands in its reach now; false when it did not
## turn them. It tries the foes nearest first, and turns the player back if
## the swing would reach none of them.
func turn_to_foe() -> bool:
	var player := get_parent() as TopDownPlayer
	if player == null or turn_degrees <= 0.0 or not is_inside_tree() or not get_foes_in_reach().is_empty():
		return false
	var around := CircleShape2D.new()
	around.radius = position.length() + _get_extent()
	var from := player.global_position
	var facing := player.facing
	# The foes within the angle, nearest first; the first the swing reaches
	# once turned to it is the one.
	var near: Array[Hurtbox] = []
	for hurtbox: Hurtbox in Hurtbox.foes_in(get_world_2d().direct_space_state, around, Transform2D(0.0, from), collision_mask, faction, 0):
		var to := hurtbox.global_position - from
		# Snapped, so a foe square to the side counts at 90 degrees.
		if not to.is_zero_approx() and snappedf(absf(rad_to_deg(facing.angle_to(to))), 0.01) <= turn_degrees:
			near.append(hurtbox)
	near.sort_custom(func(a: Hurtbox, b: Hurtbox) -> bool: return from.distance_squared_to(a.global_position) < from.distance_squared_to(b.global_position))
	for hurtbox: Hurtbox in near:
		player.face(hurtbox.global_position - from)
		if get_foes_in_reach().has(hurtbox):
			return true
	player.face(facing)
	return false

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
	swing.scale = Vector2.ONE * (finisher_scale if is_finisher() else 1.0)
	if not swing.finished.is_connected(_swings.give_back):
		swing.finished.connect(_swings.give_back)
