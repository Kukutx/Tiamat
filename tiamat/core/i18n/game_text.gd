class_name GameText
extends RefCounted

## Text the player reads, put together the way their language does: a list
## of names or changes (`list()`) and a list of whole phrases, such as the
## ways to get an item (`clauses()`), which every layer joins through here
## rather than with a separator of its own, a note in brackets after a text
## (`aside()`), and a line of parts split by dots
## (`parts()`), which wraps after a dot, never before one, a time as a
## clock reads it (`duration()`) and a stretch of the game's own clock
## (`time_span()`); a menu that shows
## lines put together elsewhere, in a translated text too ("%s · %d/%d
## donated"), keeps their dots the same way (`keep_dots()`); and a sentence
## that names a control, with a name that is a word of the language set off
## in its marks (`control()`) and written without spaces between Chinese
## words (`close_cjk_spaces()`); and how long a text takes to read
## (`reading_seconds()`), in whichever script it is written.

## The separator of a list, a translation key of the core's catalog.
const LIST_SEPARATOR := ", "

## `parts` as one list the player reads in their language: "Gel, Ore" in
## English, "凝胶、矿石" in Chinese (the core's catalog translates
## `LIST_SEPARATOR`).
static func list(parts: PackedStringArray) -> String:
	return String(TranslationServer.translate(LIST_SEPARATOR)).join(parts)

## The separator of a list of phrases, a translation key of the core's
## catalog.
const CLAUSE_SEPARATOR := "; "

## `parts`, each a phrase of its own, as one list the player reads in their
## language: "Sold at Smithy; Found in chests" in English, "铁匠铺有售；宝箱中找到"
## in Chinese (the core's catalog translates `CLAUSE_SEPARATOR`). A phrase
## may hold a list of its own, which its separator keeps apart.
static func clauses(parts: PackedStringArray) -> String:
	return String(TranslationServer.translate(CLAUSE_SEPARATOR)).join(parts)

## The brackets of a note after a text, a translation key of the core's
## catalog.
const ASIDE := " (%s)"

## `note` in brackets, to follow a text: " (+20 Energy)" in English,
## "（+20 体力）" in Chinese, whose full-width brackets take no space (the
## core's catalog translates `ASIDE`). Empty for an empty note.
static func aside(note: String) -> String:
	return "" if note.is_empty() else String(TranslationServer.translate(ASIDE)) % note

## The separator between the parts of a line ("Spring · 06:00–20:00 · Rain"):
## the space before its dot does not break, so a line that wraps ends on the
## dot and the next starts with a part, never with the dot.
const PART_SEPARATOR := "\u00a0· "
## A space a line never breaks at.
const NO_BREAK_SPACE := "\u00a0"
# A run of spaces with a Chinese or Japanese character (an ideograph, kana,
# their punctuation or a full-width form) on each side.
static var _cjk_space := RegEx.create_from_string(
		"(?<=[\\x{2E80}-\\x{9FFF}\\x{F900}-\\x{FAFF}\\x{FF00}-\\x{FFEF}]) +(?=[\\x{2E80}-\\x{9FFF}\\x{F900}-\\x{FAFF}\\x{FF00}-\\x{FFEF}])")

## The marks a sentence sets a control's name in when the name is a word of
## the language, and a prompt any name (`control()`), a translation key of
## the core's catalog.
const CONTROL_NAME := "[%s]"
# A Chinese or Japanese letter: an ideograph or kana.
static var _cjk_letter := RegEx.create_from_string("[\\x{3040}-\\x{30FF}\\x{3400}-\\x{9FFF}\\x{F900}-\\x{FAFF}]")

## `name`, a control's name as the device in use reads it (`InputPrompts`),
## as a sentence names it. A word of the language, such as a touch button's
## or a stick's Chinese name, stands in the marks the core's catalog gives
## `CONTROL_NAME`, so it never runs into the words beside it, a verb that
## reads the same least of all ("按【跳跃】跳跃", not "按跳跃跳跃"); a key's or a
## pad button's name ("E", "○") and an English one stay as they are. With
## `marked`, any name stands in the marks, as a prompt that names its control
## before what it does sets it apart ("[E] Open", "【E】打开", "【互动】打开").
static func control(name: String, marked := false) -> String:
	if name.is_empty() or (not marked and _cjk_letter.search(name) == null):
		return name
	return String(TranslationServer.translate(CONTROL_NAME)) % name

