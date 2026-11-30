extends GutTest

## The numbers that pop up where a hit lands (`DamageNumbers`): a creature's
## loss over it, the player's over them in red, rising and fading (only fading
## with reduced motion), and none once the player turns them off.

var _options: GameOptions
var _reduced_motion := false

func before_each() -> void:
	_options = GameSettings.options
	_reduced_motion = GameSettings.reduced_motion
	GameSettings.options = GameOptions.new(CombatModule.new().get_options())

func after_each() -> void:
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
	var number := DamageNumbers.pop(7, Vector2(300, 200), DamageNumbers.ENEMY_COLOR)
	assert_not_null(number)
	assert_eq(number.text, "7")
	assert_eq(number.get_parent(), DamageNumbers.host(), "among the world")
	assert_almost_eq(_middle(number), Vector2(300, 200), Vector2.ONE * 0.5, "centred where it lands")
	await get_tree().create_timer(DamageNumbers.SECONDS * 0.5).timeout
	assert_lt(_middle(number).y, 200.0 - 1.0, "rising")
	await get_tree().create_timer(DamageNumbers.SECONDS * 0.5 + 0.15).timeout
	assert_false(is_instance_valid(number), "gone once it faded")

func test_with_reduced_motion_a_number_only_fades() -> void:
	GameSettings.reduced_motion = true
	var number := DamageNumbers.pop(3, Vector2(300, 200), DamageNumbers.ENEMY_COLOR)
	await get_tree().create_timer(DamageNumbers.SECONDS * 0.5).timeout
	assert_almost_eq(_middle(number), Vector2(300, 200), Vector2.ONE * 0.5, "it stays where it showed")
	await get_tree().create_timer(DamageNumbers.SECONDS * 0.5 + 0.15).timeout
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
	assert_eq(number.get_theme_color("font_color"), DamageNumbers.PLAYER_COLOR)
	assert_almost_eq(_middle(number), Vector2(100, 100 - DamageNumbers.PLAYER_LIFT), Vector2.ONE * 0.5, "over the player")
	number.free()

func test_nothing_lost_shows_nothing() -> void:
	assert_null(DamageNumbers.pop(0, Vector2.ZERO, Color.WHITE))

func _middle(label: Label) -> Vector2:
	return label.global_position + label.size / 2.0

func _labels() -> Array:
	return DamageNumbers.host().get_children().filter(func(node: Node) -> bool: return node is Label)
