class_name CreatureSave
extends RefCounted

## Where a creature placed with a `persistent_id` (`HostileCreature`) keeps
## its state in the world's (`WorldState`): its health, whether it lies
## defeated and since which day, and the loot it left waiting; and whether one
## lies defeated before its place loads (`is_down()`).

## The `WorldState` key a creature saved under `id` keeps its state at.
static func key_of(id: StringName) -> StringName:
	return StringName("enemy:%s" % String(id))

## Whether the creature of `data` saved under `id` lies defeated, not back yet
## (`EnemyData.respawn_days`): a place tells it before its scene loads, as the
## mine's elevator names the guardians still standing on its stops.
static func is_down(id: StringName, data: EnemyData) -> bool:
	if id == &"" or data == null:
		return false
	var raw: Variant = WorldState.get_value(key_of(id), {})
	if not raw is Dictionary or not bool((raw as Dictionary).get("defeated", false)):
		return false
	var defeated_day := SaveValues.whole_number_or((raw as Dictionary).get("defeated_day", WorldClock.day), WorldClock.day)
	return not is_back(data, defeated_day, WorldClock.day)

## Whether a creature of `data` defeated on `defeated_day` is back by `day`,
## its `EnemyData.respawn_days` later.
static func is_back(data: EnemyData, defeated_day: int, day: int) -> bool:
	return day - defeated_day >= data.respawn_days
