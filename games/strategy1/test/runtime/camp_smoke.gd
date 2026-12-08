extends "res://tiamat/core/test/runtime_smoke.gd"

## Plays Iron Banners: starts a new game with its first hint, talks to the
## captain, picks the battle at the ford on the camp's war table (the mill
## locked until the ford is won, and then open), the battle in the pass
## from the muster and the duel at the gate in the duel ring and leaves each,
## walks to the lookout
## and back through the portals, sleeps in the bed, saves, changes state and
## loads it back.

const START_SCENE := "res://game/world/start.tscn"
const LOOKOUT_SCENE := "res://game/world/lookout.tscn"
const FLAG := &"smoke:new_game"
const COINS := &"smoke:coins"

func _init() -> void:
	smoke_name = "Camp smoke"
	save_directory = "user://camp_smoke"

func _run() -> void:
	var session := root.get_node("GameSession")
	var save_manager := root.get_node("SaveManager")
	var world_state := root.get_node("WorldState")
	var clock := root.get_node("WorldClock")
	var rules := root.get_node("GameRules")

	_check(rules.validate_content(root.get_node("ContentDB")).is_empty(), "Template content has rule problems")
	_check(bool(session.start_new_game()), "New game did not start")
	await _arrive(START_SCENE)
	_check(get_first_node_in_group("player") != null, "Start location has no player")
	var place := current_scene.get_node("Player/HUD/Place") as Label
	_check(place.text.begins_with("Camp · "), "The HUD does not name the camp: '%s'" % place.text)
	var status := current_scene.get_node("Player/HUD/Status") as Label
	_check(status.text.begins_with("Move with "), "The HUD did not show the first hint: '%s'" % status.text)
	await _talk(current_scene.get_node("Captain/Interactable"), "Captain Aldis")

	var host := root.get_node("MiniGameHost")
	_use(current_scene.get_node("WarTable/Interactable"))
	await process_frame
	var picker: Node = current_scene.get_node("WarTable").call("get_picker")
	_check(picker != null and bool(picker.call("is_open")), "The war table did not list its battles")
	if picker == null:
		return
	var buttons: Array = picker.call("get_buttons")
	_check(buttons.size() == 3 and not bool(buttons[0].get("disabled")) and bool(buttons[1].get("disabled")) and bool(buttons[2].get("disabled")), "The war table does not offer the ford with the mill and the watchtower locked until the ford is won")
	buttons[0].emit_signal("pressed")
	await process_frame
	_check(bool(host.is_running()) and host.get_active_id() == &"ford_battle", "The war table did not open the battle at the ford")
	var battles := root.find_children("*", "GridBattleGame", true, false)
	# Untyped: a smoke script compiles before the autoloads that the module's
	# classes name exist.
	_check(battles.size() == 1 and int(battles[0].get("battle").get("units").size()) == 8, "The battle at the ford does not show its eight units")
	host.cancel()
	await process_frame
	_check(not bool(host.is_running()), "The battle did not close")
	# Once the ford is won, the war table opens the mill.
	world_state.add_int(&"minigame:ford_battle:wins", 1)
	_use(current_scene.get_node("WarTable/Interactable"))
	await process_frame
	buttons = picker.call("get_buttons")
	_check(not bool(buttons[1].get("disabled")), "Winning the ford did not open the battle at the mill")
	buttons[1].emit_signal("pressed")
	await process_frame
	battles = root.find_children("*", "GridBattleGame", true, false)
	_check(host.get_active_id() == &"mill_battle" and battles.size() == 1 and int(battles[0].get("battle").get("units").size()) == 12, "The war table did not open the battle at the mill with its twelve units")
	host.cancel()
	await process_frame
	# Once the mill is taken, the war table opens the watchtower.
	world_state.add_int(&"minigame:mill_battle:wins", 1)
	_use(current_scene.get_node("WarTable/Interactable"))
	await process_frame
	buttons = picker.call("get_buttons")
	_check(not bool(buttons[2].get("disabled")), "Taking the mill did not open the battle at the watchtower")
	buttons[2].emit_signal("pressed")
	await process_frame
	battles = root.find_children("*", "GridBattleGame", true, false)
	_check(host.get_active_id() == &"tower_battle" and battles.size() == 1 and int(battles[0].get("battle").get("units").size()) == 11, "The war table did not open the battle at the watchtower with its eleven units")
	host.cancel()
	await process_frame

	_use(current_scene.get_node("Muster/Interactable"))
	await process_frame
	picker = current_scene.get_node("Muster").call("get_picker")
	_check(picker != null and bool(picker.call("is_open")), "The muster did not list its battles")
	if picker == null:
		return
	picker.call("get_buttons")[0].emit_signal("pressed")
	await process_frame
	_check(bool(host.is_running()) and host.get_active_id() == &"pass_battle", "The muster did not open the battle in the pass")
	var fields := root.find_children("*", "RtsBattleGame", true, false)
	_check(fields.size() == 1 and int(fields[0].get("battle").get("units").size()) == 15 and int(fields[0].get("battle").get("arrivals").call("size")) == 4, "The battle in the pass does not show its fifteen units with four on their way")
	host.cancel()
	await process_frame
	_check(not bool(host.is_running()), "The battle in the pass did not close")

	_use(current_scene.get_node("DuelRing/Interactable"))
	await process_frame
	picker = current_scene.get_node("DuelRing").call("get_picker")
	_check(picker != null and bool(picker.call("is_open")), "The duel ring did not list its duels")
	if picker == null:
		return
	buttons = picker.call("get_buttons")
	_check(buttons.size() == 2 and not bool(buttons[0].get("disabled")) and bool(buttons[1].get("disabled")), "The duel ring does not offer the gate with the warlord locked until the gate is won")
	buttons[0].emit_signal("pressed")
	await process_frame
	var duels := root.find_children("*", "CardDuelGame", true, false)
	_check(bool(host.is_running()) and host.get_active_id() == &"gate_duel" and duels.size() == 1 and int(duels[0].get("duel").get("foes").size()) == 3, "The duel ring did not open the duel at the gate with its three raiders")
	_check(duels.size() == 1 and int(duels[0].call("get_card_buttons").size()) == 5, "The duel at the gate did not deal a hand of five")
	host.cancel()
	await process_frame
	_check(not bool(host.is_running()), "The duel did not close")

	await _walk_into(current_scene.get_node("ToLookout"))
	if not await _arrive(LOOKOUT_SCENE):
		return
	_check(_player_at(current_scene.get_node("FromStartSpawn")), "The player did not arrive by the path from the start")
	await _walk_into(current_scene.get_node("ToStart"))
	if not await _arrive(START_SCENE):
		return
	_check(_player_at(current_scene.get_node("FromLookoutSpawn")), "The player did not come back by the path from the lookout")

	_use(current_scene.get_node("Bed/Interactable"))
	_check(int(clock.day) == 2, "Sleeping did not lead to the next day (day %d)" % clock.day)
	_check(bool(save_manager.has_save()), "Sleeping did not save")

	world_state.set_value(COINS, 42)
	world_state.set_value(FLAG, true)
	var problem: String = save_manager.write_save()
	_check(problem.is_empty(), "Save failed: %s" % problem)
	world_state.set_value(COINS, 7)
	world_state.set_value(FLAG, false)
	var loaded: bool = await save_manager.load_game()
	_check(loaded, "Load failed")
	_check(int(world_state.get_int(COINS)) == 42, "The world was not restored (got %d)" % world_state.get_int(COINS))
	_check(bool(rules.check("WORLD_FLAG %s, FLAG_AT_LEAST %s 42" % [FLAG, COINS])), "World rules failed after load")

func _player_at(spawn: Node2D) -> bool:
	return (get_first_node_in_group("player") as Node2D).global_position.distance_to(spawn.global_position) < 1.0

# Talks to the spot `interactable` belongs to: its balloon shows `character`'s
# first line and pauses the world; once it goes, play goes on.
func _talk(interactable: Node, character: String) -> void:
	_use(interactable)
	var dialogue := root.get_node("Dialogue")
	var balloons := root.find_children("*", "DialogueBalloon", true, false)
	_check(bool(dialogue.is_showing()) and balloons.size() == 1 and paused, "Using the %s did not start a conversation" % character)
	if balloons.is_empty():
		return
	for _frame: int in 60:
		if balloons[0].call("get_line") != null:
			break
		await process_frame
	var line: Variant = balloons[0].call("get_line")
	_check(line != null and String(line.get("character")) == character, "The %s did not speak first" % character)
	balloons[0].free()
	_check(not bool(dialogue.is_showing()) and not paused, "The conversation with the %s did not end" % character)
