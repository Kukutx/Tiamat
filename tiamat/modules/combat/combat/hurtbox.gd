class_name Hurtbox
extends Area2D

## Where an actor is hit in real time: a child of the actor (the player, a
## creature) that hits reach through `receive()`, from a melee swing that
## overlaps it (`MeleeAttack`) or a creature that strikes its actor. Damage of
## a faction hostile to the hurtbox's (`FactionData.are_hostile()`) hurts: the
## hurtbox announces it (`hurt`) for the actor to lose the health, flashes the
## actor (`flash_color`, gently with reduced motion), pushes it back by the
## hit's knockback when it is a `CharacterBody2D`, and no other hit hurts for
## `invincible_seconds`; a hit that would have hurt but for that, or for a
## roll that keeps it safe (`make_invincible()`), is told as `evaded`. A hit
## that brings an affliction (`Damage.affliction_id`, an `AfflictionData`)
## lays it on the hurtbox (`afflict()`) unless it is immune to it
## (`immune_to`), which then takes health on its own ticks (`ailed`) until it
## wears off or the hurtbox turns off (`afflictions_changed`), and may slow its
## actor while it lasts (`get_speed_scale()`, `slowed`).

signal hurt(damage: Damage)
## A hit that would have hurt reached it while no hit hurts
## (`is_invincible()`): a roll slipped it (`DodgeRoll`), or it came in the
## moment after another hit.
signal evaded(damage: Damage)
## An affliction on it took health (`afflict()`): with no push and no stun,
## even in the moments after a hit when nothing else hurts.
signal ailed(damage: Damage)
## An affliction took hold of it, not laid on it already (`afflict()`).
signal afflicted(affliction: AfflictionData)
## The afflictions on it changed (`get_afflictions()`): one took hold, one
## wore off, or they were lifted (`cure()`, `lift()`).
signal afflictions_changed
## How fast its actor goes changed (`get_speed_scale()`): an affliction that
## slows took hold or lifted.
signal slowed(speed_scale: float)

## How far toward its flash an actor turns with reduced motion, so no hit
## lights up the screen for a player who asked for calm.
const GENTLE_FLASH := 0.25
## How long a hit's knockback pushes, fading out.
const KNOCKBACK_SECONDS := 0.16
## How many hits `foes_in()` with no limit first asks the space for.
const UNLIMITED_ROOM := 32

# What `foes_in()` last found, kept so a swing or an aim allocates no result
# of its own.
static var _found := PhysicsIntersectShapeResult2D.new()

## The actor's faction.
@export var faction: StringName
## The color the actor flashes when hit, over 1 to brighten it (a white
## flash), and how long it takes to fade back.
@export var flash_color := Color(2.4, 2.4, 2.4)
@export_range(0.0, 1.0, 0.01) var flash_seconds := 0.12
## Seconds after a hit during which no other hit hurts.
@export_range(0.0, 5.0, 0.05) var invincible_seconds := 0.3
## How far a hit's knockback pushes the actor: 0 for not at all.
@export_range(0.0, 4.0, 0.05) var knockback_scale := 1.0
## The afflictions that never take hold of it, by id (an ember creature's
## burning).
@export var immune_to: Array[StringName] = []
## Whether hits reach it at all (a defeated creature's reach nothing). Turning
## it off also stops a knockback under way.
@export var enabled := true:
	set(value):
		enabled = value
		if not enabled:
			_knockback_left = 0.0
			cure()

var _invincible_left := 0.0
var _knockback := Vector2.ZERO
var _knockback_left := 0.0
var _flash: Tween
var _rest_modulate := Color.WHITE
var _afflictions := Afflictions.new()
var _speed_scale := 1.0

func _ready() -> void:
	# It runs only while a hit plays out.
	set_physics_process(false)

## The hurtbox among `actor`'s children, or null.
static func of(actor: Node) -> Hurtbox:
	if actor == null:
		return null
	for child: Node in actor.get_children():
		if child is Hurtbox:
			return child
	return null

