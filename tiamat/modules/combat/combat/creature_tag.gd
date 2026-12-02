class_name CreatureTag
extends RefCounted

## The name and health a creature (`HostileCreature`) shows over it, on its
## `health_label` ("Slime 12/30", "Hulking Slime 45/45" in an elite form).
## It shows while the creature stands, with
## `CombatSettings.tags_while_hunting` only while it hunts the player, so a
## crowd standing by shows none, and never while the HUD shows its health
## instead (`shown_elsewhere`: the boss a `BossLine` follows).
##
## Tags never cover each other: of creatures standing close, the one nearest
## the bottom of the screen keeps its tag where it is, and each tag behind
## rises just above those it would cover, gliding there and back down as they
## part (`CombatSettings.tag_glide_speed`; at once with reduced motion). One
## that would rise further than `CombatSettings.tag_most_rise` hides until
## there is room, so a crowd shows the tags of those in front rather than a
## tower of them: room to spare on every side, and clear of all the others
## pass over as they glide to their places. The first creature of a view to move
## in a physics frame lays out every tag of that view (`advance()`).

# Where a view keeps the physics frame its tags were last laid out in.
const LAID_OUT_META := &"creature_tags_laid_out"
# The room between a tag and the one it rose above, in pixels of the world:
# more than float rounding, so a tag laid just above another never counts as
# covering it.
const GAP := 1.0
# How much room to spare a hidden tag needs on every side to show again, in
# pixels of the world, so one at the edge of a crowd does not blink as the
# crowd shuffles.
const CROWD_MARGIN := 4.0

## Whether the HUD shows its health, so it shows none over it.
var shown_elsewhere := false:
	set(value):
		if value != shown_elsewhere:
			shown_elsewhere = value
			refresh()

var _creature: HostileCreature
# Whether it would show (`refresh()`), and whether it hides all the same for
# want of room above those in front of it (`lay_out()`).
var _shown := false
var _crowded := false
# Where its label stands while it covers no other, and how far above that it
# should stand now, in pixels of the world.
var _home_y := NAN
var _lift := 0.0
# How wide its text draws.
var _width := 0.0

func _init(creature: HostileCreature) -> void:
	_creature = creature

## Shows the creature's name and health over it as they are now, or hides
## them.
func refresh() -> void:
	var label := _creature.health_label
	if label == null:
		return
	var data := _creature.data
	_shown = data != null and not _creature.is_defeated and not shown_elsewhere \
		and (_creature.is_hunting() or not CombatSettings.current().tags_while_hunting)
	label.visible = _shown and not _crowded
	if data != null:
		label.text = "%s %d/%d" % [_creature.get_display_name(), _creature.health.current, _creature.health.maximum]
		_width = label.get_theme_font(&"font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size(&"font_size")).x

## Moves its label toward where it stands clear of the others, laying out the
## tags of its view first when no creature did this physics frame.
func advance(delta: float) -> void:
	var label := _creature.health_label
	if label == null:
		return
	if is_nan(_home_y):
		_home_y = label.position.y
	var view := _creature.get_viewport()
	var frame := Engine.get_physics_frames()
	if int(view.get_meta(LAID_OUT_META, -1)) != frame:
		view.set_meta(LAID_OUT_META, frame)
		lay_out(view)
	var speed := CombatSettings.current().tag_glide_speed
	var target := _home_y - _lift
	if speed <= 0.0 or GameSettings.reduced_motion:
		label.position.y = target
	else:
		label.position.y = move_toward(label.position.y, target, speed * delta)

## Where its text draws while it stands at home, in the world.
func get_home_rect() -> Rect2:
	var label := _creature.health_label
	return Rect2(_creature.global_position + Vector2(label.position.x + (label.size.x - _width) * 0.5, _get_home_y()), Vector2(_width, label.size.y))

## How far above its home its label should stand now, in pixels of the world.
func get_lift() -> float:
	return _lift

## Whether it hides for want of room above the tags in front of it.
func is_crowded() -> bool:
	return _crowded

## Raises each shown tag of `view` above those of the creatures in front of it
## that it would cover, and hides each that would rise too far.
static func lay_out(view: Viewport) -> void:
	var tags: Array[CreatureTag] = []
	for node in view.get_tree().get_nodes_in_group(HostileCreature.GROUP):
		var creature := node as HostileCreature
		if creature != null and creature.get_viewport() == view and creature.health_label != null and creature.tag._shown and creature.is_visible_in_tree():
			tags.append(creature.tag)
	var settings := CombatSettings.current()
	var most_rise := maxf(settings.tag_most_rise, 0.0)
	var gliding := settings.tag_glide_speed > 0.0 and not GameSettings.reduced_motion
	# The nearest the bottom of the screen first: it is drawn in front.
	tags.sort_custom(func(a: CreatureTag, b: CreatureTag) -> bool:
		var a_y := a._creature.global_position.y
		var b_y := b._creature.global_position.y
		return a_y > b_y if a_y != b_y else a._creature.get_instance_id() < b._creature.get_instance_id())
	# Where each tag laid out stands clear, and all it will draw over on its
	# way there from where it draws now.
	var placed: Array[Rect2] = []
	var drawn: Array[Rect2] = []
	for tag in tags:
		var home := tag.get_home_rect()
		var rect := _laid_clear(home, placed)
		var lift := home.position.y - rect.position.y
		var crowded := lift > most_rise
		if tag._crowded and not crowded:
			# A hidden tag shows again only with room to spare on every side,
			# and not where the others will pass while they glide to their
			# places.
			var spare := _laid_clear(home.grow(CROWD_MARGIN), placed)
			crowded = home.position.y - CROWD_MARGIN - spare.position.y > most_rise \
				or (gliding and drawn.any(func(other: Rect2) -> bool: return rect.intersects(other)))
		tag._set_crowded(crowded, lift)
		if not crowded:
			placed.append(rect)
			drawn.append(tag._get_drawn_rect().merge(rect))

# Where `rect` stands just above those of `placed` it would cover, and above
# those it would cover there in turn.
static func _laid_clear(rect: Rect2, placed: Array[Rect2]) -> Rect2:
	# Each pass leaves it above at least one more of them, so as many passes as
	# there are lay it clear of all.
	for _pass in placed.size():
		var covering := false
		for other in placed:
			if rect.intersects(other):
				rect.position.y = other.position.y - rect.size.y - GAP
				covering = true
		if not covering:
			break
	return rect

func _set_crowded(crowded: bool, lift: float) -> void:
	var label := _creature.health_label
	if not crowded:
		_lift = lift
		if _crowded:
			# It shows again where it now stands clear, not where it hid.
			label.position.y = _get_home_y() - _lift
	_crowded = crowded
	label.visible = _shown and not _crowded

# Where its text draws now, in the world: above its home by how far its label
# has risen so far.
func _get_drawn_rect() -> Rect2:
	var rect := get_home_rect()
	rect.position.y += _creature.health_label.position.y - _get_home_y()
	return rect

func _get_home_y() -> float:
	return _creature.health_label.position.y if is_nan(_home_y) else _home_y
