class_name CountLine
extends HudLine

## A tally of the world on the HUD: its `title` and the count the world flag
## `count_flag` holds (`WorldState`), out of `total` when the game names one,
## such as the feathers found of a level's six (`Collectible`). With
## `hides_when_empty` it shows from the first one on.

## What the tally counts, shown before the count.
@export var title := ""
## The world flag that holds the count.
@export var count_flag: StringName = &""
## How many there are to find; 0 shows the count alone. When the locations
## hold any `Collectible` of `count_flag`, validation holds them to this
## number (`ContentRegistry`), so a feather added or taken away shows.
@export var total := 0

func _watch() -> void:
	watch(WorldState.changed)

## The tally it shows out of a total, for `ContentRegistry`'s check.
func get_tally_totals() -> Dictionary:
	return {count_flag: total} if count_flag != &"" and total > 0 else {}

func _get_parts() -> PackedStringArray:
	var count := WorldState.get_int(count_flag) if count_flag != &"" else 0
	if count <= 0 and hides_when_empty:
		return PackedStringArray()
	var tally := str(count) if total <= 0 else "%d/%d" % [count, total]
	return PackedStringArray([tally if title.is_empty() else tr(title) + " " + tally])
