extends GutTest

## Creatures' tags never cover each other (`CreatureTag`): the one in front
## keeps its place, the one behind rises just above it, gliding there and back
## down once they part, at once with reduced motion; creatures far apart or
## in another view keep theirs.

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

func _fixture_content() -> Array:
	var slime := EnemyData.new()
	slime.id = &"fixture_slime"
	slime.display_name = "Slime"
	return [slime]
