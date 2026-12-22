class_name MFarmTradePanel
extends NinePatchRect

## Asks how many of a shop's item the player buys, or of their own they sell,
## and makes the trade: a purchase the player cannot pay for, or has no room
## for, does not happen. A gamepad, with no keys to type with, starts at one,
## steps the amount with left and right (`step_amount()`) and trades with its
## accept button.

var _shop_key := &""
var _index := 0
var _selling := false
var _icon: TextureRect
var _name: Label
var _question: Label
var _amount: LineEdit

func _init() -> void:
	var art := MFarmUiArt.panel("ui_pack_00", Vector2(170, 50))
	texture = art.texture
	patch_margin_left = art.patch_margin_left
	patch_margin_top = art.patch_margin_top
	patch_margin_right = art.patch_margin_right
	patch_margin_bottom = art.patch_margin_bottom
	art.free()
	size = Vector2(170, 50)
	visible = false
	z_index = 5
	var holder := MFarmUiArt.image(MFarmUiArt.texture("ui_slot"), Vector2(40, 40))
	holder.stretch_mode = TextureRect.STRETCH_SCALE
	MFarmUiArt.place(self, holder, Vector2(5, 5))
	_icon = MFarmUiArt.image(null, Vector2(36, 36))
	MFarmUiArt.place(holder, _icon, Vector2(2, 2))
	_name = MFarmUiArt.label("", 8)
	MFarmUiArt.place(self, _name, Vector2(50, 4))
	_question = MFarmUiArt.label("", 8)
	MFarmUiArt.place(self, _question, Vector2(50, 16))
	var field_bg := MFarmUiArt.panel("ui_coin_bg", Vector2(73, 15))
	MFarmUiArt.place(self, field_bg, Vector2(50, 30))
	_amount = LineEdit.new()
	_amount.add_theme_font_override(&"font", MFarmUiArt.FONT)
	_amount.add_theme_font_size_override(&"font_size", 8)
	_amount.add_theme_color_override(&"font_color", MFarmUiArt.LIGHT_TEXT_COLOR)
	_amount.add_theme_stylebox_override(&"normal", StyleBoxEmpty.new())
	_amount.add_theme_stylebox_override(&"focus", StyleBoxEmpty.new())
	_amount.placeholder_text = "How many"
	# A phone shows its number keys for an amount.
	_amount.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	_amount.size = Vector2(69, 15)
	_amount.position = Vector2(2, 0)
	_amount.text_submitted.connect(func(_text: String) -> void: _submit())
	_amount.gui_input.connect(_on_amount_input)
	field_bg.add_child(_amount)
	MFarmUiArt.place(self, _button("ui_check", "OK", _submit), Vector2(140, 4))
	MFarmUiArt.place(self, _button("ui_uncheck", "Cancel", close), Vector2(140, 26))

# Built out of the tree, the field took the height of the engine's own
# larger text and drew the amount below its frame; in the tree it fits the
# frame, the amount in its middle.
func _ready() -> void:
	_amount.size = Vector2(69, 15)

## Asks how many of the item in slot `index` to trade: of the shop's to buy,
## or, `selling`, of the player's bag to sell to the shop.
func open_trade(shop_key: StringName, index: int, selling: bool) -> void:
	var item := MFarmItemData.find(Bags.get_slot(Bags.PLAYER if selling else shop_key, index).item)
	if item == null:
		return
	if selling and item.get_sell_price() <= 0:
		GameEvents.toast("The shop does not buy that")
		return
	_shop_key = shop_key
	_index = index
	_selling = selling
	_icon.texture = item.icon
	_name.text = tr(item.display_name)
	_question.text = tr("How many will you sell?") if selling else tr("How many will you buy?")
	var pad := InputPrompts.using_gamepad
	_amount.text = "1" if pad else ""
	_amount.virtual_keyboard_enabled = not pad
	visible = true
	_amount.grab_focus()

func close() -> void:
	visible = false

## The amount asked, by `step` more or fewer, from one to the most the trade
## can take: all the player carries of it to sell, or as many as the shop has
## and the player can pay for to buy.
func step_amount(step: int) -> void:
	_amount.text = str(clampi(_amount.text.to_int() + step, 1, maxi(get_most(), 1)))
	_amount.caret_column = _amount.text.length()

func get_amount() -> int:
	return _amount.text.to_int()

## The most of the item the trade asked about can take.
func get_most() -> int:
	if _selling:
		return int(Bags.get_slot(Bags.PLAYER, _index).amount)
	var slot := Bags.get_slot(_shop_key, _index)
	var item := MFarmItemData.find(slot.item)
	if item == null:
		return 0
	return mini(int(slot.amount), Bags.money / item.price if item.price > 0 else int(slot.amount))

func _on_amount_input(event: InputEvent) -> void:
	if not (event is InputEventJoypadButton or event is InputEventJoypadMotion or PadRepeat.is_repeat(event)):
		return
	var step := 1 if ControlAction.is_press(event, &"ui_right", true) else (-1 if ControlAction.is_press(event, &"ui_left", true) else 0)
	if step != 0:
		step_amount(step)
		_amount.accept_event()
	elif event.is_action_pressed(&"ui_accept"):
		_amount.accept_event()
		_submit()

func _submit() -> void:
	var amount := _amount.text.to_int()
	if amount <= 0:
		close()
		return
	if _selling:
		if not Bags.sell(_index, amount):
			GameEvents.toast("You do not have that many")
	else:
		var slot := Bags.get_slot(_shop_key, _index)
		var item := MFarmItemData.find(slot.item)
		if item == null or int(slot.amount) < amount:
			GameEvents.toast("The shop does not have that many")
		elif item.price * amount > Bags.money:
			GameEvents.toast("You do not have enough money")
		elif not Bags.buy(_shop_key, _index, amount):
			GameEvents.toast("Your bag is full")
	close()

# `spoken` is what a screen reader calls the picture.
func _button(art: String, spoken: String, action: Callable) -> TextureButton:
	var button := TextureButton.new()
	button.accessibility_name = spoken
	button.texture_normal = MFarmUiArt.texture(art)
	button.ignore_texture_size = true
	button.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	button.size = Vector2(20, 20)
	button.pressed.connect(action)
	# A gamepad trades with its accept button and backs out with its back
	# button, so the d-pad stays on the amount.
	button.focus_mode = Control.FOCUS_NONE
	return button
