extends GutTest

## The numbers that pop up where a hit lands (`DamageNumbers`): a creature's
## loss over it, the player's over them in red, a critical hit's larger and
## in its own colour, rising and fading (only fading
## with reduced motion), above those still showing where they land, as the
## game's settings draw and time them, and none once the player turns them
## off.

const ContentFixture := preload("res://tiamat/core/test/content_fixture.gd")

var _options: GameOptions
var _reduced_motion := false

func before_each() -> void:
	_options = GameSettings.options
	_reduced_motion = GameSettings.reduced_motion
	GameSettings.options = GameOptions.new(CombatModule.new().get_options())

func after_each() -> void:
	ContentFixture.restore_definition()
	GameSettings.options = _options
	GameSettings.reduced_motion = _reduced_motion

func test_the_module_shows_each_hit_s_loss_unless_the_player_turns_them_off() -> void:
	assert_true(CombatEvents.enemy_hurt.is_connected(DamageNumbers.show_enemy_hurt), "a creature's loss")
	assert_true(CombatEvents.player_hurt.is_connected(DamageNumbers.show_player_hurt), "and the player's")
	assert_true(DamageNumbers.are_shown(), "shown from the start")
	GameSettings.options.set_value(DamageNumbers.OPTION, false)
	assert_null(DamageNumbers.pop(5, Vector2.ZERO, Color.WHITE), "none once the player turns them off")
	GameSettings.options = GameOptions.new()
	assert_true(DamageNumbers.are_shown(), "a game that leaves the option out shows them")

func test_a_creature_s_loss_rises_over_it_and_fades() -> void:
	GameSettings.reduced_motion = false
	var settings := CombatSettings.new()
	ContentFixture.use_settings(self, [settings])
	var number := DamageNumbers.pop(7, Vector2(300, 200), Color.WHITE)
	assert_not_null(number)
	assert_eq(number.text, "7")
	assert_eq(number.get_parent(), DamageNumbers.host(), "among the world")
	assert_almost_eq(_middle(number), Vector2(300, 200), Vector2.ONE * 0.5, "centred where it lands")
	await get_tree().create_timer(settings.number_seconds * 0.5).timeout
	assert_lt(_middle(number).y, 200.0 - 1.0, "rising")
	await get_tree().create_timer(settings.number_seconds * 0.5 + 0.15).timeout
	assert_false(is_instance_valid(number), "gone once it faded")

func test_a_game_sets_how_far_a_number_rises_and_how_long_it_shows() -> void:
	GameSettings.reduced_motion = false
	var settings := CombatSettings.new()
	settings.number_rise = 30.0
	settings.number_seconds = 0.3
	ContentFixture.use_settings(self, [settings])
	var number := DamageNumbers.pop(7, Vector2(300, 200), Color.WHITE)
	await get_tree().create_timer(0.15).timeout
	assert_lt(_middle(number).y, 200.0 - 15.0, "most of 30 pixels up halfway through")
	await get_tree().create_timer(0.3).timeout
	assert_false(is_instance_valid(number), "gone after its 0.3 seconds")
	settings.number_seconds = 0.0
	assert_eq(settings.find_problems(ContentDB), PackedStringArray(["hit numbers show for no time"]))

func test_with_reduced_motion_a_number_only_fades() -> void:
	GameSettings.reduced_motion = true
	var settings := CombatSettings.new()
	ContentFixture.use_settings(self, [settings])
	var number := DamageNumbers.pop(3, Vector2(300, 200), Color.WHITE)
	await get_tree().create_timer(settings.number_seconds * 0.5).timeout
	assert_almost_eq(_middle(number), Vector2(300, 200), Vector2.ONE * 0.5, "it stays where it showed")
	await get_tree().create_timer(settings.number_seconds * 0.5 + 0.15).timeout
	assert_false(is_instance_valid(number))

func test_the_player_s_loss_pops_up_over_them_in_red() -> void:
	var player := Node2D.new()
	player.add_to_group(&"player")
	player.global_position = Vector2(100, 100)
	add_child_autofree(player)
	var before := _labels()
	DamageNumbers.show_player_hurt(4)
	var shown := _labels().filter(func(label: Label) -> bool: return not before.has(label))
	assert_eq(shown.size(), 1)
	var number := shown[0] as Label
	assert_eq(number.text, "4")
	assert_eq(number.get_theme_color("font_color"), CombatSettings.current().player_number_color)
	assert_almost_eq(_middle(number), Vector2(100, 100 - CombatSettings.current().player_number_lift), Vector2.ONE * 0.5, "over the player")
	number.free()

func test_a_game_sets_how_high_over_the_player_and_how_the_numbers_look() -> void:
	var settings := CombatSettings.new()
	settings.player_number_lift = 40.0
	settings.player_number_color = Color.ORANGE
	settings.enemy_number_color = Color.LIGHT_BLUE
	settings.number_outline_color = Color.NAVY_BLUE
	settings.number_outline_size = 6
	settings.number_font_size = 30
	ContentFixture.use_settings(self, [settings])
	var player := Node2D.new()
	player.add_to_group(&"player")
	player.global_position = Vector2(100, 100)
	add_child_autofree(player)
	var before := _labels()
	DamageNumbers.show_player_hurt(4)
	DamageNumbers.show_enemy_hurt(&"fixture_slime", 6, Vector2(200, 100))
	var shown := _labels().filter(func(label: Label) -> bool: return not before.has(label))
	assert_eq(shown.size(), 2)
	var mine := shown[0] as Label
	assert_eq(mine.get_theme_color("font_color"), Color.ORANGE)
	assert_almost_eq(_middle(mine), Vector2(100, 60), Vector2.ONE * 0.5, "over a taller player's head")
	assert_eq(mine.get_theme_color("font_outline_color"), Color.NAVY_BLUE)
	assert_eq(mine.get_theme_constant("outline_size"), 6)
	assert_eq(mine.get_theme_font_size("font_size"), 30)
	var theirs := shown[1] as Label
	assert_eq(theirs.get_theme_color("font_color"), Color.LIGHT_BLUE)
	assert_almost_eq(_middle(theirs), Vector2(200, 100), Vector2.ONE * 0.5, "on the creature")
	for label: Label in shown:
		label.free()

