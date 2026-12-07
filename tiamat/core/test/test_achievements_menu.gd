extends GutTest

## The game's achievements, from the title and the pause menu
## (`AchievementsMenu`): offered in a game that has any, counting those
## unlocked, showing the unlocked first in the order they were and the locked
## dimmed, one that counts toward a goal showing how far the player is, each
## with its icon, a hidden one keeping to itself until unlocked, and under them
## the records the profile counts; the keys walk through them; it fits each
## view the game is laid out in, with names and descriptions of any length,
## and `ui_cancel` closes it back to the menu that opened it.

const ContentFixture := preload("res://tiamat/core/test/content_fixture.gd")
const MenuFit := preload("res://tiamat/core/test/menu_fit.gd")
const TEST_PATH := "user://test_achievements_menu/profile.json"

var _saved_path: String
var _saved: Dictionary

func before_each() -> void:
	_saved_path = GameProfile.profile_path
	_saved = GameProfile.to_save_data()
	GameProfile.profile_path = TEST_PATH
	GameProfile.load_save_data({})
	ContentFixture.use(self, [
		_achievement(&"fixture_a_first_step", "First Step", "Take a step."),
		_achievement(&"fixture_b_far", "Far Away", "Walk a long way."),
		_achievement(&"fixture_c_secret", "Secret", "Find the secret.", true),
		_achievement(&"fixture_d_last", "Last", "Do it last."),
	])

func after_each() -> void:
	ContentRegistry.active = ContentDB
	GameProfile.load_save_data(_saved)
	GameProfile.profile_path = _saved_path

func test_the_unlocked_come_first_in_their_order_and_a_hidden_one_keeps_to_itself() -> void:
	GameProfile.load_save_data({"profile_version": GameProfileService.PROFILE_VERSION, "achievements": {"fixture_d_last": 100, "fixture_b_far": 200}})
	var pause := _pause()
	pause.open()
	assert_true(pause.achievements_button.visible, "a game with achievements offers them")
	pause.achievements_button.pressed.emit()
	var menu := pause.achievements_menu
	assert_true(menu.visible)
	assert_true(pause.resume_button.disabled, "the pause menu waits under it")
	assert_eq(menu.get_summary(), "2 of 4 unlocked")
	assert_eq(menu.get_entries(), [
		PackedStringArray(["Last", "Do it last."]),
		PackedStringArray(["Far Away", "Walk a long way."]),
		PackedStringArray(["First Step", "Take a step."]),
		PackedStringArray([AchievementsMenu.HIDDEN_NAME, AchievementsMenu.HIDDEN_DESCRIPTION]),
	] as Array[PackedStringArray])
	assert_eq([menu.is_entry_locked(0), menu.is_entry_locked(1), menu.is_entry_locked(2), menu.is_entry_locked(3)], [false, false, true, true])
	assert_true(get_viewport().gui_get_focus_owner() is MenuEntry, "the keys start on the first")
	var cancel := InputEventAction.new()
	cancel.action = &"ui_cancel"
	cancel.pressed = true
	menu._unhandled_input(cancel)
	assert_false(menu.visible, "cancel closes it")
	assert_true(pause.visible, "and leaves the pause menu open")
	assert_false(pause.resume_button.disabled)
	assert_true(pause.achievements_button.has_focus())
	GameProfile.unlock(&"fixture_c_secret")
	pause.achievements_button.pressed.emit()
	assert_eq(menu.get_summary(), "3 of 4 unlocked")
	assert_eq(menu.get_entries()[2], PackedStringArray(["Secret", "Find the secret."]), "unlocked, a hidden one shows itself")
	pause.close()
	assert_false(menu.visible, "closing the pause menu closes it")

func test_the_locked_follow_their_order_after_the_unlocked() -> void:
	AchievementData.find(&"fixture_a_first_step").order = 20
	AchievementData.find(&"fixture_d_last").order = -10
	var ids := func() -> Array: return AchievementsMenu.in_order().map(func(achievement: AchievementData) -> StringName: return achievement.id)
	assert_eq(ids.call(), [&"fixture_d_last", &"fixture_b_far", &"fixture_c_secret", &"fixture_a_first_step"], "the lower order first, then by id")
	GameProfile.unlock(&"fixture_a_first_step")
	assert_eq(ids.call(), [&"fixture_a_first_step", &"fixture_d_last", &"fixture_b_far", &"fixture_c_secret"], "the unlocked still first")

func test_a_locked_one_shows_how_far_the_player_is_and_each_its_icon() -> void:
	var counting := _achievement(&"fixture_e_runner", "Runner", "Run ten times.")
	counting.progress_flag = &"fixture_runs"
	counting.goal = 10
	counting.icon = GradientTexture2D.new()
	var secret := _achievement(&"fixture_f_secret", "Secret", "Find it.", true)
	secret.icon = GradientTexture2D.new()
	ContentFixture.use(self, [counting, secret])
	GameProfile.add_int(&"fixture_runs", 4)
	var pause := _pause()
	pause.open()
	pause.achievements_button.pressed.emit()
	var menu := pause.achievements_menu
	assert_eq(menu.get_entries()[0], PackedStringArray(["Runner", "Run ten times.", "4 / 10"]))
	assert_almost_eq(menu.get_entry_progress(0), 0.4, 0.001, "and a bar filled as far")
	assert_eq(menu.get_entry_progress(1), -1.0, "a hidden one shows no bar")
	assert_eq(menu.get_entry_icon(0), counting.icon)
	assert_eq(menu.get_entry_icon(1), null, "a hidden one keeps its icon to itself")
	menu.close()
	GameProfile.add_int(&"fixture_runs", 6)
	pause.achievements_button.pressed.emit()
	assert_eq(menu.get_summary(), "1 of 2 unlocked")
	assert_eq(menu.get_entries()[0], PackedStringArray(["Runner", "Run ten times."]), "unlocked, it shows no count")
	assert_eq(menu.get_entry_progress(0), -1.0, "nor a bar")
	pause.close()

