class_name MineLadder
extends Node2D

@onready var interactable: Interactable = $Interactable
@onready var label: Label = $Label

## The mine the ladder is in; its MineFloorController sets it.
var mine: MineFloorController
var unlocked := false

func _ready() -> void:
	interactable.interacted.connect(_on_interacted)
	set_unlocked(false)

func set_unlocked(value: bool) -> void:
	var bottom := MineState.is_on_bottom_floor()
	unlocked = value and not bottom
	if interactable == null or label == null:
		return
	var next_floor := mini(MineState.get_current_floor() + 1, MineState.get_bottom_floor())
	interactable.enabled = unlocked
	if unlocked:
		interactable.set_prompt("Descend to Floor %d", [next_floor])
	elif bottom:
		interactable.set_prompt("Deepest floor reached")
	else:
		interactable.set_prompt("Clear the floor first")
	label.text = tr("Ladder ↓ F%d") % next_floor if unlocked else (tr("Ladder · bottom") if bottom else tr("Ladder locked"))
	modulate.a = 1.0 if unlocked else 0.55

func _on_interacted(_actor: Node) -> void:
	if not unlocked:
		return
	var next_floor := mini(MineState.get_current_floor() + 1, MineState.get_bottom_floor())
	if mine == null or not mine.travel_to_floor(next_floor):
		GameEvents.toast("Could not descend right now")
		return
	GameEvents.toastf("Descending to Mine Floor %d", [next_floor])
