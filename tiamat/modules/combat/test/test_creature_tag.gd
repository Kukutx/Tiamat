extends GutTest

## Creatures' tags never cover each other (`CreatureTag`): the one in front
## keeps its place, the one behind rises just above it, gliding there and back
## down once they part, at once with reduced motion; one that would rise too
## far hides until there is room; creatures far apart or in another view keep
## theirs.

const ContentFixture := preload("res://tiamat/core/test/content_fixture.gd")
const HOSTILE_CREATURE_SCENE := preload("res://tiamat/modules/combat/combat/hostile_creature.tscn")

var _settings: CombatSettings
var _reduced_motion := false

func before_each() -> void:
	_reduced_motion = GameSettings.reduced_motion
	_settings = CombatSettings.new()
	ContentFixture.use(self, _fixture_content())
	ContentFixture.use_settings(self, [_settings])

func after_each() -> void:
	GameSettings.reduced_motion = _reduced_motion
	ContentRegistry.active = ContentDB
	FightState.end_fight()

func test_a_tag_behind_another_rises_above_it_and_comes_back_down_apart() -> void:
	GameSettings.reduced_motion = true
	var front := _add_creature(Vector2(5000, 5004))
	var behind := _add_creature(Vector2(5020, 5000))
	var aside := _add_creature(Vector2(5400, 5000))
	await wait_physics_frames(2)
	var home := (front.health_label as Label).position.y
	assert_false(_text_rect(front).intersects(_text_rect(behind)), "neither covers the other")
	assert_eq(front.health_label.position.y, home, "the one in front keeps its place")
	assert_almost_eq(behind.health_label.position.y, home - (behind.health_label.size.y - 4.0 + CreatureTag.GAP), 0.01, "the one behind stands just above it")
	assert_eq(aside.health_label.position.y, home, "one far from them keeps its own")
	behind.global_position = Vector2(5200, 5000)
	await wait_physics_frames(2)
	assert_eq(behind.health_label.position.y, home, "apart, it comes back down")

func test_a_crowd_far_out_in_the_world_stacks_every_tag_clear_of_the_others() -> void:
	GameSettings.reduced_motion = true
	_settings.tag_most_rise = 1000.0
	var crowd: Array[HostileCreature] = []
	for index in 6:
		crowd.append(_add_creature(Vector2(123456.7 + index * 3.3, 234567.8 - index * 0.7)))
	await wait_physics_frames(2)
	for index in crowd.size():
		for other in range(index + 1, crowd.size()):
			assert_false(_text_rect(crowd[index]).intersects(_text_rect(crowd[other])), "tags %d and %d stand clear" % [index, other])

func test_a_tag_laid_just_above_another_never_counts_as_covering_it() -> void:
	GameSettings.reduced_motion = true
	# Near the origin, a tag's top less its height and back again rounds past
	# where the tag under it begins.
	var front := _add_creature(Vector2(0, 0.009))
	var behind := _add_creature(Vector2(10, -2))
	await wait_physics_frames(2)
	assert_false(_text_rect(front).intersects(_text_rect(behind)))
	assert_almost_eq(_text_rect(behind).end.y, _text_rect(front).position.y - CreatureTag.GAP, 0.01, "it stands a pixel above the other")

func test_a_tag_glides_out_of_the_way_unless_motion_is_reduced() -> void:
	GameSettings.reduced_motion = false
	_settings.tag_glide_speed = 60.0
	var front := _add_creature(Vector2(5000, 5004))
	var behind := _add_creature(Vector2(5000, 5000))
	await wait_physics_frames(2)
	var home := front.health_label.position.y
	var risen := home - behind.tag.get_lift()
	assert_gt(behind.tag.get_lift(), 0.0)
	assert_lt(behind.health_label.position.y, home, "it begins to rise")
	assert_gt(behind.health_label.position.y, risen, "a pixel a frame, not all at once")
	await wait_seconds(0.5)
	assert_almost_eq(behind.health_label.position.y, risen, 0.01, "then stands clear")

