class_name ShopStand
extends Node2D

## A stand that opens `shop`; each placed stand names the game's shop. Its
## sign shows the shop's name unless the placed stand sets a shorter one. It
## opens the game's `ShopMenu`, or one of its own where the game holds none
## (`MenuLayer.find_or_add()`).
@export var shop: ShopData
@onready var interactable: Interactable = $Interactable
@onready var label: Label = $Label

func _ready() -> void:
	interactable.interacted.connect(_on_interacted)
	if shop != null:
		if label.text.is_empty():
			label.text = shop.display_name
		interactable.set_prompt("Shop: %s", [shop.display_name])

func _on_interacted(_actor: Node) -> void:
	var menu := MenuLayer.find_or_add(self, ShopMenu.MENU_ID, ShopMenu.SCENE_PATH) as ShopMenu
	if menu != null:
		menu.open(shop)

func find_scene_problems(registry: ContentRegistry, _location: WorldLocationData) -> PackedStringArray:
	if shop == null or shop.id == &"" or registry.get_entry(ShopData.KIND, shop.id) != shop:
		return PackedStringArray(["shop stand '%s' references an unregistered shop" % name])
	return PackedStringArray()
