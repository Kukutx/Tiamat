extends GutTest

# The coverage gate proves that a translation entry exists. These tests show the
# other half: text that a service formats for the HUD and the menus is translated
# before it is formatted, so no untranslated word is left in what a player sees
# in Simplified Chinese.

var _locale_before := "en"
var _world_snapshot: Dictionary
var _skills_snapshot: Dictionary
var _inventory_snapshot: Dictionary
var _buffs_snapshot: Dictionary
var _untranslated_word := RegEx.create_from_string("[A-Za-z]{3,}")

func before_each() -> void:
	_locale_before = TranslationServer.get_locale()
	_world_snapshot = WorldState.to_save_data()
	_skills_snapshot = Skills.to_save_data()
	_inventory_snapshot = InventoryState.to_save_data()
	_buffs_snapshot = BuffState.to_save_data()
	TranslationServer.set_locale("zh_CN")

func after_each() -> void:
	TranslationServer.set_locale(_locale_before)
	WorldState.load_save_data(_world_snapshot)
	Skills.load_save_data(_skills_snapshot)
	InventoryState.load_save_data(_inventory_snapshot)
	BuffState.load_save_data(_buffs_snapshot)

func test_hud_summaries_are_translated() -> void:
	InventoryState.clear()
	_assert_translated(InventoryState.get_summary(2), "empty inventory summary")
	InventoryState.add_item_by_id(&"wood", 8)
	InventoryState.add_item_by_id(&"berry", 2)
	InventoryState.add_item_by_id(&"hay", 1)
	_assert_translated(InventoryState.get_summary(2), "inventory summary")
	_assert_translated(Skills.get_summary(), "skill summary")
	_assert_translated(Hotbar.get_text(), "hotbar")
	_assert_translated(QuestState.get_active_summary(), "active quest")
	_assert_translated(CollectionState.get_summary(), "collection summary")
	assert_true(BuffState.apply_buff(&"hearty_worker"))
	_assert_translated(BuffState.get_summary(), "buff summary")

func test_foundation_names_are_translated_by_the_foundation() -> void:
	_assert_translated(WorldClock.get_calendar_text(), "calendar text")
	_assert_translated(GameSettings.bindings.get_label(&"give_gift"), "control label")
	for skill: SkillData in SkillData.find_all():
		_assert_translated(Skills.get_skill_name(skill.id), "skill %s" % skill.id)

func test_skill_passives_are_translated_at_every_level() -> void:
	Skills.reset_new_game()
	for skill: SkillData in SkillData.find_all():
		_assert_translated(Skills.get_perk_summary(skill.id), "%s passive before its first perk" % skill.id)
	for skill: SkillData in SkillData.find_all():
		for perk: SkillPerk in skill.perks:
			Skills.add_xp(skill.id, skill.level_xp[perk.level - 2] - Skills.get_xp(skill.id))
			assert_eq(Skills.get_active_perk(skill.id), perk)
			_assert_translated(Skills.get_perk_summary(skill.id), "%s passive at level %d" % [skill.id, perk.level])

func test_daily_contract_text_is_translated_in_every_state() -> void:
	for objective: StringName in [DailyContractService.FORAGE, DailyContractService.FISH, DailyContractService.MINE, DailyContractService.SHIP, DailyContractService.HARVEST]:
		var state := _contract(objective)
		_assert_translated(DailyContractState.get_display_title(state), "%s contract title" % objective)
		_assert_translated(DailyContractState.get_display_description(state), "%s contract description" % objective)
	var offer := _contract(DailyContractService.SHIP)
	WorldState.set_value(DailyContractService.STATE_KEY, offer)
	_assert_translated(DailyContractState.get_summary(), "offered contract")
	offer["accepted"] = true
	WorldState.set_value(DailyContractService.STATE_KEY, offer)
	_assert_translated(DailyContractState.get_summary(), "accepted contract")
	offer["completed"] = true
	offer["progress"] = 2
	WorldState.set_value(DailyContractService.STATE_KEY, offer)
	_assert_translated(DailyContractState.get_summary(), "completed contract")
	offer["claimed"] = true
	WorldState.set_value(DailyContractService.STATE_KEY, offer)
	_assert_translated(DailyContractState.get_summary(), "claimed contract")

