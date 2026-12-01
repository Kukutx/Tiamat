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

## The enemy id for `floor`: the tier with the deepest minimum floor reached.
func get_enemy_id(floor: int) -> StringName:
	return EnemyTier.deepest(enemy_tiers, floor)

## The enemy ids of the guardian tiers (`EnemyTier.guardian_every`) that guard
## `floor`; empty on an ordinary floor.
func get_guardian_ids(floor: int) -> Array[StringName]:
	return EnemyTier.guardians(enemy_tiers, floor)

## Every id that `registry` does not know, as readable problems.
func find_problems(registry: ContentRegistry) -> PackedStringArray:
	var problems := PackedStringArray()
	if floors < 1:
		problems.append("mine floor table has no floors")
	if elevator_every < 0:
		problems.append("mine floor table elevator stops every %d floors" % elevator_every)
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
