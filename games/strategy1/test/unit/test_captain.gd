extends GutTest

## The captain at camp: the opening talk of the ford and the pass to take
## back, until both battles are won, and then talk of them taken.

var _world: Dictionary

func before_each() -> void:
	_world = WorldState.to_save_data()
	WorldState.clear()

func after_each() -> void:
	WorldState.load_save_data(_world)

func test_the_captain_speaks_of_the_ford_and_the_pass_once_both_are_won() -> void:
	var camp := (load("res://game/world/start.tscn") as PackedScene).instantiate()
	add_child_autofree(camp)
	var captain := camp.get_node("Captain") as DialogueSpot
	assert_eq(captain.find_scene_problems(ContentDB, null), PackedStringArray(), "each title is in the camp's dialogue")
	assert_eq(captain.get_title(), "start", "the ford and the pass to take back")
	WorldState.add_int(MiniGameDefinition.wins_key(&"ford_battle"), 1)
	assert_eq(captain.get_title(), "start", "the pass still held")
	WorldState.add_int(MiniGameDefinition.wins_key(&"pass_battle"), 1)
	assert_eq(captain.get_title(), "both_taken", "both taken")