## `parts` as one line split by `PART_SEPARATOR`. With `whole`, a line that
## wraps breaks only between parts, so a short one ("Attack 6") stays together.
static func parts(parts: PackedStringArray, whole := false) -> String:
	var shown := PackedStringArray()
	for part: String in parts:
		shown.append(part.replace(" ", NO_BREAK_SPACE) if whole else part)
	return PART_SEPARATOR.join(shown)

## `seconds` as a clock reads them: "1:15", and "1:02:05" past an hour.
static func duration(seconds: int) -> String:
	var whole := maxi(seconds, 0)
	if whole >= 3600:
		return "%d:%02d:%02d" % [whole / 3600, whole / 60 % 60, whole % 60]
	return "%d:%02d" % [whole / 60, whole % 60]

## The words of a stretch of the game's clock, translation keys of the core's
## catalog.
const SPAN_MINUTES := "%d min"
const SPAN_HOURS := "%d h"
const SPAN_HOURS_MINUTES := "%d h %d min"

## `minutes` of the game's clock (a job's, a buff's) as the player reads
## them: "45 min", "3 h", "2 h 30 min" in English, "2 小时 30 分钟" in
## Chinese (the core's catalog translates the words), never less than none.
static func time_span(minutes: int) -> String:
	var whole := maxi(minutes, 0)
	if whole < 60:
		return String(TranslationServer.translate(SPAN_MINUTES)) % whole
	if whole % 60 == 0:
		return String(TranslationServer.translate(SPAN_HOURS)) % (whole / 60)
	return String(TranslationServer.translate(SPAN_HOURS_MINUTES)) % [whole / 60, whole % 60]

## `text` with each dot that splits its parts (" · ") made `PART_SEPARATOR`,
## so a label that wraps it never starts a line with the dot.
static func keep_dots(text: String) -> String:
	return text.replace(" · ", PART_SEPARATOR)

## `text` with the spaces between two Chinese or Japanese characters taken
## out. A sentence that names a control stands the name apart from its words
## ("用 %s 移动", "按 %s 继续") for a key's name ("用 WASD 移动", "按 E 继续"),
## and reads as the language writes it once the name filled in is a word of
## the language in its marks (`control()`): a stick's or a touch button's
## ("用【摇杆】移动", "按【互动】继续"). A space beside a letter, a digit or a dot
## (" · ") stays.
static func close_cjk_spaces(text: String) -> String:
	return _cjk_space.sub(text, "", true)

## How many Latin letters a Chinese or Japanese letter (an ideograph or kana)
## reads as: an average reader takes in some twenty letters of English a
## second and some five characters of Chinese.
const CJK_READING_WEIGHT := 4.0
# A tag of BBCode, which a label draws as no character.
static var _bbcode_tag := RegEx.create_from_string("\\[[^\\]]*\\]")

## How long a reader takes over a Latin letter: about twenty a second.
const READING_SECONDS_PER_LETTER := 0.05

## How long `text` takes to read, as a count of Latin letters: each of its
## characters one, a Chinese or Japanese letter `CJK_READING_WEIGHT`. A text
## in BBCode (`bbcode`, as a RichTextLabel draws it) reads each tag as
## nothing; a plain label draws brackets as they are (`[E] Open`).
static func reading_length(text: String, bbcode := false) -> float:
	var shown := _bbcode_tag.sub(text, "", true) if bbcode else text
	var cjk := _cjk_letter.search_all(shown).size()
	return float(shown.length() - cjk) + cjk * CJK_READING_WEIGHT

## How long an unhurried reader takes over `text`: `pause` to turn to it,
## then a while for each letter it reads as (`reading_length()`). A wait that
## lets the player read a line grows with it (a dialogue's auto-advance, a
## message on a `StatusLine`), so a line stays as long in Chinese as in
## English.
static func reading_seconds(text: String, pause := 1.0, bbcode := false) -> float:
	return pause + reading_length(text, bbcode) * READING_SECONDS_PER_LETTER
