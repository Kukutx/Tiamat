class_name PlatformerModule
extends GameModule

## Wires the platformer module into the core (see `GameModule`): a world seen
## from the side, where the player runs and jumps under gravity
## (`SideViewPlayer`), on the jump control (`JUMP_CONTROL`), over a course of
## checkpoints, pits, moving and crumbling platforms, ladders, springs and
## creatures to stomp (`SideViewCheckpoint`, `RespawnZone`, `MovingPlatform`,
## `CrumblingPlatform`, `SideViewLadder`, `SideViewSpring`,
## `SideViewPatroller`). In a side view the gamepad's lower face button jumps, as players expect, so the module
## moves interacting to the left one (`INTERACT_CONTROL`, the core's interact
## on the same key); a game that lists either action places it elsewhere.

const JUMP_CONTROL := "res://tiamat/modules/platformer/controls/jump.tres"
const INTERACT_CONTROL := "res://tiamat/modules/platformer/controls/interact.tres"

func install() -> void:
	pass

func get_controls() -> Array[ControlAction]:
	var controls: Array[ControlAction] = [load(JUMP_CONTROL) as ControlAction, load(INTERACT_CONTROL) as ControlAction]
	return controls
