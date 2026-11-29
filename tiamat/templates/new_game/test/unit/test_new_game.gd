extends GutTest

## What a new game starts from: a definition that names registered locations,
## content the rules accept, a player who uses what is near, and a flower to
## find in each place, which the HUD counts. Extend these with the game's own
## tests.

## The world tally of the flowers found, which the HUD counts.
const FLOWERS := &"flowers"

var _state: Dictionary

func before_each() -> void:
	_state = WorldState.to_save_data()

func after_each() -> void:
	WorldState.load_save_data(_state)

func test_definition_names_registered_locations() -> void:
	var definition := GameDefinition.current()
	assert_not_null(definition, "tiamat/game_definition names a GameDefinition")
	assert_not_null(WorldLocationData.find(definition.start_location_id), "The start location is registered")
	assert_not_null(WorldLocationData.find(definition.home_location_id), "The home location is registered")

func test_content_passes_the_rules_check() -> void:
	var problems := GameRules.validate_content(ContentDB)
	assert_true(problems.is_empty(), "Content rule problems: %s" % [problems])

func test_the_player_walks_and_uses_what_is_near() -> void:
	var player := (load("res://game/player/player.tscn") as PackedScene).instantiate() as TopDownPlayer
	add_child_autofree(player)
	assert_not_null(player, "the player is a TopDownPlayer")
	var controller := player.get_node("InteractionController") as InteractionController
	assert_not_null(controller.prompt_label, "the HUD shows what is near")
	player.face(Vector2.RIGHT)
	assert_eq(controller.position, Vector2.RIGHT * player.reach, "what the player uses is in front of them")

func test_a_flower_found_counts_once_and_stays_found() -> void:
	WorldState.erase(FLOWERS)
	var start := (load("res://game/world/start.tscn") as PackedScene).instantiate()
	add_child_autofree(start)
	var flower := start.get_node("Flower") as Collectible
	var player := start.get_node("Player") as Node2D
	player.global_position = flower.global_position
	for _i: int in 10:
		await get_tree().physics_frame
	assert_true(flower.is_taken(), "the player takes the flower they walk into")
	assert_eq(WorldState.get_int(FLOWERS), 1, "the world counts it")
	assert_true(WorldState.get_bool(flower.world_flag), "and keeps it found")
	assert_eq((start.get_node("Player/HUD/Flowers") as Label).text, "%s 1/2" % tr("Flowers"), "which the HUD shows")
