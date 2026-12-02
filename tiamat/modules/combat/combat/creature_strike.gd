class_name CreatureStrike
extends RefCounted

## How a creature (`HostileCreature`) strikes the player: within its kind's
## `EnemyData.attack_range` where it sees them, no wall of its `sight_mask`
## between them (`CreaturePursuit.sees_from()`), so no blow or shot is spent
## on a wall, or once its body touches theirs (`TOUCH_REACH`),
## a blow to their hurtbox (`Hurtbox`) for its `contact_damage` that pushes
## them back its `knockback`, or with a `shot_speed` a shot at where they
## stand (`Projectile`) as large, as streaked and as drawn as its kind says,
## or a fan of them (`EnemyData.shot_count`).
## Each lays its kind's affliction (`EnemyData.affliction_id`), or its elite
## form's, and hits as hard as its elite form scales it. The next waits its
## `attack_cooldown` (`get_cooldown()`, shorter while it rages), which starts
## with each shot and only with a blow that hurt (the player may still be
## invincible from the last).

## How far beyond its body it feels for the player's, in pixels: a creature
## pushing against the player is in reach, whatever its `attack_range`, which
## may be shorter than its body and theirs (a slime the player stands beside).
const TOUCH_REACH := 1.0

## How long until it may strike again, in seconds.
var cooldown_left := 0.0

var _creature: HostileCreature

func _init(creature: HostileCreature) -> void:
	_creature = creature

## Counts its cooldown down by `delta` seconds.
func advance(delta: float) -> void:
	cooldown_left = maxf(cooldown_left - delta, 0.0)

## How long it waits between strikes, in seconds: its kind's
## `attack_cooldown`, its rage's share of it (`CreatureRage`).
func get_cooldown() -> float:
	return _creature.data.attack_cooldown * _creature.rage.get_cooldown_scale()

## Whether it may strike now: its cooldown is over and the player stands
## (`PlayerHurtbox.is_standing()`).
func is_ready() -> bool:
	return cooldown_left <= 0.0 and PlayerHurtbox.is_standing()

## Whether `player`, `offset` from it, is within its `attack_range` where it
## sees them, or touches its body, however large theirs: stopped (winding up,
## or walking into them), one step of `TOUCH_REACH` toward them meets them;
## moving, this frame's step slid along them.
func reaches(player: Node2D, offset: Vector2) -> bool:
	if offset.length() <= _creature.data.attack_range and CreaturePursuit.sees_from(_creature, player.global_position):
		return true
	if _creature.velocity.is_zero_approx():
		var contact := KinematicCollision2D.new()
		return _creature.test_move(_creature.global_transform, offset.normalized() * TOUCH_REACH, contact) \
			and contact.get_collider() == player
	for index: int in _creature.get_slide_collision_count():
		if _creature.get_slide_collision(index).get_collider() == player:
			return true
	return false

## Strikes `player`, `offset` from it, or shoots at them, once it `is_ready()`.
func strike(player: Node2D, offset: Vector2) -> void:
	if not is_ready():
		return
	var data := _creature.data
	var elite := _creature.elite
	var power := data.contact_damage * (elite.damage_scale if elite != null else 1.0)
	var hit := Damage.new(roundi(power), data.faction_id, _creature, offset.normalized() * data.knockback)
	hit.affliction_id = elite.affliction_id if elite != null and elite.affliction_id != &"" else data.affliction_id
	if data.shot_speed > 0.0:
		_shoot(player.global_position - _creature.global_position, hit)
		cooldown_left = get_cooldown()
		return
	var target := Hurtbox.of(player)
	if target != null and target.receive(hit):
		cooldown_left = get_cooldown()

# Throws its kind's shots of `hit` at once, a fan of them around `aim` (the
# way to the player), each pushing the player the way it flies.
func _shoot(aim: Vector2, hit: Damage) -> void:
	var data := _creature.data
	var look := load(data.shot_scene_path) as PackedScene if not data.shot_scene_path.is_empty() else null
	for turn: float in data.shot_turns():
		var way := aim.rotated(turn)
		var shot_hit := Damage.new(hit.amount, hit.faction, _creature, way.normalized() * data.knockback)
		shot_hit.affliction_id = hit.affliction_id
		var shot := Projectile.fire(_creature, _creature.global_position + way, data.shot_speed, data.attack_range * data.shot_reach, shot_hit, data.shot_color, data.shot_radius)
		shot.trail = data.shot_trail
		if look != null:
			shot.show_look(look)
