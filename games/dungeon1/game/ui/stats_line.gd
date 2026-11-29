class_name DelverStatsLine
extends VitalsLine

## What the delver has: their vitals (`VitalsLine`), their money and their
## combat level.

func _watch() -> void:
	super._watch()
	watch(Wallet.money_changed)
	watch(Skills.skill_xp_changed)

func _get_parts() -> PackedStringArray:
	var parts := super._get_parts()
	parts.append(Wallet.describe())
	parts.append(tr("Combat Lv %d") % Skills.get_level(&"combat"))
	return parts
