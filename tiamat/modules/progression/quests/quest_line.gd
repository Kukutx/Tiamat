class_name QuestLine
extends HudLine

## A line of the HUD with the quest the player is on and how far its first
## open objective has come (`QuestManager.get_active_summary()`): "Meet Wren
## 0/1", or the open one of several by its description, "Pick two wildflowers
## 1/2". It hides while no quest is under way.

func _init() -> void:
	hides_when_empty = true

func _watch() -> void:
	watch(QuestState.quest_started)
	watch(QuestState.quest_progressed)
	watch(QuestState.quest_completed)

func _get_parts() -> PackedStringArray:
	if not QuestState.has_active_quest():
		return PackedStringArray()
	return PackedStringArray([QuestState.get_active_summary()])
