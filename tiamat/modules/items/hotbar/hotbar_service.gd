class_name HotbarService
extends Node

## The player's quick-select slots: which item id sits in each slot and which
## slot is selected. Slots hold item ids, not items; the inventory owns the items.
## An item the player newly carries of a kind the game names
## (`ItemsSettings.hotbar_kinds`) takes a slot by itself (`take_new_item()`).

signal changed
signal selected_slot_changed(index: int, item_id: StringName)

## What stands between two slots in the hotbar's line (`get_text()`).
const PART_SEPARATOR := "  "

var slots: Array[StringName] = default_slots()
var selected_slot := 0

## How many slots the hotbar has (`ItemsSettings.hotbar_slots`).
static func slot_count() -> int:
	return maxi(ItemsSettings.current().hotbar_slots, 1)

## The game's starting hotbar (`ItemsSettings.start_hotbar`), padded or cut
## to `slot_count()` slots.
static func default_slots() -> Array[StringName]:
	var result: Array[StringName] = ItemsSettings.current().start_hotbar.duplicate()
	result.resize(slot_count())
	return result

func select_slot(index: int) -> void:
	if slots.is_empty():
		selected_slot = 0
		return
	var next := clampi(index, 0, slots.size() - 1)
	if next == selected_slot:
		return
	selected_slot = next
	selected_slot_changed.emit(selected_slot, get_selected_item_id())

func cycle_slot(direction: int) -> void:
	if slots.is_empty() or direction == 0:
		return
	selected_slot = posmod(selected_slot + direction, slots.size())
	selected_slot_changed.emit(selected_slot, get_selected_item_id())

func set_slot_item(index: int, item_id: StringName) -> bool:
	if index < 0 or index >= slots.size():
		return false
	if slots[index] == item_id:
		return true
	slots[index] = item_id
	changed.emit()
	if index == selected_slot:
		selected_slot_changed.emit(selected_slot, get_selected_item_id())
	return true

## Puts `item_id` in the first free slot unless a slot already holds it, else
## in the first slot, but the one in hand, of an item the player no longer
## carries; returns the slot, or -1 when every slot holds what they carry.
func ensure_item(item_id: StringName, select := false) -> int:
	if item_id == &"":
		return -1
	var existing := slots.find(item_id)
	if existing >= 0:
		if select:
			select_slot(existing)
		return existing
	var empty := slots.find(&"")
	if empty < 0:
		empty = _first_slot_run_out()
	if empty < 0:
		return -1
	set_slot_item(empty, item_id)
	if select:
		select_slot(empty)
	return empty

## Gives `item_id` a slot (`ensure_item()`) when the player has just come to
## carry it (`quantity` is all they hold) and it is of a kind the game names
## (`ItemsSettings.hotbar_kinds`); not while a game is set up or loads. The
## items module calls it on each `InventoryState.item_added`.
func take_new_item(item_id: StringName, quantity: int) -> void:
	if GameSession.is_changing() or InventoryState.get_quantity(item_id) > quantity:
		return
	var settings := ItemsSettings.current()
	var item := ItemData.find(item_id)
	if settings != null and item != null and settings.hotbar_kinds.has(item.kind):
		ensure_item(item_id)

# The first slot, but the selected one, whose item the player no longer
# carries, or -1.
func _first_slot_run_out() -> int:
	for index: int in slots.size():
		if index != selected_slot and slots[index] != &"" and InventoryState.get_quantity(slots[index]) <= 0:
			return index
	return -1

func get_selected_item_id() -> StringName:
	if selected_slot < 0 or selected_slot >= slots.size():
		return &""
	return slots[selected_slot]

func get_selected_item() -> ItemData:
	return ItemData.find(get_selected_item_id())

## The hotbar as one line of text: `get_slot_parts()` joined by
## `PART_SEPARATOR`.
func get_text() -> String:
	var texts := PackedStringArray()
	for part: Dictionary in get_slot_parts():
		texts.append(String(part["text"]))
	return PART_SEPARATOR.join(texts)

## The slots that hold an item, in order, each as {"slot": its index, "text":
## how the hotbar's line names it}: its number, its item, how many the
## inventory holds of what is not a tool, after a ">" for the slot in hand
## (">1:Hoe", " 5:Parsnip Seeds x12"). A line that knows where each part
## sits lets the player tap a slot (`HotbarLine.get_slot_at()`).
func get_slot_parts() -> Array[Dictionary]:
	var parts: Array[Dictionary] = []
	for index in slots.size():
		var item_id := slots[index]
		if item_id == &"":
			continue
		var item := ItemData.find(item_id)
		var label := tr(item.display_name) if item != null else String(item_id)
		var quantity := InventoryState.get_quantity(item_id)
		if item != null and item.kind != ItemData.Kind.TOOL:
			label += " x%d" % quantity
		var prefix := ">" if index == selected_slot else " "
		parts.append({"slot": index, "text": "%s%d:%s" % [prefix, index + 1, label]})
	return parts

func reset_new_game() -> void:
	selected_slot = 0
	slots = default_slots()
	_emit_all()

func to_save_data() -> Dictionary:
	var slot_strings: Array[String] = []
	for item_id: StringName in slots:
		slot_strings.append(String(item_id))
	return {"slots": slot_strings, "selected_slot": selected_slot}

func load_save_data(data: Dictionary) -> void:
	var loaded: Variant = data.get("slots", default_slots())
	slots.clear()
	if loaded is Array:
		for raw: Variant in loaded:
			var item_id := StringName(String(raw))
			# A binding to an item that is not current content would leave the slot
			# silently unusable.
			if item_id != &"" and ItemData.find(item_id) == null:
				item_id = &""
			slots.append(item_id)
	if slots.is_empty():
		slots = default_slots()
	# A save from a hotbar of another size: the slots it has, the first ones.
	var count := slot_count()
	if slots.size() > count:
		slots.resize(count)
	while slots.size() < count:
		slots.append(&"")
	selected_slot = clampi(SaveValues.whole_number_or(data.get("selected_slot", 0), 0), 0, maxi(slots.size() - 1, 0))
	_emit_all()

func _emit_all() -> void:
	changed.emit()
	selected_slot_changed.emit(selected_slot, get_selected_item_id())
