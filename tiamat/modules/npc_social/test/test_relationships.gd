extends GutTest

const ContentFixture := preload("res://tiamat/core/test/content_fixture.gd")

var _inventory_snapshot: Dictionary
var _clock_snapshot: Dictionary
var _relationships_snapshot: Dictionary
var _memory_snapshot: Dictionary
var _profile: NpcProfileData

func before_each() -> void:
	_inventory_snapshot = InventoryState.to_save_data()
	_clock_snapshot = WorldClock.to_save_data()
	_relationships_snapshot = RelationshipState.to_save_data()
	_memory_snapshot = NpcMemory.to_save_data()
	InventoryState.clear()
	_profile = NpcProfileData.new()
	_profile.id = &"fixture_npc"
	_profile.display_name = "Fixture"
	_profile.birthday_season = "Spring"
	_profile.birthday_day = 14
	_profile.loved_items = [&"fixture_berry"]
	_profile.liked_items = [&"fixture_radish"]
	_profile.disliked_items = [&"fixture_twig"]
	ContentFixture.use(self, [_profile, _item(&"fixture_berry"), _item(&"fixture_radish"), _item(&"fixture_twig"),
		_location(&"fixture_square", "Fixture Square"), _location(&"fixture_home", "Fixture Home")])
	# The default friendship counts, whatever the game running the tests sets.
	ContentFixture.use_settings(self, [NpcSocialSettings.new()])

func after_each() -> void:
	# The game's content is active again before the inventory loads its items,
	# and its settings before the friendships load, held to its hearts.
	ContentRegistry.active = ContentDB
	ContentFixture.restore_definition()
	WorldClock.load_save_data(_clock_snapshot)
	RelationshipState.load_save_data(_relationships_snapshot)
	NpcMemory.load_save_data(_memory_snapshot)
	InventoryState.load_save_data(_inventory_snapshot)

func test_a_game_counts_friendship_in_its_own_hearts() -> void:
	var settings := NpcSocialSettings.new()
	settings.points_per_heart = 100
	settings.max_hearts = 5
	settings.talk_points = 30
	ContentFixture.use_settings(self, [settings])
	var state := RelationshipManager.new()
	add_child_autofree(state)
	assert_true(state.record_talk(&"fixture_npc"))
	assert_eq(state.get_points(&"fixture_npc"), 30, "a day's first talk gives the game's points")
	state.add_friendship(&"fixture_npc", 1000)
	assert_eq(state.get_points(&"fixture_npc"), 500, "a friendship stops at the game's most hearts")
	assert_eq(state.get_hearts(&"fixture_npc"), 5)
	assert_eq(state.get_heart_progress(&"fixture_npc"), 1.0)
	state.add_friendship(&"fixture_npc", -280)
	assert_eq(state.get_hearts(&"fixture_npc"), 2, "a heart is the game's points")
	state.load_save_data({"points": {"fixture_npc": 9999}})
	assert_eq(state.get_points(&"fixture_npc"), 500, "a save holds no more than the game's most")

func test_settings_that_count_no_friendship_are_a_problem() -> void:
	var settings := NpcSocialSettings.new()
	settings.points_per_heart = 0
	settings.max_hearts = 0
	settings.talk_points = -1
	assert_eq(settings.find_problems(ContentRegistry.active), PackedStringArray([
		"a heart takes 0 friendship points",
		"a friendship reaches 0 hearts",
		"a talk takes friendship away",
	]))
	assert_eq(NpcSocialSettings.new().find_problems(ContentRegistry.active), PackedStringArray(), "the defaults are fine")

func test_profile_scores_loved_liked_and_disliked_gifts() -> void:
	assert_eq(_profile.friendship_for_gift(ItemData.find(&"fixture_berry")), 80)
	assert_eq(_profile.friendship_for_gift(ItemData.find(&"fixture_radish")), 45)
	assert_eq(_profile.friendship_for_gift(ItemData.find(&"fixture_twig")), -20)

