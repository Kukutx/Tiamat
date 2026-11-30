class_name ToolUse
extends Area2D

## Uses the item in the player's hand (`Hotbar.get_selected_item()`) on the
## `action` control, as a child of the player whose shape reaches what is in
## front of them (`TopDownPlayer.reach_nodes`): a tool on the nearest thing in
## reach that takes items (`use_item()`: a hoe tills and a watering can waters
## a `FarmPlot`, a pickaxe breaks a `MiningNode`), and a hoe or a can whose
## `tool_power` is above 1 works that many plots of the field around the one
## it reaches, for one plot's energy; a seed is planted in the plot in reach;
## food is eaten when nothing in reach takes it; a placeable is placed where
## the player stands (`BuildingState`). An item it has no use for (a weapon)
## it leaves to the rest, so a `MeleeAttack` can swing on the same control.
## The module offers the control for a game to list in its definition
## (`modules/lifesim/controls/use_tool.tres`: F, the gamepad's X button, a
## touch button); it declares none itself. Farm1's player uses it.

## The action of the module's control (`modules/lifesim/controls/use_tool.tres`).
const ACTION := &"use_tool"

## The control that uses the item in hand.
@export var action: StringName = ACTION

## The tool actions it uses on what is in reach; a tool of any other (a
## weapon's `attack`) is left to the rest.
const TOOL_ACTIONS: Array[StringName] = [FarmPlot.TILL_ACTION, FarmPlot.WATER_ACTION, MiningNode.TOOL_ACTION]
## How far, in steps of its field, a strong tool reaches past the plot it is
## used on, as a share of its power.
const FIELD_REACH := 1.45

var _action_busy := false

func _unhandled_input(event: InputEvent) -> void:
	if InputLock.is_player_press(event, action) and use_held():
		get_viewport().set_input_as_handled()

## Uses the item in hand as the control does: whether the press was the item's
## (it was for a tool, seed, food or placeable, even when nothing came of it
## and a toast says why), so nothing else acts on it.
func use_held() -> bool:
	var selected := Hotbar.get_selected_item()
	if selected == null:
		return false
	if selected.is_edible():
		if get_nearest_tool_target() != null:
			return false
		InventoryState.consume(selected)
		return true
	if selected.is_placeable():
		_place_selected(selected)
		return true
	if not (selected.is_seed() or (selected.is_tool() and TOOL_ACTIONS.has(selected.tool_action))):
		return false
	if selected.kind == ItemData.Kind.TOOL and not InventoryState.has_item(selected.id):
		GameEvents.toastf("You do not have %s", [selected.display_name])
		return true
	var target := get_nearest_tool_target()
	if target == null:
		GameEvents.toastf("Nothing to use %s on", [selected.display_name])
		return true
	var used := false
	if target is FarmPlot and selected.is_tool() and (selected.tool_action == FarmPlot.TILL_ACTION or selected.tool_action == FarmPlot.WATER_ACTION) and selected.tool_power > 1:
		used = _use_multi_plot_tool(selected, target as FarmPlot)
	else:
		used = bool(target.call("use_item", selected.id))
	if used:
		_play_use_animation()
	return true

## The nearest thing in reach that takes items (`use_item()`), or null.
func get_nearest_tool_target() -> Node2D:
	var nearest: Node2D = null
	var best_distance := INF
	for area: Area2D in get_overlapping_areas():
		if not area.has_method("use_item"):
			continue
		var distance := global_position.distance_squared_to(area.global_position)
		if distance < best_distance:
			best_distance = distance
			nearest = area
	return nearest

## The nearest farm plot in reach, or null.
func get_nearest_plot() -> FarmPlot:
	return get_nearest_tool_target() as FarmPlot

func _use_multi_plot_tool(tool: ItemData, target: FarmPlot) -> bool:
	if _action_busy:
		return false
	_action_busy = true
	var result := _use_multi_plot_tool_internal(tool, target)
	_action_busy = false
	return result

func _use_multi_plot_tool_internal(tool: ItemData, target: FarmPlot) -> bool:
	if tool == null or target == null:
		return false
	var field := target.get_parent() as FarmField
	if field == null:
		return target.use_item(tool.id)
	var candidates: Array[FarmPlot] = []
	var step := maxf(absf(field.cell_spacing.x), absf(field.cell_spacing.y))
	var radius := maxf(step * float(maxi(tool.tool_power - 1, 1)) * FIELD_REACH, 1.0)
	for plot: FarmPlot in field.get_all_plots():
		if plot == null or not plot.can_apply_tool_action(tool.tool_action):
			continue
		if plot.global_position.distance_to(target.global_position) <= radius:
			candidates.append(plot)
	candidates.sort_custom(func(a: FarmPlot, b: FarmPlot) -> bool:
		return a.global_position.distance_squared_to(target.global_position) < b.global_position.distance_squared_to(target.global_position)
	)
	if candidates.is_empty():
		return target.use_item(tool.id)
	var energy_cost := target.get_tool_energy_cost(tool)
	if not LifesimSettings.spend_energy(energy_cost):
		return false
	var affected := 0
	for plot: FarmPlot in candidates:
		if affected >= maxi(tool.tool_power, 1):
			break
		if plot.use_item(tool.id, false, false):
			affected += 1
	if affected <= 0:
		LifesimSettings.refund_energy(energy_cost)
		return false
	if tool.tool_action == FarmPlot.TILL_ACTION:
		GameEvents.toastf("Tilled %d plots", [affected])
	else:
		GameEvents.toastf("Watered %d plots", [affected])
	return true

func _place_selected(item: ItemData) -> void:
	if _action_busy:
		return
	_action_busy = true
	_place_selected_internal(item)
	_action_busy = false

func _place_selected_internal(item: ItemData) -> void:
	if item == null or not item.is_placeable() or not InventoryState.has_item(item.id, 1):
		return
	var location := WorldLocationData.find_current(get_tree())
	if location == null:
		GameEvents.toast("You cannot build here")
		return
	var data := PlaceableData.find(item.placeable_id)
	if data == null or not data.is_allowed_in(location):
		GameEvents.toastf("%s cannot be placed here", [item.display_name])
		return
	var record := BuildingState.place_from_inventory(item.placeable_id, location.id, global_position)
	if record.is_empty():
		GameEvents.toastf("Not enough space to place %s", [item.display_name])
		return
	_play_use_animation()
	GameEvents.toastf("Placed %s", [item.display_name])

# The player's look swings, when it has one that can (`DirectionalActorVisual`).
func _play_use_animation() -> void:
	var actor := get_parent()
	if actor == null:
		return
	var visual := actor.get_node_or_null("ActorVisual") as DirectionalActorVisual
	if visual != null:
		visual.play_action(&"attack")
