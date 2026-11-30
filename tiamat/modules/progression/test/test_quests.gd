extends GutTest

## How quests start, count the events of any module, pay out and chain on
## (`QuestManager`), with the events of the modules below progression: items,
## NPCs and skills.

const ContentFixture := preload("res://tiamat/core/test/content_fixture.gd")

var _quest_snapshot: Dictionary
var _inventory_snapshot: Dictionary
var _inventory_max_slots: int
var _player_snapshot: Dictionary
var _vitals_snapshot: Dictionary
var _hotbar_snapshot: Dictionary
var _world_snapshot: Dictionary

func before_each() -> void:
	_quest_snapshot = QuestState.to_save_data()
	_inventory_snapshot = InventoryState.to_save_data()
	_inventory_max_slots = InventoryState.max_slots
	_player_snapshot = Wallet.to_save_data()
	_vitals_snapshot = Vitals.to_save_data()
	_hotbar_snapshot = Hotbar.to_save_data()
	_world_snapshot = WorldState.to_save_data()
	ContentFixture.use(self, _content())
	WorldState.clear()
	InventoryState.clear()
	Wallet.reset_new_game()
	Vitals.reset_new_game()
	QuestState.reset_new_game()

func after_each() -> void:
	# The game's content is active again before the stores load their state.
	ContentRegistry.active = ContentDB
	WorldState.load_save_data(_world_snapshot)
	QuestState.load_save_data(_quest_snapshot)
	InventoryState.max_slots = _inventory_max_slots
	InventoryState.load_save_data(_inventory_snapshot)
	Wallet.load_save_data(_player_snapshot)
	Vitals.load_save_data(_vitals_snapshot)
	Hotbar.load_save_data(_hotbar_snapshot)

func test_load_normalizes_progress_and_drops_unknown_quests_and_statuses() -> void:
	QuestState.load_save_data({
		"fixture_study": {"status": QuestManager.Status.COMPLETED, "progress": [0]},
		"fixture_pick": {"status": 999, "progress": [2]},
		"fixture_gather": {"status": QuestManager.Status.ACTIVE, "progress": [999, 7]},
		"fixture_forage": {"status": QuestManager.Status.ACTIVE, "progress": 1},
		"removed_quest": {"status": QuestManager.Status.ACTIVE, "progress": [1]},
	})
	assert_true(QuestState.is_completed(&"fixture_study"))
	assert_eq(QuestState.get_progress(&"fixture_study"), 2, "a completed quest met every objective")
	assert_eq(QuestState.get_state(&"fixture_gather")["progress"], [3], "progress stops at what the objective requires, one per objective")
	assert_eq(QuestState.get_state(&"fixture_forage")["progress"], [0], "progress that is no list counts nothing")
	assert_false(QuestState.is_active(&"fixture_pick"))
	var saved := QuestState.to_save_data()
	assert_false(saved.has("fixture_pick"))
	assert_false(saved.has("removed_quest"))

func test_new_game_auto_starts_only_data_declared_entry_quests() -> void:
	assert_true(QuestState.is_active(&"fixture_intro"))
	for quest: QuestData in QuestData.find_all():
		if quest.auto_start:
			assert_true(quest.entry_point, "Auto-start quest %s is not an entry point" % quest.id)
			assert_true(QuestState.is_active(quest.id), "Auto-start quest %s did not start" % quest.id)
		else:
			assert_false(QuestState.is_active(quest.id), "Non-auto quest %s started unexpectedly" % quest.id)

func test_the_hud_tells_the_quest_under_way_and_how_far_it_came() -> void:
	var line := QuestLine.new()
	add_child_autofree(line)
	await get_tree().process_frame
	assert_true(QuestState.has_active_quest())
	assert_true(line.visible)
	assert_eq(line.text, "Fixture Intro  0/1", "the quest a new game started")
	NpcSocialEvents.npc_talked.emit(&"fixture_npc", true)
	InventoryState.add_item_by_id(&"fixture_berry", 2)
	await get_tree().process_frame
	assert_eq(line.text, "Fixture Gather  2/3", "the next of its chain, as far as it came")
	# A save with no quest under way, which loads with its scene.
	QuestState.load_save_data({})
	assert_false(QuestState.has_active_quest())
	line.refresh()
	assert_false(line.visible, "no quest under way, no line")

