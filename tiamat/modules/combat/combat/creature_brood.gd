class_name CreatureBrood
extends RefCounted

## The creatures one breaks into where it falls (`EnemyData.split_into_id`, as
## many as its `split_count`): a slime king's brood. They stand in a ring round
## where it fell, of its scene, and go after the player at once
## (`HostileCreature.provoke()`). They are the place's while the player stays:
## not saved, and once defeated they do not come back
## (`HostileCreature.is_brood`).

## The scene of a brood whose parent came from none.
const SCENE_PATH := "res://tiamat/modules/combat/combat/hostile_creature.tscn"

## Hatches `creature`'s brood beside it in the world; the brood, empty for a
## kind that breaks into none or a creature out of the world.
static func hatch(creature: HostileCreature) -> Array[HostileCreature]:
	var brood: Array[HostileCreature] = []
	var parent := creature.get_parent()
	var data := creature.data
	if data == null or data.split_into_id == &"" or parent == null:
		return brood
	var kind := EnemyData.find(data.split_into_id)
	if kind == null:
		return brood
	var scene := load(SCENE_PATH if creature.scene_file_path.is_empty() else creature.scene_file_path) as PackedScene
	var spread := data.collision_size.length() * 0.5
	for index in data.split_count:
		var young := scene.instantiate() as HostileCreature
		young.data = kind
		young.persistent_id = &""
		young.is_brood = true
		young.name = "%sBrood%d" % [creature.name, index + 1]
		young.position = creature.position + Vector2.RIGHT.rotated(TAU * index / data.split_count) * spread
		parent.add_child(young, true)
		young.provoke()
		brood.append(young)
	return brood
