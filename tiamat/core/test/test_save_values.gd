extends GutTest

## Reading values back from player data in the shape they were written in
## (`SaveValues`).

func test_a_whole_number_comes_back_from_an_int_or_a_float_json_gave() -> void:
	assert_eq(SaveValues.whole_number(3), 3)
	assert_eq(SaveValues.whole_number(3.0), 3)
	assert_null(SaveValues.whole_number(3.5))
	assert_null(SaveValues.whole_number("3"))
	assert_null(SaveValues.whole_number(INF))
	assert_eq(SaveValues.whole_number_or([3], 7), 7)
	assert_eq(SaveValues.count(-2), 0, "a count is never below 0")

func test_text_comes_back_only_from_text() -> void:
	assert_eq(SaveValues.text("seed"), "seed")
	assert_eq(SaveValues.text(&"seed"), "seed")
	for other: Variant in [null, 5, 2.5, true, ["seed"], {"id": "seed"}, Vector2.ONE]:
		assert_eq(SaveValues.text(other), "", "not from %s" % type_string(typeof(other)))
	assert_eq(SaveValues.text(5, "none"), "none", "else its fallback")

func test_an_id_comes_back_only_from_text() -> void:
	assert_eq(SaveValues.id("fixture_radish"), &"fixture_radish")
	assert_eq(SaveValues.id({"id": "fixture_radish"}), &"")
	assert_eq(SaveValues.id(null), &"")

func test_a_number_comes_back_only_from_a_number_that_can_be_used() -> void:
	assert_eq(SaveValues.number(3), 3.0)
	assert_eq(SaveValues.number(2.5), 2.5)
	for other: Variant in [null, "2.5", true, [2.5], {"x": 2.5}, INF, NAN]:
		assert_eq(SaveValues.number(other, -1.0), -1.0, "not from %s" % str(other))
	assert_eq(SaveValues.number("x"), 0.0, "0 by default")

func test_a_flag_comes_back_only_from_true_or_false() -> void:
	assert_true(SaveValues.flag(true))
	assert_false(SaveValues.flag(false, true))
	for other: Variant in [null, 1, 1.0, "true", [true], {"x": true}]:
		assert_false(SaveValues.flag(other), "not from %s" % str(other))
		assert_true(SaveValues.flag(other, true), "else its fallback")

func test_a_point_comes_back_only_from_numbers_a_vector2_holds() -> void:
	assert_eq(SaveValues.point(3, 4.5), Vector2(3, 4.5))
	assert_null(SaveValues.point(1e300, 0), "a double too large for a Vector2's precision")
	assert_null(SaveValues.point(0, "4"))
	assert_null(SaveValues.point(null, 0))
	assert_null(SaveValues.point([1], {"y": 2}))
