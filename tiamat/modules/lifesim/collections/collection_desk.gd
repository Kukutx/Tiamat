class_name CollectionDesk
extends Node2D

## Somewhere in the world where the player claims the collection milestones
## that are ready (`CollectionMilestoneService`): it lists each with the
## reward it pays (`CollectionMilestoneService.describe_reward()`) for the
## player to claim one (`ChoiceMenu`), and tells the collection log
## (`CollectionService.describe_log()`) while none is ready. With the
## `Interactable` child the desk needs; a game draws the desk itself, as
## children of its instance of `collection_desk.tscn` (the farm starter's
## harvest log across the path from the field).

## The heading of the list of milestones ready; empty: "Claim a Reward".
@export var title := ""

@onready var interactable: Interactable = $Interactable

func _ready() -> void:
	interactable.interacted.connect(_on_interacted)

## The milestones ready to claim, in the order of their ids.
static func get_ready() -> Array[CollectionMilestoneData]:
	var ready: Array[CollectionMilestoneData] = []
	for milestone: CollectionMilestoneData in CollectionMilestones.get_all_milestones():
		if CollectionMilestones.is_ready(milestone.id):
			ready.append(milestone)
	return ready

## Lists the milestones ready and claims the one the player picks, or tells
## the collection log while none is ready; gives the milestone claimed, or
## &"" when the player claimed none (or its reward did not fit).
func choose() -> StringName:
	var ready := get_ready()
	if ready.is_empty():
		var lines := CollectionState.describe_log()
		if lines.is_empty():
			lines.append(TranslationServer.translate("Nothing collected yet"))
		await ChoiceMenu.tell(self, "Collections", lines).picked
		return &""
	var choices: Array[ChoiceMenu.Choice] = []
	for milestone: CollectionMilestoneData in ready:
		choices.append(ChoiceMenu.Choice.new(milestone.id, TranslationServer.translate(milestone.display_name),
			CollectionMilestones.describe_reward(milestone.id)))
	var heading := title if not title.is_empty() else String(TranslationServer.translate("Claim a Reward"))
	var picked: StringName = await ChoiceMenu.ask(self, choices, heading)
	if picked == &"" or not CollectionMilestones.claim(picked):
		return &""
	return picked

func _on_interacted(_actor: Node) -> void:
	choose()
