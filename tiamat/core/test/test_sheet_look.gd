extends GutTest

## How a creature or an animal looks (`SheetLook`): by its sprite sheet's
## frames where the sheet loads, else by its stand-in shape, which shows,
## hides and glows as the sprite would.

const SHEET_PATH := "user://fixture_sheet_look.res"

func after_each() -> void:
	if FileAccess.file_exists(SHEET_PATH):
		DirAccess.remove_absolute(SHEET_PATH)

func test_a_sheet_that_loads_draws_it_and_plays_its_frames() -> void:
	assert_eq(ResourceSaver.save(ImageTexture.create_from_image(Image.create(64, 32, false, Image.FORMAT_RGBA8)), SHEET_PATH), OK)
	var look := _look()
	assert_true(look.load_sheet(SHEET_PATH, Vector2i(16, 16), 10))
	assert_true(look.has_art)
	assert_true(look.sprite.visible)
	assert_false(look.stand_in.visible)
	look.play(Vector2i(2, 5))
	assert_eq(look.sprite.region_rect, Rect2(32, 0, 16, 16), "the run's first frame")
	look.advance(0.25)
	assert_eq(look.sprite.region_rect, Rect2(0, 16, 16, 16), "two frames on")
	look.face(Vector2.LEFT)
	assert_true(look.sprite.flip_h, "it faces left")
	look.face(Vector2(0.05, 1.0))
	assert_true(look.sprite.flip_h, "going down, it keeps its facing")
	look.face(Vector2.RIGHT)
	assert_false(look.sprite.flip_h)
	look.set_shown(false)
	assert_false(look.sprite.visible or look.stand_in.visible, "hidden, neither shows")

func test_a_kind_without_art_shows_its_stand_in() -> void:
	var look := _look()
	for path: String in ["", "user://fixture_no_sheet_here.res"]:
		assert_false(look.load_sheet(path, Vector2i(16, 16), 10), path)
		assert_false(look.has_art)
		assert_false(look.sprite.visible)
		assert_true(look.stand_in.visible, "the shape stands in for the art")
	look.play(Vector2i(0, 3))
	look.advance(1.0)
	look.face(Vector2.LEFT)
	assert_false(look.sprite.flip_h, "the stand-in has no frames and no facing")
	look.set_glow(Color(2, 2, 2))
	assert_eq(look.stand_in.modulate, Color(2, 2, 2), "it glows as the sprite would")
	assert_eq(look.sprite.modulate, Color(2, 2, 2))
	look.set_glow(Color.WHITE)
	look.set_shown(false)
	assert_false(look.stand_in.visible)
	look.set_shown(true)
	assert_true(look.stand_in.visible)
	assert_false(look.sprite.visible)

func test_a_look_hidden_before_its_sheet_loads_stays_hidden() -> void:
	var look := _look()
	look.set_shown(false)
	look.load_sheet("", Vector2i(16, 16), 10)
	assert_false(look.sprite.visible or look.stand_in.visible)

func _look() -> SheetLook:
	var sprite := Sprite2D.new()
	var shape := Polygon2D.new()
	add_child_autofree(sprite)
	add_child_autofree(shape)
	return SheetLook.new(sprite, shape)
