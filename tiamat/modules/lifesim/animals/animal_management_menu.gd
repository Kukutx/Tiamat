class_name AnimalManagementMenu
extends MenuLayer

## An animal ledger's menu: the animals of a farm, one at a time, each by the
## name the player gave it and its kind ("Bessie · Chicken"), or by its kind
## alone, numbered where several of a kind have no name ("Chicken 2"), with its
## lines (home, happiness, fed, product), its name to change and a sale,
## and for each housing a feed button and its next expansion
## (`FarmExpansionService.get_next_expansion_for_housing()`): its price once it
## is offered, "Locked" before, and a press buys it or tells what it still
## needs (`get_still_needed()`), on a touchscreen as with a mouse. A housing
## with no expansion left offers none, and the row of them gives way when none
## has one. The lines under the list scroll where a phone's view, or a
## translation longer than the English, leaves them too little room, and a
## taller view shows more of them (`MenuHeight`).

## The menu's id (its group) and its scene, which an animal ledger adds when
## the game holds none of its own (`MenuLayer.find_or_add()`).
const MENU_ID := &"animal_management_menu"
const SCENE_PATH := "res://tiamat/modules/lifesim/animals/animal_management_menu.tscn"

@onready var title_label: Label = $Panel/VBox/Title
@onready var summary_label: Label = $Panel/VBox/Summary
@onready var animal_select: OptionButton = $Panel/VBox/AnimalSelect
@onready var details_label: RichTextLabel = $Panel/VBox/Scroll/Lines/Details
@onready var name_edit: LineEdit = $Panel/VBox/Scroll/Lines/RenameRow/Name
@onready var rename_button: Button = $Panel/VBox/Scroll/Lines/RenameRow/Rename
@onready var feed_row: HBoxContainer = $Panel/VBox/Scroll/Lines/FeedRow
@onready var expansion_row: HBoxContainer = $Panel/VBox/Scroll/Lines/ExpansionRow
@onready var sell_button: Button = $Panel/VBox/Actions/Sell
@onready var close_button: Button = $Panel/VBox/Actions/Close
@onready var confirm_sell: ConfirmationDialog = $ConfirmSell

var _location_id: StringName
var _selected_instance_id: StringName
## The feed and expansion button of each housing at the open location.
var _feed_buttons: Dictionary[StringName, Button] = {}
var _expansion_buttons: Dictionary[StringName, Button] = {}
# What the menu calls each animal listed, by its instance id: the name the
# player gave it, or its kind's, numbered where several of a kind have none.
var _names: Dictionary[StringName, String] = {}

func _init() -> void:
	super(MENU_ID)

func _ready() -> void:
	animal_select.item_selected.connect(_on_animal_selected)
	rename_button.pressed.connect(_rename_selected)
	sell_button.pressed.connect(_request_sell)
	close_button.pressed.connect(close)
	# The field takes left and right for its text, so down from it is the
	# button that takes the name.
	MenuLayer.chain_focus([animal_select, name_edit, rename_button] as Array[Control])
	confirm_sell.confirmed.connect(_sell_selected)
	AnimalState.ownership_changed.connect(_on_ownership_changed)
	AnimalState.housing_fed.connect(_on_housing_fed)
	FarmExpansionState.expansion_completed.connect(_on_expansion_completed)
	WorldClock.day_changed.connect(_on_day_changed)
	GameSettings.locale_changed.connect(_on_locale_changed)

func open(location_id: StringName) -> void:
	_location_id = location_id
	show_menu()
	_rebuild_housing_rows()
	_rebuild()
	_focus_primary_control()

func _rebuild() -> void:
	var previous := _selected_instance_id
	animal_select.clear()
	_names.clear()
	var listed: Array[Dictionary] = []
	# How many of each kind have no name, and how many of them are listed.
	var unnamed: Dictionary[StringName, int] = {}
	var numbered: Dictionary[StringName, int] = {}
	for record: Dictionary in AnimalState.get_owned(_location_id):
		var data := FarmAnimalData.find(StringName(String(record.get("animal_id", ""))))
		if String(record.get("instance_id", "")).is_empty() or data == null:
			continue
		listed.append(record)
		if String(record.get("custom_name", "")).is_empty():
			unnamed[data.id] = unnamed.get(data.id, 0) + 1
	for record: Dictionary in listed:
		var instance_id := StringName(String(record["instance_id"]))
		var data := FarmAnimalData.find(StringName(String(record.get("animal_id", ""))))
		var kind := tr(data.display_name)
		var custom_name := String(record.get("custom_name", ""))
		if not custom_name.is_empty():
			_names[instance_id] = custom_name
			animal_select.add_item("%s · %s" % [custom_name, kind])
		else:
			numbered[data.id] = numbered.get(data.id, 0) + 1
			_names[instance_id] = kind if unnamed[data.id] < 2 else "%s %d" % [kind, numbered[data.id]]
			animal_select.add_item(_names[instance_id])
		animal_select.set_item_metadata(animal_select.item_count - 1, String(instance_id))
		if instance_id == previous:
			animal_select.select(animal_select.item_count - 1)

	if animal_select.item_count > 0:
		if animal_select.selected < 0:
			animal_select.select(0)
		_selected_instance_id = StringName(String(animal_select.get_item_metadata(animal_select.selected)))
	else:
		_selected_instance_id = &""
	_refresh_summary()
	_refresh_selected()

