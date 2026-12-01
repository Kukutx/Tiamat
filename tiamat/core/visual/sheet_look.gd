class_name SheetLook
extends RefCounted

## How a creature or an animal looks: the frames of its sprite sheet on a
## `Sprite2D` (`SheetAnimator`), or, while its kind has no art, a stand-in
## shape (`Polygon2D`) that shows, hides and glows all the same, so a kind
## whose art is missing still plays. The node owns both and places them; this
## draws them.

## The sprite the sheet draws on, and the shape that stands in for it.
var sprite: Sprite2D
var stand_in: Polygon2D
## Whether the sheet loaded: its frames show, else the stand-in.
var has_art := false

var _animator: SheetAnimator
var _shown := true

func _init(target: Sprite2D, shape: Polygon2D) -> void:
	sprite = target
	stand_in = shape

## Draws the sheet at `path`, cells of `frame_size` played at `fps`, on the
## sprite; where no texture loads from it, the stand-in shows instead. True
## when the sheet loaded.
func load_sheet(path: String, frame_size: Vector2i, fps: int) -> bool:
	var texture: Texture2D = null
	if not path.is_empty() and ResourceLoader.exists(path):
		texture = load(path) as Texture2D
	has_art = texture != null
	if has_art:
		sprite.texture = texture
		sprite.region_enabled = true
		sprite.region_filter_clip_enabled = true
	_animator = SheetAnimator.new(sprite, frame_size, fps) if has_art else null
	set_shown(_shown)
	return has_art

## Shows the sprite or the stand-in, whichever draws it, or hides both.
func set_shown(shown: bool) -> void:
	_shown = shown
	sprite.visible = shown and has_art
	stand_in.visible = shown and not has_art

## Plays frames `frames.x` to `frames.y` of the sheet (`SheetAnimator.play()`);
## the stand-in has none to play.
func play(frames: Vector2i, loops := true, restart := false) -> void:
	if _animator != null:
		_animator.play(frames, loops, restart)

## Moves the frames on by `delta` seconds.
func advance(delta: float) -> void:
	if _animator != null:
		_animator.advance(delta)

## Turns the sprite left or right as `direction` goes, its sheet drawn facing
## right; a direction up or down keeps its facing, as does the stand-in, which
## looks the same either way.
func face(direction: Vector2) -> void:
	if has_art and absf(direction.x) > 0.1:
		sprite.flip_h = direction.x < 0.0

## Tints both by `color` over their own colours (`CanvasItem.modulate`), as a
## glow; `Color.WHITE` for none.
func set_glow(color: Color) -> void:
	sprite.modulate = color
	stand_in.modulate = color