func test_a_critical_hit_s_number_draws_larger_in_its_own_colour() -> void:
	var settings := CombatSettings.new()
	settings.number_font_size = 20
	settings.critical_number_color = Color.GOLD
	settings.critical_number_scale = 1.5
	ContentFixture.use_settings(self, [settings])
	var before := _labels()
	CombatEvents.enemy_hurt.emit(&"fixture_slime", 6, Vector2(200, 100), false)
	CombatEvents.enemy_hurt.emit(&"fixture_slime", 12, Vector2(400, 100), true)
	var shown := _labels().filter(func(label: Label) -> bool: return not before.has(label))
	assert_eq(shown.size(), 2)
	var plain := shown[0] as Label
	var critical := shown[1] as Label
	assert_eq(plain.get_theme_font_size("font_size"), 20)
	assert_eq(plain.get_theme_color("font_color"), settings.enemy_number_color)
	assert_eq(critical.get_theme_font_size("font_size"), 30, "half as large again")
	assert_eq(critical.get_theme_color("font_color"), Color.GOLD)
	assert_almost_eq(_middle(critical), Vector2(400, 100), Vector2.ONE * 0.5, "centred where it lands too")
	var view := critical.get_viewport().get_visible_rect().size
	settings.number_font_size = 4
	var small := DamageNumbers.pop(3, Vector2(600, 100), Color.WHITE, 1.5)
	assert_eq(small.get_theme_font_size("font_size"), roundi(maxi(4, ReadableText.min_font_size(view)) * 1.5), "larger than a phone's smallest, not raised to it")
	for label: Label in shown + [small]:
		label.free()

func test_a_number_too_small_to_read_on_a_phone_draws_larger() -> void:
	var settings := CombatSettings.new()
	settings.number_font_size = 4
	ContentFixture.use_settings(self, [settings])
	var number := DamageNumbers.pop(2, Vector2(300, 200), Color.WHITE)
	var view := number.get_viewport().get_visible_rect().size
	assert_eq(number.get_theme_font_size("font_size"), maxi(4, ReadableText.min_font_size(view)))
	assert_gt(number.get_theme_font_size("font_size"), 4)
	number.free()

func test_numbers_landing_at_once_stack_and_a_number_elsewhere_stays_put() -> void:
	for reduced: bool in [false, true]:
		GameSettings.reduced_motion = reduced
		var first := DamageNumbers.pop(5, Vector2(300, 200), Color.WHITE)
		var second := DamageNumbers.pop(2, Vector2(300, 200), Color.WHITE)
		var third := DamageNumbers.pop(9, Vector2(310, 204), Color.WHITE)
		assert_almost_eq(_middle(first), Vector2(300, 200), Vector2.ONE * 0.5, "the first where it lands")
		assert_lt(_middle(second).y, _middle(first).y, "the next above it")
		assert_almost_eq(_middle(second).x, 300.0, 0.5, "straight above")
		for pair: Array in [[first, second], [first, third], [second, third]]:
			assert_false((pair[0] as Label).get_global_rect().grow(-1.0).intersects((pair[1] as Label).get_global_rect()), "none over another")
		var apart := DamageNumbers.pop(4, Vector2(600, 200), Color.WHITE)
		assert_almost_eq(_middle(apart), Vector2(600, 200), Vector2.ONE * 0.5, "one elsewhere where it lands")
		for label: Label in [first, second, third, apart]:
			label.free()
	var later := DamageNumbers.pop(5, Vector2(300, 200), Color.WHITE)
	assert_almost_eq(_middle(later), Vector2(300, 200), Vector2.ONE * 0.5, "where it lands once the others are gone")
	later.free()

func test_numbers_with_a_thick_outline_stack_clear_of_each_other_s_outline() -> void:
	GameSettings.reduced_motion = true
	var settings := CombatSettings.new()
	settings.number_outline_size = 16
	ContentFixture.use_settings(self, [settings])
	var first := DamageNumbers.pop(5, Vector2(300, 200), Color.WHITE)
	var second := DamageNumbers.pop(2, Vector2(300, 200), Color.WHITE)
	assert_almost_eq(_middle(first), Vector2(300, 200), Vector2.ONE * 0.5, "the first where it lands")
	assert_false(first.get_global_rect().grow(16.0).grow(-1.0).intersects(second.get_global_rect().grow(16.0)), "the next clear of its outline")
	var beside := DamageNumbers.pop(4, Vector2(300 + DamageNumbers.SIZE.x + 34.0, 200), Color.WHITE)
	assert_almost_eq(_middle(beside), Vector2(300 + DamageNumbers.SIZE.x + 34.0, 200), Vector2.ONE * 0.5, "one whose outline does not meet theirs where it lands")
	for label: Label in [first, second, beside]:
		label.free()

func test_nothing_lost_shows_nothing() -> void:
	assert_null(DamageNumbers.pop(0, Vector2.ZERO, Color.WHITE))

func _middle(label: Label) -> Vector2:
	return label.global_position + label.size / 2.0

func _labels() -> Array:
	return DamageNumbers.host().get_children().filter(func(node: Node) -> bool: return node is Label)
