class_name PlatformerModule
extends GameModule

## Wires the platformer module into the core (see `GameModule`): a world seen
## from the side, where the player runs and jumps under gravity
## (`SideViewPlayer`), on the jump control (`JUMP_CONTROL`), over a course of
## checkpoints, pits, moving and crumbling platforms, ladders, springs and
## creatures to stomp (`SideViewCheckpoint`, `RespawnZone`, `MovingPlatform`,
## `CrumblingPlatform`, `SideViewLadder`, `SideViewSpring`,
## `SideViewPatroller`). In a side view the gamepad's lower face button
## jumps, as players expect, so the module moves interacting to the left one
## (`INTERACT_CONTROL`, the core's interact on the same key), whose button on
## a phone shows only while the player stands at something to use, since few
## spots of a level have one; a game that lists either action places it
## elsewhere. The
## player may turn on jump assist in the settings
## (`SideViewPlayer.ASSIST_OPTION`): an extra jump in the air and more
## forgiving timing, for whoever finds the jumps too hard.

const JUMP_CONTROL := "res://tiamat/modules/platformer/controls/jump.tres"
const INTERACT_CONTROL := "res://tiamat/modules/platformer/controls/interact.tres"
const OPTIONS: Array[String] = [
	"res://tiamat/modules/platformer/options/jump_assist.tres",
]

func install() -> void:
	pass

func get_controls() -> Array[ControlAction]:
	var controls: Array[ControlAction] = [load(JUMP_CONTROL) as ControlAction, load(INTERACT_CONTROL) as ControlAction]
	return controls

func get_options() -> Array[GameOption]:
	var options: Array[GameOption] = []
	for path: String in OPTIONS:
		options.append(load(path) as GameOption)
	return options