func test_talking_collecting_and_foraging_complete_their_quests_and_start_the_next() -> void:
	var money_before := Wallet.money
	NpcSocialEvents.npc_talked.emit(&"fixture_npc", true)
	assert_true(QuestState.is_completed(&"fixture_intro"))
	assert_eq(Wallet.money, money_before + 50)
	assert_true(QuestState.is_active(&"fixture_gather"))
	InventoryState.add_item_by_id(&"fixture_berry", 2)
	assert_false(QuestState.is_completed(&"fixture_gather"))
	InventoryState.add_item_by_id(&"fixture_berry", 1)
	assert_true(QuestState.is_completed(&"fixture_gather"))
	assert_true(QuestState.is_active(&"fixture_forage"))
	ItemsEvents.item_foraged.emit(&"fixture_radish", 1, Vector2.ZERO)
	assert_true(QuestState.is_completed(&"fixture_forage"))

func test_only_items_the_player_gains_count_as_collected() -> void:
	NpcSocialEvents.npc_talked.emit(&"fixture_npc", true)
	InventoryState.add_item_by_id(&"fixture_berry", 2)
	# Berries put away and taken back, or refunded, are the same berries.
	assert_true(InventoryState.return_items_atomic({"fixture_berry": 2}))
	assert_eq(QuestState.get_progress(&"fixture_gather"), 2)
	assert_true(InventoryState.apply_transaction_atomic({}, {"fixture_berry": 1}))
	assert_true(QuestState.is_completed(&"fixture_gather"))

func test_item_reward_quest_waits_for_inventory_space_then_completes_atomically() -> void:
	QuestState.load_save_data({})
	InventoryState.clear()
	InventoryState.max_slots = 1
	assert_eq(InventoryState.add_item_by_id(&"fixture_crate", 1), 0)
	assert_true(QuestState.start_quest(&"fixture_favor"))
	var money_before := Wallet.money

	NpcSocialEvents.npc_talked.emit(&"fixture_elder", true)
	var blocked_state := QuestState.get_state(&"fixture_favor")
	assert_true(QuestState.is_active(&"fixture_favor"))
	assert_eq(blocked_state["progress"], [1])
	assert_true(blocked_state.get("reward_snapshot", {}) is Dictionary)
	assert_false((blocked_state.get("reward_snapshot", {}) as Dictionary).is_empty())
	assert_eq(Wallet.money, money_before)
	assert_eq(InventoryState.get_quantity(&"fixture_snack"), 0)
	assert_false(QuestState.is_active(&"fixture_study"))
	assert_true(QuestState.start_quest(&"fixture_errands"))
	watch_signals(GameEvents)
	ItemsEvents.item_foraged.emit(&"fixture_radish", 1, Vector2.ZERO)
	assert_signal_not_emitted(GameEvents, "toast_requested", "an event that moves another quest on retries no waiting reward")

	assert_true(InventoryState.remove_item(&"fixture_crate", 1))
	await get_tree().process_frame
	assert_true(QuestState.is_completed(&"fixture_favor"))
	assert_eq(Wallet.money, money_before + 200)
	assert_eq(InventoryState.get_quantity(&"fixture_snack"), 1)
	assert_true(QuestState.is_active(&"fixture_study"))

func test_loaded_quest_waiting_for_inventory_space_completes_with_its_promised_reward() -> void:
	QuestState.load_save_data({
		"fixture_favor": {
			"status": QuestManager.Status.ACTIVE,
			"progress": [1],
			"reward_snapshot": {"items": {"fixture_twig": 5}, "money": 654},
		},
	})
	InventoryState.clear()
	var money_before := Wallet.money
	QuestState.complete_ready_quests()
	assert_true(QuestState.is_completed(&"fixture_favor"))
	assert_true(QuestState.is_active(&"fixture_study"))
	assert_eq(Wallet.money, money_before + 654)
	assert_eq(InventoryState.get_quantity(&"fixture_twig"), 5)
	assert_eq(InventoryState.get_quantity(&"fixture_snack"), 0)