## One feed and one expansion button for each housing at the open location.
func _rebuild_housing_rows() -> void:
	for row: HBoxContainer in [feed_row, expansion_row]:
		for child: Node in row.get_children():
			row.remove_child(child)
			child.queue_free()
	_feed_buttons.clear()
	_expansion_buttons.clear()
	for housing_id: StringName in AnimalState.get_housing_ids(_location_id):
		_feed_buttons[housing_id] = _add_row_button(feed_row, _feed_housing.bind(housing_id))
		_expansion_buttons[housing_id] = _add_row_button(expansion_row, _purchase_next_expansion.bind(housing_id))

func _add_row_button(row: HBoxContainer, action: Callable) -> Button:
	var button := MenuLayer.list_button()
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(action)
	row.add_child(button)
	return button

func _focus_primary_control() -> void:
	if animal_select.item_count > 0:
		animal_select.grab_focus()
		return
	# Not on a hidden button: a housing with no expansion left shows none.
	var buttons: Array[Button] = []
	buttons.assign(_feed_buttons.values() + _expansion_buttons.values())
	MenuLayer.focus_kept(buttons, null, close_button)

func _refresh_summary() -> void:
	title_label.text = tr("Animal Ledger")
	var parts := PackedStringArray()
	for housing_id: StringName in _feed_buttons:
		parts.append("%s %d/%d" % [tr(AnimalState.get_housing_name(housing_id)), AnimalState.get_housing_occupancy(housing_id), AnimalState.get_housing_capacity(housing_id)])
	for item_id: StringName in AnimalState.get_feed_item_ids(_location_id):
		var item := ItemData.find(item_id)
		parts.append("%s %d" % [tr(item.display_name) if item != null else String(item_id), InventoryState.get_quantity(item_id)])
	summary_label.text = " · ".join(parts)
	for housing_id: StringName in _feed_buttons:
		var needs := AnimalState.get_feed_needs(housing_id)
		var unfed := 0
		var can_feed := false
		for item_id: StringName in needs:
			unfed += needs[item_id]
			can_feed = can_feed or InventoryState.has_item(item_id)
		var feed_button := _feed_buttons[housing_id]
		feed_button.text = tr("Feed %s (%d)") % [tr(AnimalState.get_housing_name(housing_id)), unfed]
		feed_button.disabled = not can_feed
		_refresh_expansion_button(_expansion_buttons[housing_id], housing_id)
	expansion_row.visible = _expansion_buttons.values().any(func(button: Button) -> bool: return button.visible)

func _refresh_selected() -> void:
	var record := AnimalState.get_record(_selected_instance_id)
	if record.is_empty():
		details_label.text = tr("No animals owned here.")
		name_edit.text = ""
		rename_button.disabled = true
		sell_button.disabled = true
		return
	var data := FarmAnimalData.find(StringName(String(record.get("animal_id", ""))))
	if data == null:
		return
	var display_name: String = _names.get(_selected_instance_id, tr(data.display_name))
	# The name the player gave it, to change; empty, the field asks for one.
	name_edit.text = String(record.get("custom_name", ""))
	var state := AnimalState.get_animal_state(_selected_instance_id)
	var happiness := int(state.get("happiness", 50))
	var fed_today := int(state.get("last_fed_day", 0)) >= WorldClock.day
	var last_product_day := int(state.get("last_product_day", WorldClock.day))
	var product_ready := fed_today and WorldClock.day - last_product_day >= data.product_interval_days
	var product := ItemData.find(data.product_item_id)
	var product_name := tr(product.display_name) if product != null else tr("None")
	# Two lines under the list that names the animal and its kind, so a phone
	# shows them whole beside the buttons: where it lives and how it is, then
	# what it gives.
	var housing := tr(AnimalState.get_housing_name(StringName(String(record.get("housing_id", "")))))
	details_label.text = "%s · %s\n%s" % [
		housing,
		tr("Happiness: %d/100 · Fed today: %s") % [happiness, tr("Yes") if fed_today else tr("No")],
		tr("Product: %s%s") % [product_name, tr(" · ready") if product_ready else ""],
	]
	rename_button.disabled = false
	sell_button.disabled = false
	sell_button.text = tr("Sell %s · %dg") % [display_name, int(round(float(data.purchase_price) * 0.5))]

func _on_animal_selected(index: int) -> void:
	if index < 0 or index >= animal_select.item_count:
		return
	_selected_instance_id = StringName(String(animal_select.get_item_metadata(index)))
	_refresh_selected()

func _rename_selected() -> void:
	if AnimalState.rename_animal(_selected_instance_id, name_edit.text):
		_rebuild()
	else:
		GameEvents.toast(tr("Animal name must be 1–20 characters"))

