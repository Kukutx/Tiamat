extends GutTest

## The hotbar's slots (`HotbarService`): saved and loaded, and picked by a
## press on the HUD's line (`HotbarLine`), which underlines the slot in hand
## and, too narrow for every slot, keeps that one in view.

const ContentFixture := preload("res://tiamat/core/test/content_fixture.gd")

func before_each() -> void:
	ContentFixture.use(self, [_item(&"fixture_pick"), _item(&"fixture_hoe"), _item(&"fixture_rod"), _item(&"fixture_net")])

func after_each() -> void:
	# GUT frees the fixture content only after this hook.
	ContentRegistry.active = ContentDB

func test_hotbar_round_trip() -> void:
	var hotbar := HotbarService.new()
	add_child_autofree(hotbar)
	assert_true(hotbar.set_slot_item(2, &"fixture_pick"))
	hotbar.select_slot(2)
	var restored := HotbarService.new()
	add_child_autofree(restored)
	restored.load_save_data(hotbar.to_save_data())
	assert_eq(restored.selected_slot, 2)
	assert_eq(restored.get_selected_item_id(), &"fixture_pick")
	assert_eq(restored.get_selected_item(), ItemData.find(&"fixture_pick"))

func test_removed_legacy_hotbar_item_is_cleared_without_touching_inventory_payload() -> void:
	var hotbar := HotbarService.new()
	add_child_autofree(hotbar)
	hotbar.load_save_data({
		"selected_slot": 0,
		"slots": ["removed_item", "fixture_hoe", "", "", "", "", "", "", ""],
	})
	assert_eq(hotbar.slots[0], &"")
	assert_eq(hotbar.slots[1], &"fixture_hoe")
	assert_eq(hotbar.get_selected_item_id(), &"")
	assert_null(hotbar.get_selected_item())

func test_a_slot_saved_as_no_text_loads_empty() -> void:
	var settings := ItemsSettings.new()
	settings.hotbar_slots = 5
	ContentFixture.use_settings(self, [settings])
	var hotbar := HotbarService.new()
	add_child_autofree(hotbar)
	hotbar.load_save_data({
		"selected_slot": 0,
		"slots": [null, 5, {"id": "fixture_pick"}, ["fixture_hoe"], "fixture_rod"],
	})
	assert_eq(hotbar.slots, [&"", &"", &"", &"", &"fixture_rod"] as Array[StringName], "a slot a hand edit left no text is empty")

func test_a_game_gives_its_hotbar_as_many_slots_as_it_sets() -> void:
	var settings := ItemsSettings.new()
	settings.hotbar_slots = 4
	settings.start_hotbar.assign([&"fixture_pick", &"", &"fixture_hoe"])
	ContentFixture.use_settings(self, [settings])
	var hotbar := HotbarService.new()
	add_child_autofree(hotbar)
	hotbar.reset_new_game()
	assert_eq(hotbar.slots, [&"fixture_pick", &"", &"fixture_hoe", &""] as Array[StringName], "a new game's start, padded to its four")
	hotbar.load_save_data({"selected_slot": 7, "slots": ["fixture_rod", "", "", "", "", "", "", "fixture_net", ""]})
	assert_eq(hotbar.slots, [&"fixture_rod", &"", &"", &""] as Array[StringName], "a save of nine keeps its first four")
	assert_eq(hotbar.selected_slot, 3, "and the slot in hand is one of them")
	hotbar.load_save_data({"selected_slot": 0, "slots": ["fixture_net"]})
	assert_eq(hotbar.slots.size(), 4, "a shorter save is padded")

func test_a_start_hotbar_longer_than_the_hotbar_is_a_problem() -> void:
	var settings := ItemsSettings.new()
	settings.hotbar_slots = 2
	settings.start_hotbar.assign([&"fixture_pick", &"fixture_hoe", &"fixture_rod"])
	assert_eq(settings.find_problems(ContentRegistry.active), PackedStringArray(["the start hotbar fills 3 slots of the hotbar's 2"]))
	settings.hotbar_slots = 3
	assert_eq(settings.find_problems(ContentRegistry.active), PackedStringArray())