func test_chain_progresses_through_gifts_forage_talks_levels_upgrades_and_a_measure() -> void:
	QuestState.load_save_data({})
	assert_true(QuestState.start_quest(&"fixture_gift"))
	NpcSocialEvents.gift_given.emit(&"fixture_npc", &"fixture_twig", 5)
	assert_false(QuestState.is_completed(&"fixture_gift"), "another gift does not count")
	NpcSocialEvents.gift_given.emit(&"fixture_npc", &"fixture_berry", 5)
	assert_true(QuestState.is_completed(&"fixture_gift"))
	assert_true(QuestState.is_active(&"fixture_pick"))
	ItemsEvents.item_foraged.emit(&"fixture_radish", 2, Vector2.ZERO)
	assert_true(QuestState.is_completed(&"fixture_pick"))
	assert_true(QuestState.is_active(&"fixture_favor"))
	NpcSocialEvents.npc_talked.emit(&"fixture_elder", true)
	assert_true(QuestState.is_completed(&"fixture_favor"))
	assert_true(QuestState.is_active(&"fixture_study"))
	Skills.skill_leveled_up.emit(&"fixture_foraging", 2)
	assert_false(QuestState.is_completed(&"fixture_study"))
	Skills.skill_leveled_up.emit(&"fixture_foraging", 3)
	assert_true(QuestState.is_completed(&"fixture_study"))
	assert_true(QuestState.is_active(&"fixture_upgrade"))
	ProgressionEvents.tool_upgraded.emit(&"fixture_crate_upgrade", &"fixture_crate")
	assert_true(QuestState.is_completed(&"fixture_upgrade"))
	assert_true(QuestState.is_active(&"fixture_hoard"))
	assert_eq(QuestState.get_progress(&"fixture_hoard"), 1, "a measured objective starts at what it measures: the favor's snack")
	InventoryState.add_item_by_id(&"fixture_berry", 1)
	assert_eq(QuestState.get_progress(&"fixture_hoard"), 2)
	InventoryState.add_item_by_id(&"fixture_twig", 1)
	assert_true(QuestState.is_completed(&"fixture_hoard"))

func test_a_quest_of_several_objectives_completes_once_all_are_met() -> void:
	QuestState.load_save_data({})
	assert_true(QuestState.start_quest(&"fixture_errands"))
	watch_signals(QuestState)
	ItemsEvents.item_foraged.emit(&"fixture_radish", 4, Vector2.ZERO)
	assert_eq(QuestState.get_state(&"fixture_errands")["progress"], [2, 0], "the forage counts up to what it requires")
	assert_signal_emitted_with_parameters(QuestState, "quest_progressed", [&"fixture_errands", 0, 2, 2])
	assert_true(QuestState.is_active(&"fixture_errands"))
	NpcSocialEvents.npc_talked.emit(&"fixture_other_npc", true)
	assert_true(QuestState.is_active(&"fixture_errands"), "a talk with someone else is not the errand")
	NpcSocialEvents.npc_talked.emit(&"fixture_npc", false)
	assert_true(QuestState.is_completed(&"fixture_errands"))
	var journal := QuestState.get_journal_entries()
	assert_eq(journal.size(), 1)
	assert_eq((journal[0]["objectives"] as Array).size(), 2)
	assert_eq(journal[0]["objectives"][1], {"description": "Tell the fixture NPC", "progress": 1, "required": 1})

func test_the_quests_page_tells_each_quest_under_way_then_those_done() -> void:
	assert_true(PauseMenu.get_page_ids().has(&"quests"), "the module adds the page")
	QuestState.load_save_data({})
	assert_eq(PauseMenu.get_page_lines(&"quests"), PackedStringArray(), "none before a quest starts, so it is not offered")
	assert_true(QuestState.start_quest(&"fixture_intro"))
	assert_true(QuestState.start_quest(&"fixture_bouquet"))
	InventoryState.add_item_by_id(&"fixture_berry", 1)
	var bouquet := PackedStringArray([
		"Fixture Bouquet",
		"  Berries for the elder",
		"  · Pick two berries  1/2",
		"  · Bring them to the elder  0/1",
	])
	assert_eq(QuestState.describe_journal(), bouquet + PackedStringArray(["Fixture Intro  0/1"]),
		"a quest of one objective tells how far it came by its title, one of several each objective")
	NpcSocialEvents.npc_talked.emit(&"fixture_npc", true)
	assert_eq(PauseMenu.get_page_lines(&"quests"), bouquet + PackedStringArray(["Fixture Gather  0/3", "Fixture Intro · Complete"]),
		"the next of the chain under way, the quest done after them")

