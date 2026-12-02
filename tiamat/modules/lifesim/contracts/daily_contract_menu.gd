class_name DailyContractMenu
extends MenuLayer

## The notice board's menu: today's contract (`DailyContractState`), what it
## asks, how far it has come, its reward and deadline, and the one thing to
## do with it now (accept, claim). The panel is as tall as the notice needs,
## up to the view's height, and scrolls the notice only past that
## (`MenuHeight`), so a phone shows the reward without a scroll.

## The menu's id (its group) and its scene, which a notice board adds when the
## game holds none of its own (`MenuLayer.find_or_add()`).
const MENU_ID := &"daily_contract_menu"
const SCENE_PATH := "res://tiamat/modules/lifesim/contracts/daily_contract_menu.tscn"

@onready var title_label: Label = $Panel/Layout/Title
@onready var body_label: RichTextLabel = $Panel/Layout/BodyScroll/Body
@onready var action_button: Button = $Panel/Layout/Action
@onready var close_button: Button = $Panel/Layout/Close

func _init() -> void:
	super(MENU_ID)

func _ready() -> void:
	action_button.pressed.connect(_on_action)
	close_button.pressed.connect(close)
	DailyContractState.contract_changed.connect(_on_contract_changed)

func open() -> void:
	show_menu()
	_refresh()
	if action_button.disabled:
		close_button.grab_focus()
	else:
		action_button.grab_focus()

func _on_action() -> void:
	var state := DailyContractState.get_contract()
	if state.is_empty():
		return
	if not bool(state.get("accepted", false)):
		DailyContractState.accept()
	elif bool(state.get("completed", false)) and not bool(state.get("claimed", false)):
		DailyContractState.claim()
	_refresh()

func _on_contract_changed(_contract: Dictionary) -> void:
	if visible:
		_refresh()

func _refresh() -> void:
	_show_contract()
	# An action that no longer applies hands the focus to closing.
	if action_button.disabled and action_button.has_focus():
		close_button.grab_focus()

func _show_contract() -> void:
	var state := DailyContractState.get_contract()
	if state.is_empty():
		title_label.text = tr("Town Notice Board")
		body_label.text = tr("No notice available today.")
		action_button.disabled = true
		action_button.text = tr("Unavailable")
		return
	title_label.text = DailyContractState.get_display_title(state)
	var accepted := bool(state.get("accepted", false))
	var completed := bool(state.get("completed", false))
	var claimed := bool(state.get("claimed", false))
	var progress := int(state.get("progress", 0))
	var required := maxi(int(state.get("required", 1)), 1)
	body_label.text = tr("[b]%s[/b]\n\n%s\n\nProgress: %d/%d\nReward: %dg\nDeadline: Day %d") % [
		tr("Accepted") if accepted else tr("Available"),
		DailyContractState.get_display_description(state),
		progress,
		required,
		int(state.get("reward_money", 0)),
		int(state.get("expires_day", WorldClock.day)),
	]
	if claimed:
		action_button.text = tr("Claimed")
		action_button.disabled = true
	elif completed:
		action_button.text = tr("Claim Reward")
		action_button.disabled = false
	elif accepted:
		action_button.text = tr("In Progress")
		action_button.disabled = true
	else:
		action_button.text = tr("Accept Contract")
		action_button.disabled = false
