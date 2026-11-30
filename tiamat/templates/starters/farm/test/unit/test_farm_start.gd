extends GutTest

## What the farm starter gives a new game: a hoe, a watering can and turnip
## seeds in the hotbar from the start, and a field of six plots by the start
## where the player tills, sows and waters with the item in hand and harvests
## a turnip three watered days later, for the energy the HUD shows, and the
## harvest log across the path pays the first harvest in more seeds; the seed
## stand by the path buys the turnips and sells more seeds, at a counter of its
## own; the pause menu's calendar tells the day and its weather. Extend these
## with the game's own tests.

const HOE := &"hoe"
const CAN := &"watering_can"
const SEEDS := &"turnip_seeds"
const TURNIP := &"turnip"
const FIRST_HARVEST := &"first_harvest"
const ENERGY := &"energy"
## The days a turnip takes, each watered.
const GROWING_DAYS := 3

var _inventory: Dictionary
var _hotbar: Dictionary
var _vitals: Dictionary
var _world: Dictionary
var _clock: Dictionary
var _wallet: Dictionary
var _seed: int

func before_each() -> void:
	_inventory = InventoryState.to_save_data()
	_hotbar = Hotbar.to_save_data()
	_vitals = Vitals.to_save_data()
	_world = WorldState.to_save_data()
	_clock = WorldClock.to_save_data()
	_wallet = Wallet.to_save_data()
	_seed = GameRandom.world_seed
	InventoryState.clear()
	WorldState.clear()
	Vitals.reset_new_game()
	for item_id: StringName in ItemsSettings.current().start_items:
		InventoryState.add_item_by_id(item_id, ItemsSettings.current().start_items[item_id])
	Hotbar.reset_new_game()
	WorldClock.set_time(1, 8 * 60)
	# Rain would water the field itself; the test waters it.
	while _rains_while_it_grows():
		GameRandom.set_seed(GameRandom.world_seed + 1)

func after_each() -> void:
	InventoryState.load_save_data(_inventory)
	Hotbar.load_save_data(_hotbar)
	Vitals.load_save_data(_vitals)
	Wallet.load_save_data(_wallet)
	# The clock first: the plots still in the tree keep a new day, which the
	# world's restore below then takes back.
	GameRandom.set_seed(_seed)
	WorldClock.load_save_data(_clock)
	WorldState.load_save_data(_world)

func test_a_new_game_starts_with_a_hoe_a_can_and_seeds_at_hand() -> void:
	assert_eq(Hotbar.get_selected_item_id(), HOE, "the hoe in hand")
	assert_true(Hotbar.slots.has(CAN), "the can in the hotbar")
	assert_true(Hotbar.slots.has(SEEDS), "and the seeds")
	assert_gt(InventoryState.get_quantity(SEEDS), 0)