func test_a_crowd_shows_the_tags_in_front_and_hides_those_with_no_room() -> void:
	GameSettings.reduced_motion = true
	var column: Array[HostileCreature] = []
	for index in 4:
		column.append(_add_creature(Vector2(5000, 5004 - index)))
	await wait_physics_frames(2)
	var step := column[0].health_label.size.y + CreatureTag.GAP
	_settings.tag_most_rise = step * 2.5
	await wait_physics_frames(2)
	for index in 3:
		assert_true(column[index].health_label.visible, "tag %d rises %.0f, within reach" % [index, column[index].tag.get_lift()])
		assert_false(column[index].tag.is_crowded())
	assert_false(column[3].health_label.visible, "the last would rise past the others' three")
	assert_true(column[3].tag.is_crowded())
	for index in 3:
		for other in range(index + 1, 3):
			assert_false(_text_rect(column[index]).intersects(_text_rect(column[other])), "tags %d and %d stand clear" % [index, other])
	column[0].global_position.x += 300.0
	await wait_physics_frames(2)
	assert_true(column[3].health_label.visible, "with the front one gone, there is room")
	var home := column[0].health_label.position.y
	assert_almost_eq(column[3].health_label.position.y, home - (2.0 * step - 2.0), 0.01, "it shows where it stands clear")
	_settings.tag_most_rise = 0.0
	await wait_physics_frames(2)
	assert_true(column[1].health_label.visible, "at 0 the one in front still shows")
	assert_false(column[2].health_label.visible, "and each that would cover it hides")
	assert_false(column[3].health_label.visible)

func test_a_hidden_tag_needs_a_little_more_room_to_show_again() -> void:
	GameSettings.reduced_motion = false
	# Slow, so a tag gliding where it shows again would still be on its way.
	_settings.tag_glide_speed = 6.0
	var front := _add_creature(Vector2(5000, 5004))
	var behind := _add_creature(Vector2(5000, 5000))
	await wait_physics_frames(2)
	var step := front.health_label.size.y + CreatureTag.GAP
	_settings.tag_most_rise = step - 5.0
	await wait_physics_frames(2)
	assert_false(behind.health_label.visible, "a pixel more than it may rise")
	behind.global_position.y = 4998
	await wait_physics_frames(2)
	assert_false(behind.health_label.visible, "within reach, but not by its margin")
	behind.global_position.y = 4994
	await wait_physics_frames(2)
	assert_true(behind.health_label.visible, "clear by its margin")
	assert_almost_eq(behind.health_label.position.y, front.health_label.position.y - (step - 10.0), 0.01, "where it stands clear now, not gliding from where it hid")
	behind.global_position.y = 4998
	await wait_physics_frames(2)
	assert_true(behind.health_label.visible, "shown, it stays while within reach")

func test_a_hidden_tag_needs_room_to_spare_beside_another_too() -> void:
	GameSettings.reduced_motion = true
	_settings.tag_most_rise = 0.0
	var front := _add_creature(Vector2(5000, 5004))
	var behind := _add_creature(Vector2(5000, 5000))
	await wait_physics_frames(2)
	assert_false(behind.health_label.visible, "at 0, one that would cover another hides")
	var width := _text_rect(front).size.x
	behind.global_position.x = 5000 + width + 1.0
	await wait_physics_frames(2)
	assert_false(_text_rect(front).intersects(_text_rect(behind)), "a pixel clear beside it")
	assert_false(behind.health_label.visible, "but with no room to spare")
	behind.global_position.x = 5000 + width + CreatureTag.CROWD_MARGIN + 1.0
	await wait_physics_frames(2)
	assert_true(behind.health_label.visible, "with room to spare")
	behind.global_position.x = 5000 + width + 1.0
	await wait_physics_frames(2)
	assert_true(behind.health_label.visible, "shown, it stays while clear")

