extends GutTest

## How a grid battle's board times what it shows (`GridBattleBoard`): a unit
## walks its path at the game's `walk_cells_per_second`, past as many cells in
## a frame as that takes, or stands where it went at once with reduced motion,
## and the number of a hit shows for the game's `float_seconds`.

const ContentFixture := preload("res://tiamat/core/test/content_fixture.gd")
const TacticsFixture := preload("res://tiamat/modules/tactics/test/tactics_fixture.gd")

var _reduced_motion := false

func before_each() -> void:
	_reduced_motion = GameSettings.reduced_motion
	GameSettings.reduced_motion = false
	ContentFixture.use(self, TacticsFixture.entries())

func after_each() -> void:
	GameSettings.reduced_motion = _reduced_motion

func test_a_unit_walks_as_fast_as_the_game_sets() -> void:
	var battle := TacticsFixture.battle()
	var knight := battle.add_unit(BattleUnitData.find(&"fixture_knight"), FactionData.PLAYER, Vector2i(0, 0))
	var board: GridBattleBoard = autofree(GridBattleBoard.new())
	board.walk_cells_per_second = 4.0
	board.show_battle(battle)
	var path: Array[Vector2i] = [Vector2i(1, 0), Vector2i(2, 0)]
	knight.cell = Vector2i(2, 0)
	battle.unit_moved.emit(knight, path)
	board._process(0.3)
	assert_false(board.is_settled(), "a cell and a bit of two at 4 cells a second")
	board._process(0.25)
	assert_true(board.is_settled(), "both cells in half a second")
	board.walk_cells_per_second = 1.0
	knight.cell = Vector2i(0, 0)
	var back: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 0)]
	battle.unit_moved.emit(knight, back)
	board._process(0.55)
	assert_false(board.is_settled(), "half a cell at 1 cell a second")
	GameSettings.reduced_motion = true
	board._process(0.01)
	assert_true(board.is_settled(), "with reduced motion it stands where it went at once")

func test_a_fast_unit_walks_past_several_cells_in_one_frame() -> void:
	var battle := TacticsFixture.battle()
	var knight := battle.add_unit(BattleUnitData.find(&"fixture_knight"), FactionData.PLAYER, Vector2i(0, 0))
	var board: GridBattleBoard = autofree(GridBattleBoard.new())
	board.walk_cells_per_second = 10.0
	board.show_battle(battle)
	var path: Array[Vector2i] = [Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0)]
	knight.cell = Vector2i(3, 0)
	battle.unit_moved.emit(knight, path)
	board._process(0.25)
	assert_false(board.is_settled(), "two and a half cells of three in a quarter second")
	board._process(0.06)
	assert_true(board.is_settled(), "all three in under a third of a second, not a cell a frame")

func test_a_hit_s_number_shows_as_long_as_the_game_sets() -> void:
	var battle := TacticsFixture.battle()
	var knight := battle.add_unit(BattleUnitData.find(&"fixture_knight"), FactionData.PLAYER, Vector2i(0, 0))
	var raider := battle.add_unit(BattleUnitData.find(&"fixture_raider"), FactionData.MONSTERS, Vector2i(1, 0))
	var board: GridBattleBoard = autofree(GridBattleBoard.new())
	board.float_seconds = 0.4
	board.show_battle(battle)
	var hits: Array[Dictionary] = [{"unit": raider, "amount": 3}]
	battle.unit_acted.emit(knight, BattleActionData.find(&"fixture_strike"), raider.cell, hits)
	board._process(0.3)
	assert_false(board.is_settled(), "still showing at 0.3 seconds")
	board._process(0.15)
	assert_true(board.is_settled(), "gone after its 0.4 seconds")