func test_a_turnip_grows_in_the_field_by_the_start_in_three_watered_days() -> void:
	var start := (load("res://game/world/start.tscn") as PackedScene).instantiate()
	add_child_autofree(start)
	var field := start.get_node("Field") as FarmField
	assert_eq(field.get_plot_count(), 6, "a field of six plots")
	var plot := field.get_plot(Vector2i(1, 1))
	var player := start.get_node("Player") as TopDownPlayer
	var hand := player.get_node("ToolUse") as ToolUse
	player.global_position = plot.global_position + Vector2(0, 30)
	player.face(Vector2.UP)
	for _i: int in 3:
		await get_tree().physics_frame
	assert_eq(hand.get_nearest_plot(), plot, "the player's hand reaches the plot before them")
	var full := Vitals.get_value(ENERGY)
	_hold(HOE)
	assert_true(hand.use_held())
	assert_true(plot.tilled, "the hoe tills it")
	_hold(SEEDS)
	assert_true(hand.use_held())
	assert_eq(plot.crop_id, TURNIP, "a turnip is sown")
	for day: int in GROWING_DAYS:
		assert_false(plot.can_harvest(), "not ripe on day %d" % (day + 1))
		_hold(CAN)
		assert_true(hand.use_held())
		assert_true(plot.watered, "the can waters it")
		WorldClock.set_time(WorldClock.day + 1, 6 * 60)
	assert_true(plot.can_harvest(), "ripe after three watered days")
	plot.interact(player)
	assert_eq(InventoryState.get_quantity(TURNIP), 1, "harvested")
	assert_true(Hotbar.slots.has(TURNIP), "into the hotbar, to eat or keep")
	assert_lt(Vitals.get_value(ENERGY), full, "the work took energy")
	await get_tree().process_frame
	assert_eq((start.get_node("Player/HUD/Energy") as Label).text, Vitals.describe(ENERGY), "which the HUD shows")
	# The first harvest pays more seeds at the harvest log across the path.
	var log := start.get_node("HarvestLog") as CollectionDesk
	var seeds := InventoryState.get_quantity(SEEDS)
	var outcome := {}
	(func() -> void: outcome["claimed"] = await log.choose()).call()
	assert_true(ChoiceMenu.of(log).choose(FIRST_HARVEST), "the log offers the first harvest")
	assert_eq(outcome.get("claimed"), FIRST_HARVEST)
	assert_eq(InventoryState.get_quantity(SEEDS), seeds + 3, "for three more seeds")

func test_the_seed_stand_buys_turnips_and_sells_seeds_at_a_counter_of_its_own() -> void:
	var start := (load("res://game/world/start.tscn") as PackedScene).instantiate()
	add_child_autofree(start)
	var stand := start.get_node("SeedStand") as ShopStand
	(stand.get_node("Interactable") as Interactable).interact(start.get_node("Player"))
	var counter := get_tree().get_first_node_in_group(ShopMenu.MENU_ID) as ShopMenu
	assert_not_null(counter, "the stand opens a counter of its own")
	if counter == null:
		return
	assert_eq(counter.get_parent(), stand)
	assert_true(counter.is_open())
	Wallet.money = 0
	InventoryState.add_item_by_id(TURNIP, 1)
	var seeds := InventoryState.get_quantity(SEEDS)
	assert_eq(ShopState.sell(TURNIP), 1, "a turnip sells")
	var price := stand.shop.get_buy_price(ItemData.find(SEEDS))
	assert_gt(price, 0)
	var affordable := int(Wallet.money / float(price))
	assert_gt(affordable, 1, "it pays for more than one seed, so a harvest pays for the next")
	assert_eq(ShopState.buy(stand.shop, SEEDS, affordable), affordable)
	assert_eq(InventoryState.get_quantity(SEEDS), seeds + affordable)
	counter.close()

func test_the_pause_menu_s_calendar_tells_the_day_and_its_weather() -> void:
	var start := (load("res://game/world/start.tscn") as PackedScene).instantiate()
	add_child_autofree(start)
	var pause := start.get_node("Player/HUD/PauseMenu") as PauseMenu
	pause.open()
	var page := pause.get_page_button(&"calendar")
	assert_not_null(page, "the pause menu offers the calendar")
	if page != null:
		page.pressed.emit()
		var today := ChoiceMenu.of(pause).get_body().get_slice("\n", 0)
		assert_string_contains(today, GameCalendar.current().get_date_text(1), "today's date")
		# A game that rolls weather tells it too.
		if GameWeatherSystem.has_weather():
			assert_string_contains(today, tr(WeatherState.get_weather_name()), "and its weather")
	pause.close()

# Puts `item_id` in the player's hand, as a tap on its slot does.
func _hold(item_id: StringName) -> void:
	Hotbar.select_slot(Hotbar.slots.find(item_id))

func _rains_while_it_grows() -> bool:
	for day: int in range(1, GROWING_DAYS + 2):
		if WeatherState.is_ground_wet(day):
			return true
	return false
