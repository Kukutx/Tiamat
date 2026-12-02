class_name TouchLayout
extends RefCounted

## Where the touch controls (`TouchControls`) sit in a view: the stick at a
## lower corner, the game's buttons at the other, around the first, and the
## corner button that goes back. The controls place themselves so, and the
## test of every screen asks where they will sit in a view of its own
## (`ScreenFit.find_under_touch()`).

## The most buttons a game's controls get.
const MAX_BUTTONS := 5
## Sizes against the height of the view, at the normal touch size
## (`GameSettings.get_touch_scale()`): of a landscape view no taller than
## `TALLEST` of its width, so a tablet's taller view (4:3) shows more of the
## game rather than larger controls over it, which would cover the player at
## the edge of a level.
const STICK_RADIUS := 0.13
const BUTTON_RADIUS := 0.085
const CORNER_RADIUS := 0.06
const MARGIN := 0.05
## The tallest a landscape view's height counts, against its width: 16:9's.
const TALLEST := 9.0 / 16.0
## How far down the view the pause button sits, at its edge.
const PAUSE_HEIGHT := 0.4
## Where the buttons after the first sit around it, in their radii: left, up
## and left, up, then further left and up (mirrored while the player has the
## stick at the right, `GameSettings.touch_stick_right`), with a gap between
## any two, so none hides part of another.
const BUTTON_PLACES: Array[Vector2] = [Vector2(-2.4, 0.0), Vector2(-2.15, -2.15), Vector2(0.0, -2.4), Vector2(-4.6, 0.2), Vector2(-4.35, -2.2)]

## Where the controls sit in a view of `view`, in its part `clear` that a
## notch or rounded corners leave clear: the stick's square, the corner
## button's, then each of `buttons` buttons', in the view's coordinates.
## `pause` places the corner button as in play, at the edge above the stick
## (the HUD fills the top corners), else at the top right corner, as a menu's
## close button; `size_scale` and `stick_right` are the player's size of them
## and side of the stick (the buttons take the other, smaller where the
## clear part leaves them too little room beside it).
static func place(view: Vector2, clear: Rect2, buttons: int, pause := true, size_scale := 1.0, stick_right := false) -> Array[Rect2]:
	var unit := get_unit(view)
	var margin := unit * MARGIN
	var left := clear.position.x + margin
	var right := clear.end.x - margin
	var top := clear.position.y + margin
	var bottom := clear.end.y - margin
	var stick := unit * STICK_RADIUS * size_scale
	var stick_x := right - stick * 1.15 if stick_right else left + stick * 1.15
	var places: Array[Rect2] = [_square(Vector2(stick_x, bottom - stick * 1.15), stick)]
	var corner := unit * CORNER_RADIUS * size_scale
	if pause:
		var pause_x := right - corner if stick_right else left + corner
		places.append(_square(Vector2(pause_x, view.y * PAUSE_HEIGHT), corner))
	else:
		places.append(_square(Vector2(right - corner, top + corner), corner))
	var radius := unit * BUTTON_RADIUS * size_scale
	# Short of room beside the stick (a notch's wide strip cut off), the
	# buttons draw smaller: as wide as they need, in their radii, and a gap.
	var across: float = 2.4 if buttons <= 1 else 1.2 + BUTTON_PLACES.slice(0, buttons - 1).map(func(place: Vector2) -> float: return 1.0 - place.x).max()
	radius = minf(radius, (right - left - stick * 2.15) / (across + 0.15))
	var first_x := left + radius * 1.2 if stick_right else right - radius * 1.2
	var first := Vector2(first_x, bottom - radius * 1.2)
	for index: int in buttons:
		var place := Vector2.ZERO if index == 0 else BUTTON_PLACES[index - 1]
		# The places lie toward the middle, so they mirror when the buttons
		# take the left.
		if stick_right:
			place.x = -place.x
		places.append(_square(first + place * radius, radius if index > 0 else radius * 1.2))
	return places

## What the controls size against in a view of `view` (see `STICK_RADIUS`):
## its height, but in landscape no more than `TALLEST` of its width.
static func get_unit(view: Vector2) -> float:
	return minf(view.y, view.x * TALLEST) if view.x >= view.y else view.y

static func _square(center: Vector2, radius: float) -> Rect2:
	var size := Vector2.ONE * radius * 2.0
	return Rect2(center - size * 0.5, size)
