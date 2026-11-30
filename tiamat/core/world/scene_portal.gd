class_name ScenePortal
extends Area2D

## A way to another location the player walks into: the edge of a field, a
## gap in a wall (an `InteractivePortal` is one they use on purpose). Its
## `actions` (`GameRules`) run as the player steps in, before the travel: the
## way back to camp that ends a run (`END_RUN`, the roguelite module's); one
## that fails stops the ones after it and keeps the player where they are,
## until they step in again.

@export var target_location_id: StringName
@export var target_spawn_id: StringName
@export var enabled := true
## Actions run as the player steps in, before the travel starts.
@export var actions: PackedStringArray = PackedStringArray()

var _travel_requested := false

func _ready() -> void:
	body_entered.connect(_on_body_entered)

func _on_body_entered(body: Node2D) -> void:
	if not enabled or _travel_requested or not body.is_in_group("player"):
		return
	if not WorldTravel.can_enter_portal():
		return
	_travel_requested = true
	enabled = false
	_start_travel.call_deferred()

func _start_travel() -> void:
	if target_location_id == &"":
		_reopen()
		GameEvents.toast("Portal target is unavailable")
		return
	# Another portal may have started a travel since the player stepped in:
	# its toll is not taken for a travel that cannot start.
	if not WorldTravel.can_enter_portal():
		_reopen()
		return
	if not actions.is_empty() and not GameRules.run_actions(actions):
		_reopen()
		return
	if not WorldTravel.travel_to(target_location_id, target_spawn_id):
		_reopen()
		return
	# Not awaited: an arrival frees this portal with its location.
	WorldTravel.travel_ended.connect(_on_travel_ended, CONNECT_ONE_SHOT)

# A travel that failed after it started leaves the player here.
func _on_travel_ended(arrived: bool) -> void:
	if not arrived:
		_reopen()

func _reopen() -> void:
	_travel_requested = false
	enabled = true

## Its actions must run as written (where it leads, `ContentRegistry` checks).
func find_scene_problems(_registry: ContentRegistry, _location: WorldLocationData) -> PackedStringArray:
	var problems := PackedStringArray()
	for problem: String in GameRules.validate_actions(actions):
		problems.append("portal '%s': %s" % [name, problem])
	return problems
