class_name CreatureTag
extends RefCounted

## The name and health a creature (`HostileCreature`) shows over it, on its
## `health_label` ("Slime 12/30", "Hulking Slime 45/45" in an elite form).
## It shows while the creature stands, with
## `CombatSettings.tags_while_hunting` only while it hunts the player, so a
## crowd standing by shows none, and never while the HUD shows its health
## instead (`shown_elsewhere`: the boss a `BossLine` follows).

## Whether the HUD shows its health, so it shows none over it.
var shown_elsewhere := false:
	set(value):
		if value != shown_elsewhere:
			shown_elsewhere = value
			refresh()

var _creature: HostileCreature

func _init(creature: HostileCreature) -> void:
	_creature = creature

## Shows the creature's name and health over it as they are now, or hides
## them.
func refresh() -> void:
	var label := _creature.health_label
	if label == null:
		return
	var data := _creature.data
	label.visible = data != null and not _creature.is_defeated and not shown_elsewhere \
		and (_creature.is_hunting() or not CombatSettings.current().tags_while_hunting)
	if data != null:
		label.text = "%s %d/%d" % [_creature.get_display_name(), _creature.health.current, _creature.health.maximum]
