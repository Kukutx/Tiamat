class_name PotionDrinker
extends Node

## The player's quick drink, a child of the player: on `action` it drinks the
## first item the inventory holds that lifts an affliction on the player
## (`PlayerHurtbox.would_cure()`, an antidote while poisoned), else the first
## that restores health (`CombatSettings.health_vital_id`), so the player heals
## in a fight without a menu. Nothing while the controls are held. A game
## lists the module's control (`controls/drink_potion.tres`) among its own.

## The input action that drinks.
@export var action: StringName = &"drink_potion"

func _unhandled_input(event: InputEvent) -> void:
	if not InputLock.is_player_press(event, action):
		return
	drink()
	get_viewport().set_input_as_handled()

## What `drink()` drinks now: the first item the inventory holds that lifts an
## affliction on the player, else the first that restores health; null when it
## holds neither.
static func find_potion() -> ItemData:
	var healing: ItemData = null
	for entry: Dictionary in InventoryState.get_entries():
		var item := ItemData.find(StringName(String(entry["id"])))
		if item == null:
			continue
		if PlayerHurtbox.would_cure(item):
			return item
		if healing == null and int(item.restores.get(CombatSettings.current().health_vital_id, 0)) > 0:
			healing = item
	return healing

## Drinks `find_potion()`. False, with a toast, when the inventory holds none,
## or when the player needs none (`InventoryStore.consume()`).
func drink() -> bool:
	var potion := find_potion()
	if potion == null:
		GameEvents.toast("No potion at hand")
		return false
	return InventoryState.consume(potion)
