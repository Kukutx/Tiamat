class_name CreaturePursuit
extends RefCounted

## When a creature (`HostileCreature`) goes after the player: within its
## kind's `EnemyData.chase_radius` where it sees them (`sees()`) and, chasing
## them, for its `lose_sight_seconds` after it lost sight of them there; or
## however far for its `provoked_seconds` once provoked (`provoke()`): by a hit
## from the player's side, or by the cry of one of its side hurt within that
## one's `call_radius` (`call_pack()`).

var _creature: HostileCreature
# How long it still goes after the player however far.
var _left := 0.0
# How long since it last saw the player within its chase radius.
var _unseen := INF

func _init(creature: HostileCreature) -> void:
	_creature = creature

## Counts the time it is provoked down by `delta` seconds.
func advance(delta: float) -> void:
	_left = maxf(_left - delta, 0.0)
	_unseen += delta

## Whether it goes after `player`: within its `chase_radius` where it sees
## them, or a while after it lost sight of them there as it hunts them, or
## however far while provoked.
func goes_after(player: Node2D) -> bool:
	if player == null:
		return false
	if _left > 0.0:
		return true
	if _creature.global_position.distance_to(player.global_position) > _creature.data.chase_radius:
		_unseen = INF
		return false
	if sees(player):
		_unseen = 0.0
		return true
	return _creature.is_hunting() and _unseen < _creature.data.lose_sight_seconds

## Whether it sees `player`: no body of its kind's `EnemyData.sight_mask`
## stands between them.
func sees(player: Node2D) -> bool:
	var mask := _creature.data.sight_mask
	return mask == 0 or not Projectile.wall_between(_creature.get_world_2d().direct_space_state, _creature.global_position, player.global_position, mask)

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
