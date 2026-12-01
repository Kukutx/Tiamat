class_name ItemsSettings
extends ModuleSettings

## What a game sets for the items module (`GameDefinition.module_settings`):
## what a new game starts with, and how many slots its hotbar has.

## Money a new game starts with (`Wallet`).
@export_range(0, 999999) var start_money := 0
## Items a new game starts with, as item id → amount.
@export var start_items: Dictionary[StringName, int] = {}
## How many slots the hotbar has (`HotbarService`): fewer leave a phone's
## screen more room. The number keys pick the first nine.
@export_range(1, 12, 1) var hotbar_slots := 9
## The hotbar of a new game, slot by slot (item ids; empty for a free slot),
## at most `hotbar_slots` long.
@export var start_hotbar: Array[StringName] = []
## The kinds of item that take a hotbar slot by themselves once the player
## carries one they did not (`HotbarService.take_new_item()`): seeds bought, a
## potion found. Empty, the player binds every slot.
@export var hotbar_kinds: Array[ItemData.Kind] = []

## The running game's items settings.
static func current() -> ItemsSettings:
	return GameDefinition.current().get_settings(ItemsSettings) as ItemsSettings

func find_problems(registry: ContentRegistry) -> PackedStringArray:
	var problems := PackedStringArray()
	for item_id: StringName in start_items:
		if not registry.has_entry(ItemData.KIND, item_id):
			problems.append("start item '%s' is no item" % item_id)
		elif start_items[item_id] <= 0:
			problems.append("start item '%s' has no amount" % item_id)
	for item_id: StringName in start_hotbar:
		if item_id != &"" and not registry.has_entry(ItemData.KIND, item_id):
			problems.append("start hotbar item '%s' is no item" % item_id)
	if hotbar_slots < 1:
		problems.append("the hotbar has no slots")
	elif start_hotbar.size() > hotbar_slots:
		problems.append("the start hotbar fills %d slots of the hotbar's %d" % [start_hotbar.size(), hotbar_slots])
	return problems
