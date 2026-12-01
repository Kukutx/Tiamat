class_name TacticsSettings
extends ModuleSettings

## What a game sets for its grid battles (`GameDefinition.module_settings`).

## Whether time goes on while the player picks a unit's commands (active
## time: the foes keep acting) or stands still until they are given (wait).
@export var time_flows_while_choosing := false
## How fast battle time passes, against real time.
@export_range(0.25, 4.0, 0.05) var battle_speed := 1.0
## How far toward its next turn, of a full gauge's 100, a unit's gauge starts
## for each of its move and its action it skipped: a unit that waits comes
## back sooner. Below half a gauge, so a unit that skips both still waits.
@export_range(0.0, 49.0, 1.0) var skip_bonus := AtbBattle.SKIP_BONUS

## The running game's grid battle settings.
static func current() -> TacticsSettings:
	return GameDefinition.current().get_settings(TacticsSettings) as TacticsSettings

func find_problems(_registry: ContentRegistry) -> PackedStringArray:
	var problems := PackedStringArray()
	if battle_speed <= 0.0:
		problems.append("battle speed %s is not above 0" % battle_speed)
	if skip_bonus < 0.0 or skip_bonus * 2.0 >= AtbBattle.GAUGE_FULL:
		problems.append("a skipped move or action starts the gauge %s of %s toward the next turn, but both must stay below a full one" % [skip_bonus, AtbBattle.GAUGE_FULL])
	return problems