func _request_sell() -> void:
	var record := AnimalState.get_record(_selected_instance_id)
	if record.is_empty():
		return
	var data := FarmAnimalData.find(StringName(String(record.get("animal_id", ""))))
	if data == null:
		return
	var display_name: String = _names.get(_selected_instance_id, tr(data.display_name))
	confirm_sell.dialog_text = tr("Sell %s for %dg? This cannot be undone.") % [display_name, int(round(float(data.purchase_price) * 0.5))]
	confirm_sell.popup_centered()

func _sell_selected() -> void:
	AnimalState.sell_animal(_selected_instance_id)
	_selected_instance_id = &""
	_rebuild()

func _feed_housing(housing_id: StringName) -> void:
	var fed := AnimalState.feed_housing(housing_id)
	GameEvents.toast(tr_n("Fed %d animal", "Fed %d animals", fed) % fed if fed > 0 else tr("No animals were fed"))
	_refresh_summary()
	_refresh_selected()

func _refresh_expansion_button(button: Button, housing_id: StringName) -> void:
	var expansion := FarmExpansionState.get_next_expansion_for_housing(housing_id)
	# A housing with no expansion left offers none: its row leaves the
	# animal's lines the room (`_refresh_summary()`).
	button.visible = expansion != null
	button.disabled = expansion == null
	if expansion == null:
		return
	var expansion_name := tr(expansion.display_name)
	button.text = "%s · %dg" % [expansion_name, expansion.money_cost] if FarmExpansionState.is_available(expansion.id) else tr("%s · Locked") % expansion_name
	var requirements := PackedStringArray()
	for raw_id: Variant in expansion.materials.keys():
		var item_id := StringName(String(raw_id))
		var item := ItemData.find(item_id)
		requirements.append("%s x%d" % [tr(item.display_name) if item != null else tr(String(item_id).capitalize()), int(expansion.materials[raw_id])])
	requirements.append_array(_unmet_condition(expansion))
	button.tooltip_text = "%s\n%s" % [tr(expansion.description), " · ".join(requirements)]
	# It takes a press while it cannot be bought yet and tells what it still
	# needs (`_purchase_next_expansion()`): a touchscreen shows no tooltip.
	button.disabled = false

## What the next expansion of `housing_id` still needs before it can be
## bought, as the player reads it: the expansions it follows, its condition,
## the money and the materials the player is short of. Empty once it can be
## bought; none when the housing has none left.
func get_still_needed(housing_id: StringName) -> PackedStringArray:
	var needed := PackedStringArray()
	var expansion := FarmExpansionState.get_next_expansion_for_housing(housing_id)
	if expansion == null:
		return needed
	for prerequisite: StringName in expansion.prerequisites:
		if not FarmExpansionState.is_completed(prerequisite):
			var before := FarmExpansionState.get_expansion(prerequisite)
			needed.append(tr(before.display_name) if before != null else String(prerequisite))
	needed.append_array(_unmet_condition(expansion))
	if Wallet.money < expansion.money_cost:
		needed.append(tr("%dg") % expansion.money_cost)
	for raw_id: Variant in expansion.materials.keys():
		var item_id := StringName(String(raw_id))
		var amount := int(expansion.materials[raw_id])
		if InventoryState.get_quantity(item_id) < amount:
			var item := ItemData.find(item_id)
			needed.append("%s x%d" % [tr(item.display_name) if item != null else tr(String(item_id).capitalize()), amount])
	return needed

# What the condition of `expansion` asks, while it does not hold, as the
# player reads it; "more progress" for a condition that describes nothing (a
# world flag), so a locked expansion never says it needs nothing.
func _unmet_condition(expansion: FarmExpansionData) -> PackedStringArray:
	if GameRules.check(expansion.condition):
		return PackedStringArray()
	var told := GameRules.describe(expansion.condition)
	return told if not told.is_empty() else PackedStringArray([tr("more progress")])

func _purchase_next_expansion(housing_id: StringName) -> void:
	var expansion := FarmExpansionState.get_next_expansion_for_housing(housing_id)
	if expansion == null:
		return
	var needed := get_still_needed(housing_id)
	if not needed.is_empty():
		GameEvents.toast(tr("%s still needs %s") % [tr(expansion.display_name), GameText.list(needed)])
		return
	FarmExpansionState.purchase(expansion.id)
	_refresh_summary()

func _on_expansion_completed(_expansion_id: StringName, _housing_id: StringName, _capacity: int) -> void:
	if visible:
		_refresh_summary()

func _on_ownership_changed(location_id: StringName) -> void:
	if visible and location_id == _location_id:
		_rebuild()

func _on_housing_fed(_housing_id: StringName, _count: int) -> void:
	if visible:
		_refresh_summary()
		_refresh_selected()

func _on_day_changed(_day: int) -> void:
	if visible:
		_refresh_summary()
		_refresh_selected()

func _on_locale_changed(_locale: String) -> void:
	if visible:
		_rebuild()