func test_birthdays_are_calendar_based_and_double_gift_friendship() -> void:
	assert_true(_profile.is_birthday(14))
	assert_false(_profile.is_birthday(13))
	WorldClock.set_time(14, 10 * 60)
	InventoryState.add_item_by_id(&"fixture_berry", 1)
	var state := RelationshipManager.new()
	add_child_autofree(state)
	assert_eq(state.give_gift(_profile, &"fixture_berry"), 160)
	assert_eq(state.get_points(&"fixture_npc"), 160)

func test_a_game_sets_what_each_gift_and_a_birthday_give() -> void:
	var settings := NpcSocialSettings.new()
	settings.loved_gift_points = 100
	settings.disliked_gift_points = -5
	settings.birthday_gift_scale = 3.0
	ContentFixture.use_settings(self, [settings])
	assert_eq(_profile.friendship_for_gift(ItemData.find(&"fixture_berry")), 100, "a loved gift gives the game's points")
	assert_eq(_profile.friendship_for_gift(ItemData.find(&"fixture_twig")), -5, "and a disliked one")
	WorldClock.set_time(14, 10 * 60)
	InventoryState.add_item_by_id(&"fixture_berry", 1)
	var state := RelationshipManager.new()
	add_child_autofree(state)
	assert_eq(state.give_gift(_profile, &"fixture_berry"), 300, "a birthday counts it three times")
	assert_eq(state.describe_birthday(_profile), "Their birthday: a gift counts 3 times")
	settings.birthday_gift_scale = 1.5
	assert_eq(state.describe_birthday(_profile), "Their birthday: a gift counts 1.5 times")
	settings.birthday_gift_scale = 1.0
	assert_eq(state.describe_birthday(_profile), "It is their birthday", "one that counts as any other day says only whose it is")
	settings.birthday_gift_scale = 0.5
	assert_eq(settings.find_problems(ContentRegistry.active), PackedStringArray(["a birthday makes a gift count for less"]))

func test_the_birthdays_ahead_come_soonest_first() -> void:
	var early := NpcProfileData.new()
	early.id = &"fixture_early"
	early.birthday_season = "Spring"
	early.birthday_day = 3
	var none := NpcProfileData.new()
	none.id = &"fixture_none"
	ContentFixture.use(self, [_profile, early, none])
	assert_eq(_profile.next_birthday(1, 28), 14)
	assert_eq(_profile.next_birthday(15, 10), -1, "none in the days asked")
	var upcoming := NpcProfileData.find_upcoming_birthdays(1, 28)
	assert_eq(upcoming.map(func(entry: Dictionary) -> StringName: return (entry["profile"] as NpcProfileData).id), [&"fixture_early", &"fixture_npc"])
	assert_eq(upcoming.map(func(entry: Dictionary) -> int: return int(entry["day"])), [3, 14])
	early.display_name = "Early"
	assert_eq(GameCalendar.find_occasions(1, 28), [{"day": 3, "text": "Early's birthday"}, {"day": 14, "text": "Fixture's birthday"}] as Array[Dictionary],
		"the module tells the birthdays to the calendar's pages")

func test_only_the_first_talk_of_a_day_counts() -> void:
	WorldClock.set_time(3, 10 * 60)
	var state := RelationshipManager.new()
	add_child_autofree(state)
	assert_true(state.record_talk(&"fixture_npc"), "the first talk today")
	assert_false(state.record_talk(&"fixture_npc"), "a second talk the same day")
	assert_eq(state.get_points(&"fixture_npc"), 10, "only the first adds friendship")
	WorldClock.set_time(4, 10 * 60)
	assert_true(state.record_talk(&"fixture_npc"), "the next day's first talk")

