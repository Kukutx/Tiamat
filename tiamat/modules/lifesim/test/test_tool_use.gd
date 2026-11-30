extends GutTest

## The item in the player's hand used on what is in reach (`ToolUse`), on
## tools, seeds and food the test builds: a hoe tills the plot in reach and a
## seed is planted in it, a strong hoe tills the plots around it for one
## plot's energy, food is eaten only when nothing in reach takes it, and a
## weapon is left to the rest.

const ContentFixture := preload("res://tiamat/core/test/content_fixture.gd")
## The vital the life-sim work spends here.
const ENERGY := &"fixture_energy"
const PLOT_SCENE := preload("res://tiamat/modules/lifesim/farming/farm_plot.tscn")
## How far the hand reaches, in pixels.
const REACH := 20.0

var _clock_day: int
var _clock_minute: int
var _seed: int
var _inventory_snapshot: Dictionary
var _vitals_snapshot: Dictionary
var _world_snapshot: Dictionary
var _hotbar_snapshot: Dictionary

func before_each() -> void:
	_clock_day = WorldClock.day
	_clock_minute = WorldClock.minute_of_day
	_seed = GameRandom.world_seed
	_inventory_snapshot = InventoryState.to_save_data()
	_vitals_snapshot = Vitals.to_save_data()
	_world_snapshot = WorldState.to_save_data()
	_hotbar_snapshot = Hotbar.to_save_data()
	ContentFixture.use(self, [
		_item(&"fixture_hoe", ItemData.Kind.TOOL, FarmPlot.TILL_ACTION),
		_item(&"fixture_strong_hoe", ItemData.Kind.TOOL, FarmPlot.TILL_ACTION, 2),
		_item(&"fixture_blade", ItemData.Kind.TOOL, &"attack"),
		_seeds(),
		_crop(),
		_item(&"fixture_turnip_root", ItemData.Kind.CROP),
		_bread(),
		ContentFixture.vital(ENERGY),
	])
	var settings := LifesimSettings.new()
	settings.energy_vital_id = ENERGY
	ContentFixture.use_settings(self, [settings])
	InventoryState.clear()
	WorldState.clear()
	Hotbar.reset_new_game()
	WorldClock.set_time(1, 8 * 60)
	# Rain would water the plot as soon as it is tilled.
	while WeatherState.is_ground_wet(1):
		GameRandom.set_seed(GameRandom.world_seed + 1)
	Vitals.set_value(ENERGY, 50)

func after_each() -> void:
	# GUT frees the fixture after this; restore against the game's content.
	ContentRegistry.active = ContentDB
	# The clock first: a field still in the tree keeps its plots on a new day,
	# which the world's restore below then takes back.
	GameRandom.set_seed(_seed)
	WorldClock.set_time(_clock_day, _clock_minute)
	InventoryState.load_save_data(_inventory_snapshot)
	Vitals.load_save_data(_vitals_snapshot)
	WorldState.load_save_data(_world_snapshot)
	Hotbar.load_save_data(_hotbar_snapshot)

func test_a_hoe_tills_the_plot_in_reach_and_a_seed_is_planted_in_it() -> void:
	var plot := _plot(Vector2.ZERO)
	var hand := await _hand(Vector2(4.0, 0.0))
	assert_eq(hand.get_nearest_plot(), plot)
	_hold(&"fixture_hoe", 1)
	assert_true(hand.use_held(), "the press is the hoe's")
	assert_true(plot.tilled)
	_hold(&"fixture_turnip_seeds", 3)
	assert_true(hand.use_held())
	assert_eq(plot.crop_id, &"fixture_turnip", "the seed is planted")
	assert_eq(InventoryState.get_quantity(&"fixture_turnip_seeds"), 2)

func test_with_nothing_in_reach_a_tool_takes_the_press_and_does_nothing() -> void:
	var plot := _plot(Vector2.ZERO)
	var hand := await _hand(Vector2(200.0, 0.0))
	_hold(&"fixture_hoe", 1)
	assert_true(hand.use_held(), "the press is still the hoe's, told so in a toast")
	assert_false(plot.tilled)
	assert_eq(Vitals.get_value(ENERGY), 50, "and costs nothing")

