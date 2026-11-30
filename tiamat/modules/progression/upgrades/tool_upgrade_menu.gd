class_name ToolUpgradeMenu
extends MenuLayer

## The menu's id (its group) and its scene, which a forge adds when the game
## holds none of its own (`MenuLayer.find_or_add()`).
const MENU_ID := &"tool_upgrade_menu"
const SCENE_PATH := "res://tiamat/modules/progression/upgrades/tool_upgrade_menu.tscn"

@onready var money_label: Label = $Panel/VBox/Money
@onready var items_container: VBoxContainer = $Panel/VBox/Scroll/Items
@onready var close_button: Button = $Panel/VBox/Close

func _init() -> void:
	super(MENU_ID)

func _ready() -> void:
	close_button.pressed.connect(close)
	InventoryState.changed.connect(_refresh_if_open)
	Wallet.money_changed.connect(_on_money_changed)
	Skills.skill_xp_changed.connect(_on_skill_changed)
	UpgradeState.tool_upgraded.connect(_on_tool_upgraded)
	GameSettings.locale_changed.connect(_on_locale_changed)

func open() -> void:
	show_menu()
	_rebuild(false)

## Builds the upgrades' buttons; `keep_focus`, on the upgrade whose button had
## it (`MenuLayer.focus_kept()`).
func _rebuild(keep_focus := true) -> void:
	var kept: Variant = MenuLayer.focused_key(self) if keep_focus else null
	for child: Node in items_container.get_children():
		child.queue_free()
	money_label.text = tr("Money: %dg") % Wallet.money
	var buttons: Array[Button] = []
	for upgrade: ToolUpgradeData in UpgradeState.get_all_upgrades():
		if upgrade == null:
			continue
		var button := MenuLayer.list_button()
		button.text = "%s — %s" % [tr(upgrade.display_name), UpgradeState.get_requirement_text(upgrade)]
		button.disabled = not UpgradeState.can_upgrade(upgrade)
		button.set_meta(MenuLayer.FOCUS_KEY, upgrade.id)
		button.pressed.connect(_upgrade.bind(upgrade.id))
		items_container.add_child(button)
		buttons.append(button)
	MenuLayer.focus_kept(buttons, kept, close_button)

func _upgrade(upgrade_id: StringName) -> void:
	UpgradeState.upgrade(upgrade_id)
	_rebuild()

func _refresh_if_open() -> void:
	if visible:
		_rebuild()

func _on_locale_changed(_locale: String) -> void:
	_refresh_if_open()

func _on_money_changed(_amount: int) -> void:
	_refresh_if_open()

func _on_skill_changed(_skill: StringName, _xp: int, _level: int) -> void:
	_refresh_if_open()

func _on_tool_upgraded(_upgrade_id: StringName, _source: StringName, _result: StringName) -> void:
	_refresh_if_open()
