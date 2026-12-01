extends GutTest

## How a command battle's field times what it shows (`RtsBattleField`): the
## line of a blow shows for the game's `flash_seconds` and the mark of an
## order for its `mark_seconds`.

const ContentFixture := preload("res://tiamat/core/test/content_fixture.gd")
const RtsFixture := preload("res://tiamat/modules/rts/test/rts_fixture.gd")

func before_each() -> void:
	ContentFixture.use(self, RtsFixture.entries())

func test_a_blow_s_line_and_an_order_s_mark_show_as_long_as_the_game_sets() -> void:
	var battle := RtsFixture.battle()
	var footman := RtsFixture.add(battle, &"fixture_footman", FactionData.PLAYER, Vector2(20.0, 20.0))
	var raider := RtsFixture.add(battle, &"fixture_raider", FactionData.MONSTERS, Vector2(30.0, 20.0))
	var field: RtsBattleField = autofree(RtsBattleField.new())
	field.flash_seconds = 0.1
	field.mark_seconds = 0.4
	field.show_battle(battle)
	battle.unit_attacked.emit(footman, raider, 5)
	field.mark(Vector2(60.0, 20.0))
	field._process(0.05)
	assert_false(field.is_settled(), "both show at first")
	field._process(0.1)
	assert_false(field.is_settled(), "the blow's line is gone, the order's mark still shows")
	field._process(0.3)
	assert_true(field.is_settled(), "and gone after its 0.4 seconds")

func test_a_blow_s_line_alone_shows_as_long_as_the_game_sets() -> void:
	var battle := RtsFixture.battle()
	var footman := RtsFixture.add(battle, &"fixture_footman", FactionData.PLAYER, Vector2(20.0, 20.0))
	var raider := RtsFixture.add(battle, &"fixture_raider", FactionData.MONSTERS, Vector2(30.0, 20.0))
	var field: RtsBattleField = autofree(RtsBattleField.new())
	field.flash_seconds = 0.1
	field.show_battle(battle)
	battle.unit_attacked.emit(footman, raider, 5)
	field._process(0.05)
	assert_false(field.is_settled(), "still showing at 0.05 seconds")
	field._process(0.07)
	assert_true(field.is_settled(), "gone after its 0.1 seconds, before the 0.18 it showed for")
