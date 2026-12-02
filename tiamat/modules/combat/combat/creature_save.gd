class_name CreatureSave
extends RefCounted

## Where a creature placed with a `persistent_id` (`HostileCreature`) keeps
## its state in the world's (`WorldState`): its health, whether it lies
## defeated and since which day, and the loot it left waiting (`get_data()`,
## `load_data()`); and whether one lies defeated before its place loads
## (`is_down()`).

var _creature: HostileCreature

func _init(creature: HostileCreature) -> void:
	_creature = creature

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
	var defeated: Variant = (raw as Dictionary).get("defeated") if raw is Dictionary else false
	if not (defeated is bool and defeated):
		return false
	var defeated_day := SaveValues.whole_number_or((raw as Dictionary).get("defeated_day", WorldClock.day), WorldClock.day)
	return not is_back(data, defeated_day, WorldClock.day)

## Whether a creature of `data` defeated on `defeated_day` is back by `day`,
## its `EnemyData.respawn_days` later.
static func is_back(data: EnemyData, defeated_day: int, day: int) -> bool:
	return day - defeated_day >= data.respawn_days

## The state it saves: its health, whether it lies defeated and since which
## day, and how much of its drop waits where it fell.
func get_data() -> Dictionary:
	return {
		"health": _creature.health.current,
		"defeated": _creature.is_defeated,
		"defeated_day": _creature.defeated_day,
		"pending_drop_quantity": _creature.drop.quantity,
	}

## Takes up `state` as saved, within bounds: its health up to its full, a
## defeat no later than today (at no health), and full health when it stands
## with none. Its health set anew, it is not cornered (`CreatureFlight`).
func load_data(state: Dictionary) -> void:
	var creature := _creature
	var max_health := creature.get_max_health()
	var current_day := maxi(WorldClock.day, 1)
	creature.health.reset(max_health)
	creature.health.current = clampi(SaveValues.whole_number_or(state.get("health", max_health), max_health), 0, max_health)
	var raw_defeated: Variant = state.get("defeated", false)
	creature.is_defeated = raw_defeated is bool and bool(raw_defeated)
	if creature.is_defeated:
		creature.defeated_day = clampi(SaveValues.whole_number_or(state.get("defeated_day", current_day), current_day), 1, current_day)
		creature.health.current = 0
	else:
		creature.defeated_day = 0
		if creature.health.is_depleted():
			creature.health.reset(max_health)
	creature.drop.load_count(state.get("pending_drop_quantity", 0))
	creature.flight.calm()

## Keeps its state in the world's, when it has a `persistent_id`.
func persist() -> void:
	if _creature.persistent_id != &"":
		WorldState.set_value(key_of(_creature.persistent_id), get_data())

## The state it kept in the world's: empty when it kept none or has no
## `persistent_id`.
func read() -> Dictionary:
	if _creature.persistent_id == &"":
		return {}
	var raw: Variant = WorldState.get_value(key_of(_creature.persistent_id), {})
	return raw if raw is Dictionary else {}

## The world state it keeps: none without a `persistent_id`.
func get_keys() -> PackedStringArray:
	return PackedStringArray([String(key_of(_creature.persistent_id))]) if _creature.persistent_id != &"" else PackedStringArray()
