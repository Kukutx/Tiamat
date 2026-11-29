class_name VitalsLine
extends HudLine

## The player's vitals on the HUD, each as `Vitals.describe()` reads it
## ("Health 24/30"): the ones `vital_ids` names, in that order, or every vital
## of the game when it names none. A game whose line tells more beside them,
## such as the money, extends it (Ember Depths' stats line).

## The vitals it shows, in this order; none shows every vital of the game.
@export var vital_ids: Array[StringName] = []

func _watch() -> void:
	watch(Vitals.changed)

func _get_parts() -> PackedStringArray:
	if vital_ids.is_empty():
		return Vitals.describe_all()
	var parts := PackedStringArray()
	for vital_id: StringName in vital_ids:
		parts.append(Vitals.describe(vital_id))
	return parts