func test_gift_daily_limit_blocks_item_removed_reentrancy() -> void:
	WorldClock.set_time(1, 10 * 60)
	InventoryState.add_item_by_id(&"fixture_berry", 2)
	var state := RelationshipManager.new()
	add_child_autofree(state)
	var observed := {"entered": false, "inner_delta": -999}
	var reenter := func(_item_id: StringName, _quantity: int) -> void:
		if bool(observed["entered"]):
			return
		observed["entered"] = true
		observed["inner_delta"] = state.give_gift(_profile, &"fixture_berry")
	InventoryState.item_removed.connect(reenter)
	var outer_delta := state.give_gift(_profile, &"fixture_berry")
	if InventoryState.item_removed.is_connected(reenter):
		InventoryState.item_removed.disconnect(reenter)
	assert_eq(outer_delta, _profile.friendship_for_gift(ItemData.find(&"fixture_berry")))
	assert_eq(int(observed["inner_delta"]), 0)
	assert_eq(InventoryState.get_quantity(&"fixture_berry"), 1)
	assert_eq(state.get_points(&"fixture_npc"), outer_delta)

func test_relationship_load_sanitizes_points_and_future_daily_markers() -> void:
	WorldClock.set_time(12, 10 * 60)
	var state := RelationshipManager.new()
	add_child_autofree(state)
	state.load_save_data({
		"points": {"fixture_npc": 999999, "fixture_other_npc": -300},
		"last_talk_day": {"fixture_npc": 9999, "fixture_other_npc": -2},
		"last_gift_day": {"fixture_npc": 7777, "fixture_other_npc": -4},
	})
	assert_eq(state.get_points(&"fixture_npc"), NpcSocialSettings.current().max_points())
	assert_eq(state.get_points(&"fixture_other_npc"), 0)
	var saved := state.to_save_data()
	assert_eq(int((saved["last_talk_day"] as Dictionary).get("fixture_npc", -1)), 12)
	assert_eq(int((saved["last_talk_day"] as Dictionary).get("fixture_other_npc", -1)), 0)
	assert_eq(int((saved["last_gift_day"] as Dictionary).get("fixture_npc", -1)), 12)
	assert_eq(int((saved["last_gift_day"] as Dictionary).get("fixture_other_npc", -1)), 0)

func test_profile_tells_how_it_takes_a_gift() -> void:
	assert_eq(_profile.taste_of(ItemData.find(&"fixture_berry")), NpcProfileData.Taste.LOVED)
	assert_eq(_profile.taste_of(ItemData.find(&"fixture_radish")), NpcProfileData.Taste.LIKED)
	assert_eq(_profile.taste_of(ItemData.find(&"fixture_twig")), NpcProfileData.Taste.DISLIKED)
	assert_eq(_profile.taste_of(_item(&"fixture_pebble")), NpcProfileData.Taste.NEUTRAL)

func test_a_gift_tells_how_the_npc_takes_it_and_the_save_keeps_it() -> void:
	WorldClock.set_time(3, 10 * 60)
	for item_id: StringName in [&"fixture_berry", &"fixture_radish", &"fixture_twig"]:
		InventoryState.add_item_by_id(item_id, 1)
	var state := RelationshipManager.new()
	add_child_autofree(state)
	assert_eq(state.get_known_taste(&"fixture_npc", &"fixture_berry"), -1, "nothing is known before a gift")
	assert_eq(state.describe_known_tastes(&"fixture_npc"), PackedStringArray())
	assert_false(state.has_given_gift_today(&"fixture_npc"))
	state.give_gift(_profile, &"fixture_twig")
	assert_true(state.has_given_gift_today(&"fixture_npc"))
	WorldClock.set_time(4, 10 * 60)
	assert_false(state.has_given_gift_today(&"fixture_npc"), "a new day takes another gift")
	state.give_gift(_profile, &"fixture_berry")
	WorldClock.set_time(5, 10 * 60)
	state.give_gift(_profile, &"fixture_radish")
	assert_eq(state.get_known_taste(&"fixture_npc", &"fixture_berry"), NpcProfileData.Taste.LOVED)
	var told := PackedStringArray([tr("Loves: %s") % "Fixture Berry", tr("Likes: %s") % "Fixture Radish", tr("Dislikes: %s") % "Fixture Twig"])
	assert_eq(state.describe_known_tastes(&"fixture_npc"), told, "the best first")
	assert_eq(state.describe_known_takers(&"fixture_twig"), PackedStringArray([tr("%s dislikes it") % "Fixture"]))
	assert_eq(state.describe_known_takers(&"fixture_pebble"), PackedStringArray(), "an item never given")
	var saved := state.to_save_data()
	(saved["known_tastes"] as Dictionary)["fixture_npc"]["fixture_pebble"] = 9
	(saved["known_tastes"] as Dictionary)["fixture_other_npc"] = "not tastes"
	var restored := RelationshipManager.new()
	add_child_autofree(restored)
	restored.load_save_data(JSON.parse_string(JSON.stringify(saved)))
	assert_eq(restored.describe_known_tastes(&"fixture_npc"), told, "a save keeps what the gifts told")
	assert_eq(restored.get_known_taste(&"fixture_npc", &"fixture_pebble"), -1, "a taste out of range is dropped")
	restored.load_save_data({"points": {}})
	assert_eq(restored.describe_known_tastes(&"fixture_npc"), PackedStringArray(), "a save from before tastes were kept")

