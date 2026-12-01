extends GutTest

## Where an idle creature strolls (`CreatureRoam`, `EnemyData.wander_radius`):
## rests as long as its kind says, then walks to spots around where it was
## placed at its kind's pace (even one that chased the player from its first
## frame), gives up a spot it cannot reach, and walks back from where a chase
## drew it.

const ContentFixture := preload("res://tiamat/core/test/content_fixture.gd")
const HOSTILE_CREATURE_SCENE := preload("res://tiamat/modules/combat/combat/hostile_creature.tscn")
const STEP := 1.0 / 60.0
const SPEED := 20.0

func before_each() -> void:
	ContentFixture.use(self, _fixture_content())

func after_each() -> void:
	ContentRegistry.active = ContentDB
	# The creatures the test left go after this hook; their fight goes now.
	FightState.end_fight()

func test_it_rests_then_walks_to_spots_within_its_radius() -> void:
	var home := Vector2(100, 100)
	var roam := CreatureRoam.new(home, 30.0, GameRandom.stream("fixture roam"))
	var at := home
	assert_eq(roam.step(at, STEP, SPEED), Vector2.ZERO, "it rests first")
	var arrivals := 0
	var farthest := 0.0
	for frame in range(60 * 30):
		var was_walking := roam.is_walking()
		at += _move(roam.step(at, STEP, SPEED))
		farthest = maxf(farthest, at.distance_to(home))
		assert_lte(roam.get_spot().distance_to(home), 30.0 + 0.001, "every spot lies within its radius")
		if was_walking and not roam.is_walking():
			arrivals += 1
			assert_lte(at.distance_to(roam.get_spot()), maxf(CreatureRoam.ARRIVED, SPEED * STEP) + 0.001, "it rests once at its spot")
	assert_gte(arrivals, 5, "over half a minute it strolls to spot after spot")
	assert_lte(farthest, 30.0 + SPEED * STEP, "and never strays past its radius")
	assert_gt(farthest, 5.0, "though it does stroll")

func test_every_stroll_sets_off_from_home() -> void:
	# A spot it stood at already ended a stroll before its first step: it
	# rested twice over, and a creature of the world stood still for seconds.
	var still := 0
	for index in 1000:
		var rolls := GameRandomStream.new(("fixture stroll %d" % index).sha256_buffer())
		var roam := CreatureRoam.new(Vector2.ZERO, 24.0, rolls)
		var way := Vector2.ZERO
		while roam.get_spot() == Vector2.ZERO:
			way = roam.step(Vector2.ZERO, STEP, SPEED)
		if way.length() <= CreatureRoam.ARRIVED or not roam.is_walking():
			still += 1
	assert_eq(still, 0, "of a thousand creatures, each walks off once it has rested")

func test_it_rests_as_long_as_it_is_told() -> void:
	var roam := CreatureRoam.new(Vector2.ZERO, 30.0, GameRandom.stream("fixture told"), 2.0, 2.0)
	var rested := 0.0
	while roam.step(Vector2.ZERO, STEP, SPEED).is_zero_approx() and rested < 10.0:
		rested += STEP
	assert_almost_eq(rested, 2.0, STEP * 1.5, "it rests the two seconds it was told")
	var restless := CreatureRoam.new(Vector2.ZERO, 30.0, GameRandom.stream("fixture restless"), 0.0, 0.0)
	var at := Vector2.ZERO
	var moving := 0
	for frame in range(60 * 10):
		var way := restless.step(at, STEP, SPEED)
		at += _move(way)
		if not way.is_zero_approx():
			moving += 1
	assert_gt(moving, 540, "one told not to rest strolls on and on, nine frames in ten at least")

func test_a_kind_that_rests_longer_than_it_may_is_a_problem() -> void:
	var kind := EnemyData.new()
	kind.id = &"fixture_confused"
	kind.rest_from = 5.0
	kind.rest_to = 2.0
	assert_eq(kind.find_problems(ContentRegistry.active), PackedStringArray(["rests at least 5.0 seconds but at most 2.0"]))
	kind.rest_to = 5.0
	assert_eq(kind.find_problems(ContentRegistry.active), PackedStringArray(), "resting just as long each time is fine")

func test_it_gives_a_spot_it_cannot_reach_up_and_rests() -> void:
	var home := Vector2(0, 0)
	var roam := CreatureRoam.new(home, 40.0, GameRandom.stream("fixture blocked"))
	var frames := 0
	while not roam.is_walking() and frames < 60 * 10:
		roam.step(home, STEP, SPEED)
		frames += 1
	assert_true(roam.is_walking(), "it sets off for a spot")
	var patience := home.distance_to(roam.get_spot()) / SPEED * CreatureRoam.PATIENCE
	var walked := 0.0
	# A wall holds it where it stands.
	while walked < patience + 1.0:
		if roam.step(home, STEP, SPEED).is_zero_approx():
			break
		walked += STEP
	assert_false(roam.is_walking(), "it gives the spot up")
	assert_almost_eq(walked, patience, STEP * 2.0, "once its patience runs out")
	assert_eq(roam.step(home, STEP, SPEED), Vector2.ZERO, "and rests before it tries another")

