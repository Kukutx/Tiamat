class_name SaveValues
extends RefCounted

## Reading values back from player data. A save or the profile is JSON, which
## gives every number back as a float, and a file can be edited by hand, so a
## value is taken only in the shape it was written in.

## Beyond 2^53 a float no longer holds every whole number exactly, so an int
## further from 0 does not come back from JSON as it went in.
const MAX_WHOLE_NUMBER := 9007199254740992.0
const MAX_WHOLE_INT := 9007199254740992

## `value` as an int when it is a whole number: an int, or a float JSON gave
## back for one; otherwise null.
static func whole_number(value: Variant) -> Variant:
	if typeof(value) == TYPE_INT:
		return value
	if typeof(value) == TYPE_FLOAT and is_finite(value) and value == floorf(value) and absf(value) <= MAX_WHOLE_NUMBER:
		return int(value)
	return null

## `value` as an int when it is a whole number (see `whole_number`), otherwise
## `fallback`.
static func whole_number_or(value: Variant, fallback: int) -> int:
	var whole: Variant = whole_number(value)
	return fallback if whole == null else int(whole)

## `value` as a count: a whole number of 0 or more (see `whole_number`);
## anything else reads as 0.
static func count(value: Variant) -> int:
	return maxi(whole_number_or(value, 0), 0)

## `value` as a number when it is one that can be used (an int or a float, not
## infinite nor NaN), otherwise `fallback`. GDScript makes no number of a list
## or a dictionary with `float()`: it stops the load that tries.
static func number(value: Variant, fallback := 0.0) -> float:
	if typeof(value) == TYPE_INT or (typeof(value) == TYPE_FLOAT and is_finite(value)):
		return float(value)
	return fallback

## The position `x` and `y` read back (`number()`) make, when both are numbers
## a `Vector2` holds, otherwise null: a number too large for its single
## precision (1e300, which a double holds) would make it infinite, and put
## whatever stands there out of the world.
static func point(x: Variant, y: Variant) -> Variant:
	var at := Vector2(number(x, NAN), number(y, NAN))
	return at if at.is_finite() else null

## `value` when it is true or false, otherwise `fallback`. GDScript compares
## no other kind of value with a bool: `value == true` stops the load.
static func flag(value: Variant, fallback := false) -> bool:
	return value if typeof(value) == TYPE_BOOL else fallback

## `value` as text when it is text (a String or a StringName), otherwise
## `fallback`. GDScript makes no text of a number, a list or a dictionary
## with `String()`: it stops the load that tries.
static func text(value: Variant, fallback := "") -> String:
	return String(value) if value is String or value is StringName else fallback

## `value` as an id when it is text (see `text`), otherwise none.
static func id(value: Variant) -> StringName:
	return StringName(text(value))
