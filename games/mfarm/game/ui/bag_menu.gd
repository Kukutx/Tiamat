class_name MFarmBagMenu
extends Control

## MFarm's bags on screen: the action bar along the bottom, the player's bag
## (the bag button or the bag control), and a box's or a shop's stock beside
## it. Stacks are dragged between slots; dragged to or from a shop they are
## sold or bought through the trade panel, dragged out onto the land they
## are dropped there. Escape closes what is open, as does the close tag of a
## box's or a shop's bag, which names the device's own way to close (ESC,
## the pad's back button, × on touch). While a box or a shop is open the
## player stands still.
##
## On a gamepad the d-pad walks the slots of the bags open (the player stands
## still while their own bag is open too), the accept button lifts the stack
## in focus and puts it down on the slot in focus next, as a drag would (on
## the same slot, it is put in the player's hands as a click would), and the
## back button puts a lifted stack back, then closes the trade, then the bags.
## The trade's amount steps with left and right there.
##
## A menu opened over the bags (the pause menu) has their input and the focus
## while it is on top (`InputLock.is_top()`); they take both back as it closes.

const LOCK := &"mfarm_bag"
const BAG_COLUMNS := 4
const BASE_COLUMNS := 4
## The middle of the screen, where the bags open (`MFarmUiArt.pin()`).
const MIDDLE := Vector2(0.5, 0.5)

var _action_bar: Control
var _player_bag: Control
var _base_bag: Control
var _base_slots: Control
var _money: Label
var _base_key := &""
var _slots: Array[MFarmSlot] = []
var _tooltip: MFarmItemTooltip
# Tells a screen reader of the item the player takes in hand.
@onready var _spoken := SpokenLine.new()
var _trade: MFarmTradePanel
var _escape_label: Label
var _lifted: MFarmSlot
var _traded_from: MFarmSlot
# Whether the bags are out of the tree or on their way out: a scene change
# takes the HUD out, its slots first, before it frees it.
var _away := true

func _enter_tree() -> void:
	_away = false

func _exit_tree() -> void:
	_away = true

func _ready() -> void:
	add_to_group(&"mfarm_bag_menu")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_action_bar()
	_build_player_bag()
	_base_bag = Control.new()
	_base_bag.visible = false
	add_child(_base_bag)
	_tooltip = MFarmItemTooltip.new()
	add_child(_tooltip)
	_trade = MFarmTradePanel.new()
	MFarmUiArt.pin(_trade, _trade.size, MIDDLE, Vector2(-_trade.size.x * 0.5, 75))
	add_child(_trade)
	_trade.visibility_changed.connect(_on_trade_shown)
	Bags.bag_changed.connect(_on_bag_changed)
	add_child(_spoken)
	Bags.selected_changed.connect(_on_selected_changed)
	Bags.money_changed.connect(_on_money_changed)
	InputPrompts.input_method_changed.connect(_on_input_method_changed.unbind(1))
	InputLock.changed.connect(_follow_device)
	_refresh_slots(Bags.PLAYER)
	_on_money_changed(Bags.money)

## The box or shop open beside the player's bag, or empty.
func get_open_bag() -> StringName:
	return _base_key if _base_bag.visible else &""

func is_open() -> bool:
	return _player_bag.visible or _base_bag.visible

func toggle_bag() -> void:
	if _base_bag.visible:
		close()
	else:
		_player_bag.visible = not _player_bag.visible
		MFarmUiArt.centre(_player_bag, _player_bag.size)
		_tooltip.hide_item()
		if not _player_bag.visible:
			_lift(null)
		_follow_device()

## Opens a box's bag beside the player's.
func open_box(box_key: StringName) -> void:
	_open_base(box_key)

## Opens a shop's stock beside the player's bag.
func open_shop(shop_key: StringName, template_id: StringName) -> void:
	Bags.ensure_bag(shop_key, template_id)
	_open_base(shop_key)

func close() -> void:
	_player_bag.visible = false
	_base_bag.visible = false
	_base_key = &""
	_tooltip.hide_item()
	_lift(null)
	_traded_from = null
	_trade.close()
	_follow_device()