func test_a_strong_hoe_tills_the_plots_around_for_one_plot_s_energy() -> void:
	var field := FarmField.new()
	field.field_id = &"fixture_field"
	field.location_id = &"fixture_place"
	field.columns = 3
	field.rows = 1
	field.cell_spacing = Vector2(45, 32)
	add_child_autofree(field)
	var first := field.get_plot(Vector2i(0, 0))
	var hand := await _hand(first.global_position)
	_hold(&"fixture_strong_hoe", 1)
	var cost := first.get_tool_energy_cost(ItemData.find(&"fixture_strong_hoe"))
	assert_true(hand.use_held())
	var tilled := field.get_all_plots().filter(func(plot: FarmPlot) -> bool: return plot.tilled)
	assert_eq(tilled.size(), 2, "as many plots as its power")
	assert_eq(Vitals.get_value(ENERGY), 50 - cost)

func test_food_is_eaten_only_when_nothing_in_reach_takes_it() -> void:
	var plot := _plot(Vector2.ZERO)
	var hand := await _hand(Vector2.ZERO)
	_hold(&"fixture_bread", 2)
	Vitals.set_value(ENERGY, 10)
	assert_false(hand.use_held(), "beside a plot, the press goes on to what is there")
	assert_eq(InventoryState.get_quantity(&"fixture_bread"), 2)
	plot.position = Vector2(300.0, 0.0)
	await _physics_frames()
	assert_true(hand.use_held())
	assert_eq(InventoryState.get_quantity(&"fixture_bread"), 1, "eaten")
	assert_eq(Vitals.get_value(ENERGY), 30)

func test_a_weapon_is_left_to_the_rest() -> void:
	_plot(Vector2.ZERO)
	var hand := await _hand(Vector2.ZERO)
	_hold(&"fixture_blade", 1)
	assert_false(hand.use_held(), "a swing on the same control takes it")
	Hotbar.set_slot_item(Hotbar.selected_slot, &"")
	assert_false(hand.use_held(), "nor does an empty hand")

func test_the_module_offers_the_control_it_uses() -> void:
	var control := load("res://tiamat/modules/lifesim/controls/use_tool.tres") as ControlAction
	assert_eq(control.action, ToolUse.ACTION)
	assert_true(control.touch_button, "a phone gets a button for it")

func _plot(at: Vector2) -> FarmPlot:
	var plot := PLOT_SCENE.instantiate() as FarmPlot
	plot.persistent_id = &""
	plot.position = at
	add_child_autofree(plot)
	return plot

func _hand(at: Vector2) -> ToolUse:
	var hand := ToolUse.new()
	hand.collision_layer = 0
	hand.collision_mask = 16
	hand.position = at
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = REACH
	shape.shape = circle
	hand.add_child(shape)
	add_child_autofree(hand)
	await _physics_frames()
	return hand

func _physics_frames() -> void:
	for _frame in 3:
		await get_tree().physics_frame

# Gives the player `quantity` of `item_id` and puts it in their hand.
func _hold(item_id: StringName, quantity: int) -> void:
	InventoryState.add_item_by_id(item_id, quantity)
	Hotbar.set_slot_item(Hotbar.selected_slot, item_id)

func _item(id: StringName, kind: ItemData.Kind, action := &"", power := 1) -> ItemData:
	var item := ItemData.new()
	item.id = id
	item.display_name = String(id).capitalize()
	item.kind = kind
	item.tool_action = action
	item.tool_power = power
	if kind == ItemData.Kind.TOOL:
		item.max_stack = 1
	return item

func _seeds() -> ItemData:
	var seeds := _item(&"fixture_turnip_seeds", ItemData.Kind.SEED)
	seeds.crop_id = &"fixture_turnip"
	return seeds

func _crop() -> CropData:
	var crop := CropData.new()
	crop.id = &"fixture_turnip"
	crop.display_name = "Fixture Turnip"
	crop.days_to_mature = 2
	crop.harvest_item_id = &"fixture_turnip_root"
	return crop

func _bread() -> ItemData:
	var bread := _item(&"fixture_bread", ItemData.Kind.FOOD)
	bread.restores = {ENERGY: 20}
	return bread