func test_a_delivery_follows_what_the_player_carries_and_is_taken_as_the_reward_is_given() -> void:
	QuestState.load_save_data({})
	InventoryState.add_item_by_id(&"fixture_berry", 1)
	assert_true(QuestState.start_quest(&"fixture_bouquet"))
	assert_eq(QuestState.get_progress(&"fixture_bouquet"), 1, "the berries carried before it started count")
	assert_eq(QuestState.get_active_summary(), "Pick two berries  1/2", "the open one of its objectives")
	NpcSocialEvents.npc_talked.emit(&"fixture_elder", true)
	assert_eq(QuestState.get_progress(&"fixture_bouquet", 1), 0, "the elder takes them only once the player carries both")
	InventoryState.add_item_by_id(&"fixture_berry", 2)
	assert_eq(QuestState.get_progress(&"fixture_bouquet"), 2)
	assert_eq(QuestState.get_active_summary(), "Bring them to the elder  0/1")
	var money_before := Wallet.money
	NpcSocialEvents.npc_talked.emit(&"fixture_elder", true)
	assert_true(QuestState.is_completed(&"fixture_bouquet"))
	assert_eq(InventoryState.get_quantity(&"fixture_berry"), 1, "the two delivered are taken")
	assert_eq(InventoryState.get_quantity(&"fixture_snack"), 1, "as the reward is given")
	assert_eq(Wallet.money, money_before + 30)

func test_a_measure_passes_its_arguments_as_the_types_its_method_takes() -> void:
	var tally := QuestObjective.new()
	tally.event = &"InventoryState.changed"
	tally.measure = &"WorldState.get_int fixture_tally 5"
	assert_eq(tally.read_measure(), 5, "a number where the method takes an int: a tally not kept yet")
	WorldState.set_value(&"fixture_tally", 3)
	assert_eq(tally.read_measure(), 3)
	tally.measure = &"WorldState.get_int fixture_tally many"
	assert_eq(tally.read_measure(), 0, "a word where it takes an int reads nothing")
	tally.measure = &"WorldState.get_int fixture_unset 9223372036854775807"
	assert_eq(tally.read_measure(), 9223372036854775807, "the largest int")
	tally.measure = &"WorldState.get_int fixture_unset -9223372036854775808"
	assert_eq(tally.read_measure(), -9223372036854775807 - 1, "and the smallest")
	tally.measure = &"WorldState.get_int fixture_unset 9223372036854775808"
	assert_eq(tally.read_measure(), 0, "a number beyond an int reads nothing")

func test_a_delivery_met_without_the_items_waits_for_them() -> void:
	QuestState.load_save_data({"fixture_bouquet": {"status": QuestManager.Status.ACTIVE, "progress": [2, 1]}})
	InventoryState.add_item_by_id(&"fixture_berry", 1)
	QuestState.complete_ready_quests()
	assert_true(QuestState.is_active(&"fixture_bouquet"), "one berry is not the delivery")
	assert_eq(InventoryState.get_quantity(&"fixture_snack"), 0)
	InventoryState.add_item_by_id(&"fixture_berry", 1)
	QuestState.complete_ready_quests()
	assert_true(QuestState.is_completed(&"fixture_bouquet"))
	assert_eq(InventoryState.get_quantity(&"fixture_berry"), 0)

func test_it_listens_only_to_what_active_quests_count_and_not_while_the_game_changes() -> void:
	QuestState.load_save_data({})
	assert_true(QuestState._listeners.is_empty(), "no active quest listens to nothing")
	assert_true(QuestState.start_quest(&"fixture_gift"))
	assert_eq(QuestState._listeners.keys(), [&"NpcSocialEvents.gift_given"])
	GameSaveManager._restoring = true
	NpcSocialEvents.gift_given.emit(&"fixture_npc", &"fixture_berry", 5)
	GameSaveManager._restoring = false
	assert_true(QuestState.is_active(&"fixture_gift"), "what a load or a new game announces is not play")
	NpcSocialEvents.gift_given.emit(&"fixture_npc", &"fixture_berry", 5)
	assert_true(QuestState.is_completed(&"fixture_gift"))
	assert_false(QuestState._listeners.has(&"NpcSocialEvents.gift_given"), "a completed quest stops listening")