## The accept button on a slot, on a gamepad: lifts its stack, or puts the
## stack lifted down on it (`move_stack()`); on the slot it was lifted from,
## puts it back in the player's hands, or out of them, as a click does.
func press_slot(slot: MFarmSlot) -> void:
	if _lifted == null:
		if slot.get_item() != null:
			_lift(slot)
		return
	var from := _lifted
	_lift(null)
	if from == slot:
		if slot.bag_key == Bags.PLAYER:
			Bags.select(slot.index)
		return
	move_stack(from.bag_key, from.index, slot.bag_key, slot.index)
	if _trade.visible:
		_traded_from = from

## The slot whose stack is lifted, or null.
func get_lifted() -> MFarmSlot:
	return _lifted

## A stack dropped on another slot: moved, or traded with a shop.
func move_stack(from_key: StringName, from_index: int, to_key: StringName, to_index: int) -> void:
	_tooltip.hide_item()
	if MFarmBagService.is_shop(from_key) and to_key == Bags.PLAYER:
		_trade.open_trade(from_key, from_index, false)
	elif from_key == Bags.PLAYER and MFarmBagService.is_shop(to_key):
		_trade.open_trade(to_key, from_index, true)
	elif not MFarmBagService.is_shop(from_key) and not MFarmBagService.is_shop(to_key):
		Bags.move_slot(from_key, from_index, to_key, to_index)

## A stack of the player's bag dragged out onto the land: one of it lands
## under the cursor, when it can be dropped there.
func drop_on_ground(bag_key: StringName, index: int) -> void:
	var item := MFarmItemData.find(Bags.get_slot(bag_key, index).item)
	var grid := get_tree().get_first_node_in_group(&"mfarm_farm_grid") as MFarmFarmGrid
	var player := get_tree().get_first_node_in_group(&"player") as Node2D
	if bag_key != Bags.PLAYER or item == null or grid == null or player == null or not item.can_drop:
		return
	var target := get_viewport().get_canvas_transform().affine_inverse() * get_viewport().get_mouse_position()
	if grid.map == null or not grid.map.can_drop(MFarmMapData.cell_of(target)):
		return
	if Bags.take_from_slot(Bags.PLAYER, index, 1) == 1:
		grid.drop_item(item.id, target, player.global_position)

func _input(event: InputEvent) -> void:
	if not event.is_action_pressed(&"ui_cancel") or not _owns_input():
		return
	if _lifted != null:
		_lift(null)
	elif _trade.visible and is_open():
		_trade.close()
	elif is_open() or _trade.visible:
		close()
	else:
		return
	get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"open_bag") and _owns_input():
		toggle_bag()
		get_viewport().set_input_as_handled()

## Names the close tag of a box's or a shop's bag as the device in use closes
## it: the old game's ESC on a keyboard, the pad's back button, × on touch.
func _name_escape() -> void:
	if not is_instance_valid(_escape_label):
		return
	var keys := not (InputPrompts.using_touch or InputPrompts.using_gamepad)
	_escape_label.text = "ESC" if keys else InputPrompts.get_action_prompt(&"ui_cancel")

