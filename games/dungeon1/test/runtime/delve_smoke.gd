extends "res://tiamat/core/test/runtime_smoke.gd"

## Plays Ember Depths' loop through its scenes: a new game at camp with its
## first hint, a word with the Old Delver and a look at the Ember Forge, down
## into the depths and one depth further, each floor cleared with the player's
## own swings, the run's report back at camp, a pact made on the way down,
## saving refused in the depths and kept at camp, the save loaded back, and a
## defeat that returns the player to camp a quarter poorer. As a main loop it
## compiles before the autoloads exist, so it names no class of the game or
## the foundation and reaches them through the tree.

const CAMP_SCENE := "res://game/world/camp.tscn"
const DEPTHS_SCENE := "res://game/world/depths.tscn"

func _init() -> void:
	smoke_name = "Delve smoke"
	save_directory = "user://delve_smoke"

func _run() -> void:
	var session := root.get_node("GameSession")
	var save_manager := root.get_node("SaveManager")
	var wallet := root.get_node("Wallet")
	var vitals := root.get_node("Vitals")
	var inventory := root.get_node("InventoryState")
	var depth_run := root.get_node("DepthRun")
	var profile := root.get_node("GameProfile")

	_check(bool(session.start_new_game()), "New game did not start")
	await _arrive(CAMP_SCENE)
	_check(int(wallet.money) == 30 and int(inventory.get_quantity(&"rusty_sword")) == 1, "New game did not start with the camp's kit")
	var status := current_scene.get_node("Player/HUD/Status") as Label
	_check(status.text.begins_with("Move with "), "The HUD did not show the first hint: '%s'" % status.text)
	await _talk(current_scene.get_node("OldDelver/Interactable"), "Old Delver")
	_use(current_scene.get_node("EmberForge/Interactable"))
	var forge: Node = current_scene.get_node("EmberForge").get_node_or_null("ChoiceMenu")
	_check(forge != null and bool(forge.call("is_open")) and (forge.call("get_buttons") as Array).size() == 5, "The Ember Forge did not list its five upgrades")
	if forge != null:
		forge.call("close")

	_use(current_scene.get_node("DepthEntrance/Interactable"))
	await _arrive(DEPTHS_SCENE)
	_check(int(depth_run.get_depth()) == 1 and int(depth_run.get_run()) == 1, "The entrance did not start a run at the first depth")
	_check(not bool(save_manager.save_game()), "Saving in the depths was not refused")
	_check(String(save_manager.get_save_block_reason()) == "Return to camp to save", "The depths gave another reason not to save: %s" % save_manager.get_save_block_reason())
	_use(current_scene.get_node("Stairs/Interactable"))
	await process_frame
	_check(current_scene.scene_file_path == DEPTHS_SCENE and int(depth_run.get_depth()) == 1, "The stairs opened before the floor was cleared")

	await _clear_floor()
	_use(current_scene.get_node("Stairs/Interactable"))
	await _arrive(DEPTHS_SCENE)
	_check(int(depth_run.get_depth()) == 2 and int(depth_run.get_deepest()) == 2, "The stairs did not lead to the second depth")
	_check((current_scene.call("get_enemies") as Array).size() == 3, "The second depth did not spawn three enemies")
	await _clear_floor()
	_use(current_scene.get_node("Rope/Interactable"))
	await _arrive(CAMP_SCENE)
	_check(int(inventory.get_quantity(&"slime_gel")) > 0, "The player came back without what the enemies dropped")
	_check(bool(profile.is_unlocked(&"first_blood")), "Defeating an enemy did not unlock First Blood")
	_check(int(profile.get_int(&"deepest_depth")) == 2, "The profile did not keep the deepest depth")
	await _read_report("Run 1 · Returned", "Depth Reached: 2\nCreatures Defeated: ")

	var problem: String = save_manager.write_save()
	_check(problem.is_empty(), "Saving at camp failed: %s" % problem)
	var details := Array(save_manager.get_slot_summary(1)["details"])
	_check(details.has("Deepest 2"), "The slot does not show the deepest depth: %s" % [details])
	wallet.set_money(1)
	_use(current_scene.get_node("DepthEntrance/Interactable"))
	_make_pact(&"no_pact")
	await _arrive(DEPTHS_SCENE)
	var loaded: bool = await _load_own_save()
	_check(loaded, "Load failed")
	await _arrive(CAMP_SCENE)
	_check(int(wallet.money) == 30, "Loading did not restore the money (got %d)" % wallet.money)
	_check(int(depth_run.get_run()) == 1 and int(depth_run.get_deepest()) == 2, "Loading did not restore the run")

	_use(current_scene.get_node("DepthEntrance/Interactable"))
	_make_pact(&"pact_of_ash")
	await _arrive(DEPTHS_SCENE)
	_check(int(depth_run.get_run()) == 2 and int(depth_run.get_depth()) == 1, "A new run did not start at the first depth")
	_check(int(root.get_node("RunState").call("get_boon_stacks", &"pact_of_ash")) == 1, "The run did not start under the Pact of Ash")
	vitals.drain(&"hp", int(vitals.get_value(&"hp")))
	var money_lost: int = await root.get_node("CombatEvents").player_defeated
	await _arrive(CAMP_SCENE)
	_check(money_lost == 8 and int(wallet.money) == 22, "Defeat did not cost a quarter of 30g (lost %d)" % money_lost)
	_check(bool(vitals.is_full(&"hp")), "Defeat did not restore the player's health")
	_check(int(depth_run.get_run()) == 2 and not bool(root.get_node("RunState").is_active()), "The defeat did not end the run")
	await _read_report("Run 2 · Defeated", "Depth Reached: 1")

	# Once the world reached the fifth depth, the way down asks where to start.
	depth_run.get("track").call("set_depth", 5)
	_use(current_scene.get_node("DepthEntrance/Interactable"))
	var start: Node = current_scene.get_node("DepthEntrance").get_node_or_null("ChoiceMenu")
	_check(start != null and bool(start.call("is_open")) and (start.call("get_buttons") as Array).size() == 2, "The way down did not offer the first depth and the fifth")
	if start == null:
		return
	start.call("choose", &"5")
	_make_pact(&"no_pact")
	await _arrive(DEPTHS_SCENE)
	_check(int(depth_run.get_depth()) == 5 and int(depth_run.get_run()) == 3, "The shortcut did not start a run at the fifth depth")
	var guardians := current_scene.call("get_guardians") as Array
	_check(guardians.size() == 1 and (current_scene.call("get_enemies") as Array).size() == 3, "The fifth depth did not hold its warden and two creatures")

