class_name DamageNumbers
extends RefCounted

## The numbers that pop up where a hit lands: how much health a creature lost
## (`CombatEvents.enemy_hurt`, a hit or an affliction's tick) over where it
## stands, and how much the player lost (`CombatEvents.player_hurt`) over them,
## in red, and a critical hit's larger and in a colour of its own
## (`CombatSettings.critical_number_scale`); how far over them, their colors
## and their size are the game's
## (`CombatSettings`), and a phone reads them however far out the camera
## draws the world (`ReadableText`). Each rises its `number_rise` and fades
## over its `number_seconds` (`CombatSettings`); with reduced motion it stays
## where it rose from and only fades. A number that would show over another
## still showing shows above it instead, so a hit and an affliction's tick at
## once, or two creatures hurt side by side, both read.
## The player turns them off with the combat module's Damage Numbers option
## (`OPTION`, on unless a game's definition says otherwise). `CombatModule`
## connects them.

## The player's switch for them (`GameSettings.get_option()`).
const OPTION := &"damage_numbers"
## Drawn over the world's actors and effects.
const Z_INDEX := 60
## The group of the numbers showing now.
const GROUP := &"hit_numbers"
const SIZE := Vector2(48.0, 14.0)

## Pops up the health a creature lost at `position`, larger and in its own
## colour for a `critical` hit.
static func show_enemy_hurt(_enemy_id: StringName, amount: int, position: Vector2, critical := false) -> void:
	var settings := CombatSettings.current()
	if critical:
		pop(amount, position, settings.critical_number_color, settings.critical_number_scale)
	else:
		pop(amount, position, settings.enemy_number_color)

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

## Where the top left of a number that would cover `spot` shows clear of the
## numbers showing now (`GROUP`): above the highest of them it would cover.
## Each is taken with its outline, `margin` pixels round its text, so no
## number's outline runs over another's digits.
static func clear_spot(spot: Rect2, margin := 0.0) -> Vector2:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return spot.position
	var drawn := spot.grow(margin)
	var shown := tree.get_nodes_in_group(GROUP)
	for attempt in shown.size():
		var moved := false
		for node: Node in shown:
			var other := (node as Control).get_global_rect().grow(margin)
			if drawn.grow(-1.0).intersects(other):
				drawn.position.y = other.position.y - drawn.size.y
				moved = true
		if not moved:
			break
	return drawn.position + Vector2(margin, margin)

## Pops `amount` up among the world (`host()`), centred on `at` in `color`,
## `scale` times as large as the others (once raised to read on a phone), or
## above the numbers showing there (`clear_spot()`); the label, or null when
## the player turned them off or nothing was lost.
static func pop(amount: int, at: Vector2, color: Color, scale := 1.0) -> Label:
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
	label.add_theme_constant_override("outline_size", settings.number_outline_size)
	label.z_index = Z_INDEX
	parent.add_child(label)
	ReadableText.raise(label)
	if scale != 1.0:
		label.add_theme_font_size_override("font_size", maxi(roundi(label.get_theme_font_size("font_size") * scale), 1))
	# As wide as `SIZE`, as tall as its font asks.
	label.size = SIZE
	label.global_position = clear_spot(Rect2(at - label.size / 2.0, label.size), settings.number_outline_size)
	label.add_to_group(GROUP)
	var seconds := maxf(settings.number_seconds, 0.01)
	var tween := label.create_tween()
	if not GameSettings.reduced_motion:
		tween.tween_property(label, "position:y", label.position.y - settings.number_rise, seconds) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(label, "modulate:a", 0.0, seconds * 0.4).set_delay(seconds * 0.6)
	tween.tween_callback(label.queue_free)
	return label
