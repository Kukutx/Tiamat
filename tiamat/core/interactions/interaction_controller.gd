class_name InteractionController
extends Area2D

signal focus_changed(target: Interactable)

## The group of the controllers in the tree, which `is_in_reach()` reads.
const GROUP := &"interaction_controllers"

@export var action: StringName = &"interact"
@export var actor: Node
@export var prompt_label: Label

var _nearby: Array[Interactable] = []
var _focused: Interactable
# The focus by id: one freed without leaving the area still reads as a change.
var _focused_id := 0

func _ready() -> void:
	add_to_group(GROUP)
	area_entered.connect(_on_area_entered)
	area_exited.connect(_on_area_exited)
	# The prompt names the key or button on the device in use, in the
	# player's language.
	InputPrompts.prompts_changed.connect(_update_prompt)
	# Nothing can be pressed while the controls are held (a talk, a menu, a
	# cutscene), so the prompt waits until they are given back.
	InputLock.changed.connect(_update_prompt)
	_refresh_focus()

func _process(_delta: float) -> void:
	_refresh_focus()

func _exit_tree() -> void:
	# The player who leaves (another place, the title) stands at nothing.
	if is_instance_valid(_focused):
		_focused.set_focused(false)

func _unhandled_input(event: InputEvent) -> void:
	if not InputLock.is_player_press(event, action):
		return
	_refresh_focus()
	if _focused == null:
		return
	get_viewport().set_input_as_handled()
	_focused.interact(actor if actor != null else owner)

func _on_area_entered(area: Area2D) -> void:
	if area is Interactable and not _nearby.has(area):
		_nearby.append(area)
		_refresh_focus()

func _on_area_exited(area: Area2D) -> void:
	if area is Interactable:
		_nearby.erase(area)
		_refresh_focus()

# Focuses the nearest enabled interactable in reach. A disabled one stays
# nearby: it is focused once it is enabled again.
func _refresh_focus() -> void:
	for index in range(_nearby.size() - 1, -1, -1):
		if not is_instance_valid(_nearby[index]):
			_nearby.remove_at(index)
	var next_focus: Interactable = null
	var best_distance := INF
	for item: Interactable in _nearby:
		if not item.enabled:
			continue
		var distance := global_position.distance_squared_to(item.global_position)
		if distance < best_distance:
			best_distance = distance
			next_focus = item
	var next_id := next_focus.get_instance_id() if next_focus != null else 0
	if next_id == _focused_id:
		return
	# The prompt is written when the focus or what it says changes, not every frame.
	if is_instance_valid(_focused):
		if _focused.prompt_changed.is_connected(_update_prompt):
			_focused.prompt_changed.disconnect(_update_prompt)
		_focused.set_focused(false)
	_focused = next_focus
	_focused_id = next_id
	if _focused != null:
		_focused.prompt_changed.connect(_update_prompt)
		_focused.set_focused(true)
	focus_changed.emit(_focused)
	_update_prompt()

func get_focused() -> Interactable:
	_refresh_focus()
	return _focused

## Whether a controller in `tree` that reads `action` stands at something to
## use with it.
static func is_in_reach(tree: SceneTree, action: StringName) -> bool:
	for node: Node in tree.get_nodes_in_group(GROUP):
		var controller := node as InteractionController
		if controller != null and controller.action == action and controller.get_focused() != null:
			return true
	return false

func _update_prompt() -> void:
	if prompt_label == null:
		return
	prompt_label.visible = _focused != null and not InputLock.is_locked()
	prompt_label.text = get_prompt_text()

## What the prompt says: the key or button on the device in use in its marks,
## then what pressing it does ("[E] Open", "【互动】打开"); empty with nothing
## in focus.
func get_prompt_text() -> String:
	if _focused == null:
		return ""
	return GameText.close_cjk_spaces("%s %s" % [GameText.control(InputPrompts.get_action_prompt(action), true), _focused.get_prompt_text()])