func test_project_and_milestone_summaries_are_translated() -> void:
	for project: TownProjectData in TownProjectData.find_all():
		_assert_translated(TownProjects.get_project_summary(project.id), "project %s" % project.id)
	_assert_translated(TownProjects.get_project_summary(&"missing_project"), "unknown project")
	for milestone: CollectionMilestoneData in CollectionMilestones.get_all_milestones():
		_assert_translated(CollectionMilestones.get_summary(milestone), "milestone %s" % milestone.id)
	for category: StringName in CollectionService.CATEGORIES:
		_assert_translated(CollectionState.get_category_name(category), "category %s" % category)

func test_the_collections_page_is_translated() -> void:
	CollectionState.clear()
	var crops := CollectionState.get_total_ids(CollectionService.CROPS)
	assert_gt(crops.size(), 1, "farm1 has more than one crop to collect")
	CollectionState.record(CollectionService.CROPS, crops[0], 3)
	assert_false(CollectionMilestones.get_all_milestones().is_empty(), "farm1 has collection milestones")
	var page := CollectionState.describe_log()
	var text := "\n".join(page)
	assert_string_contains(text, " x3")
	assert_string_contains(text, "??? — ")
	_assert_translated(text, "collections page")

func test_what_a_purchase_and_a_sale_tell_are_translated() -> void:
	var wallet := Wallet.to_save_data()
	InventoryState.clear()
	Wallet.set_money(500)
	var toasts: Array[String] = []
	var record := func(message: String) -> void: toasts.append(message)
	GameEvents.toast_requested.connect(record)
	# Hay, which no quest counts, so the shop's are the only toasts.
	assert_eq(ShopState.buy(ShopData.find(&"general_store"), &"hay", 2), 2)
	assert_eq(ShopState.sell(&"hay", 1), 1)
	GameEvents.toast_requested.disconnect(record)
	Wallet.load_save_data(wallet)
	assert_eq(toasts, ["购买了%s x2，花费 40g" % tr("Hay"), "出售了%s x1，获得 5g" % tr("Hay")] as Array[String], "the name and the numbers each where the sentence says")
	for message: String in toasts:
		_assert_translated(message, "shop toast")

func test_save_and_load_results_are_translated() -> void:
	# The test runner has no playable location, so saving is blocked and loading
	# an empty slot fails; both report a reason to the player.
	var manager := GameSaveManager.new()
	add_child_autofree(manager)
	manager.save_directory = "user://test_localized_text"
	manager.select_slot(1)
	var messages: Array[String] = []
	manager.save_completed.connect(func(_success: bool, message: String) -> void: messages.append(message))
	manager.load_completed.connect(func(_success: bool, message: String) -> void: messages.append(message))
	_assert_translated(manager.get_save_block_reason(), "save block reason")
	assert_false(manager.save_game())
	assert_false(await manager.load_game())
	assert_eq(messages.size(), 2)
	for message: String in messages:
		_assert_translated(message, "save or load result")

func test_npc_schedule_activities_are_translated() -> void:
	var checked := 0
	for profile: NpcProfileData in NpcProfileData.find_all():
		for entry: NpcScheduleEntry in profile.schedule_entries:
			_assert_translated(tr(entry.activity), "activity of %s" % profile.id)
			checked += 1
	assert_gt(checked, 0)

func test_the_townsfolk_page_is_translated() -> void:
	var text := "\n".join(RelationshipState.describe_townsfolk())
	assert_string_contains(text, "天后生日", "farm1's townsfolk tell how far off their birthdays are")
	_assert_translated(text, "townsfolk page")
	var occasions := GameCalendar.find_occasions(WorldClock.day, GameCalendar.current().get_days_per_year())
	assert_false(occasions.is_empty(), "farm1's birthdays are occasions of the calendar")
	for occasion: Dictionary in occasions:
		_assert_translated(String(occasion["text"]), "occasion on day %d" % int(occasion["day"]))

func test_weather_names_are_translated() -> void:
	var weathers := ContentDB.get_entries(WeatherData.KIND)
	assert_eq(weathers.size(), 3)
	for weather: WeatherData in weathers:
		_assert_translated(tr(weather.display_name), "weather %s" % weather.id)

func _contract(objective: StringName) -> Dictionary:
	return {
		"objective_type": String(objective),
		"target_item_id": "berry",
		"required": 2,
		"reward_money": 100,
		"generated_day": WorldClock.day,
		"expires_day": WorldClock.day + 2,
		"accepted": false,
		"progress": 0,
		"completed": false,
		"claimed": false,
	}

func _assert_translated(text: String, what: String) -> void:
	assert_false(text.is_empty(), "%s is empty" % what)
	assert_null(_untranslated_word.search(text), "%s still shows untranslated text: %s" % [what, text])