func test_one_a_chase_drew_away_walks_back_within_its_radius() -> void:
	var home := Vector2(0, 0)
	var roam := CreatureRoam.new(home, 20.0, GameRandom.stream("fixture home"))
	var at := Vector2(200, 0)
	for frame in range(60 * 20):
		at += _move(roam.step(at, STEP, SPEED))
	assert_lte(at.distance_to(home), 20.0 + SPEED * STEP, "it strolls home")

func test_the_same_stream_strolls_the_same_way() -> void:
	var first := CreatureRoam.new(Vector2.ZERO, 50.0, GameRandom.stream("fixture same"))
	var second := CreatureRoam.new(Vector2.ZERO, 50.0, GameRandom.stream("fixture same"))
	var at_first := Vector2.ZERO
	var at_second := Vector2.ZERO
	for frame in range(60 * 10):
		at_first += _move(first.step(at_first, STEP, SPEED))
		at_second += _move(second.step(at_second, STEP, SPEED))
	assert_eq(at_first, at_second)

func test_a_creature_strolls_near_where_it_was_placed_and_a_guardian_stands() -> void:
	var roamer := _add_creature(&"fixture_roamer", Vector2(5000, 5000))
	var guardian := _add_creature(&"fixture_guardian", Vector2(5200, 5000))
	var farthest := 0.0
	# Its first rest is at most its kind's `rest_to` long; then it strolls a
	# second.
	for frame in range(roundi((roamer.data.rest_to + 1.0) * Engine.physics_ticks_per_second)):
		await get_tree().physics_frame
		farthest = maxf(farthest, roamer.global_position.distance_to(Vector2(5000, 5000)))
	assert_gt(farthest, 1.0, "a creature with a wander radius strolls")
	assert_lte(farthest, roamer.data.wander_radius + CreatureRoam.ARRIVED, "within it")
	assert_eq(roamer.get_state(), HostileCreature.STATE_IDLE, "strolling is idle: it hunts no one")
	assert_eq(guardian.global_position, Vector2(5200, 5000), "one without stands at its post")

func test_a_creature_that_chases_from_its_first_frame_strolls_around_where_it_was_placed() -> void:
	var player := CharacterBody2D.new()
	player.add_to_group(&"player")
	player.global_position = Vector2(5060, 5000)
	add_child_autofree(player)
	var roamer := _add_creature(&"fixture_roamer", Vector2(5000, 5000))
	for frame in range(30):
		await get_tree().physics_frame
	assert_eq(roamer.get_state(), HostileCreature.STATE_CHASE, "the player stood near from the first")
	assert_gt(roamer.global_position.x, 5005.0, "and it went after them")
	assert_eq(roamer.get_home(), Vector2(5000, 5000), "yet it strolls around where it was placed")

func test_a_restless_quick_kind_strolls_at_its_full_speed_at_once() -> void:
	var critter := _add_creature(&"fixture_critter", Vector2(5400, 5000))
	var roamer := _add_creature(&"fixture_roamer", Vector2(5600, 5000))
	for frame in range(3):
		await get_tree().physics_frame
	assert_almost_eq(critter.velocity.length(), critter.data.move_speed, 0.01, "it never rests and strolls at its full speed")
	assert_eq(roamer.velocity, Vector2.ZERO, "one of the usual kind is still at its first rest")

func _move(way: Vector2) -> Vector2:
	return way.normalized() * SPEED * STEP if not way.is_zero_approx() else Vector2.ZERO

func _add_creature(kind: StringName, at: Vector2) -> HostileCreature:
	var creature := HOSTILE_CREATURE_SCENE.instantiate() as HostileCreature
	creature.data = EnemyData.find(kind)
	creature.global_position = at
	add_child_autofree(creature)
	return creature

# A slime that strolls 24 pixels around, one that stands, and a critter that
# darts about at its full speed and never rests.
func _fixture_content() -> Array:
	var roamer := EnemyData.new()
	roamer.id = &"fixture_roamer"
	roamer.wander_radius = 24.0
	var guardian := EnemyData.new()
	guardian.id = &"fixture_guardian"
	var critter := EnemyData.new()
	critter.id = &"fixture_critter"
	critter.wander_radius = 24.0
	critter.roam_pace = 1.0
	critter.rest_from = 0.0
	critter.rest_to = 0.0
	return [roamer, guardian, critter]
