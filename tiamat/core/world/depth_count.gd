class_name DepthCount
extends Resource

## How many of something a depth of a way down holds (`DepthTrack`): a mine
## floor's rocks and creatures, a dungeon depth's creatures. It is `base` and
## one more for every `every` depths (the depth divided by `every`, rounded
## down), never fewer than `least` nor more than `most` (`at()`): `base` 3,
## `every` 2, `least` 4 and `most` 10 hold 4 on depths 2 and 3, 5 on 4 and 5,
## and 10 from depth 14 on.

## The count before the depth adds to it.
@export_range(0, 999, 1) var base := 0
## Every how many depths one more comes; 0: the depth adds none.
@export_range(0, 999, 1) var every := 1
## The fewest a depth holds.
@export_range(0, 999, 1) var least := 0
## The most a depth holds.
@export_range(0, 999, 1) var most := 1

## A count of `from_base` and one more every `per` depths, from `fewest` to
## `at_most`.
static func make(from_base: int, per: int, fewest: int, at_most: int) -> DepthCount:
	var count := DepthCount.new()
	count.base = from_base
	count.every = per
	count.least = fewest
	count.most = at_most
	return count

## How many a depth of `depth` holds.
func at(depth: int) -> int:
	var grown := base
	if every > 0:
		grown += floori(float(maxi(depth, 0)) / float(every))
	return clampi(grown, mini(maxi(least, 0), most), maxi(most, 0))

## What is wrong with the count, as readable problems.
func find_problems() -> PackedStringArray:
	var problems := PackedStringArray()
	if base < 0 or every < 0 or least < 0 or most < 0:
		problems.append("counts below zero (base %d, every %d, least %d, most %d)" % [base, every, least, most])
	if least > most:
		problems.append("holds at least %d but at most %d" % [least, most])
	return problems
