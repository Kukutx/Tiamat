class_name DeferredRewardSnapshot
extends RefCounted

## A reward promised now and granted later (quests, mail, projects, milestones):
## `{"items": {item_id: quantity}, "money": int}`. Freezing it when it is promised
## keeps what the player receives stable while content changes before the claim.

static func capture(item_quantities: Dictionary, money: int = 0) -> Dictionary:
	var items: Dictionary = {}
	for raw_id: Variant in item_quantities.keys():
		var item_id := String(raw_id)
		var quantity := SaveValues.count(item_quantities[raw_id])
		if item_id.is_empty() or quantity <= 0:
			continue
		items[item_id] = quantity
	return {
		"items": items,
		"money": maxi(money, 0),
	}

## The stored snapshot when it is well formed, otherwise a new capture of
## `items` and `money`.
static func ensure(snapshot: Variant, items: Dictionary, money: int = 0) -> Dictionary:
	if snapshot is Dictionary:
		var existing: Dictionary = snapshot
		var raw_items: Variant = existing.get("items", {})
		if raw_items is Dictionary and existing.has("money"):
			return capture(raw_items as Dictionary, SaveValues.count(existing["money"]))
	return capture(items, money)

## Adds the snapshot's items to the inventory, all or none, as it takes
## `taken` (item id -> count) in the same step (`apply_transaction_atomic()`).
## Items that are no longer content are skipped.
static func grant_items(snapshot: Dictionary, taken := {}) -> bool:
	var raw_items: Variant = snapshot.get("items", {})
	if not raw_items is Dictionary:
		return false
	var items: Dictionary = {}
	for raw_id: Variant in (raw_items as Dictionary).keys():
		if ItemData.find(StringName(String(raw_id))) != null:
			items[raw_id] = SaveValues.count((raw_items as Dictionary)[raw_id])
	return InventoryState.apply_transaction_atomic(taken, items)

static func get_money(snapshot: Dictionary) -> int:
	return SaveValues.count(snapshot.get("money", 0))
