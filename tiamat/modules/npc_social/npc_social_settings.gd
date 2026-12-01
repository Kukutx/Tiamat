class_name NpcSocialSettings
extends ModuleSettings

## What a game sets for the NPC and social module
## (`GameDefinition.module_settings`): how friendship is counted
## (`RelationshipManager`), in hearts and the points that make one, and what a
## day's first talk with an NPC and a gift of each taste give.

## How many friendship points make a heart.
@export_range(1, 10000, 1) var points_per_heart := 250
## The most hearts a friendship reaches.
@export_range(1, 99, 1) var max_hearts := 10
## The friendship points the first talk of the day with an NPC gives.
@export_range(0, 10000, 1) var talk_points := 10

@export_group("Gifts")
## The friendship points a gift gives by how the NPC takes it
## (`NpcProfileData.taste_of()`), before a birthday scales them.
@export_range(-1000, 1000, 1) var loved_gift_points := 80
@export_range(-1000, 1000, 1) var liked_gift_points := 45
@export_range(-1000, 1000, 1) var neutral_gift_points := 15
@export_range(-1000, 1000, 1) var disliked_gift_points := -20
## How many times a gift counts on the NPC's birthday; 1 counts it as on any
## other day.
@export_range(1.0, 10.0, 0.5) var birthday_gift_scale := 2.0

## The running game's NPC and social settings.
static func current() -> NpcSocialSettings:
	return GameDefinition.current().get_settings(NpcSocialSettings) as NpcSocialSettings

## The most friendship points a friendship reaches: its full hearts.
func max_points() -> int:
	return maxi(points_per_heart, 1) * maxi(max_hearts, 0)

## The friendship points a gift the NPC takes with `taste` gives, before a
## birthday scales them.
func gift_points(taste: NpcProfileData.Taste) -> int:
	match taste:
		NpcProfileData.Taste.LOVED:
			return loved_gift_points
		NpcProfileData.Taste.LIKED:
			return liked_gift_points
		NpcProfileData.Taste.DISLIKED:
			return disliked_gift_points
		_:
			return neutral_gift_points

## The friendship a gift of `points` gives on the NPC's birthday.
func birthday_points(points: int) -> int:
	return roundi(points * birthday_gift_scale)

## What the player reads on an NPC's birthday of how a gift counts: "Their
## birthday: a gift counts twice", or as many times as the game scales it.
func describe_birthday_gift() -> String:
	if is_equal_approx(birthday_gift_scale, 2.0):
		return String(TranslationServer.translate("Their birthday: a gift counts twice"))
	if birthday_gift_scale <= 1.0:
		return String(TranslationServer.translate("It is their birthday"))
	# A whole number reads without its ".0": "3 times", "1.5 times".
	var times := str(roundi(birthday_gift_scale)) if is_equal_approx(birthday_gift_scale, roundf(birthday_gift_scale)) else String.num(birthday_gift_scale, 2)
	return String(TranslationServer.translate("Their birthday: a gift counts %s times")) % times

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
	if birthday_gift_scale < 1.0:
		problems.append("a birthday makes a gift count for less")
	return problems
