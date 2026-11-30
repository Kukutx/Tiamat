extends GutTest

## What the action starter gives a new game: a stick in the hotbar from the
## start, which the player swings at the slime of the lookout, and a slime
## whose touch takes the player's health, which the HUD shows; a slime
## defeated leaves a jelly that mends the player at a press of the drink
## control (the combat module's `PotionDrinker`). Extend these with the
## game's own tests.

const STICK := &"stick"
const HEALTH := &"health"
const JELLY := &"slime_jelly"
## Physics frames a slime gets to reach the player and strike.
const STRIKE_FRAMES := 180

var _inventory: Dictionary
var _hotbar: Dictionary
var _vitals: Dictionary
var _world: Dictionary
var _reduced_motion := false

func before_each() -> void:
	_reduced_motion = GameSettings.reduced_motion
	GameSettings.reduced_motion = true
	_inventory = InventoryState.to_save_data()
	_hotbar = Hotbar.to_save_data()
	_vitals = Vitals.to_save_data()
	_world = WorldState.to_save_data()
	InventoryState.clear()
	WorldState.clear()
	Vitals.reset_new_game()
	for item_id: StringName in ItemsSettings.current().start_items:
		InventoryState.add_item_by_id(item_id, ItemsSettings.current().start_items[item_id])
	Hotbar.reset_new_game()

func after_each() -> void:
	InventoryState.load_save_data(_inventory)
	Hotbar.load_save_data(_hotbar)
	Vitals.load_save_data(_vitals)
	WorldState.load_save_data(_world)
	GameSettings.reduced_motion = _reduced_motion
	# The slime the test left goes after this hook; its fight goes now.
	FightState.end_fight()

func test_a_new_game_starts_with_the_stick_at_hand() -> void:
	assert_eq(InventoryState.get_quantity(STICK), 1, "the player carries the stick")
	assert_eq(WeaponUse.selected(MeleeAttack.TOOL_ACTION), ItemData.find(STICK), "selected in the hotbar, as the weapon a swing uses")

func test_the_stick_hurts_the_slime_at_the_lookout() -> void:
	var lookout := _lookout()
	var slime := lookout.get_node("Slime") as HostileCreature
	var player := lookout.get_node("Player") as TopDownPlayer
	player.global_position = slime.global_position + Vector2(-14, 0)
	player.face(Vector2.RIGHT)
	for _i: int in 3:
		await get_tree().physics_frame
	var health := slime.health.current
	assert_true((player.get_node("MeleeAttack") as MeleeAttack).attack_selected_weapon(), "the player swings the stick")
	assert_lt(slime.health.current, health, "and it lands on the slime")

func test_the_slime_s_touch_takes_health_which_the_hud_shows() -> void:
	var lookout := _lookout()
	var slime := lookout.get_node("Slime") as HostileCreature
	var player := lookout.get_node("Player") as Node2D
	player.global_position = slime.global_position + Vector2(-12, 0)
	var full := Vitals.get_value(HEALTH)
	for _i: int in STRIKE_FRAMES:
		await get_tree().physics_frame
		if Vitals.get_value(HEALTH) < full:
			break
	assert_lt(Vitals.get_value(HEALTH), full, "the slime strikes the player beside it")
	await get_tree().process_frame
	assert_eq((lookout.get_node("Player/HUD/Health") as Label).text, Vitals.describe(HEALTH), "and the HUD shows the health left")

func test_a_defeated_slime_leaves_a_jelly_the_player_drinks_at_a_press() -> void:
	var lookout := _lookout()
	var slime := lookout.get_node("Slime") as HostileCreature
	assert_true(slime.take_damage(slime.get_max_health()))
	assert_true(slime.is_defeated)
	assert_eq(InventoryState.get_quantity(JELLY), 1, "the slime leaves a jelly in the bag")
	Vitals.drain(HEALTH, 10)
	var hurt := Vitals.get_value(HEALTH)
	var press := InputEventAction.new()
	press.action = &"drink_potion"
	press.pressed = true
	Input.parse_input_event(press)
	await get_tree().process_frame
	assert_eq(InventoryState.get_quantity(JELLY), 0, "a press of the drink control drinks it")
	assert_eq(Vitals.get_value(HEALTH), hurt + 8, "and it mends the player")

func _lookout() -> Node:
	var lookout := (load("res://game/world/lookout.tscn") as PackedScene).instantiate()
	add_child_autofree(lookout)
	return lookout
