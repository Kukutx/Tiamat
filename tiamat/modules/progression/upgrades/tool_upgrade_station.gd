class_name ToolUpgradeStation
extends Node2D

@onready var interactable: Interactable = $Interactable

func _ready() -> void:
	interactable.interacted.connect(_on_interacted)

func _on_interacted(_actor: Node) -> void:
	var menu := MenuLayer.find_or_add(self, ToolUpgradeMenu.MENU_ID, ToolUpgradeMenu.SCENE_PATH) as ToolUpgradeMenu
	if menu != null:
		menu.open()