## Two entry points: an intro that starts with a new game (talk, collect,
## forage) and a chain started by hand (give, forage, talk, level up, upgrade,
## hold three stacks); a quest of two objectives; and a delivery of two
## berries to the elder.
func _content() -> Array:
	var intro := _quest(&"fixture_intro", [_objective(&"NpcSocialEvents.npc_talked", "EVENT_ARG npc_id fixture_npc")], &"fixture_gather")
	intro.entry_point = true
	intro.auto_start = true
	intro.reward_money = 50
	var gift := _quest(&"fixture_gift", [_objective(&"NpcSocialEvents.gift_given", "EVENT_ARG item_id fixture_berry")], &"fixture_pick")
	gift.entry_point = true
	var favor := _quest(&"fixture_favor", [_objective(&"NpcSocialEvents.npc_talked", "EVENT_ARG npc_id fixture_elder")], &"fixture_study")
	favor.reward_money = 200
	favor.reward_items = {"fixture_snack": 1}
	var hoard := _objective(&"InventoryState.changed", "", &"", 3)
	hoard.measure = &"InventoryState.get_used_slots"
	var tell := _objective(&"NpcSocialEvents.npc_talked", "EVENT_ARG npc_id fixture_npc")
	tell.description = "Tell the fixture NPC"
	var forage := _objective(&"ItemsEvents.item_foraged", "", &"quantity", 2)
	forage.description = "Forage two things"
	var errands := _quest(&"fixture_errands", [forage, tell], &"")
	errands.entry_point = true
	var pick := _objective(&"InventoryState.item_gained", "EVENT_ARG item_id fixture_berry", &"", 2)
	pick.measure = &"InventoryState.get_quantity fixture_berry"
	pick.description = "Pick two berries"
	var bring := _objective(&"NpcSocialEvents.npc_talked", "EVENT_ARG npc_id fixture_elder, HAS_ITEM fixture_berry 2")
	bring.description = "Bring them to the elder"
	var bouquet := _quest(&"fixture_bouquet", [pick, bring], &"")
	bouquet.entry_point = true
	bouquet.description = "Berries for the elder"
	bouquet.delivered_items = {"fixture_berry": 2}
	bouquet.reward_items = {"fixture_snack": 1}
	bouquet.reward_money = 30
	var crate := _item(&"fixture_crate")
	crate.max_stack = 1
	var foraging := SkillData.new()
	foraging.id = &"fixture_foraging"
	foraging.display_name = "Foraging"
	return [
		intro,
		_quest(&"fixture_gather", [_objective(&"InventoryState.item_gained", "EVENT_ARG item_id fixture_berry", &"quantity", 3)], &"fixture_forage"),
		_quest(&"fixture_forage", [_objective(&"ItemsEvents.item_foraged", "EVENT_ARG item_id fixture_radish", &"quantity")], &""),
		gift,
		_quest(&"fixture_pick", [_objective(&"ItemsEvents.item_foraged", "EVENT_ARG item_id fixture_radish", &"quantity", 2)], &"fixture_favor"),
		favor,
		_quest(&"fixture_study", [_objective(&"Skills.skill_leveled_up", "EVENT_ARG skill_id fixture_foraging", &"", 2)], &"fixture_upgrade"),
		_quest(&"fixture_upgrade", [_objective(&"ProgressionEvents.tool_upgraded", "EVENT_ARG tool_upgrade_id fixture_crate_upgrade")], &"fixture_hoard"),
		_quest(&"fixture_hoard", [hoard], &""),
		errands,
		bouquet,
		crate,
		foraging,
		_item(&"fixture_berry"),
		_item(&"fixture_radish"),
		_item(&"fixture_snack"),
		_item(&"fixture_twig"),
	]

func _quest(id: StringName, objectives: Array[QuestObjective], next_quest_id: StringName) -> QuestData:
	var quest := QuestData.new()
	quest.id = id
	quest.title = String(id).capitalize()
	quest.objectives = objectives
	quest.next_quest_id = next_quest_id
	return quest

func _objective(event: StringName, condition: String, count_per := &"", required_amount := 1) -> QuestObjective:
	var objective := QuestObjective.new()
	objective.event = event
	objective.condition = condition
	objective.count_per = count_per
	objective.required_amount = required_amount
	return objective

func _item(id: StringName) -> ItemData:
	var item := ItemData.new()
	item.id = id
	item.display_name = String(id).capitalize()
	return item
