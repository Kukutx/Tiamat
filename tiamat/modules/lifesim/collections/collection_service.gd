class_name CollectionService
extends Node

## The player's collection log: how many of each item they have harvested,
## caught, mined, collected from animals, processed, foraged and shipped, one
## category each (`CATEGORIES`), and how many items each category holds in the
## game's content. It counts them by itself from the modules' events
## (`LifesimEvents`, `ItemsEvents`, `ShippingState`).
##
## The counts live in `WorldState` (`collection:records`), so they are saved
## with the world and a new game starts empty. `item_discovered` fires the first
## time an item is counted in a category, which `CollectionMilestones` follows.

signal collection_changed(category: StringName, item_id: StringName, count: int)
## Emitted when an item is recorded in a category for the first time.
signal item_discovered(category: StringName, item_id: StringName)

const STATE_KEY := &"collection:records"
const CROPS := &"crops"
const FISH := &"fish"
const MINERALS := &"minerals"
const ANIMAL_PRODUCTS := &"animal_products"
const PROCESSED := &"processed"
const FORAGE := &"forage"
const SHIPPED := &"shipped"
const CATEGORIES: Array[StringName] = [CROPS, FISH, MINERALS, ANIMAL_PRODUCTS, PROCESSED, FORAGE, SHIPPED]

# category -> its item ids, for the content of `_total_ids_revision`.
var _total_ids: Dictionary = {}
var _total_ids_revision := -1

func _ready() -> void:
	LifesimEvents.crop_harvested.connect(_on_crop_harvested)
	LifesimEvents.fish_caught.connect(_on_fish_caught)
	LifesimEvents.resource_mined.connect(_on_resource_mined)
	LifesimEvents.animal_product_collected.connect(_on_animal_product_collected)
	LifesimEvents.item_processed.connect(_on_item_processed)
	ItemsEvents.item_foraged.connect(_on_item_foraged)
	ShippingState.item_shipped.connect(_on_item_shipped)

func record(category: StringName, item_id: StringName, quantity: int = 1) -> int:
	if category == &"" or item_id == &"" or quantity <= 0:
		return get_count(category, item_id)
	# Only the category that changes is copied; the others are shared with the
	# records WorldState held, which nothing changes in place.
	var records := _records().duplicate()
	var category_key := String(category)
	var raw_category: Variant = records.get(category_key, {})
	var category_data: Dictionary = (raw_category as Dictionary).duplicate() if raw_category is Dictionary else {}
	var previous := _count_of(category_data, item_id)
	var next := previous + quantity
	category_data[String(item_id)] = next
	records[category_key] = category_data
	WorldState.set_value(STATE_KEY, records)
	collection_changed.emit(category, item_id, next)
	if previous == 0:
		item_discovered.emit(category, item_id)
	return next

func get_count(category: StringName, item_id: StringName) -> int:
	var category_data: Variant = _records().get(String(category), {})
	return _count_of(category_data, item_id) if category_data is Dictionary else 0

func is_discovered(category: StringName, item_id: StringName) -> bool:
	return get_count(category, item_id) > 0

func get_discovered_count(category: StringName) -> int:
	var category_data: Variant = _records().get(String(category), {})
	if not category_data is Dictionary:
		return 0
	var count := 0
	for item_id: StringName in _get_total_ids(category):
		if _count_of(category_data, item_id) > 0:
			count += 1
	return count

## The ids of the items `category` holds in the running game's content, sorted.
func get_total_ids(category: StringName) -> Array[StringName]:
	return _get_total_ids(category).duplicate()

## How many items `category` holds in the running game's content.
func get_total_count(category: StringName) -> int:
	return _get_total_ids(category).size()

# The cached ids of `category`; callers do not change them.
func _get_total_ids(category: StringName) -> Array[StringName]:
	if _total_ids_revision != ContentRegistry.active.revision:
		_total_ids.clear()
		_total_ids_revision = ContentRegistry.active.revision
	if not _total_ids.has(category):
		_total_ids[category] = _find_total_ids(category)
	return _total_ids[category]

func _find_total_ids(category: StringName) -> Array[StringName]:
	var ids: Dictionary = {}
	match category:
		CROPS:
			for crop: CropData in CropData.find_all():
				if crop != null and crop.harvest_item_id != &"":
					ids[String(crop.harvest_item_id)] = true
		FISH:
			for fish: FishData in FishData.find_all():
				if fish != null and fish.item_id != &"":
					ids[String(fish.item_id)] = true
		MINERALS:
			for node: MiningNodeData in MiningNodeData.find_all():
				if node != null and node.drop_item_id != &"":
					ids[String(node.drop_item_id)] = true
		ANIMAL_PRODUCTS:
			for animal: FarmAnimalData in FarmAnimalData.find_all():
				if animal == null:
					continue
				if animal.product_item_id != &"":
					ids[String(animal.product_item_id)] = true
				if animal.premium_product_item_id != &"":
					ids[String(animal.premium_product_item_id)] = true
		PROCESSED:
			for recipe: ProcessingRecipeData in ProcessingRecipeData.find_all():
				if recipe != null and recipe.output_item_id != &"":
					ids[String(recipe.output_item_id)] = true
		FORAGE:
			for forage: ForageEntryData in ForageEntryData.find_all():
				if forage != null and forage.item_id != &"":
					ids[String(forage.item_id)] = true
		SHIPPED:
			for item: ItemData in ItemData.find_all():
				if item != null and item.sell_price > 0 and item.kind != ItemData.Kind.TOOL and item.kind != ItemData.Kind.QUEST:
					ids[String(item.id)] = true
	var result: Array[StringName] = []
	var keys: Array[String] = []
	for raw_id: Variant in ids.keys():
		keys.append(String(raw_id))
	keys.sort()
	for key: String in keys:
		result.append(StringName(key))
	return result

