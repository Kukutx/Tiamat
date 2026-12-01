class_name MineFloorTable
extends Resource

## What the mine generates on the floors below the first, and how deep it goes:
## the game provides one (its `GameSetup` module assigns it to
## `MineState.floor_table`). Rocks and enemies are named by content id.

## How many floors the mine goes down; the ladder of the last leads no deeper.
@export_range(1, 9999, 1) var floors := 120
## Every how many floors the elevator stops, besides floor 1; 0: at floor 1
## only.
@export_range(0, 999, 1) var elevator_every := 5
## How many rocks a floor holds (`DepthCount`): by default 3 and one more
## every second floor, 4 to 10.
@export var rock_count := DepthCount.make(3, 2, 4, 10)
## How many creatures a floor holds besides its guardians, half as many on a
## guarded floor: by default 1 and one more every third floor, 1 to 4.
@export var enemy_count := DepthCount.make(1, 3, 1, 4)

## The rock placed when no ore tier is rolled.
@export var default_rock_id: StringName
## Ore tiers, rarest first; the first unlocked tier is guaranteed on each floor.
@export var rock_tiers: Array[MineRockTier] = []
@export var enemy_tiers: Array[EnemyTier] = []
## How often the ordinary enemies of a floor come in an elite form
## (`EliteData`); none without.
@export var elite_odds: EliteOdds
## The hazards of the ground (`Hazard`) spread over the floors, the deeper the
## more; none without.
@export var hazards: HazardSpread
## Which floors hold a chest (`LootChest`) and what it holds: each found once
## in a world, and a guarded floor's hoard sealed until its guardians fall;
## none without.
@export var chests: ChestSpread

@export_group("Layout")
## Where a floor's rocks, creatures, hazards and chest may stand, in the mine
## scene's coordinates.
@export var area := Rect2(-205, -132, 450, 264)
## How far apart they stand.
@export_range(8.0, 400.0, 1.0) var spacing := 42.0
## Where the player comes into the mine scene, and how far all of it keeps
## from there.
@export var way_in := Vector2(-305, 0)
@export_range(0.0, 400.0, 1.0) var way_in_clearance := 95.0
## Where the mine scene's ladder down stands, and how far all of it keeps from
## there.
@export var way_down := Vector2(300, 0)
@export_range(0.0, 400.0, 1.0) var way_down_clearance := 70.0

## The enemy id for `floor`: the tier with the deepest minimum floor reached.
func get_enemy_id(floor: int) -> StringName:
	return EnemyTier.deepest(enemy_tiers, floor)

## The enemy ids of the guardian tiers (`EnemyTier.guardian_every`) that guard
## `floor`; empty on an ordinary floor.
func get_guardian_ids(floor: int) -> Array[StringName]:
	return EnemyTier.guardians(enemy_tiers, floor)

## Whether `point` keeps clear of the floor's way in and its way down.
func is_clear_of_ways(point: Vector2) -> bool:
	return point.distance_to(way_in) >= way_in_clearance and point.distance_to(way_down) >= way_down_clearance

## Every id that `registry` does not know, and a floor laid out on no area or
## one its ways leave no room on, as readable problems.
func find_problems(registry: ContentRegistry) -> PackedStringArray:
	var problems := PackedStringArray()
	if not area.has_area():
		problems.append("mine floor table lays its floors out on no area")
	elif not _has_room():
		problems.append("mine floor table leaves no room on its floors clear of the ways in and down")
	if floors < 1:
		problems.append("mine floor table has no floors")
	if elevator_every < 0:
		problems.append("mine floor table elevator stops every %d floors" % elevator_every)
	for counted: Array in [["rock count", rock_count], ["enemy count", enemy_count]]:
		if counted[1] == null:
			problems.append("mine floor table has no %s" % counted[0])
			continue
		for problem: String in (counted[1] as DepthCount).find_problems():
			problems.append("mine floor table %s %s" % [counted[0], problem])
	if not registry.has_entry(MiningNodeData.KIND, default_rock_id):
		problems.append("mine floor table default rock '%s' is not a mining node" % default_rock_id)
	for tier: MineRockTier in rock_tiers:
		if tier == null or not registry.has_entry(MiningNodeData.KIND, tier.rock_id):
			problems.append("mine floor table rock tier '%s' is not a mining node" % (tier.rock_id if tier != null else &""))
			continue
		var rock := registry.get_entry(MiningNodeData.KIND, tier.rock_id) as MiningNodeData
		if rock != null and floors >= 1 and rock.minimum_mine_floor > floors:
			problems.append("mine floor table rock tier '%s' is found from floor %d, below the mine's last floor %d" % [tier.rock_id, rock.minimum_mine_floor, floors])
	for tier: EnemyTier in enemy_tiers:
		if tier != null and floors >= 1 and tier.minimum_depth > floors:
			problems.append("mine floor table enemy tier '%s' comes from floor %d, below the mine's last floor %d" % [tier.enemy_id, tier.minimum_depth, floors])
	for problem: String in EnemyTier.find_problems(enemy_tiers, registry):
		problems.append("mine floor table %s" % problem)
	if hazards != null:
		for problem: String in hazards.find_problems():
			problems.append("mine floor table %s" % problem)
	if chests != null:
		for problem: String in chests.find_problems(registry):
			problems.append("mine floor table %s" % problem)
	return problems

# Whether some point of the area, on a grid of the spacing, keeps clear of the
# ways.
func _has_room() -> bool:
	var step := maxf(spacing, 8.0)
	var y := area.position.y
	while y <= area.end.y:
		var x := area.position.x
		while x <= area.end.x:
			if is_clear_of_ways(Vector2(x, y)):
				return true
			x += step
		y += step
	return false