## The hurtboxes that are on, of a side hostile to `faction`
## (`FactionData.are_hostile()`), on the layers of `mask` and touching
## `shape` placed at `at` in `space`, among the first `most` the space finds,
## or every one with `most` 0: what a swing reaches (`MeleeAttack`, every
## one) or a shot is aimed among (`RangedAttack`), asked at once rather than
## after the next physics frame.
static func foes_in(space: PhysicsDirectSpaceState2D, shape: Shape2D, at: Transform2D, mask: int, faction: StringName, most := 32) -> Array[Hurtbox]:
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	query.transform = at
	query.collision_mask = mask
	query.collide_with_areas = true
	query.collide_with_bodies = false
	# With no limit, asked again with room for twice as many while the space
	# fills what it was given.
	var room := most if most > 0 else UNLIMITED_ROOM
	_found.max_intersections = room
	space.intersect_shape_into(query, _found)
	while most <= 0 and _found.get_intersection_count() >= room:
		room *= 2
		_found.max_intersections = room
		space.intersect_shape_into(query, _found)
	var foes: Array[Hurtbox] = []
	for index: int in _found.get_intersection_count():
		var hurtbox := _found.get_collider(index) as Hurtbox
		if hurtbox != null and hurtbox.enabled and FactionData.are_hostile(faction, hurtbox.faction) and not foes.has(hurtbox):
			foes.append(hurtbox)
	return foes

## Takes `damage`: false when it does not hurt (see `can_be_hurt_by()`).
func receive(damage: Damage) -> bool:
	if not can_be_hurt_by(damage):
		if is_invincible() and _threatens(damage):
			evaded.emit(damage)
		return false
	_invincible_left = invincible_seconds
	_knockback = damage.knockback * knockback_scale
	_knockback_left = 0.0 if _knockback.is_zero_approx() else KNOCKBACK_SECONDS
	set_physics_process(_invincible_left > 0.0 or _knockback_left > 0.0)
	_flash_actor()
	hurt.emit(damage)
	if damage.affliction_id != &"":
		afflict(AfflictionData.find(damage.affliction_id), damage.faction)
	return true

## Whether `damage` would hurt: the hurtbox is on and not invincible, and the
## damage is some and comes from a hostile faction.
func can_be_hurt_by(damage: Damage) -> bool:
	return _threatens(damage) and not is_invincible()

# Whether `damage` would hurt it were it not invincible.
func _threatens(damage: Damage) -> bool:
	return enabled and damage != null and damage.amount > 0 and FactionData.are_hostile(damage.faction, faction)

## Whether no hit hurts now, after the last one.
func is_invincible() -> bool:
	return _invincible_left > 0.0

## Lays `affliction` on it, from a hit of `from_faction`, in real time
## (`Afflictions.lay()`): it takes health on its ticks (`ailed`), and laid
## again lasts as long again from now, so hits faster than its ticks keep it
## burning, for `get_affliction_scale()` of its `seconds`. False when nothing
## is laid: on a hurtbox that is off, cannot ail (`can_ail()`), is immune to
## it (`immune_to`) or resists it so well it would not last a tick.
func afflict(affliction: AfflictionData, from_faction: StringName = &"") -> bool:
	if affliction == null or not enabled or not can_ail() or immune_to.has(affliction.id):
		return false
	if _afflictions.lay(affliction, from_faction, get_affliction_scale(affliction)):
		afflicted.emit(affliction)
		afflictions_changed.emit()
		_check_speed()
	elif not _afflictions.has(affliction.id):
		return false
	set_physics_process(true)
	return true

## How long `affliction` lasts on it, as a share of its
## `AfflictionData.seconds`: whole on a hurtbox, less on a player who resists
## it (`PlayerHurtbox.AFFLICTION_SECONDS_STAT`).
func get_affliction_scale(_affliction: AfflictionData) -> float:
	return 1.0

## Lifts the affliction `affliction_id` from it: true when it was on.
func lift(affliction_id: StringName) -> bool:
	if not _afflictions.lift(affliction_id):
		return false
	afflictions_changed.emit()
	_check_speed()
	return true