func get_category_entries(category: StringName) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for item_id: StringName in _get_total_ids(category):
		var item := ItemData.find(item_id)
		result.append({
			"id": String(item_id),
			"display_name": item.display_name if item != null else String(item_id).capitalize(),
			"count": get_count(category, item_id),
			"discovered": is_discovered(category, item_id),
		})
	return result

## The ways the life-sim gives each item (`LifesimModule.find_item_sources()`),
## gathered once for a whole log's hints (`get_hint()`).
static func gather_hints() -> ItemSources:
	var hints := ItemSources.new()
	if ContentRegistry.active != null:
		LifesimModule.find_item_sources(ContentRegistry.active, hints)
	return hints

## A hint at where to find `item_id`, for a log that keeps an item not yet
## collected a mystery: the first way the life-sim gives it ("Caught at River
## (Spring · 06:00–20:00)"), of `hints` (`gather_hints()`); "" for none.
static func get_hint(item_id: StringName, hints: ItemSources = null) -> String:
	var ways := (hints if hints != null else gather_hints()).get_ways(item_id)
	return ways[0] if not ways.is_empty() else ""

## The pause menu's Collections page: each category whose items the game's
## content gives, with how many of them the player has collected ("Fish —
## 1/3"), each collected item with how many ("  Trout x4") and each not yet
## collected a mystery but for a hint at where to find it ("  ??? — Caught at
## River (Spring)", `get_hint()`), then each milestone and how far it has come
## (`CollectionMilestoneService.get_summary()`). None in a game whose content
## gives no category any item.
func describe_log() -> PackedStringArray:
	var lines := PackedStringArray()
	var hints: ItemSources = null
	for category: StringName in CATEGORIES:
		var entries := get_category_entries(category)
		if entries.is_empty():
			continue
		if hints == null:
			hints = gather_hints()
		lines.append("%s — %d/%d" % [get_category_name(category), get_discovered_count(category), entries.size()])
		for entry: Dictionary in entries:
			if bool(entry["discovered"]):
				lines.append("  %s x%d" % [tr(String(entry["display_name"])), int(entry["count"])])
				continue
			var hint := get_hint(StringName(String(entry["id"])), hints)
			lines.append("  ???" if hint.is_empty() else "  ??? — " + hint)
	var milestones := CollectionMilestones.get_all_milestones()
	if lines.is_empty() or milestones.is_empty():
		return lines
	lines.append("")
	for milestone: CollectionMilestoneData in milestones:
		lines.append(CollectionMilestones.get_summary(milestone))
	return lines

func get_summary() -> String:
	var parts := PackedStringArray()
	for category: StringName in CATEGORIES:
		parts.append("%s %d/%d" % [get_category_name(category), get_discovered_count(category), _get_total_ids(category).size()])
	return " · ".join(parts)

func get_category_name(category: StringName) -> String:
	match category:
		CROPS: return tr("Crops")
		FISH: return tr("Fish")
		MINERALS: return tr("Mining")
		ANIMAL_PRODUCTS: return tr("Animals")
		PROCESSED: return tr("Processed")
		FORAGE: return tr("Forage")
		SHIPPED: return tr("Shipped")
		_: return String(category).capitalize()

func clear() -> void:
	WorldState.erase(STATE_KEY)

# The records as WorldState holds them; read, never changed in place.
func _records() -> Dictionary:
	var raw: Variant = WorldState.get_value(STATE_KEY, {})
	return raw if raw is Dictionary else {}

static func _count_of(category_data: Dictionary, item_id: StringName) -> int:
	return SaveValues.count(category_data.get(String(item_id), 0))

func _on_crop_harvested(_crop_id: StringName, item_id: StringName, quantity: int, _position: Vector2) -> void:
	record(CROPS, item_id, maxi(quantity, 1))

func _on_fish_caught(_fish_id: StringName, item_id: StringName) -> void:
	record(FISH, item_id, 1)

func _on_resource_mined(_node_id: StringName, item_id: StringName, quantity: int, _position: Vector2) -> void:
	record(MINERALS, item_id, maxi(quantity, 1))

func _on_animal_product_collected(_animal_id: StringName, item_id: StringName, quantity: int, _position: Vector2) -> void:
	record(ANIMAL_PRODUCTS, item_id, maxi(quantity, 1))

func _on_item_processed(_recipe_id: StringName, item_id: StringName, quantity: int, _position: Vector2) -> void:
	record(PROCESSED, item_id, maxi(quantity, 1))

func _on_item_foraged(item_id: StringName, quantity: int, _position: Vector2) -> void:
	record(FORAGE, item_id, maxi(quantity, 1))

func _on_item_shipped(item_id: StringName, quantity: int, _value: int) -> void:
	record(SHIPPED, item_id, maxi(quantity, 1))
