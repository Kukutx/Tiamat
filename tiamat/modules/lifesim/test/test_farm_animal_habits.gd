extends GutTest

## What a farm animal does from moment to moment (`FarmAnimal`): it walks,
## eats or stands as often and as long as its kind says
## (`FarmAnimalData.walk_chance`, `busy_from`), and a kind whose chances or
## spells cannot be is a content problem.

const ContentFixture := preload("res://tiamat/core/test/content_fixture.gd")
const ANIMAL_SCENE := preload("res://tiamat/modules/lifesim/animals/farm_animal.tscn")

func before_each() -> void:
	ContentFixture.use(self, _content())

func after_each() -> void:
	ContentRegistry.active = ContentDB

func test_a_kind_that_always_walks_keeps_on_walking() -> void:
	var hen := _add_animal(&"fixture_restless_hen", Vector2(6000, 6000))
	var moving := 0
	for frame in range(90):
		await get_tree().physics_frame
		if not hen.velocity.is_zero_approx():
			moving += 1
	assert_gt(moving, 60, "after its first short stand it walks from spot to spot")
	assert_lte(hen.global_position.distance_to(Vector2(6000, 6000)), hen.data.wander_radius + 3.0, "around where it stood")

func test_a_kind_that_always_eats_stays_where_it_stands() -> void:
	var pig := _add_animal(&"fixture_hungry_pig", Vector2(6400, 6000))
	assert_eq(pig.get_behavior(), FarmAnimal.Behavior.IDLE, "it stands first")
	for frame in range(90):
		await get_tree().physics_frame
	assert_eq(pig.get_behavior(), FarmAnimal.Behavior.EAT, "then eats")
	assert_eq(pig.global_position, Vector2(6400, 6000), "and never walks off")

func test_a_kind_whose_chances_or_spells_cannot_be_is_a_problem() -> void:
	var odd := _animal(&"fixture_odd")
	odd.walk_chance = 0.7
	odd.eat_chance = 0.5
	odd.busy_from = 5.0
	odd.busy_to = 2.0
	assert_eq(odd.find_problems(ContentRegistry.active), PackedStringArray([
		"walks and eats more often than it does anything (0.7 and 0.5)",
		"keeps at what it does at least 5.0 seconds but at most 2.0",
	]))
	odd.eat_chance = 0.3
	odd.busy_to = 5.0
	assert_eq(odd.find_problems(ContentRegistry.active), PackedStringArray(), "walking or eating each time, the same spell each time, is fine")

func _add_animal(kind: StringName, at: Vector2) -> FarmAnimal:
	var animal := ANIMAL_SCENE.instantiate() as FarmAnimal
	animal.data = FarmAnimalData.find(kind)
	animal.persistent_id = &""
	animal.global_position = at
	add_child_autofree(animal)
	return animal

# A hen that only ever walks, for a tenth of a second at a time between
# walks, and a pig that only ever eats, a tenth of a second at a time.
func _content() -> Array:
	var hen := _animal(&"fixture_restless_hen")
	hen.walk_chance = 1.0
	hen.eat_chance = 0.0
	hen.busy_from = 0.1
	hen.busy_to = 0.1
	hen.move_speed = 60.0
	var pig := _animal(&"fixture_hungry_pig")
	pig.walk_chance = 0.0
	pig.eat_chance = 1.0
	pig.busy_from = 0.1
	pig.busy_to = 0.1
	var hay := ItemData.new()
	hay.id = &"fixture_hay"
	hay.display_name = "Hay"
	hay.tags = PackedStringArray(["animal_feed"])
	return [hen, pig, hay]

func _animal(id: StringName) -> FarmAnimalData:
	var animal := FarmAnimalData.new()
	animal.id = id
	animal.display_name = String(id).capitalize()
	animal.housing_type = &"coop"
	animal.feed_item_id = &"fixture_hay"
	return animal