## The afflictions on it that `item` lifts, eaten or drunk: those whose
## `AfflictionData.cure_tag` it has.
func find_cured_by(item: ItemData) -> Array[AfflictionData]:
	var cured: Array[AfflictionData] = []
	if item == null:
		return cured
	for affliction: AfflictionData in _afflictions.get_all():
		if not affliction.cure_tag.is_empty() and item.has_tag(affliction.cure_tag):
			cured.append(affliction)
	return cured

## The afflictions on it now, in the order laid.
func get_afflictions() -> Array[AfflictionData]:
	return _afflictions.get_all()

## Whether the affliction `affliction_id` is on it now.
func is_afflicted(affliction_id: StringName) -> bool:
	return _afflictions.has(affliction_id)

## The seconds the affliction `affliction_id` lasts on it yet; 0 when it is
## not on.
func get_affliction_seconds_left(affliction_id: StringName) -> float:
	return _afflictions.get_seconds_left(affliction_id)

## The afflictions on it now, each with the seconds it lasts yet, in the
## player's language (`Afflictions.describe()`: "Burning 2s").
func describe_afflictions() -> PackedStringArray:
	return _afflictions.describe()

## Lifts every affliction from it.
func cure() -> void:
	if _afflictions.is_empty():
		return
	_afflictions.clear()
	afflictions_changed.emit()
	_check_speed()

## How fast its actor goes now, as a share of its speed: slower while an
## affliction that slows is on it (`AfflictionData.speed_scale`), 1.0
## otherwise.
func get_speed_scale() -> float:
	return _speed_scale

## Whether an affliction may take its health now: while it is on.
func can_ail() -> bool:
	return enabled

## Lets no hit hurt for `seconds` from now (a dodge, `DodgeRoll`), or for
## longer while the last hit's moment lasts longer.
func make_invincible(seconds: float) -> void:
	_invincible_left = maxf(_invincible_left, seconds)
	set_physics_process(_invincible_left > 0.0 or _knockback_left > 0.0)

## Seconds the last hit's knockback still pushes the actor.
func get_knockback_left() -> float:
	return _knockback_left

func _physics_process(delta: float) -> void:
	_invincible_left = maxf(_invincible_left - delta, 0.0)
	if _knockback_left > 0.0:
		var push := _knockback * (_knockback_left / KNOCKBACK_SECONDS)
		_knockback_left = maxf(_knockback_left - delta, 0.0)
		var body := get_parent() as CharacterBody2D
		if body != null:
			body.move_and_collide(push * delta)
	var laid := _afflictions.size()
	_afflictions.advance(delta, _on_tick)
	if _afflictions.size() < laid:
		afflictions_changed.emit()
	_check_speed()
	if _invincible_left <= 0.0 and _knockback_left <= 0.0 and _afflictions.is_empty():
		set_physics_process(false)

# An affliction's tick takes health, flashing the actor in its colour, while
# it may (a tick may have defeated the actor and cured it of the rest).
func _on_tick(affliction: AfflictionData, tick: Damage) -> void:
	if can_ail():
		_flash_actor(affliction.color)
		ailed.emit(tick)

func _check_speed() -> void:
	var speed_scale := _afflictions.get_speed_scale()
	if speed_scale != _speed_scale:
		_speed_scale = speed_scale
		slowed.emit(speed_scale)

# Flashes the actor `color`, or `flash_color` with none.
func _flash_actor(color: Variant = null) -> void:
	var actor := get_parent() as CanvasItem
	if actor == null:
		return
	if _flash != null and _flash.is_valid():
		_flash.kill()
	else:
		_rest_modulate = actor.modulate
	var flash: Color = flash_color if color == null else color
	actor.modulate = _rest_modulate.lerp(flash, GENTLE_FLASH) if GameSettings.reduced_motion else flash
	_flash = create_tween()
	_flash.tween_property(actor, "modulate", _rest_modulate, flash_seconds)
