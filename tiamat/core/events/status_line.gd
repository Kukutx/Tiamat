class_name StatusLine
extends Label

## A line of short messages for the player: the toasts `GameEvents` sends, the
## hints it sends (`HintData`) on a line that shows them, what a save or a load
## says (`SaveManager`), and whatever the game shows with `show_message()`.
## Each message stays `seconds_per_message`, a hint `seconds_per_hint`, or
## as long as it takes to read when that is longer
## (`GameText.reading_seconds()`, in Chinese as in English); one that arrives
## while another is shown waits its turn, so messages sent together, such as
## a harvest and the achievement it unlocked, are each read. A hint names its controls anew when the player picks up
## another device, rebinds them or picks another language, shown or waiting
## (`InputPrompts.prompts_changed`), so it never names the keyboard's keys to
## a player on a gamepad or a touchscreen. A hint about the controls of play
## waits while a menu or a talk holds them (`HintData.waits_for_play`), and
## one on show when they open goes back to wait, at the head of the line, to
## show in full once play goes on; messages show meanwhile. Hints the player
## turns off (`GameSettings.hints`) go: one on show, and those waiting, which,
## never read, count as not shown, to show another time once hints are back
## on. A screen reader speaks each message as it shows (a polite live region).

## How long a message stays.
@export_range(0.1, 30.0, 0.1) var seconds_per_message := 2.5
## How long a hint stays.
@export_range(0.1, 30.0, 0.1) var seconds_per_hint := 6.0
## How many messages wait at most; the oldest waiting one gives way.
@export_range(1, 20) var max_waiting := 3
## Whether it shows the toasts `GameEvents` sends.
@export var shows_toasts := true
## Whether it shows the hints `GameEvents` sends.
@export var shows_hints := false
## Whether it shows what a save or a load the player asked for says.
@export var shows_saves := true
## Whether its text has a dark outline, to read over any ground
## (`ReadableText.outline()`).
@export var outlined := true
## Whether a message wider than the line wraps onto another below it, to be
## read in full rather than run past its ends: past the edge of the view, or
## under the touch control a line draws back from (`TouchClearance`).
@export var wraps := true
## Whether a dark band stands behind its text while it shows a message, so
## the message stands apart from the names and signs of the world under it
## (`ReadableText.back()`).
@export var backed := true

var _waiting: PackedStringArray = []
# How long each waiting message stays.
var _waiting_seconds: PackedFloat64Array = []
# The hint each waiting message is, or &"" for a message that is none.
var _waiting_hints: Array[StringName] = []
var _seconds_left := 0.0
# The hint on show, or &"".
var _hint_id := &""

func _ready() -> void:
	text = ""
	accessibility_live = AccessibilityServer.LIVE_POLITE
	if wraps:
		autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if outlined:
		ReadableText.outline(self)
	if backed:
		ReadableText.back(self)
	if shows_toasts:
		GameEvents.toast_requested.connect(show_message)
	if shows_hints:
		GameEvents.hint_requested.connect(_show_hint)
		InputPrompts.prompts_changed.connect(_rename_hint)
		InputLock.changed.connect(_on_lock_changed)
		GameSettings.changed.connect(_on_settings_changed)
	if shows_saves:
		SaveManager.save_completed.connect(_show_save_message)
		SaveManager.load_completed.connect(_show_save_message)

func _process(delta: float) -> void:
	if _seconds_left <= 0.0:
		return
	_seconds_left -= delta
	if _seconds_left > 0.0:
		return
	_show_next()

## Shows `message` (already translated) now, or after the messages before it,
## for `seconds` (`seconds_per_message` when 0). The message on show, said
## again, stays for a while longer instead.
func show_message(message: String, seconds := 0.0) -> void:
	_add(message, seconds, &"")

## The messages waiting their turn, in order.
func get_waiting() -> PackedStringArray:
	return _waiting.duplicate()

func _show_save_message(_success: bool, message: String) -> void:
	show_message(message)

func _show_hint(message: String, hint_id: StringName) -> void:
	_add(message, seconds_per_hint, hint_id)

func _add(message: String, seconds: float, hint_id: StringName) -> void:
	if message.is_empty():
		return
	if seconds <= 0.0:
		seconds = seconds_per_message
	if (_seconds_left <= 0.0 and not _waits(hint_id)) or (message == text and _waiting.is_empty()):
		_show(message, maxf(seconds, _seconds_left) if message == text else seconds, hint_id)
		return
	if not _waiting.is_empty() and message == _waiting[-1]:
		return
	_waiting.append(message)
	_waiting_seconds.append(seconds)
	_waiting_hints.append(hint_id)
	if _waiting.size() > max_waiting:
		_remove_waiting(0)

func _remove_waiting(index: int) -> void:
	_waiting.remove_at(index)
	_waiting_seconds.remove_at(index)
	_waiting_hints.remove_at(index)

# Shows the first waiting message that may show now (`_waits()`), or nothing.
func _show_next() -> void:
	for index: int in _waiting.size():
		if not _waits(_waiting_hints[index]):
			_show(_hint_message(_waiting_hints[index], _waiting[index]), _waiting_seconds[index], _waiting_hints[index])
			_remove_waiting(index)
			return
	text = ""
	_hint_id = &""
	_seconds_left = 0.0

# Whether hint `hint_id` waits now: a hint of play while a menu or a talk
# holds the controls. A message that is no hint, or a hint the running game
# does not hold, never waits.
func _waits(hint_id: StringName) -> bool:
	if hint_id.is_empty() or not InputLock.is_locked():
		return false
	var hint := HintData.find(hint_id)
	return hint != null and hint.waits_for_play

# A hint of play on show as a menu or a talk takes the controls goes back to
# wait at the head of the line, in full; once play goes on, what waited shows.
func _on_lock_changed() -> void:
	if _seconds_left > 0.0:
		if not _waits(_hint_id):
			return
		_waiting.insert(0, text)
		_waiting_seconds.insert(0, seconds_per_hint)
		_waiting_hints.insert(0, _hint_id)
	_show_next()

# Hints turned off: the hint on show goes, and those waiting, never read, count
# as not shown (`HintData.get_shown_flag()`), so each shows the next time it
# is asked for once hints are back on.
func _on_settings_changed() -> void:
	if GameSettings.hints:
		return
	for index: int in range(_waiting.size() - 1, -1, -1):
		var hint_id := _waiting_hints[index]
		if not hint_id.is_empty():
			GameProfile.set_flag(HintData.get_shown_flag(hint_id), false)
			_remove_waiting(index)
	if _seconds_left > 0.0 and not _hint_id.is_empty():
		_show_next()

func _show(message: String, seconds: float, hint_id := &"") -> void:
	text = message
	# A long message stays until it is read, in Chinese as in English, as it
	# reads when it shows: a waiting hint names its controls anew then.
	_seconds_left = maxf(seconds, GameText.reading_seconds(message))
	_hint_id = hint_id

# The hint on show names its controls as the device in use performs them; a
# waiting one does when its turn comes.
func _rename_hint() -> void:
	if _seconds_left > 0.0 and not _hint_id.is_empty():
		text = _hint_message(_hint_id, text)

# The text of hint `hint_id` now, or `message` for a message that is no hint
# of the running game.
func _hint_message(hint_id: StringName, message: String) -> String:
	if hint_id.is_empty():
		return message
	var hint := HintData.find(hint_id)
	return hint.get_message() if hint != null else message
