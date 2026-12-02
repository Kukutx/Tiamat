extends GutTest

## The HUD's line of the boss that hunts the player (`BossLine`): its name and
## health over a bar of what it has left, in its rage colour as it rages; the
## first boss to hunt them of several, none that is no boss, and nothing once
## it falls, leaves or the fight ends; the boss it shows shows no name and
## health over it meanwhile.

const ContentFixture := preload("res://tiamat/core/test/content_fixture.gd")
const HOSTILE_CREATURE_SCENE := preload("res://tiamat/modules/combat/combat/hostile_creature.tscn")

var _line: BossLine
var _reduced_motion := false
var _options: GameOptions

func before_each() -> void:
	_reduced_motion = GameSettings.reduced_motion
	GameSettings.reduced_motion = true
	# The player's choices of foe strength would change the creatures' health:
	# none keeps each kind's own.
	_options = GameSettings.options
	GameSettings.options = GameOptions.new()
	var settings := CombatSettings.new()
	settings.fight_calm_seconds = 0.0
	ContentFixture.use(self, _fixture_content())
	ContentFixture.use_settings(self, [settings])
	FightState.end_fight()
	_line = BossLine.new()
	_line.size = Vector2(200, 18)
	add_child_autofree(_line)

func after_each() -> void:
	GameSettings.reduced_motion = _reduced_motion
	GameSettings.options = _options
	ContentRegistry.active = ContentDB
	# The creatures the test left go after this hook; their fight goes now.
	FightState.end_fight()
	# So do the rings of those that fell or raged, which no later test should
	# meet.
	for child in get_children():
		if child is BurstRing:
			child.free()

func test_a_boss_that_hunts_the_player_shows_its_health_as_a_bar() -> void:
	await _told()
	assert_false(_line.visible, "hidden while no boss hunts the player")
	var grunt := _add_creature(&"fixture_grunt")
	FightState.set_hunting(grunt, true)
	await _told()
	assert_false(_line.visible, "a creature that is no boss shows nothing")
	var tyrant := _add_creature(&"fixture_tyrant")
	FightState.set_hunting(tyrant, true)
	await _told()
	assert_true(_line.visible)
	assert_eq(_line.get_boss(), tyrant)
	assert_eq(_line.text, "Tyrant 40/40")
	assert_false(tyrant.health_label.visible, "none over it while the line shows it")
	assert_true(grunt.health_label.visible, "the others keep theirs")
	assert_eq(_line.get_bar().rect, Rect2(0, 15, 200, 3), "a full bar along its bottom edge")
	assert_eq(_line.get_bar().color, _line.bar_color)
	tyrant.take_damage(10)
	await _told()
	assert_eq(_line.text, "Tyrant 30/40", "told again as it is hurt")
	assert_eq(_line.get_bar().rect, Rect2(0, 15, 150, 3))
	tyrant.take_damage(10)
	await _told()
	assert_true(tyrant.rage.is_raging())
	assert_eq(_line.get_bar().color, _line.rage_color, "in its rage colour as it rages")
	tyrant.take_damage(20)
	await _told()
	assert_false(_line.visible, "gone as it falls")
	assert_eq(_line.get_bar().rect, Rect2())

func test_the_line_follows_the_first_boss_and_the_next_as_it_leaves() -> void:
	var first := _add_creature(&"fixture_tyrant")
	var second := _add_creature(&"fixture_tyrant")
	second.take_damage(5)
	FightState.set_hunting(first, true)
	FightState.set_hunting(second, true)
	await _told()
	assert_eq(_line.get_boss(), first, "the first to hunt the player")
	assert_eq(_line.text, "Tyrant 40/40")
	assert_true(second.health_label.visible, "the next keeps its name and health over it")
	first.free()
	await _told()
	assert_eq(_line.get_boss(), second, "the next as the first leaves")
	assert_eq(_line.text, "Tyrant 35/40")
	assert_false(second.health_label.visible, "till the line shows it")
	second.take_damage(5)
	await _told()
	assert_eq(_line.text, "Tyrant 30/40", "and its health from then on")
	FightState.end_fight()
	await _told()
	assert_false(_line.visible, "nothing once the fight ends")
	assert_true(second.health_label.visible, "and its own shows again")
	second.take_damage(1)
	await _told()
	assert_false(_line.visible, "however the boss that hunted is hurt after")

# The line is told at the end of the frame something changed.
func _told() -> void:
	await get_tree().process_frame

func _add_creature(kind: StringName) -> HostileCreature:
	var creature := HOSTILE_CREATURE_SCENE.instantiate() as HostileCreature
	creature.data = EnemyData.find(kind)
	creature.global_position = Vector2(-9000, -9000)
	add_child_autofree(creature)
	return creature

# A creature, and a boss with 40 health that rages at half of it.
func _fixture_content() -> Array:
	var grunt := EnemyData.new()
	grunt.id = &"fixture_grunt"
	grunt.display_name = "Grunt"
	var tyrant := EnemyData.new()
	tyrant.id = &"fixture_tyrant"
	tyrant.display_name = "Tyrant"
	tyrant.max_health = 40
	tyrant.enrage_below = 0.5
	tyrant.boss = true
	return [grunt, tyrant]
