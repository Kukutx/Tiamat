class_name NpcSocialSettings
extends ModuleSettings

## What a game sets for the NPC and social module
## (`GameDefinition.module_settings`): how friendship is counted
## (`RelationshipManager`), in hearts and the points that make one, and what a
## day's first talk with an NPC gives.

## How many friendship points make a heart.
@export_range(1, 10000, 1) var points_per_heart := 250
## The most hearts a friendship reaches.
@export_range(1, 99, 1) var max_hearts := 10
## The friendship points the first talk of the day with an NPC gives.
@export_range(0, 10000, 1) var talk_points := 10

## The running game's NPC and social settings.
static func current() -> NpcSocialSettings:
	return GameDefinition.current().get_settings(NpcSocialSettings) as NpcSocialSettings

## The most friendship points a friendship reaches: its full hearts.
func max_points() -> int:
	return maxi(points_per_heart, 1) * maxi(max_hearts, 0)

## Whether `hearts` is a number of hearts a friendship reaches, 0 to
## `max_hearts`.
func is_heart_count(hearts: int) -> bool:
	return hearts >= 0 and hearts <= max_hearts

func find_problems(_registry: ContentRegistry) -> PackedStringArray:
	var problems := PackedStringArray()
	if points_per_heart < 1:
		problems.append("a heart takes %d friendship points" % points_per_heart)
	if max_hearts < 1:
		problems.append("a friendship reaches %d hearts" % max_hearts)
	if talk_points < 0:
		problems.append("a talk takes friendship away")
	return problems