func test_records_show_under_the_achievements_with_what_the_profile_counts() -> void:
	ContentFixture.use(self, [
		_achievement(&"fixture_a_first_step", "First Step", "Take a step."),
		_record(&"fixture_runs", "Runs", 20),
		_record(&"fixture_depth", "Deepest", 10),
	])
	GameProfile.add_int(&"fixture_runs", 7)
	var pause := _pause()
	pause.open()
	pause.achievements_button.pressed.emit()
	var menu := pause.achievements_menu
	assert_eq(menu.get_records(), PackedStringArray(["Deepest: 0", "Runs: 7"]), "in their order, each as the profile counts it")
	assert_eq(menu.get_entries().size(), 1, "the records are not achievements")
	pause.close()

func test_a_record_of_a_time_reads_as_minutes_and_seconds() -> void:
	var fastest := _record(&"fixture_fastest", "Fastest", 0)
	fastest.shows_time = true
	ContentFixture.use(self, [fastest])
	assert_eq(fastest.get_value_text(), "-", "a dash until a time is kept")
	GameProfile.lower_int(&"fixture_fastest", 75)
	assert_eq(fastest.get_value_text(), "1:15")
	GameProfile.set_flag(&"fixture_fastest", 3725)
	assert_eq(fastest.get_value_text(), "1:02:05", "hours too, past one")
	var pause := _pause()
	pause.open()
	pause.achievements_button.pressed.emit()
	assert_eq(pause.achievements_menu.get_records(), PackedStringArray(["Fastest: 1:02:05"]))
	pause.close()

func test_a_game_with_records_alone_offers_them() -> void:
	ContentFixture.use(self, [_record(&"fixture_runs", "Runs", 0)])
	var pause := _pause()
	pause.open()
	assert_true(pause.achievements_button.visible)
	pause.achievements_button.pressed.emit()
	var menu := pause.achievements_menu
	assert_eq(menu.get_records(), PackedStringArray(["Runs: 0"]))
	assert_false(menu.get_node("%Summary").visible, "no count of achievements it has none of")
	assert_true(get_viewport().gui_get_focus_owner() is MenuEntry, "the keys start on the first record")
	pause.close()

func test_a_game_without_achievements_offers_none() -> void:
	ContentFixture.use(self, [])
	var pause := _pause()
	pause.open()
	assert_false(pause.achievements_button.visible)
	pause.close()
	var title := (load("res://tiamat/core/ui/title_screen.tscn") as PackedScene).instantiate() as GameTitleScreen
	add_child_autofree(title)
	assert_false(title.achievements_button.visible)

func test_the_title_opens_them_and_the_keys_walk_through_them() -> void:
	var title := (load("res://tiamat/core/ui/title_screen.tscn") as PackedScene).instantiate() as GameTitleScreen
	add_child_autofree(title)
	assert_true(title.achievements_button.visible)
	title.achievements_button.pressed.emit()
	var menu := title.achievements_menu
	assert_true(menu.visible)
	assert_true(title.new_game_button.disabled, "the title waits under it")
	await get_tree().process_frame
	var first := get_viewport().gui_get_focus_owner()
	assert_true(first is MenuEntry)
	var down := InputEventAction.new()
	down.action = &"ui_down"
	down.pressed = true
	get_viewport().push_input(down)
	await get_tree().process_frame
	var second := get_viewport().gui_get_focus_owner()
	assert_true(second is MenuEntry and second != first, "down goes to the next")
	menu.close()
	assert_false(title.new_game_button.disabled)
	assert_true(title.achievements_button.has_focus())

func test_the_achievements_fit_each_view() -> void:
	ContentFixture.use(self, [
		_achievement(&"fixture_a_first_step", "A Fixture Achievement Of A Rather Long Name For The Patient",
			"Take a step, and then another, and keep on walking until the road runs out beneath you."),
		_achievement(&"fixture_c_secret", "Secret", "Find the secret.", true),
		_record(&"fixture_runs", "A Fixture Record Of A Rather Long Name For The Patient", 20),
	])
	GameProfile.load_save_data({"profile_version": GameProfileService.PROFILE_VERSION, "achievements": {"fixture_a_first_step": 100}})
	var pause := _pause()
	pause.open()
	pause.achievements_button.pressed.emit()
	await wait_process_frames(2)
	assert_eq(MenuFit.find_unreachable(pause.achievements_menu), PackedStringArray())
	assert_eq(await MenuFit.find_overflow_in_views(pause.achievements_menu), PackedStringArray())
	pause.close()

func _pause() -> PauseMenu:
	var menu := (load("res://tiamat/core/ui/pause_menu.tscn") as PackedScene).instantiate() as PauseMenu
	add_child_autofree(menu)
	return menu

func _record(id: StringName, title: String, order: int) -> RecordData:
	var record := RecordData.new()
	record.id = id
	record.display_name = title
	record.flag = id
	record.order = order
	return record

func _achievement(id: StringName, title: String, description: String, hidden := false) -> AchievementData:
	var achievement := AchievementData.new()
	achievement.id = id
	achievement.display_name = title
	achievement.description = description
	achievement.hidden = hidden
	return achievement
