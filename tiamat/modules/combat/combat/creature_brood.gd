class_name CreatureBrood
extends RefCounted

## The creatures one breaks into where it falls (`EnemyData.split_into_id`, as
## many as its `split_count`): a slime king's brood, and those one calls to its
## side (`CreatureSummons`, `spawn()`). They stand in a ring round
## where it fell, of its scene, and go after the player at once, however far,
## for `PURSUIT_SECONDS` or their kind's longer `provoked_seconds`
## (`HostileCreature.provoke()`), even a kind no hit provokes. They are the place's while the player stays:
## not saved, and once defeated they do not come back
## (`HostileCreature.is_brood`).

## How long a brood goes after the player however far, at least.
const PURSUIT_SECONDS := 5.0
## The scene of a brood whose parent came from none.
const SCENE_PATH := "res://tiamat/modules/combat/combat/hostile_creature.tscn"

## Hatches `creature`'s brood beside it in the world; the brood, empty for a
## kind that breaks into none or a creature out of the world.
static func hatch(creature: HostileCreature) -> Array[HostileCreature]:
	var data := creature.data
	if data == null or data.split_into_id == &"":
		var none: Array[HostileCreature] = []
		return none
	return spawn(creature, EnemyData.find(data.split_into_id), data.split_count, "Brood", data.collision_size.length() * 0.5)

## Makes `count` of `kind` in a ring `spread` pixels round `creature`, of its
## scene, beside it in the world, named after it with `label`, going after the
## player at once and not saved (`HostileCreature.is_brood`), with its spoils
## or none as it has (`HostileCreature.spoils`); them, empty for no kind or a
## creature out of the world.
static func spawn(creature: HostileCreature, kind: EnemyData, count: int, label: String, spread: float) -> Array[HostileCreature]:
	var made: Array[HostileCreature] = []
	var parent := creature.get_parent()
	if kind == null or parent == null:
		return made
	var scene := load(SCENE_PATH if creature.scene_file_path.is_empty() else creature.scene_file_path) as PackedScene
	for index in count:
		var young := scene.instantiate() as HostileCreature
		young.data = kind
		young.persistent_id = &""
		young.is_brood = true
		# The brood of one that drops nothing drops nothing either.
		young.spoils = creature.spoils
		young.name = "%s%s%d" % [creature.name, label, index + 1]
		young.position = creature.position + Vector2.RIGHT.rotated(TAU * index / count) * spread
		parent.add_child(young, true)
		young.provoke(maxf(kind.provoked_seconds, PURSUIT_SECONDS))
		made.append(young)
	return made
