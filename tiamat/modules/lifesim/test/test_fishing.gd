extends GutTest

const ContentFixture := preload("res://tiamat/core/test/content_fixture.gd")
## The vital the life-sim work spends here.
const ENERGY := &"fixture_energy"

var _clock_snapshot: Dictionary
var _inventory_snapshot: Dictionary
var _vitals_snapshot: Dictionary
var _hotbar_snapshot: Dictionary
var _world_snapshot: Dictionary
var _skill_snapshot: Dictionary
var _settings: LifesimSettings

func before_each() -> void:
	_clock_snapshot = WorldClock.to_save_data()
	_inventory_snapshot = InventoryState.to_save_data()
	_vitals_snapshot = Vitals.to_save_data()
	_hotbar_snapshot = Hotbar.to_save_data()
	_world_snapshot = WorldState.to_save_data()
	_skill_snapshot = Skills.to_save_data()
	ContentFixture.use(self, _fixture_content() + [ContentFixture.vital(ENERGY)])
	_use_energy()

func after_each() -> void:
	# GUT frees the fixture content only after this method: restore the
	# services with the game's content, which their snapshots name.
	ContentRegistry.active = ContentDB
	WorldClock.load_save_data(_clock_snapshot)
	InventoryState.load_save_data(_inventory_snapshot)
	Vitals.load_save_data(_vitals_snapshot)
	Hotbar.load_save_data(_hotbar_snapshot)
	WorldState.load_save_data(_world_snapshot)
	Skills.load_save_data(_skill_snapshot)

func test_fish_data_filters_location_season_and_time() -> void:
	var trout := FishData.find(&"fixture_trout")
	assert_true(trout.is_available(&"fixture_river", 1, 8 * 60, &"fixture_clear"))
	assert_false(trout.is_available(&"fixture_harbor", 1, 8 * 60, &"fixture_clear"))
	assert_false(trout.is_available(&"fixture_river", 29, 8 * 60, &"fixture_clear"))
	assert_false(trout.is_available(&"fixture_river", 1, 21 * 60, &"fixture_clear"))

func test_fishing_service_uses_location_specific_pools() -> void:
	WorldClock.set_time(1, 13 * 60)
	var service := FishingService.new()
	add_child_autofree(service)
	var river := service.get_available_fish(&"fixture_river")
	var harbor := service.get_available_fish(&"fixture_harbor")
	assert_true(river.any(func(f: FishData) -> bool: return f.id == &"fixture_carp"))
	assert_false(river.any(func(f: FishData) -> bool: return f.id == &"fixture_sardine"))
	assert_true(harbor.any(func(f: FishData) -> bool: return f.id == &"fixture_sardine"))
	assert_false(harbor.any(func(f: FishData) -> bool: return f.id == &"fixture_carp"))

func test_storm_fish_requires_storm_weather() -> void:
	var eel := FishData.find(&"fixture_eel")
	assert_true(eel.is_available(&"fixture_harbor", 1, 12 * 60, &"fixture_storm"))
	assert_false(eel.is_available(&"fixture_harbor", 1, 12 * 60, &"fixture_clear"))
	assert_false(eel.is_available(&"fixture_river", 1, 12 * 60, &"fixture_storm"))

func test_fishing_sequence_round_trips() -> void:
	var source := FishingService.new()
	add_child_autofree(source)
	source.cast_count = 9
	var restored := FishingService.new()
	add_child_autofree(restored)
	restored.load_save_data(source.to_save_data())
	assert_eq(restored.cast_count, 9)

func test_fishing_state_machine_waits_bites_and_reels() -> void:
	WorldClock.set_time(1, 13 * 60)
	InventoryState.clear()
	Vitals.refill(ENERGY)

	var service := FishingService.new()
	add_child_autofree(service)
	_quick_bites()
	assert_true(service.start_cast(&"fixture_river", 0))
	assert_true(service.is_active())
	assert_eq(service.cast_state, FishingService.CastState.WAITING)
	service._process(0.06)
	assert_eq(service.cast_state, FishingService.CastState.BITE)
	assert_true(service.reel_in())
	assert_false(service.is_active())
	assert_eq(service.cast_state, FishingService.CastState.IDLE)
	assert_eq(InventoryState.get_quantity(&"fixture_trout") + InventoryState.get_quantity(&"fixture_carp"), 1)