func test_a_press_on_a_slot_of_the_hud_line_picks_it() -> void:
	var saved := Hotbar.to_save_data()
	Hotbar.load_save_data({"selected_slot": 0, "slots": ["fixture_pick", "", "fixture_hoe", "", "", "", "", "", ""]})
	var line := HotbarLine.new()
	add_child_autofree(line)
	line.size = Vector2(400, 20)
	line.refresh()
	assert_eq(line.text, ">1:Fixture Pick x0   3:Fixture Hoe x0")
	assert_eq(line.mouse_filter, Control.MOUSE_FILTER_PASS, "a press beside the slots passes on to the game")
	var font := line.get_theme_font(&"font")
	var font_size := line.get_theme_font_size(&"font_size")
	var first := font.get_string_size(">1:Fixture Pick x0", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var gap := font.get_string_size(HotbarService.PART_SEPARATOR, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	assert_eq(line.get_slot_at(first / 2.0), 0)
	assert_eq(line.get_slot_at(first + gap * 0.25), 0, "a press just past a part is still the part's")
	assert_eq(line.get_slot_at(first + gap + 4.0), 2)
	assert_eq(line.get_slot_at(390.0), -1, "nothing past the last slot")
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = Vector2(first + gap + 4.0, 8.0)
	line._gui_input(press)
	assert_eq(Hotbar.selected_slot, 2, "a press picks the slot")
	line.refresh()
	var hoe_at := line.text.find(">3:Fixture Hoe x0")
	var hoe_from := font.get_string_size(line.text.left(hoe_at), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var hoe_to := font.get_string_size(line.text.left(hoe_at + ">3:Fixture Hoe x0".length()), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	assert_eq(line.get_selected_span(), Vector2(hoe_from, hoe_to), "the slot in hand is underlined, as wide as its text")
	Hotbar.select_slot(1)
	assert_eq(line.get_selected_span(), Vector2.ZERO, "an empty slot in hand underlines nothing")
	Hotbar.select_slot(2)
	InputLock.lock(&"fixture_menu")
	press.position = Vector2(first / 2.0, 8.0)
	line._gui_input(press)
	InputLock.unlock(&"fixture_menu")
	assert_eq(Hotbar.selected_slot, 2, "not while the player cannot act")
	Hotbar.load_save_data(saved)

func test_a_line_too_narrow_for_every_slot_keeps_the_slot_in_hand_in_view() -> void:
	var saved := Hotbar.to_save_data()
	Hotbar.load_save_data({"selected_slot": 3, "slots": ["fixture_pick", "fixture_hoe", "fixture_rod", "fixture_net", "", "", "", "", ""]})
	var line := HotbarLine.new()
	line.clip_text = true
	add_child_autofree(line)
	var font := line.get_theme_font(&"font")
	var font_size := line.get_theme_font_size(&"font_size")
	var gap := HotbarService.PART_SEPARATOR
	var kept := gap.join([HotbarLine.LEFT_OUT, " 3:Fixture Rod x0", ">4:Fixture Net x0"])
	line.size = Vector2(font.get_string_size(kept, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x + 2.0, 20)
	line.refresh()
	assert_eq(line.text, kept, "the slots before the one in hand that leave it no room are left out")
	var left_out := font.get_string_size(HotbarLine.LEFT_OUT, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	assert_eq(line.get_slot_at(left_out / 2.0), 1, "a press on what stands for them picks the last one left out")
	var span := line.get_selected_span()
	assert_lt(span.x, span.y)
	assert_lte(span.y, line.size.x, "the slot in hand is underlined in view")
	Hotbar.select_slot(1)
	line.refresh()
	assert_true(line.text.contains(">2:Fixture Hoe x0"), "the slot picked comes into view: %s" % line.text)
	assert_lte(line.get_selected_span().y, line.size.x)
	Hotbar.select_slot(0)
	line.refresh()
	assert_true(line.text.begins_with(">1:Fixture Pick x0"), "the first slot in hand: the line begins at it, and the end is cut")
	var every := gap.join([">1:Fixture Pick x0", " 2:Fixture Hoe x0", " 3:Fixture Rod x0", " 4:Fixture Net x0"])
	assert_eq(line.text, every)
	Hotbar.select_slot(3)
	line.size.x = font.get_string_size(every, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x + 2.0
	await get_tree().process_frame
	assert_eq(line.text, gap.join([" 1:Fixture Pick x0", " 2:Fixture Hoe x0", " 3:Fixture Rod x0", ">4:Fixture Net x0"]), "a line grown wide enough shows every slot again")
	line.clip_text = false
	line.size.x = 40.0
	line.refresh()
	assert_true(line.text.begins_with(" 1:Fixture Pick x0"), "a line that does not cut its text shows every slot")
	Hotbar.load_save_data(saved)

func test_a_line_cut_after_the_slot_in_hand_leaves_room_for_its_ellipsis() -> void:
	var saved := Hotbar.to_save_data()
	Hotbar.load_save_data({"selected_slot": 1, "slots": ["fixture_pick", "fixture_hoe", "fixture_rod", "fixture_net", "", "", "", "", ""]})
	var line := HotbarLine.new()
	line.clip_text = true
	line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	add_child_autofree(line)
	var font := line.get_theme_font(&"font")
	var font_size := line.get_theme_font_size(&"font_size")
	var width := func(text: String) -> float: return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var gap := HotbarService.PART_SEPARATOR
	# The slot in hand ends at the edge, and the slots after it are cut.
	line.size = Vector2(width.call(gap.join([" 1:Fixture Pick x0", ">2:Fixture Hoe x0"])) + 1.0, 20)
	line.refresh()
	assert_true(line.text.begins_with(HotbarLine.LEFT_OUT), "the slot before it is left out: %s" % line.text)
	var through := line.text.left(line.text.find(">2:Fixture Hoe x0") + ">2:Fixture Hoe x0".length())
	assert_lte(width.call(through) + width.call(HotbarLine.LEFT_OUT), line.size.x, "the slot in hand and the ellipsis after it both fit")
	line.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	line.refresh()
	assert_true(line.text.begins_with(" 1:Fixture Pick x0"), "with no ellipsis to make room for, the slot in hand fits as it is")
	Hotbar.load_save_data(saved)

func test_a_press_finds_the_slot_the_line_shows_until_it_tells_again() -> void:
	var saved := Hotbar.to_save_data()
	Hotbar.load_save_data({"selected_slot": 3, "slots": ["fixture_pick", "fixture_hoe", "fixture_rod", "fixture_net", "", "", "", "", ""]})
	var line := HotbarLine.new()
	line.clip_text = true
	add_child_autofree(line)
	var font := line.get_theme_font(&"font")
	var font_size := line.get_theme_font_size(&"font_size")
	var gap := HotbarService.PART_SEPARATOR
	line.size = Vector2(font.get_string_size(gap.join([HotbarLine.LEFT_OUT, " 3:Fixture Rod x0", ">4:Fixture Net x0"]), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x + 2.0, 20)
	line.refresh()
	var on_left_out := font.get_string_size(HotbarLine.LEFT_OUT, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x / 2.0
	Hotbar.select_slot(line.get_slot_at(on_left_out))
	assert_eq(Hotbar.selected_slot, 1)
	assert_eq(line.get_slot_at(on_left_out), 1, "a second press before the line tells again finds what it still shows")
	Hotbar.load_save_data(saved)

func test_a_screen_reader_is_told_the_slot_picked() -> void:
	Hotbar.reset_new_game()
	var line: HotbarLine = add_child_autofree(HotbarLine.new())
	Hotbar.set_slot_item(1, &"fixture_hoe")
	Hotbar.set_slot_item(2, &"")
	var spoken := line.find_children("*", "SpokenLine", true, false)[0] as SpokenLine
	Hotbar.select_slot(1)
	assert_eq(spoken.text, HotbarLine.describe_slot(1))
	assert_string_starts_with(spoken.text, "2:Fixture Hoe")
	Hotbar.select_slot(2)
	assert_eq(spoken.text, "3", "an empty slot is its number")
	Hotbar.reset_new_game()

static func _item(id: StringName) -> ItemData:
	var item := ItemData.new()
	item.id = id
	item.display_name = String(id).capitalize()
	return item