func test_a_hidden_tag_shows_again_only_once_the_others_glide_clear() -> void:
	GameSettings.reduced_motion = true
	_settings.tag_most_rise = 20.0
	var column: Array[HostileCreature] = []
	for index in 3:
		column.append(_add_creature(Vector2(5000, 5002 - index)))
	await wait_physics_frames(2)
	var home := column[0].health_label.position.y
	assert_gt(column[1].tag.get_lift(), 0.0, "the middle one rose")
	assert_false(column[2].health_label.visible, "the last had no room")
	GameSettings.reduced_motion = false
	_settings.tag_glide_speed = 30.0
	column[0].global_position.x += 300.0
	await wait_physics_frames(2)
	assert_lt(column[1].health_label.position.y, home - 1.0, "the middle one still gliding down")
	assert_false(column[2].health_label.visible, "the last waits for it")
	for frame in 120:
		await wait_physics_frames(1)
		if column[2].health_label.visible:
			break
	assert_true(column[2].health_label.visible, "then shows")
	assert_false(_drawn_rect(column[1], home).intersects(_drawn_rect(column[2], home)), "clear of the one below as it draws")

func test_a_hidden_tag_waits_for_one_still_to_glide_through_its_place() -> void:
	GameSettings.reduced_motion = true
	_settings.tag_most_rise = 1000.0
	var column: Array[HostileCreature] = []
	for index in 5:
		column.append(_add_creature(Vector2(6000, 6004 - index)))
	await wait_physics_frames(2)
	# Room for the fourth to rise over three others, not the fifth over four.
	_settings.tag_most_rise = (column[3].tag.get_lift() + column[4].tag.get_lift()) / 2.0
	await wait_physics_frames(2)
	assert_true(column[3].health_label.visible, "the fourth rose")
	assert_false(column[4].health_label.visible, "the last had no room")
	var home := column[0].health_label.position.y
	GameSettings.reduced_motion = false
	_settings.tag_glide_speed = 30.0
	for index in 3:
		column[index].global_position.x += 300.0 + index * 300.0
	await wait_physics_frames(2)
	assert_lt(_drawn_rect(column[3], home).end.y, column[4].tag.get_home_rect().position.y - 8.0, "the fourth still draws well above where the last would stand")
	assert_false(column[4].health_label.visible, "the last waits while the fourth glides down through its place")
	var shown := false
	for frame in 240:
		await wait_physics_frames(1)
		if column[4].health_label.visible:
			shown = true
			assert_false(_drawn_rect(column[3], home).intersects(_drawn_rect(column[4], home)), "never over the fourth as it glides")
	assert_true(shown, "then shows")

func test_tags_in_another_view_are_not_in_the_way() -> void:
	GameSettings.reduced_motion = true
	var view := SubViewport.new()
	add_child_autofree(view)
	var here := _add_creature(Vector2(5000, 5004))
	var there := HOSTILE_CREATURE_SCENE.instantiate() as HostileCreature
	there.data = EnemyData.find(&"fixture_slime")
	view.add_child(there)
	there.global_position = Vector2(5000, 5000)
	await wait_physics_frames(2)
	assert_eq(there.tag.get_lift(), 0.0, "a creature of another view stands apart")
	assert_eq(here.tag.get_lift(), 0.0)

func _add_creature(at: Vector2) -> HostileCreature:
	var creature := HOSTILE_CREATURE_SCENE.instantiate() as HostileCreature
	creature.data = EnemyData.find(&"fixture_slime")
	add_child_autofree(creature)
	creature.global_position = at
	return creature

# Where a creature's tag draws its text now, in the world.
func _text_rect(creature: HostileCreature) -> Rect2:
	var home := creature.tag.get_home_rect()
	home.position.y -= creature.tag.get_lift()
	return home

# Where a creature's tag draws its text now, its label `home` standing
# where it covers none.
func _drawn_rect(creature: HostileCreature, home: float) -> Rect2:
	var rect := creature.tag.get_home_rect()
	rect.position.y += creature.health_label.position.y - home
	return rect

func _fixture_content() -> Array:
	var slime := EnemyData.new()
	slime.id = &"fixture_slime"
	slime.display_name = "Slime"
	return [slime]