func test_the_townsfolk_page_tells_where_each_npc_is_now() -> void:
	_profile.default_location_id = &"fixture_home"
	_profile.schedule_entries = [_entry(8 * 60, &"fixture_square", "Morning walk"), _entry(18 * 60, &"", "Supper")]
	WorldClock.set_time(3, 9 * 60)
	assert_eq(_profile.describe_whereabouts(), "Fixture Square · Morning walk")
	WorldClock.set_time(3, 19 * 60)
	assert_eq(_profile.describe_whereabouts(), "Fixture Home · Supper", "an entry without a location is at the default one")
	WorldClock.set_time(4, 6 * 60)
	assert_eq(_profile.describe_whereabouts(), "Fixture Home · Supper", "before the day's first entry, where the day before left them")
	var state := RelationshipManager.new()
	add_child_autofree(state)
	assert_eq(state.describe_townsfolk(), PackedStringArray(["Fixture — Villager · 0 hearts", "  Now: Fixture Home · Supper", "  Birthday in 10 days: Spring 14"]))
	assert_true(PauseMenu.get_page_ids().has(&"townsfolk"), "the module adds the page")
	_profile.schedule_entries = []
	_profile.birthday_season = ""
	assert_eq(state.describe_day(_profile), PackedStringArray(), "nothing to tell of one without a schedule, birthday, talk or gift")

func test_the_townsfolk_page_counts_the_days_to_each_birthday() -> void:
	var state := RelationshipManager.new()
	add_child_autofree(state)
	WorldClock.set_time(13, 10 * 60)
	assert_eq(state.describe_birthday(_profile), "Birthday in 1 day: Spring 14")
	WorldClock.set_time(14, 10 * 60)
	assert_eq(state.describe_birthday(_profile), "Their birthday: a gift counts twice", "a birthday today")
	assert_eq(state.describe_day(_profile), PackedStringArray(["Their birthday: a gift counts twice"]))
	WorldClock.set_time(15, 10 * 60)
	var year := GameCalendar.current().get_days_per_year()
	assert_eq(state.describe_birthday(_profile), "Birthday in %d days: Spring 14, Year 2" % (year - 1), "the next one is a year on")
	_profile.birthday_season = ""
	assert_eq(state.describe_birthday(_profile), "", "an NPC without a birthday")