func _open_base(bag_key: StringName) -> void:
	_base_key = bag_key
	for child: Node in _base_bag.get_children():
		child.queue_free()
	_slots.assign(_slots.filter(func(slot: MFarmSlot) -> bool: return slot.bag_key == Bags.PLAYER))
	var count := Bags.get_slots(bag_key).size()
	var rows := ceili(float(count) / BASE_COLUMNS)
	var frame := MFarmUiArt.panel("ui_pack_07", Vector2(104, rows * 20 + 28))
	_base_bag.add_child(frame)
	_base_bag.size = frame.size
	var holder := MFarmUiArt.panel("ui_pack_02", Vector2(94, rows * 20 + 8))
	MFarmUiArt.place(frame, holder, Vector2(5, 15))
	var escape := TextureButton.new()
	escape.accessibility_name = "Back"
	escape.texture_normal = MFarmUiArt.texture("ui_button_01")
	escape.ignore_texture_size = true
	escape.stretch_mode = TextureButton.STRETCH_SCALE
	escape.size = Vector2(22, 14)
	# A gamepad closes with its back button; the d-pad keeps to the slots.
	escape.focus_mode = Control.FOCUS_NONE
	escape.pressed.connect(close)
	MFarmUiArt.place(frame, escape, Vector2(-3, -9))
	_escape_label = MFarmUiArt.label("", 8, MFarmUiArt.LIGHT_TEXT_COLOR)
	_escape_label.size = escape.size
	_escape_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_escape_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	escape.add_child(_escape_label)
	_name_escape()
	for index: int in count:
		var slot := _make_slot(bag_key, index)
		MFarmUiArt.place(holder, slot, Vector2(7 + (index % BASE_COLUMNS) * 20, 4 + (index / BASE_COLUMNS) * 20))
	MFarmUiArt.pin(_base_bag, _base_bag.size, MIDDLE, Vector2(-_base_bag.size.x - 8, -_base_bag.size.y * 0.5))
	_base_bag.visible = true
	_player_bag.visible = true
	MFarmUiArt.pin(_player_bag, _player_bag.size, MIDDLE, Vector2(8, -_player_bag.size.y * 0.5))
	_refresh_slots(bag_key)
	_lift(null)
	_follow_device()

func _build_action_bar() -> void:
	_action_bar = MFarmUiArt.panel("ui_slot_frame", Vector2(222, 24))
	MFarmUiArt.pin(_action_bar, _action_bar.size, Vector2(0.5, 1), Vector2(-_action_bar.size.x * 0.5, -_action_bar.size.y))
	add_child(_action_bar)
	var bag_button := TextureButton.new()
	bag_button.texture_normal = MFarmUiArt.texture("ui_pack_03")
	bag_button.ignore_texture_size = true
	bag_button.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	bag_button.size = Vector2(20, 20)
	bag_button.tooltip_text = "Bag"
	bag_button.accessibility_name = "Bag"
	bag_button.focus_mode = Control.FOCUS_NONE
	bag_button.pressed.connect(toggle_bag)
	MFarmUiArt.place(_action_bar, bag_button, Vector2(-22, 2))
	for index: int in Bags.ACTION_BAR_SIZE:
		var slot := _make_slot(Bags.PLAYER, index, Vector2(22, 22))
		MFarmUiArt.place(_action_bar, slot, Vector2(1 + index * 22, 1))

func _build_player_bag() -> void:
	_player_bag = MFarmUiArt.panel("ui_pack_07", Vector2(117, 130))
	_player_bag.visible = false
	add_child(_player_bag)
	var holder := MFarmUiArt.panel("ui_pack_02", Vector2(97, 95))
	MFarmUiArt.place(_player_bag, holder, Vector2(10, 25))
	var bag_size := Bags.get_slots(Bags.PLAYER).size()
	for index: int in range(Bags.ACTION_BAR_SIZE, bag_size):
		var place := index - Bags.ACTION_BAR_SIZE
		var slot := _make_slot(Bags.PLAYER, index)
		MFarmUiArt.place(holder, slot, Vector2(8.5 + (place % BAG_COLUMNS) * 20, 8.5 + (place / BAG_COLUMNS) * 20))
	var head := MFarmUiArt.image(MFarmUiArt.texture("ui_pack_06"), Vector2(16, 16))
	MFarmUiArt.place(_player_bag, head, Vector2(_player_bag.size.x - 18, -2))
	MFarmUiArt.place(head, MFarmUiArt.image(MFarmUiArt.texture("ui_head_01"), Vector2(16, 16)), Vector2.ZERO)
	var coin_holder := MFarmUiArt.image(MFarmUiArt.texture("ui_pack_06"), Vector2(16, 16))
	MFarmUiArt.place(_player_bag, coin_holder, Vector2(2, -2))
	MFarmUiArt.place(coin_holder, MFarmUiArt.image(MFarmUiArt.texture("ui_pack_05"), Vector2(12, 12)), Vector2(2, 2))
	var money_bg := MFarmUiArt.panel("ui_coin_bg", Vector2(40, 12))
	MFarmUiArt.place(_player_bag, money_bg, Vector2(20, 0))
	_money = MFarmUiArt.label("", 8, MFarmUiArt.LIGHT_TEXT_COLOR)
	_money.size = money_bg.size
	_money.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_money.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	money_bg.add_child(_money)

