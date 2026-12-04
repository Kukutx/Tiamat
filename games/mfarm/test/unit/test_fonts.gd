extends GutTest

## MFarm draws its words in the old project's fonts, cut down to what it shows
## (`tools/subset_font.js`) so a phone or a browser does not load 24 MB of
## fonts: the pixel font holds every character of every catalog the game
## registers, the brush font every character of the game's name in each of its
## languages, and nothing the game shows names the full fonts the importer
## copied, which its exports leave out.

const FULL_FONTS := "res://game/unity/fonts/"

func test_the_pixel_font_holds_every_character_of_the_catalogs() -> void:
	var missing := {}
	for path: String in ProjectSettings.get_setting("internationalization/locale/translations", PackedStringArray()):
		var translation := load(path) as Translation
		if translation == null:
			continue
		for message: String in translation.get_translated_message_list():
			for character: String in _missing(MFarmUiArt.FONT, message):
				missing[character] = path.get_file()
	assert_eq(missing, {}, "characters the pixel font lacks, by the catalog that uses them")

func test_the_brush_font_holds_the_game_s_name_in_each_language() -> void:
	var title := (load("res://game/ui/title.tscn") as PackedScene).instantiate()
	var title_font: Font = title.get(&"title_font")
	title.free()
	assert_not_null(title_font, "the title's font")
	var game_name := String(ProjectSettings.get_setting("application/config/name", ""))
	var locale := TranslationServer.get_locale()
	for language: String in GameLocales.supported():
		TranslationServer.set_locale(language)
		assert_eq(_missing(title_font, tr(game_name)), PackedStringArray(), "%s in %s" % [tr(game_name), language])
	TranslationServer.set_locale(locale)

func test_nothing_the_game_shows_names_the_full_fonts() -> void:
	var found := PackedStringArray()
	_search("res://game", found)
	assert_eq(found, PackedStringArray(), "files that name %s, which the exports leave out" % FULL_FONTS)
	for line: String in FileAccess.get_file_as_string("res://export_presets.cfg").split("\n"):
		if line.begins_with("exclude_filter="):
			assert_string_contains(line, "game/unity/fonts/*")

func _search(directory: String, found: PackedStringArray) -> void:
	for file: String in DirAccess.get_files_at(directory):
		if file.get_extension() in ["gd", "tscn", "tres"] and FileAccess.get_file_as_string(directory.path_join(file)).contains(FULL_FONTS):
			found.append(directory.path_join(file))
	for child: String in DirAccess.get_directories_at(directory):
		_search(directory.path_join(child), found)

static func _missing(font: Font, text: String) -> PackedStringArray:
	var missing := PackedStringArray()
	for index: int in text.length():
		var code := text.unicode_at(index)
		if code > 0x20 and code != 0xA0 and code != 0x3000 and not font.has_char(code) and not missing.has(text[index]):
			missing.append(text[index])
	return missing
