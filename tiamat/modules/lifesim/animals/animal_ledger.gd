class_name AnimalLedger
extends Node2D

## The location whose animals the ledger manages; empty: the location it is in.
@export var location_id: StringName
@onready var interactable: Interactable = $Interactable

func _ready() -> void:
	interactable.interacted.connect(_on_interacted)

func _on_interacted(_actor: Node) -> void:
	var menu := MenuLayer.find_or_add(self, AnimalManagementMenu.MENU_ID, AnimalManagementMenu.SCENE_PATH) as AnimalManagementMenu
	if menu == null:
		return
	var managed := location_id
	if managed == &"":
		var location := WorldLocationData.find_current(get_tree())
		managed = location.id if location != null else &""
	menu.open(managed)
