class_name HitStop
extends RefCounted

## The weight of a blow: as a hit lands, the whole game runs at `SCALE` of its
## speed for a few hundredths of a second of real time (`hold()`), then on at
## the speed it ran at before. A hold while another lasts lasts to whichever
## ends later; a paused game holds nothing. The combat module's swing holds
## the game as it lands (`MeleeAttack.hit_stop_seconds`), as it shakes the
## screen (`GameCamera.shake_view()`).

## How fast the game runs while held, of its speed before.
const SCALE := 0.05

# Counts the holds that ran past the last: only the latest one's end lets go.
static var _holds := 0
# When the hold lasting now ends, in milliseconds of real time
# (`Time.get_ticks_msec()`); 0 while none lasts.
static var _until := 0
# The speed the game ran at before the hold.
static var _speed := 1.0

## Holds the game `node` is in for `seconds` of real time; false when it
## holds nothing: no time, a node out of the tree, a paused game.
static func hold(node: Node, seconds: float) -> bool:
	if seconds <= 0.0 or node == null or not node.is_inside_tree() or node.get_tree().paused:
		return false
	var end := Time.get_ticks_msec() + roundi(seconds * 1000.0)
	if _until == 0:
		_speed = Engine.time_scale
		Engine.time_scale = _speed * SCALE
	elif end <= _until:
		return true
	_until = end
	_holds += 1
	var this_hold := _holds
	node.get_tree().create_timer(seconds, true, false, true).timeout.connect(
		func() -> void:
			if this_hold == _holds:
				release())
	return true

## Whether a hold lasts now.
static func is_holding() -> bool:
	return _until != 0

## Ends the hold lasting now at once: the game runs at its speed before.
static func release() -> void:
	if _until == 0:
		return
	_until = 0
	Engine.time_scale = _speed
