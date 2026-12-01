extends GutTest

## How many of something a depth holds (`DepthCount`).

func test_a_count_grows_with_depth_between_its_least_and_most() -> void:
	var count := DepthCount.make(3, 2, 4, 10)
	assert_eq(count.at(2), 4, "never fewer than the least")
	assert_eq(count.at(3), 4)
	assert_eq(count.at(4), 5, "one more every second depth")
	assert_eq(count.at(5), 5)
	assert_eq(count.at(14), 10)
	assert_eq(count.at(200), 10, "never more than the most")
	assert_eq(count.at(-3), 4, "a depth above the first counts as the top")
	assert_eq(count.find_problems(), PackedStringArray())

func test_a_count_that_does_not_grow_stays_at_its_base() -> void:
	var count := DepthCount.make(2, 0, 0, 5)
	assert_eq(count.at(1), 2)
	assert_eq(count.at(90), 2)

func test_a_count_tells_what_is_wrong_with_it() -> void:
	var count := DepthCount.make(1, 1, 6, 3)
	assert_eq(count.at(10), 3, "a least above the most yields the most")
	assert_eq(count.find_problems(), PackedStringArray(["holds at least 6 but at most 3"]))
	count.least = 0
	count.every = -1
	assert_eq(count.find_problems(), PackedStringArray(["counts below zero (base 1, every -1, least 0, most 3)"]))
