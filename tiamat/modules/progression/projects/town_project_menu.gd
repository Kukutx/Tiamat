class_name TownProjectMenu
extends MenuLayer

## The menu's id (its group) and its scene, which a town project board adds
## when the game holds none of its own (`MenuLayer.find_or_add()`).
const MENU_ID := &"town_project_menu"
const SCENE_PATH := "res://tiamat/modules/progression/projects/town_project_menu.tscn"

@onready var title_label: Label = $Panel/Layout/Title
@onready var projects_container: VBoxContainer = $Panel/Layout/Scroll/Projects
@onready var close_button: Button = $Panel/Layout/Close

var _location_id: StringName

func _init() -> void:
	super(MENU_ID)

func _ready() -> void:
	close_button.pressed.connect(close)
	TownProjects.project_changed.connect(_on_project_changed)
	InventoryState.changed.connect(_refresh_if_visible)
	GameSettings.locale_changed.connect(_on_locale_changed)

func open(location_id: StringName) -> void:
	_location_id = location_id
	show_menu()
	_rebuild(false)

## Builds the projects' blocks; `keep_focus`, on the project whose button had
## it (`MenuLayer.focus_kept()`), so a donation leaves the player on it.
func _rebuild(keep_focus := true) -> void:
	var kept: Variant = MenuLayer.focused_key(self) if keep_focus else null
	for child: Node in projects_container.get_children():
		child.queue_free()
	var location := WorldLocationData.find(_location_id)
	title_label.text = tr("%s Projects") % (tr(location.display_name) if location != null else tr("Town"))
	var projects := TownProjects.get_projects_for_location(_location_id)
	var sources := ItemSources.gather()
	var buttons: Array[Button] = []
	if projects.is_empty():
		var empty := Label.new()
		empty.text = tr("No restoration projects are registered here yet.")
		projects_container.add_child(empty)
	for project: TownProjectData in projects:
		var block := VBoxContainer.new()
		var heading := Label.new()
		heading.text = tr(project.display_name)
		heading.add_theme_font_size_override("font_size", 14)
		block.add_child(heading)
		var body := RichTextLabel.new()
		body.fit_content = true
		body.custom_minimum_size = Vector2(0, 72)
		body.bbcode_enabled = true
		body.text = project_text(project, sources)
		block.add_child(body)
		var action := MenuLayer.list_button()
		_configure_action(action, project)
		action.set_meta(MenuLayer.FOCUS_KEY, project.id)
		block.add_child(action)
		projects_container.add_child(block)
		buttons.append(action)
	# Down goes on to the next project, scrolled out of sight under its text,
	# before the Close below the list.
	var order: Array[Control] = []
	order.assign(buttons)
	order.append(close_button)
	MenuLayer.chain_focus(order)
	MenuLayer.focus_kept(buttons, kept, close_button)

## What the block of `project` tells: its description, each material with how
## much is given and carried, and where to get one still needed while the
## player carries too little of it (`ItemSources`, `sources`), then its reward.
func project_text(project: TownProjectData, sources: ItemSources) -> String:
	var lines := PackedStringArray([tr(project.description), "", "[b]%s[/b]" % tr("Materials")])
	for raw_id: Variant in project.requirements.keys():
		var item_id := StringName(String(raw_id))
		var item := ItemData.find(item_id)
		var required := project.get_required_quantity(item_id)
		var progress := TownProjects.get_progress(project.id, item_id)
		var carried := InventoryState.get_quantity(item_id)
		lines.append(tr("• %s  %d/%d  (carrying %d)") % [tr(item.display_name) if item != null else String(item_id), progress, required, carried])
		var ways := sources.get_ways(item_id)
		if progress + carried < required and not ways.is_empty():
			lines.append("   [i]%s[/i]" % (tr("Where to get: %s") % GameText.clauses(ways)))
	lines.append("")
	lines.append("[b]%s[/b]" % tr("Reward"))
	if project.reward_money > 0:
		lines.append("• %dg" % project.reward_money)
	for raw_id: Variant in project.reward_items.keys():
		var item := ItemData.find(StringName(String(raw_id)))
		lines.append("• %s x%d" % [tr(item.display_name) if item != null else String(raw_id), int(project.reward_items[raw_id])])
	if not project.prerequisites.is_empty() and not TownProjects.is_available(project.id):
		lines.append("")
		lines.append("[i]%s[/i]" % tr("Complete the earlier town project first."))
	return "\n".join(lines)

func _configure_action(button: Button, project: TownProjectData) -> void:
	if not TownProjects.is_available(project.id):
		button.text = tr("Locked")
		button.disabled = true
	elif TownProjects.is_claimed(project.id):
		button.text = tr("Completed")
		button.disabled = true
	elif TownProjects.is_completed(project.id):
		button.text = tr("Claim Reward")
		button.disabled = false
		button.pressed.connect(_claim.bind(project.id))
	else:
		button.text = tr("Donate Available Materials")
		button.disabled = not _has_any_donation(project)
		button.pressed.connect(_donate.bind(project.id))

func _has_any_donation(project: TownProjectData) -> bool:
	for raw_id: Variant in project.requirements.keys():
		var item_id := StringName(String(raw_id))
		if TownProjects.get_progress(project.id, item_id) < project.get_required_quantity(item_id) and InventoryState.has_item(item_id, 1):
			return true
	return false

func _donate(project_id: StringName) -> void:
	if TownProjects.contribute_all_available(project_id) <= 0:
		GameEvents.toast(tr("You are not carrying any needed materials"))
	_rebuild()

func _claim(project_id: StringName) -> void:
	TownProjects.claim_reward(project_id)
	_rebuild()

func _on_project_changed(_project_id: StringName, _state: Dictionary) -> void:
	_refresh_if_visible()

func _on_locale_changed(_locale: String) -> void:
	_refresh_if_visible()

func _refresh_if_visible() -> void:
	if visible:
		_rebuild()