func _make_slot(bag_key: StringName, index: int, slot_size := MFarmSlot.SIZE) -> MFarmSlot:
	var slot := MFarmSlot.new(bag_key, index, slot_size)
	slot.menu = self
	slot.hovered.connect(_on_slot_hovered)
	_slots.append(slot)
	return slot

func _refresh_slots(bag_key: StringName) -> void:
	for slot: MFarmSlot in _slots:
		if is_instance_valid(slot) and slot.bag_key == bag_key:
			slot.refresh()

func _on_bag_changed(bag_key: StringName) -> void:
	_refresh_slots(bag_key)

# Lifts `slot`'s stack, putting down the one lifted before; null, none.
func _lift(slot: MFarmSlot) -> void:
	if is_instance_valid(_lifted):
		_lifted.set_lifted(false)
	_lifted = slot
	if slot != null:
		slot.set_lifted(true)

# Fits the bags to the device in use. A box or a shop holds the player
# still, and on a gamepad their own bag does too; there the slots of the bags
# open take the focus, so the d-pad walks them, the one in hand first, or the
# box's or shop's first, and give it to the trade while it asks how many.
# A menu over them keeps the input and the focus: the bags leave both alone
# until it closes (`InputLock.changed` calls this again then). On their way
# out of the tree they leave both alone too: the lock they hold is given back
# as they go (`InputLock.lock()`), and one taken then would outlive them.
func _follow_device() -> void:
	if _away:
		return
	var pad := InputPrompts.using_gamepad and is_open()
	if not (_base_bag.visible or (pad and _player_bag.visible)):
		InputLock.unlock(LOCK)
	elif not _owns_input():
		return
	elif not InputLock.is_held(LOCK):
		InputLock.lock(LOCK, false, self)
	for slot: MFarmSlot in _slots:
		if is_instance_valid(slot):
			slot.focus_mode = Control.FOCUS_ALL if pad and not _trade.visible and slot.is_visible_in_tree() else Control.FOCUS_NONE
	if not pad or _trade.visible:
		return
	var focus := get_viewport().gui_get_focus_owner()
	if focus is MFarmSlot and focus.is_visible_in_tree():
		return
	var key := _base_key if _base_bag.visible else Bags.PLAYER
	var index := 0 if _base_bag.visible else (Bags.selected if Bags.selected >= 0 else Bags.ACTION_BAR_SIZE)
	if is_instance_valid(_traded_from) and _traded_from.is_visible_in_tree():
		key = _traded_from.bag_key
		index = _traded_from.index
	_traded_from = null
	for slot: MFarmSlot in _slots:
		if is_instance_valid(slot) and slot.bag_key == key and slot.index == index:
			slot.grab_focus()
			return

# Whether the bags read the input: nothing holds the controls, or their own
# lock is on top, not a menu opened over them.
func _owns_input() -> bool:
	return not InputLock.is_locked() or InputLock.is_top(self)

func _on_input_method_changed() -> void:
	_name_escape()
	_follow_device()

func _on_trade_shown() -> void:
	_follow_device()

func _on_selected_changed(_index: int) -> void:
	_refresh_slots(Bags.PLAYER)
	var item := Bags.get_selected_item()
	_spoken.say(tr(item.display_name) if item != null else "")

func _on_money_changed(money: int) -> void:
	_money.text = str(money)

func _on_slot_hovered(slot: MFarmSlot, inside: bool) -> void:
	if inside and slot.get_item() != null:
		_tooltip.show_item(slot.get_item(), slot.get_global_rect(), MFarmBagService.is_shop(slot.bag_key))
	else:
		_tooltip.hide_item()