func test_a_villager_that_offers_gifts_asks_to_talk_or_give_one() -> void:
	WorldClock.set_time(3, 10 * 60)
	var npc := (load("res://tiamat/modules/npc_social/npc/villager.tscn") as PackedScene).instantiate() as GameNpc
	npc.profile = _profile
	npc.offers_gifts = true
	add_child_autofree(npc)
	assert_false(npc.can_take_gift(), "nothing carried to give")
	InventoryState.add_item_by_id(&"fixture_berry", 2)
	InventoryState.add_item_by_id(&"fixture_twig", 1)
	assert_true(npc.can_take_gift())
	npc.interactable.interacted.emit(self)
	var menu := ChoiceMenu.of(npc)
	assert_not_null(menu, "speaking to them asks first")
	if menu == null:
		return
	assert_eq(menu.get_choice_ids(), [GameNpc.TALK, GameNpc.GIFT] as Array[StringName])
	assert_true(menu.choose(GameNpc.GIFT))
	assert_true(menu.is_open(), "then which gift")
	assert_eq(menu.get_choice_ids(), [&"fixture_berry", &"fixture_twig"] as Array[StringName], "each gift carried")
	assert_true(menu.choose(&"fixture_berry"))
	assert_eq(RelationshipState.get_known_taste(&"fixture_npc", &"fixture_berry"), NpcProfileData.Taste.LOVED, "the gift given")
	assert_eq(InventoryState.get_quantity(&"fixture_berry"), 1)
	assert_false(npc.can_take_gift(), "one gift a day")
	npc.interactable.interacted.emit(self)
	assert_false(menu.is_open(), "so the next word is a talk")
	for balloon: Node in get_tree().root.find_children("*", "DialogueBalloon", true, false):
		balloon.free()
	InputLock.unlock(DialogueService.LOCK)

func test_a_villager_that_offers_gifts_talks_when_the_player_picks_talk() -> void:
	WorldClock.set_time(3, 10 * 60)
	var npc := (load("res://tiamat/modules/npc_social/npc/villager.tscn") as PackedScene).instantiate() as GameNpc
	npc.profile = _profile
	npc.offers_gifts = true
	add_child_autofree(npc)
	InventoryState.add_item_by_id(&"fixture_berry", 1)
	var talked: Array[StringName] = []
	var on_talked := func(npc_id: StringName, _first: bool) -> void: talked.append(npc_id)
	NpcSocialEvents.npc_talked.connect(on_talked)
	npc.interactable.interacted.emit(self)
	assert_true(ChoiceMenu.of(npc).choose(GameNpc.TALK))
	NpcSocialEvents.npc_talked.disconnect(on_talked)
	assert_eq(talked, [&"fixture_npc"] as Array[StringName], "the talk counts as today's")
	assert_eq(InventoryState.get_quantity(&"fixture_berry"), 1, "and gives nothing")
	for balloon: Node in get_tree().root.find_children("*", "DialogueBalloon", true, false):
		balloon.free()
	InputLock.unlock(DialogueService.LOCK)

func test_relationship_points_are_bounded_and_persist() -> void:
	var state := RelationshipManager.new()
	add_child_autofree(state)
	state.add_friendship(&"fixture_npc", 600)
	assert_eq(state.get_points(&"fixture_npc"), 600)
	assert_eq(state.get_hearts(&"fixture_npc"), 2)

	var restored := RelationshipManager.new()
	add_child_autofree(restored)
	restored.load_save_data(state.to_save_data())
	assert_eq(restored.get_points(&"fixture_npc"), 600)

func test_the_hearts_are_counted_in_the_players_language() -> void:
	assert_eq(tr_n("%d heart", "%d hearts", 1) % 1, "1 heart")
	assert_eq(tr_n("%d heart", "%d hearts", 3) % 3, "3 hearts")
	TranslationServer.set_locale("zh_CN")
	var chinese := tr_n("%d heart", "%d hearts", 3) % 3
	TranslationServer.set_locale(GameLocales.SOURCE)
	assert_eq(chinese, "3 颗心", "Chinese has one form for every count")

## A giftable item (a gift is no tool or seed).
func _item(id: StringName) -> ItemData:
	var item := ItemData.new()
	item.id = id
	item.display_name = String(id).capitalize()
	item.kind = ItemData.Kind.GIFT
	return item

static func _location(id: StringName, display_name: String) -> WorldLocationData:
	var location := WorldLocationData.new()
	location.id = id
	location.display_name = display_name
	return location

static func _entry(minute: int, location_id: StringName, activity: String) -> NpcScheduleEntry:
	var entry := NpcScheduleEntry.new()
	entry.minute_of_day = minute
	entry.location_id = location_id
	entry.activity = activity
	return entry
