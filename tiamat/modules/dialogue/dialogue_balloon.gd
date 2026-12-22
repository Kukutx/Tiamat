class_name DialogueBalloon
extends CanvasLayer

## The box a conversation shows in (`Dialogue`): the lines of a dialogue
## file, read by the `DialogueManager` addon (`start()`), or of a chat made
## while it runs (`start_chat()`), in a panel along the bottom of the game's
## view, whatever the view's size, in the game's theme, with the speaker's
## name, the line typing out at the player's text speed
## (`GameSettings.get_seconds_per_character()`) and the responses to choose
## from. Interact, accept or a click shows the rest of a line that is still
## typing, then moves on; a line with a `time` moves on by itself, and so does
## every line without responses once the player has had time to read it, when
## they turn on auto-advance (`AUTO_ADVANCE_OPTION`). Interact picks the
## response in focus as accept does, and a response is picked once: the
## responses hide until the next line shows. Back (`SKIP_ACTION`: Escape, a
## pad's back button, the corner button of the touch controls) skips: the
## lines up to the next question run through unread, what each does still
## happening (an item given, a quest begun), and the question shows in full;
## at a question, Back ends the conversation with it unanswered, as it does
## with no question ahead. A long line makes the panel grow upwards. While a
## line takes a moment to come (a chat's, from a language model) the panel
## shows an ellipsis. A screen reader speaks each line whole, with its
## speaker, as it starts to type out (`SpokenLine`).
##
## The world is paused while it shows (the conversation's lock), so the
## balloon runs while paused, and it reads input only while that lock is on
## top (`InputLock.is_top()`). It frees itself when the dialogue ends.

## The actions that move a conversation on.
const ADVANCE_ACTIONS: Array[StringName] = [&"ui_accept", &"interact"]
## The action that skips a conversation (`skip()`).
const SKIP_ACTION := &"ui_cancel"
## The most lines one skip runs through before it shows the line it is at, so
## a dialogue that goes round without a question still stops.
const SKIP_MOST := 256
## How long a non-inline mutation may run before the panel hides until the next
## line, so a quick one does not flicker it.
const MUTATION_HIDE_SECONDS := 0.1
## How long the next line may take before the panel shows `PENDING_TEXT`, so a
## line that comes at once does not flicker it.
const PENDING_SECONDS := 0.25
const PENDING_TEXT := "…"
## The player's option (`GameOption`, the dialogue module's) that moves a line
## on by itself once they have had time to read it.
const AUTO_ADVANCE_OPTION := &"auto_advance_dialogue"
## How long auto-advance leaves a line that has typed out before the time to
## read it (`GameText.reading_seconds()`, a Chinese character as several
## letters).
const AUTO_ADVANCE_PAUSE := 1.0
## How long a line marked `[next=auto]` stays for each letter it reads as
## (`GameText.reading_length()`), as Dialogue Manager times one.
const AUTO_TIME_PER_CHARACTER := 0.02

@onready var _panel: Control = %Panel
@onready var _name_label: Label = %NameLabel
@onready var _line_label: DialogueLineLabel = %LineLabel
@onready var _responses: DialogueResponsesMenu = %Responses
@onready var _more: Control = %More

var _resource: DialogueResource
var _game_states: Array = []
var _chat: DialogueChat
# Gives the line with an id: Callable(id: String) -> DialogueLine; it may await.
var _next_line: Callable
var _line: DialogueLine
# The line is shown in full and a press moves on.
var _waiting := false
# Counts the lines asked for, so only the latest one asked shows.
var _asked := 0
# A skip is running through the lines up to the next question.
var _skipping := false
# The next line is on its way (`_go_to()`), and Back was pressed meanwhile: the
# skip runs on from that line once it comes, so no line is asked for twice.
var _fetching := false
var _skip_asked := false
# Ends a line with a `time`; hides the panel while a mutation runs; shows that
# the next line is on its way. Children, so nothing waits on the balloon once
# it is gone, made once it is ready, so a balloon that never shows leaves none.
@onready var _line_timer := Timer.new()
@onready var _mutation_timer := Timer.new()
@onready var _pending_timer := Timer.new()
# Tells a screen reader each line whole, as it starts to type out.
@onready var _spoken := SpokenLine.new()

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_spoken)
	_panel.hide()
	_responses.response_selected.connect(_on_response_selected)
	_panel.gui_input.connect(_on_panel_gui_input)
	DialogueManager.mutated.connect(_on_mutated)
	for timer: Timer in [_line_timer, _mutation_timer, _pending_timer]:
		timer.one_shot = true
		add_child(timer)
	_line_timer.timeout.connect(_on_line_timer)
	_mutation_timer.timeout.connect(_panel.hide)
	_pending_timer.timeout.connect(_show_pending)