# Picks `pact` at the way down, which asks after the first run whether the
# next starts under a pact.
func _make_pact(pact: StringName) -> void:
	var menu: Node = current_scene.get_node("DepthEntrance").get_node_or_null("ChoiceMenu")
	_check(menu != null and bool(menu.call("is_open")) and (menu.call("get_choice_ids") as Array).has(pact), "The way down did not offer %s" % pact)
	if menu != null:
		menu.call("choose", pact)

# Reads the report of the run that ended once camp shows it: its title is
# `title` and its lines begin with `lines`.
func _read_report(title: String, lines: String) -> void:
	var menu: Node = null
	for _frame: int in 120:
		menu = current_scene.get_node("RunSummary").get_node_or_null("ChoiceMenu")
		if menu != null and bool(menu.call("is_open")):
			break
		await process_frame
	_check(menu != null and bool(menu.call("is_open")), "Camp did not tell the run's report (%s)" % title)
	if menu == null:
		return
	var shown := (menu.get_node("%Title") as Label).text
	var body := String(menu.call("get_body"))
	_check(shown == title and body.begins_with(lines), "The report did not tell the run: '%s' / '%s'" % [shown, body])
	menu.call("choose", &"ok")
	_check(not paused and not bool(menu.call("is_open")), "Reading the report on did not give play back")

# Defeats every enemy of the floor with the player's swings, standing next to
# each in turn.
func _clear_floor() -> void:
	var player := get_first_node_in_group("player") as Node2D
	var melee: Node = player.get_node("MeleeAttack")
	for enemy: Node2D in current_scene.call("get_enemies"):
		for _swing: int in 20:
			if bool(enemy.get("is_defeated")):
				break
			while bool(melee.call("is_cooling_down")):
				await physics_frame
			player.global_position = enemy.global_position + Vector2(0, 12)
			await physics_frame
			await physics_frame
			melee.call("attack_selected_weapon")
		_check(bool(enemy.get("is_defeated")), "%s survived twenty swings" % enemy.name)
	await process_frame
	_check(bool(current_scene.call("is_cleared")), "The floor was not cleared")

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
