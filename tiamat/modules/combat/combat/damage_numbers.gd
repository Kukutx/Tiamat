class_name DamageNumbers
extends RefCounted

## The numbers that pop up where a hit lands: how much health a creature lost
## (`CombatEvents.enemy_hurt`, a hit or an affliction's tick) over where it
## stands, and how much the player lost (`CombatEvents.player_hurt`) over them,
## in red; how far over them, their colors and their size are the game's
## (`CombatSettings`), and a phone reads them however far out the camera
## draws the world (`ReadableText`). Each rises `RISE` pixels and fades over
## `SECONDS`; with reduced motion it stays where it rose from and only fades.
## The player turns them off with the combat module's Damage Numbers option
## (`OPTION`, on unless a game's definition says otherwise). `CombatModule`
## connects them.

## The player's switch for them (`GameSettings.get_option()`).
const OPTION := &"damage_numbers"
## How far a number rises, in pixels, and how long it shows, in seconds.
const RISE := 10.0
const SECONDS := 0.7
## Drawn over the world's actors and effects.
const Z_INDEX := 60
const SIZE := Vector2(48.0, 14.0)

## Pops up the health a creature lost at `position`.
static func show_enemy_hurt(_enemy_id: StringName, amount: int, position: Vector2) -> void:
	pop(amount, position, CombatSettings.current().enemy_number_color)

## Pops up the health the player lost over them (`CombatSettings.player_number_lift`).
static func show_player_hurt(amount: int) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var player := tree.get_first_node_in_group(&"player") as Node2D if tree != null else null
	if player != null:
		var settings := CombatSettings.current()
		pop(amount, player.global_position + Vector2(0.0, -settings.player_number_lift), settings.player_number_color)

## Where the numbers go: the running scene (the place the player is in), or
## the root while none runs.
static func host() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return null
	return tree.current_scene if tree.current_scene != null else tree.root

## Whether the player wants the numbers: on unless they turned the option off
## (or a game declares none).
static func are_shown() -> bool:
	if GameSettings.options.find(OPTION) == null:
		return true
	var shown: Variant = GameSettings.get_option(OPTION)
	return not (shown is bool) or bool(shown)

## Pops `amount` up among the world (`host()`), centred on `at` in `color`; the
## label, or null when the player turned them off or nothing was lost.
static func pop(amount: int, at: Vector2, color: Color) -> Label:
	var parent := host()
	if amount <= 0 or not are_shown() or parent == null:
		return null
	var label := Label.new()
	label.text = str(amount)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var settings := CombatSettings.current()
	label.add_theme_font_size_override("font_size", settings.number_font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", settings.number_outline_color)
	label.add_theme_constant_override("outline_size", 3)
	label.z_index = Z_INDEX
	parent.add_child(label)
	ReadableText.raise(label)
	# As wide as `SIZE`, as tall as its font asks.
	label.size = SIZE
	label.global_position = at - label.size / 2.0
	var tween := label.create_tween()
	if not GameSettings.reduced_motion:
		tween.tween_property(label, "position:y", label.position.y - RISE, SECONDS) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(label, "modulate:a", 0.0, SECONDS * 0.4).set_delay(SECONDS * 0.6)
	tween.tween_callback(label.queue_free)
	return label