## Shows `resource` from `cue` on (`Dialogue.show_dialogue()` calls it once
## the balloon is in the tree); `extra_game_states` are what its lines may read.
func start(resource: DialogueResource, cue: String = "", extra_game_states: Array = []) -> void:
	_resource = resource
	_game_states = [self] + extra_game_states
	_next_line = func(id: String) -> DialogueLine: return await _resource.get_next_dialogue_line(id, _game_states)
	_go_to(cue)

## Shows `chat`'s lines from its first on (`Dialogue.show_chat()` calls it once
## the balloon is in the tree).
func start_chat(chat: DialogueChat) -> void:
	_chat = chat
	_next_line = chat.get_line
	_go_to(DialogueChat.FIRST)

## The line on show, or null before the first one.
func get_line() -> DialogueLine:
	return _line

## Whether the line on show is still typing out.
func is_typing() -> bool:
	return _line_label.is_typing

## Moves the conversation on as a press of an advance action does: shows the
## rest of a line still typing, else goes to the next line of a line without
## responses that waits for the player.
func advance() -> void:
	if _line == null or _skipping:
		return
	if _line_label.is_typing:
		_line_label.skip_typing()
	elif _waiting:
		_go_to(_line.next_id)

## Skips as Back does: a question on show ends the conversation, unanswered;
## else the lines up to the next question run through without waiting to be
## read (their mutations run as they would, those within a line too) and that
## question shows in full, its responses offered. A conversation with no
## question ahead ends.
func skip() -> void:
	if _skipping:
		return
	if _fetching:
		_skip_asked = true
	elif _line == null:
		return
	elif _line.responses.is_empty():
		_run_on(_line)
	elif _line_label.is_typing_out():
		_line_label.show_whole()
	else:
		_end()

# Shows the first line from `line` on that asks a question, in full, running
# through the lines before it unread; the conversation ends where they end.
func _run_on(line: DialogueLine) -> void:
	_skipping = true
	_fetching = false
	_skip_asked = false
	_asked += 1
	var asked := _asked
	_waiting = false
	_line_timer.stop()
	_pending_timer.stop()
	_more.hide()
	var on_show := _line
	if line != null and line == on_show:
		# What the line on show does within it is done first, each to its
		# end, so what follows reads it.
		await _line_label.show_whole()
		if asked != _asked:
			_skipping = false
			return
	_panel.hide()
	for _line_run: int in SKIP_MOST:
		if line == null or not line.responses.is_empty():
			break
		if line != on_show:
			# So is what a line read past does within it, as it would typing.
			await DialogueLineLabel.run_effects(line.inline_mutations, line.extra_game_states)
			if asked != _asked:
				_skipping = false
				return
		line = await _next_line.call(line.next_id)
		if asked != _asked:
			_skipping = false
			return
	_skipping = false
	_show_line(line)
	if line != null and _line_label.is_typing_out():
		_line_label.show_whole()

# A press anywhere but on the panel, which reads its own clicks; the focused
# response takes accept itself.
func _unhandled_input(event: InputEvent) -> void:
	if not InputLock.is_top(self):
		return
	# Back counts while the first line is on its way, too.
	if event.is_action_pressed(SKIP_ACTION):
		get_viewport().set_input_as_handled()
		skip()
		return
	if _line == null or not _is_advance_press(event):
		return
	get_viewport().set_input_as_handled()
	var focused := get_viewport().gui_get_focus_owner()
	if _responses.visible:
		if not event is InputEventMouseButton and focused != null and focused.get_parent() == _responses and focused.has_meta("response") and not (focused is BaseButton and (focused as BaseButton).disabled):
			_responses.response_selected.emit(focused.get_meta("response"))
	else:
		advance()

