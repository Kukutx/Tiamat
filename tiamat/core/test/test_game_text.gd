extends GutTest

## Lists the player reads in their language, lines of parts that wrap
## between parts, after a dot, and sentences that name a control written as
## Chinese writes them, a name that is a Chinese word in its marks, and
## how long a text takes to read in either script (`GameText`).

var _locale: String

func before_each() -> void:
	_locale = TranslationServer.get_locale()

func after_each() -> void:
	TranslationServer.set_locale(_locale)

func test_a_list_reads_in_the_player_s_language() -> void:
	TranslationServer.set_locale("en")
	assert_eq(GameText.list(PackedStringArray(["Gel", "Ore"])), "Gel, Ore")
	assert_eq(GameText.list(PackedStringArray(["Gel"])), "Gel", "one part alone")
	assert_eq(GameText.list(PackedStringArray()), "", "none")
	TranslationServer.set_locale("zh_CN")
	assert_eq(GameText.list(PackedStringArray(["凝胶", "矿石"])), "凝胶、矿石")

func test_a_list_of_phrases_reads_in_the_player_s_language() -> void:
	TranslationServer.set_locale("en")
	assert_eq(GameText.clauses(PackedStringArray(["Sold at Smithy", "Found in chests"])), "Sold at Smithy; Found in chests")
	assert_eq(GameText.clauses(PackedStringArray(["Sold at Smithy"])), "Sold at Smithy", "one phrase alone")
	assert_eq(GameText.clauses(PackedStringArray()), "", "none")
	TranslationServer.set_locale("zh_CN")
	assert_eq(GameText.clauses(PackedStringArray(["铁匠铺有售", "宝箱中找到"])), "铁匠铺有售；宝箱中找到")

func test_a_note_in_brackets_reads_in_the_player_s_language() -> void:
	TranslationServer.set_locale("en")
	assert_eq("Stew" + GameText.aside("+20 Energy"), "Stew (+20 Energy)")
	assert_eq("Stew" + GameText.aside(""), "Stew", "no note, no brackets")
	TranslationServer.set_locale("zh_CN")
	assert_eq("炖菜" + GameText.aside("+20 体力"), "炖菜（+20 体力）", "full-width, with no space before")

func test_a_line_of_parts_wraps_after_a_dot_never_before_one() -> void:
	var parts := PackedStringArray(["Attack 6", "Defense 2", "Move 3"])
	assert_eq(GameText.parts(parts), "Attack 6\u00a0· Defense 2\u00a0· Move 3")
	assert_eq(GameText.parts(parts, true), "Attack\u00a06\u00a0· Defense\u00a02\u00a0· Move\u00a03", "each part kept together")
	assert_eq(GameText.parts(PackedStringArray(["Attack 6"])), "Attack 6", "one part alone")
	var font := ThemeDB.fallback_font
	var whole := GameText.parts(parts, true)
	var one_line := font.get_string_size(whole, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 16).x
	for width: float in [one_line * 0.4, one_line * 0.6, one_line * 0.8]:
		var lines := _wrap(whole, font, width)
		assert_gt(lines.size(), 1, "%d wide wraps" % width)
		for line: String in lines:
			assert_false(line.strip_edges().begins_with("·"), "'%s' does not start with the dot" % line)
		for part: String in parts:
			assert_true(Array(lines).any(func(line: String) -> bool: return line.contains(part.replace(" ", GameText.NO_BREAK_SPACE))), "%s stays on one line" % part)

func test_a_time_reads_as_a_clock_reads_it() -> void:
	assert_eq(GameText.duration(0), "0:00")
	assert_eq(GameText.duration(75), "1:15")
	assert_eq(GameText.duration(3725), "1:02:05", "hours past one")
	assert_eq(GameText.duration(-4), "0:00", "never less than nothing")

func test_a_stretch_of_the_game_s_clock_reads_in_hours_and_minutes() -> void:
	TranslationServer.set_locale("en")
	assert_eq(GameText.time_span(45), "45 min")
	assert_eq(GameText.time_span(180), "3 h", "whole hours say no minutes")
	assert_eq(GameText.time_span(150), "2 h 30 min")
	assert_eq(GameText.time_span(1440), "24 h", "a day-long buff")
	assert_eq(GameText.time_span(-5), "0 min", "never less than none")
	TranslationServer.set_locale("zh_CN")
	assert_eq(GameText.time_span(45), "45 分钟")
	assert_eq(GameText.time_span(150), "2 小时 30 分钟")

func test_a_line_put_together_elsewhere_keeps_its_dots_off_the_start_of_a_line() -> void:
	assert_eq(GameText.keep_dots("Hp 30 · Hits for 8 · Drops Gel"), "Hp 30\u00a0· Hits for 8\u00a0· Drops Gel")
	assert_eq(GameText.keep_dots("Hp 30\u00a0· Drops Gel"), "Hp 30\u00a0· Drops Gel", "a dot kept already stays as it is")
	assert_eq(GameText.keep_dots("Gel, Ore"), "Gel, Ore")
	var font := ThemeDB.fallback_font
	var kept := GameText.keep_dots("Hp 30 · Hits for 8 · Inflicts Burning · Immune to Poison · Drops Gel")
	var one_line := font.get_string_size(kept, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 16).x
	for share: float in [0.2, 0.3, 0.45, 0.6, 0.8]:
		for line: String in _wrap(kept, font, one_line * share):
			assert_false(line.strip_edges().begins_with("·"), "'%s' does not start with the dot" % line)

