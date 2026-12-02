class_name CreaturePursuit
extends RefCounted

## When a creature (`HostileCreature`) goes after the player: within its
## kind's `EnemyData.chase_radius` where it sees them (`sees()`) and, chasing
## them, for its `lose_sight_seconds` after it lost sight of them there; or
## however far for its `provoked_seconds` once provoked (`provoke()`): by a hit
## from the player's side, or by the cry of one of its side hurt within that
## one's `call_radius` (`call_pack()`). Out of sight it makes for where it
## last saw them (`heading()`), round the corner they went round, however near
## they stand (`in_sight()`).

var _creature: HostileCreature
# How long it still goes after the player however far.
var _left := 0.0
# How long since it last saw the player within its chase radius, and where.
var _unseen := INF
var _last_seen := Vector2.ZERO

func _init(creature: HostileCreature) -> void:
	_creature = creature

## Counts the time it is provoked, and the time since it last saw the
## player, on by `delta` seconds, and watches for `player`: every frame,
## whatever it does (provoked, winding up, charging), so its while after
## losing sight of them counts from when it did.
func advance(delta: float, player: Node2D) -> void:
	_left = maxf(_left - delta, 0.0)
	_unseen += delta
	if not _is_near(player):
		_unseen = INF
	elif sees(player):
		_unseen = 0.0
		_last_seen = player.global_position

## Whether it goes after `player`: within its `chase_radius` where it sees
## them, or a while after it lost sight of them there as it hunts them, or
## however far while provoked.
func goes_after(player: Node2D) -> bool:
	if player == null:
		return false
	if _left > 0.0:
		return true
	return _is_near(player) and (_unseen == 0.0 or (_creature.is_hunting() and _unseen < _creature.data.lose_sight_seconds))

## Where it heads for `player`: where they stand while it sees them, or while
## provoked, as it knows; where it last saw them while it looks for them.
func heading(player: Node2D) -> Vector2:
	return player.global_position if _unseen == 0.0 or _left > 0.0 or is_inf(_unseen) else _last_seen

## Whether it sees `player` now: as it looked for them this frame
## (`advance()`) within its chase radius, with a look of its own beyond it.
func in_sight(player: Node2D) -> bool:
	if _is_near(player):
		return _unseen == 0.0
	return player != null and sees(player)

func _is_near(player: Node2D) -> bool:
	return player != null and _creature.global_position.distance_to(player.global_position) <= _creature.data.chase_radius

## Whether it sees `player`: no body of its kind's `EnemyData.sight_mask`
## stands between them.
func sees(player: Node2D) -> bool:
	return sees_from(_creature, player.global_position)

## Whether `creature` sees what stands `at`: no body of its kind's
## `EnemyData.sight_mask` stands between them (its strikes and shots ask too,
## `CreatureStrike`).
static func sees_from(creature: HostileCreature, at: Vector2) -> bool:
	var mask := creature.data.sight_mask
	return mask == 0 or not Projectile.wall_between(creature.get_world_2d().direct_space_state, creature.global_position, at, mask)

## Has it go after the player however far for its kind's `provoked_seconds`,
## or for `seconds` when given; a defeated creature is not provoked.
func provoke(seconds := -1.0) -> void:
	if not _creature.is_defeated and _creature.data != null:
		_left = maxf(_left, seconds if seconds >= 0.0 else _creature.data.provoked_seconds)

## Has it give up being provoked (as it falls).
func calm() -> void:
	_left = 0.0

## Its cry (`EnemyData.call_radius`): the creatures of its side within it go
## after the player too, each for its own `provoked_seconds`.
func call_pack() -> void:
	var data := _creature.data
	if data == null or data.call_radius <= 0.0:
		return
	for node: Node in _creature.get_tree().get_nodes_in_group(HostileCreature.GROUP):
		var other := node as HostileCreature
		if other != null and other != _creature and other.data != null \
				and not FactionData.are_hostile(data.faction_id, other.data.faction_id) \
				and _creature.global_position.distance_to(other.global_position) <= data.call_radius:
			other.provoke()