func _on_panel_gui_input(event: InputEvent) -> void:
	if _line != null and not _skipping and InputLock.is_top(self) and event is InputEventMouseButton and _is_advance_press(event):
		_panel.accept_event()
		advance()

static func _is_advance_press(event: InputEvent) -> bool:
	var mouse := event as InputEventMouseButton
	if mouse != null:
		return mouse.pressed and mouse.button_index == MOUSE_BUTTON_LEFT
	return ADVANCE_ACTIONS.any(func(action: StringName) -> bool: return InputMap.has_action(action) and event.is_action_pressed(action))

func _show_line(line: DialogueLine) -> void:
	_line = line
	_waiting = false
	_line_timer.stop()
	_mutation_timer.stop()
	_pending_timer.stop()
	if line == null:
		queue_free()
		return
	_name_label.text = tr(line.character, &"dialogue")
	_name_label.visible = not line.character.is_empty()
	_responses.hide()
	_responses.responses = line.responses
	_more.hide()
	_line_label.seconds_per_step = GameSettings.get_seconds_per_character()
	_line_label.dialogue_line = line
	_panel.show()
	var words := _line_label.get_parsed_text()
	_spoken.say(words if line.character.is_empty() else tr("%s: %s") % [_name_label.text, words])
	var shown := _asked
	if not line.text.is_empty():
		_line_label.type_out()
		await _line_label.finished_typing
	# A skip, or a line asked for since, has taken over: it times nothing.
	if _line != line or _asked != shown or _skipping:
		return
	if not line.responses.is_empty():
		_responses.show()
	elif not line.time.is_empty():
		_line_timer.start(maxf(GameText.reading_length(line.text, true) * AUTO_TIME_PER_CHARACTER if line.time == "auto" else line.time.to_float(), 0.01))
	else:
		_waiting = true
		_more.show()
		if bool(GameSettings.get_option(AUTO_ADVANCE_OPTION)):
			_line_timer.start(auto_advance_seconds(line.text))

## How long auto-advance leaves a line of `text` once it has typed out.
static func auto_advance_seconds(text: String) -> float:
	return GameText.reading_seconds(text, AUTO_ADVANCE_PAUSE, true)

# A line moves on when its time is up; one the player waits on (auto-advance)
# waits while a menu over the conversation takes the input.
func _on_line_timer() -> void:
	if _skipping or _line == null:
		return
	if _waiting and not InputLock.is_top(self):
		_line_timer.start(AUTO_ADVANCE_PAUSE)
		return
	_go_to(_line.next_id)

func _go_to(next_id: String) -> void:
	_waiting = false
	_line_timer.stop()
	_responses.hide()
	_more.hide()
	_asked += 1
	var asked := _asked
	_pending_timer.start(PENDING_SECONDS)
	_fetching = true
	# What the line on show does within it ends first: the next line may read
	# it (an effect at a line's end, or one a press started with the rest).
	await _line_label.wait_for_effects()
	if asked != _asked:
		return
	var line: DialogueLine = await _next_line.call(next_id)
	if asked != _asked:
		return
	_fetching = false
	if _skip_asked:
		_skip_asked = false
		_run_on(line)
	else:
		_show_line(line)

# Ends the conversation where it is: no line after this one shows.
func _end() -> void:
	_asked += 1
	_fetching = false
	_show_line(null)

func _show_pending() -> void:
	_line_label.text = PENDING_TEXT
	_line_label.visible_ratio = 1.0
	_name_label.visible = _line != null and not _line.character.is_empty()
	_panel.show()

func _on_response_selected(response: DialogueResponse) -> void:
	if _line != null and _responses.visible:
		_go_to(response.next_id)

func _on_mutated(mutation: Dictionary) -> void:
	if not bool(mutation.is_inline):
		_waiting = false
		# A mutation, not a slow line: the panel hides while it runs.
		_pending_timer.stop()
		_mutation_timer.start(MUTATION_HIDE_SECONDS)