func test_a_game_sets_how_long_a_fish_takes_to_bite_and_stays_on_the_hook() -> void:
	WorldClock.set_time(1, 13 * 60)
	InventoryState.clear()
	Vitals.refill(ENERGY)
	Skills.reset_new_game()
	_settings.bite_delay_from = 3.0
	_settings.bite_delay_to = 3.0
	_settings.bite_window = 2.0
	var service := FishingService.new()
	add_child_autofree(service)
	assert_true(service.start_cast(&"fixture_river", 0))
	service._process(2.9)
	assert_eq(service.cast_state, FishingService.CastState.WAITING, "the game's wait")
	service._process(0.2)
	assert_eq(service.cast_state, FishingService.CastState.BITE)
	assert_almost_eq(service.get_effective_bite_window(), 2.0, 0.001, "the game's window")
	service._process(1.9)
	assert_eq(service.cast_state, FishingService.CastState.BITE, "still on the hook")
	service._process(0.2)
	assert_eq(service.cast_state, FishingService.CastState.IDLE, "it got away")
	assert_eq(_settings.find_problems(ContentRegistry.active), PackedStringArray())
	_settings.bite_delay_to = 1.0
	assert_eq(_settings.find_problems(ContentRegistry.active), PackedStringArray(["a cast waits at least 3.0 seconds for a bite but at most 1.0"]))

func test_a_bag_with_room_for_no_fish_casts_no_line_and_keeps_its_energy() -> void:
	WorldClock.set_time(1, 13 * 60)
	InventoryState.clear()
	Vitals.refill(ENERGY)
	var slots := InventoryState.max_slots
	InventoryState.max_slots = 1
	var filler := ItemData.find(&"fixture_sardine")
	InventoryState.add_item(filler, filler.max_stack - 1)
	var service := FishingService.new()
	add_child_autofree(service)
	var energy := Vitals.get_value(ENERGY)
	assert_false(service.can_hold_a_catch(&"fixture_river"), "the one slot holds sardines, which the river does not give")
	assert_false(service.start_cast(&"fixture_river", 4))
	assert_false(service.is_active())
	assert_false(service.try_fish(&"fixture_river", 4))
	assert_eq(Vitals.get_value(ENERGY), energy, "no energy goes on a catch the bag cannot hold")
	assert_eq(service.cast_count, 0, "nor a roll")
	assert_true(service.can_hold_a_catch(&"fixture_harbor"), "the harbour's sardines stack onto them")
	InventoryState.max_slots = slots

func test_going_back_reels_the_line_in_empty() -> void:
	WorldClock.set_time(1, 13 * 60)
	InventoryState.clear()
	Vitals.refill(ENERGY)
	var service := FishingService.new()
	add_child_autofree(service)
	_quick_bites()
	assert_true(service.start_cast(&"fixture_river", 0))
	var line := service.get_status_text()
	assert_true(line.ends_with(" reels in") and not line.contains("{"), "the line names the control that goes back: %s" % line)
	var back := InputEventAction.new()
	back.action = &"ui_cancel"
	back.pressed = true
	Input.parse_input_event(back)
	Input.flush_buffered_events()
	assert_false(service.is_active(), "the back button, which the touch controls' corner button over a cast presses, ends it")
	assert_false(InputLock.is_held(&"fishing_cast"), "and gives the controls back")
	assert_eq(InventoryState.get_quantity(&"fixture_trout") + InventoryState.get_quantity(&"fixture_carp"), 0, "with no fish")

func test_a_cast_ends_with_the_player_s_activities() -> void:
	WorldClock.set_time(1, 13 * 60)
	Vitals.refill(ENERGY)
	assert_true(FishingState.start_cast(&"fixture_river", 0))
	assert_true(InputLock.is_held(&"fishing_cast"))
	# Passing out or a load ends the cast before it saves or travels.
	GameSession.end_activities()
	assert_false(FishingState.is_active())
	assert_false(InputLock.is_held(&"fishing_cast"))