func test_a_control_named_in_a_sentence_joins_chinese_words_without_spaces() -> void:
	assert_eq(GameText.close_cjk_spaces("用 摇杆 移动，按 互动 使用身旁的东西。"), "用摇杆移动，按互动使用身旁的东西。", "a stick's and a touch button's names")
	assert_eq(GameText.close_cjk_spaces("用 WASD 移动，按 E 使用身旁的东西。"), "用 WASD 移动，按 E 使用身旁的东西。", "a key's name stands apart")
	assert_eq(GameText.close_cjk_spaces("钓鱼 · 上钩！按 互动"), "钓鱼 · 上钩！按互动", "the spaces of a dot stay")
	assert_eq(GameText.close_cjk_spaces("在绿色区域内按 ○ · 剩余次数：3"), "在绿色区域内按 ○ · 剩余次数：3", "a pad's symbol stands apart")
	assert_eq(GameText.close_cjk_spaces("第 3 天"), "第 3 天", "beside a digit")
	assert_eq(GameText.close_cjk_spaces("按  （互动）  继续"), "按（互动）继续", "a run of spaces, beside full-width marks")
	assert_eq(GameText.close_cjk_spaces("ボタン を 押す"), "ボタンを押す", "Japanese too")
	assert_eq(GameText.close_cjk_spaces("Press A to continue"), "Press A to continue")
	assert_eq(GameText.close_cjk_spaces(""), "")

func test_a_control_named_by_a_word_of_the_language_stands_in_its_marks() -> void:
	TranslationServer.set_locale("zh_CN")
	assert_eq(GameText.control("跳跃"), "【跳跃】", "a touch button's name")
	assert_eq(GameText.close_cjk_spaces("按 %s 跳跃" % GameText.control("跳跃")), "按【跳跃】跳跃", "never run into the verb it names")
	assert_eq(GameText.close_cjk_spaces("用 %s 移动" % GameText.control("左摇杆 / 十字键")), "用【左摇杆 / 十字键】移动", "a pad's sticks, named in words")
	assert_eq(GameText.close_cjk_spaces("按 %s 使用身旁的东西" % GameText.control("E")), "按 E 使用身旁的东西", "a key's name stands apart as it is")
	assert_eq(GameText.control("○"), "○", "a pad's symbol")
	assert_eq(GameText.control("十字键 ←"), "【十字键 ←】")
	assert_eq(GameText.control("ボタン"), "【ボタン】", "kana too")
	assert_eq(GameText.control(""), "")
	assert_eq(GameText.control("E", true), "【E】", "a prompt marks a key's name too")
	assert_eq(GameText.control("", true), "", "and no name at all")
	TranslationServer.set_locale("en")
	assert_eq(GameText.control("Jump"), "Jump", "an English name as it is")
	assert_eq(GameText.control("E", true), "[E]")

func test_a_chinese_character_takes_as_long_to_read_as_several_latin_letters() -> void:
	assert_eq(GameText.reading_length("Hello"), 5.0)
	assert_eq(GameText.reading_length("你好"), 2 * GameText.CJK_READING_WEIGHT)
	assert_eq(GameText.reading_length("按 E 继续"), 3 * GameText.CJK_READING_WEIGHT + 3.0, "a key's name and the spaces as letters")
	assert_eq(GameText.reading_length("今天，好。"), 3 * GameText.CJK_READING_WEIGHT + 2.0, "a mark of punctuation as one")
	assert_eq(GameText.reading_length("[b]Hi[/b] [wave]there[/wave]", true), 8.0, "a tag of BBCode reads as nothing")
	assert_eq(GameText.reading_length("[E] Open"), 8.0, "a plain label's brackets read as they are drawn")
	assert_eq(GameText.reading_length("あいう"), 3 * GameText.CJK_READING_WEIGHT, "kana too")
	assert_gte(GameText.reading_length("今天天气不错，我们去钓鱼吧。"), GameText.reading_length("The weather is fine today, let's go fishing."), "a line takes about as long in Chinese as in English")

# The lines `text` takes in `font` at 16 when it wraps at `width`.
func _wrap(text: String, font: Font, width: float) -> PackedStringArray:
	var paragraph := TextParagraph.new()
	paragraph.add_string(text, font, 16)
	paragraph.width = width
	paragraph.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND
	var lines := PackedStringArray()
	for index: int in paragraph.get_line_count():
		var range_of := paragraph.get_line_range(index)
		lines.append(text.substr(range_of.x, range_of.y - range_of.x))
	return lines