func test_fishing_blocks_energy_and_item_signal_reentrancy() -> void:
	WorldClock.set_time(1, 13 * 60)
	InventoryState.clear()
	Vitals.refill(ENERGY)
	var service := FishingService.new()
	add_child_autofree(service)
	_quick_bites()

	var energy_before := Vitals.get_value(ENERGY)
	var start_observed := {"entered": false, "inner_result": true}
	var energy_listener := func(_vital_id: StringName, _current: int, _maximum: int) -> void:
		if bool(start_observed["entered"]):
			return
		start_observed["entered"] = true
		start_observed["inner_result"] = service.start_cast(&"fixture_river", 4)
	Vitals.changed.connect(energy_listener)
	assert_true(service.start_cast(&"fixture_river", 4))
	if Vitals.changed.is_connected(energy_listener):
		Vitals.changed.disconnect(energy_listener)
	assert_true(bool(start_observed["entered"]))
	assert_false(bool(start_observed["inner_result"]))
	assert_eq(Vitals.get_value(ENERGY), energy_before - 4)

	service._process(0.06)
	assert_eq(service.cast_state, FishingService.CastState.BITE)
	var pending := service.get("_pending_fish") as FishData
	assert_not_null(pending)
	if pending != null:
		var caught_item_id := pending.item_id
		var reel_observed := {"entered": false, "inner_result": true}
		var item_listener := func(item_id: StringName, _quantity: int) -> void:
			if item_id != caught_item_id or bool(reel_observed["entered"]):
				return
			reel_observed["entered"] = true
			reel_observed["inner_result"] = service.reel_in()
		InventoryState.item_added.connect(item_listener)
		assert_true(service.reel_in())
		if InventoryState.item_added.is_connected(item_listener):
			InventoryState.item_added.disconnect(item_listener)
		assert_true(bool(reel_observed["entered"]))
		assert_false(bool(reel_observed["inner_result"]))
		assert_eq(InventoryState.get_quantity(caught_item_id), 1)
		assert_eq(service.cast_state, FishingService.CastState.IDLE)

# A river with a trout (spring and autumn, 6:00 to 20:00, clear or rainy
# weather) and a carp that bites any time; a harbor with a sardine that bites
# any time and an eel that bites only in storms.
func _fixture_content() -> Array:
	return [
		_item(&"fixture_trout"),
		_item(&"fixture_carp"),
		_item(&"fixture_sardine"),
		_item(&"fixture_eel"),
		_fish(&"fixture_trout", &"fixture_river", PackedStringArray(["Spring", "Autumn"]), 6 * 60, 20 * 60,
			[&"fixture_clear", &"fixture_rain"]),
		_fish(&"fixture_carp", &"fixture_river", PackedStringArray(), 0, 24 * 60, []),
		_fish(&"fixture_sardine", &"fixture_harbor", PackedStringArray(), 0, 24 * 60, []),
		_fish(&"fixture_eel", &"fixture_harbor", PackedStringArray(["Spring", "Summer", "Autumn"]), 8 * 60, 23 * 60,
			[&"fixture_storm"]),
	]

func _item(id: StringName) -> ItemData:
	var item := ItemData.new()
	item.id = id
	item.display_name = String(id).capitalize()
	item.tags = PackedStringArray(["fish"])
	return item

func _fish(id: StringName, location_id: StringName, seasons: PackedStringArray, start_minute: int, end_minute: int,
		allowed_weather: Array) -> FishData:
	var fish := FishData.new()
	fish.id = id
	fish.item_id = id
	fish.locations.assign([location_id])
	fish.seasons = seasons
	fish.start_minute = start_minute
	fish.end_minute = end_minute
	fish.allowed_weather.assign(allowed_weather)
	return fish

# Makes `ENERGY` the vital the life-sim work spends.
func _use_energy() -> void:
	_settings = LifesimSettings.new()
	_settings.energy_vital_id = ENERGY
	ContentFixture.use_settings(self, [_settings])

# A fish bites at once, and stays a second.
func _quick_bites() -> void:
	_settings.bite_delay_from = 0.01
	_settings.bite_delay_to = 0.01
	_settings.bite_window = 1.0
