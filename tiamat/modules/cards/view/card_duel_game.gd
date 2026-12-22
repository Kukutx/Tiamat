class_name CardDuelGame
extends MiniGame

## The cards module's minigame: the card duel (`CardDuel`) its settings name
## (`duel`, a `CardDuelData` id), the player playing the duel's deck or the
## one the caller's context hands them (`deck`, card ids). The foes stand at
## the top, each with its health, block, afflictions and the move it plays
## next (`CardDuelText.describe_intent()`); the player's own stand below them,
## and the hand, the energy and End Turn at the side, which scrolls when the
## hand outgrows a short view, such as a phone's. The player picks a card
## with the move keys and accept, or the mouse; a card that aims at one foe,
## with more than one standing, then asks which (`Mode.TARGET`), and cancel
## goes back to the hand. On a touchscreen a tap on a card or a foe first
## shows what it does and a second tap plays it, so a finger's slip plays
## nothing. The side tells what the card or foe in focus does, and the line
## at the bottom what the last play and the foes' moves did. Cancel at the
## hand, pressed twice, gives the duel up. It ends won or lost a moment after
## the duel does (`END_SECONDS`), with the player's health left as its score,
## and tells `CardsEvents`.
##
## The foes start with the health the player's foe strength gives them
## (`FOE_STRENGTH_OPTION`), as the duel begins. Every shuffle rolls on the
## world's stream of the duel and of how many times it was fought
## (`GameRandom.stream()`), so a load replays the same duel.

enum Mode {
	## The player picks a card from the hand or ends the turn.
	HAND,
	## The player picks the foe the card aims at.
	TARGET,
	## The duel is over; its outcome shows.
	DONE,
}

## How long the duel's outcome shows before the minigame ends.
const END_SECONDS := 1.2
## The player's option of how strong the foes of a card duel are: each choice
## starts them with its number's share of their kinds' health
## (`GameOption.choice_scales`); one with none starts them with all of it.
const FOE_STRENGTH_OPTION := &"card_foe_strength"
## The key of the world's count of how many times the player fought a duel,
## of its id, which keys the duel's shuffles (`WorldState`).
const FOUGHT_KEY := "cards:fought:%s"

var duel: CardDuel
var data: CardDuelData

var _mode := Mode.HAND
# The hand's card the player picked, which waits for its foe in Mode.TARGET.
var _card := -1
# What a first tap showed on a touchscreen: a card's place in the hand or a
# foe's in the duel's, as "card:<n>" or "foe:<n>".
var _shown := ""
var _end_left := 0.0
var _title: Label
var _foes: HBoxContainer
var _player: Label
var _info: Label
var _energy: Label
var _hand: VBoxContainer
var _end_turn: Button
var _hint: Label
var _message: Label
# The lines of the message, each told anew in the language of the moment.
var _lines: Array[Callable] = []
var _text := CardDuelText.new()

func setup(settings: Dictionary) -> void:
	data = CardDuelData.find(StringName(str(settings.get("duel", ""))))
	_build()
	InputPrompts.prompts_changed.connect(_show_hint)
	GameSettings.locale_changed.connect(_retell.unbind(1))
	if data == null:
		push_warning("CardDuelGame: unknown card duel '%s'" % settings.get("duel", ""))
		# Deferred: the host waits for `finished` only once setup returns.
		finish.call_deferred(MiniGameResult.lost(0, {"reason": "unknown duel"}))
		return
	var deck: Array[StringName] = []
	var given: Variant = settings.get("deck", [])
	if given is Array:
		for card_id: Variant in given:
			deck.append(StringName(str(card_id)))
	var fought := _count_fought()
	duel = CardDuel.new(data, GameRandom.stream("card_duel:%s:%d" % [data.id, fought]), deck, GameSettings.options.scale_of(FOE_STRENGTH_OPTION))
	duel.turn_started.connect(_on_turn_started)
	duel.card_played.connect(_on_card_played)
	duel.foe_moved.connect(_on_foe_moved)
	duel.fighter_ailed.connect(_on_fighter_ailed)
	duel.fighter_defeated.connect(_on_fighter_defeated)
	duel.ended.connect(_on_ended)
	_title.text = tr(data.display_name)
	duel.start()

func find_settings_problems(settings: Dictionary, registry: ContentRegistry) -> PackedStringArray:
	var problems := PackedStringArray()
	if settings.has("duel") and not registry.has_entry(CardDuelData.KIND, StringName(str(settings["duel"]))):
		problems.append("sets unknown card duel '%s'" % settings["duel"])
	if settings.has("deck"):
		var deck: Array[StringName] = []
		if settings["deck"] is Array:
			for card_id: Variant in settings["deck"]:
				deck.append(StringName(str(card_id)))
		problems.append_array(CardDuelData.find_deck_problems(deck, registry))
	return problems

## The player's health as the duel in `settings` starts: its score when no
## foe touches them.
func get_best_possible_score(settings: Dictionary, registry: ContentRegistry) -> int:
	var entry := registry.get_entry(CardDuelData.KIND, StringName(str(settings.get("duel", "")))) as CardDuelData
	return entry.player_health if entry != null else -1

func get_mode() -> Mode:
	return _mode

## Plays the card at `index` of the hand, as a press of its button does: at
## once, or, aimed at one foe of several, once the player picks it.
func choose_card(index: int) -> void:
	if _mode != Mode.HAND or duel == null or not duel.can_play(index):
		return
	var card := duel.hand[index]
	if card.needs_target() and duel.get_targets().size() > 1:
		_card = index
		_set_mode(Mode.TARGET)
		return
	duel.play(index)

## Plays the picked card at the foe at `index` of the duel's foes, as a press
## of the foe does.
func choose_foe(index: int) -> void:
	if _mode != Mode.TARGET or index < 0 or index >= duel.foes.size() or duel.foes[index].is_down():
		return
	var card := _card
	_card = -1
	_set_mode(Mode.HAND)
	duel.play(card, index)

## Ends the player's turn, as End Turn does.
func end_turn() -> void:
	if _mode == Mode.HAND and duel != null and not duel.is_over:
		_tell([])
		duel.end_turn()

## The buttons of the hand's cards, in its order.
func get_card_buttons() -> Array[Button]:
	var buttons: Array[Button] = []
	for child: Node in _hand.get_children():
		if not child.is_queued_for_deletion():
			buttons.append(child as Button)
	return buttons

## The buttons of the foes, in the duel's order.
func get_foe_buttons() -> Array[Button]:
	var buttons: Array[Button] = []
	for child: Node in _foes.get_children():
		buttons.append(child as Button)
	return buttons

func get_end_turn_button() -> Button:
	return _end_turn

func _process(delta: float) -> void:
	if is_finished() or duel == null or not duel.is_over:
		return
	_end_left -= delta
	if _end_left <= 0.0:
		var details := {"duel": data.id}
		finish(MiniGameResult.won(duel.player.health, details) if duel.won else MiniGameResult.lost(0, details))

func _unhandled_input(event: InputEvent) -> void:
	if not has_input() or duel == null or duel.is_over:
		return
	if event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		if _mode == Mode.TARGET:
			_card = -1
			_set_mode(Mode.HAND)
		elif confirm_give_up():
			duel.forfeit()
		else:
			_tell([get_give_up_prompt])

func _set_mode(mode: Mode) -> void:
	_mode = mode
	_shown = ""
	_show_all()
	_show_hint()
	var focus: Control = null
	if _mode == Mode.TARGET:
		for button: Button in get_foe_buttons():
			if not button.disabled:
				focus = button
				break
	elif _mode == Mode.HAND:
		var focused := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
		var buttons := get_card_buttons()
		if focused != null and buttons.has(focused) and not (focused as Button).disabled:
			focus = focused
		for button: Button in buttons:
			if focus == null and not button.disabled:
				focus = button
		if focus == null:
			focus = _end_turn
	if focus != null and is_inside_tree():
		focus.grab_focus()

# Shows the foes, the player, the hand and the energy as the duel stands.
func _show_all() -> void:
	if duel == null:
		return
	var foe_buttons := get_foe_buttons()
	for index: int in duel.foes.size():
		var foe := duel.foes[index]
		var button := foe_buttons[index] if index < foe_buttons.size() else _add_foe(index)
		var lines := PackedStringArray([_text.name_of(foe), _text.describe_fighter(foe)])
		if foe.is_down():
			lines[1] = tr("Defeated")
		else:
			lines.append(_text.describe_intent(foe))
		button.text = "\n".join(lines)
		button.disabled = _mode != Mode.TARGET or foe.is_down()
		button.focus_mode = Control.FOCUS_ALL if _mode == Mode.TARGET else Control.FOCUS_NONE
	_player.text = "%s: %s" % [_text.name_of(duel.player), _text.describe_fighter(duel.player)]
	_energy.text = tr("Energy %d/%d, draw pile %d, discard %d") % [duel.energy, data.energy, duel.draw_pile.size(), duel.discard_pile.size()]
	var buttons := get_card_buttons()
	for index: int in maxi(buttons.size(), duel.hand.size()):
		if index >= duel.hand.size():
			# Hidden and freed at the frame's end: a button may go while its
			# own press is told.
			buttons[index].hide()
			buttons[index].queue_free()
			continue
		var button := buttons[index] if index < buttons.size() else _add_card(index)
		button.text = _text.describe_hand_card(duel.hand[index])
		button.disabled = _mode != Mode.HAND or not duel.can_play(index)
	_end_turn.disabled = _mode != Mode.HAND or duel.is_over
	_show_info()

# What the player does now, as the device in use does it.
func _show_hint() -> void:
	var touch := InputPrompts.using_touch
	match _mode:
		Mode.HAND:
			_hint.text = tr("Tap a card, then tap it again to play it.") if touch else tr("Pick a card to play, or end the turn.")
		Mode.TARGET:
			_hint.text = InputPrompts.name_controls(tr("Tap a foe, then tap it again. {ui_cancel} goes back.") if touch else tr("Pick a foe. {ui_cancel} goes back."))
		_:
			_hint.text = ""

# What the card or foe in focus does, or what the foes do next.
func _show_info() -> void:
	var focused := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	var cards := get_card_buttons()
	var foes := get_foe_buttons()
	if focused != null and cards.has(focused) and cards.find(focused) < duel.hand.size():
		var card := duel.hand[cards.find(focused)]
		_info.text = "%s: %s" % [tr(card.display_name), _text.describe_card(card)]
	elif focused != null and foes.has(focused):
		var foe := duel.foes[foes.find(focused)]
		_info.text = "%s: %s" % [_text.name_of(foe), _text.describe_intent(foe)]
	else:
		var incoming := duel.get_incoming_damage()
		_info.text = tr("Coming: %d through your block.") % incoming if incoming > 0 else tr("Your block holds what comes.")

func _add_foe(index: int) -> Button:
	var button := Button.new()
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.clip_text = true
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.focus_entered.connect(_show_info)
	button.pressed.connect(func() -> void: _tap("foe:%d" % index, func() -> void: choose_foe(index)))
	_foes.add_child(button)
	ReadableText.raise(button)
	return button

func _add_card(index: int) -> Button:
	var button := Button.new()
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.clip_text = true
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.focus_mode = Control.FOCUS_ALL
	button.focus_entered.connect(_show_info)
	button.pressed.connect(func() -> void: _tap("card:%d" % index, func() -> void: choose_card(index)))
	_hand.add_child(button)
	ReadableText.raise(button)
	return button

# Does `act` at once, or, on a touchscreen, on the second tap of what `what`
# names, the first only showing it.
func _tap(what: String, act: Callable) -> void:
	if InputPrompts.using_touch and _shown != what:
		_shown = what
		_show_info()
		return
	_shown = ""
	act.call()

# How many times the player fought this duel before, from its count in the
# world (`WorldState`, `FOUGHT_KEY`), counted up for this one.
func _count_fought() -> int:
	return WorldState.add_int(StringName(FOUGHT_KEY % data.id), 1) - 1

func _on_turn_started(_turn: int) -> void:
	_set_mode(Mode.HAND)

func _on_card_played(card: CardData, hits: Array[Dictionary]) -> void:
	_tell([func() -> String: return "%s: %s" % [tr(card.display_name), _text.describe_hits(hits)]])
	if duel.is_over:
		return
	if _mode == Mode.HAND:
		_set_mode(Mode.HAND)

func _on_foe_moved(foe: DuelFighter, move: CardData, hits: Array[Dictionary]) -> void:
	_add_message(func() -> String:
		var line := tr("%s plays %s.") % [_text.name_of(foe), tr(move.display_name)]
		var told := _text.describe_hits(hits)
		return "%s %s" % [line, told] if not told.is_empty() else line)

func _on_fighter_ailed(fighter: DuelFighter, affliction: AfflictionData, amount: int) -> void:
	_add_message(func() -> String:
		if fighter.is_player():
			return tr("You take %d from %s.") % [amount, tr(affliction.display_name)]
		return tr("%s takes %d from %s.") % [_text.name_of(fighter), amount, tr(affliction.display_name)])

func _on_fighter_defeated(fighter: DuelFighter) -> void:
	if not fighter.is_player():
		CardsEvents.foe_defeated.emit(fighter.data.id)

func _on_ended(won: bool) -> void:
	_end_left = END_SECONDS
	_set_mode(Mode.DONE)
	_add_message(get_outcome_text.bind(won))
	CardsEvents.duel_ended.emit(data.id, won)

# Adds `line`, which tells it, to the message line: the foes' moves of a
# turn follow each other there (`end_turn()` clears it first).
func _add_message(line: Callable) -> void:
	_lines.append(line)
	_show_message()

# Makes `lines`, each of which tells one, the message line.
func _tell(lines: Array[Callable]) -> void:
	_lines = lines
	_show_message()

func _show_message() -> void:
	var told := PackedStringArray()
	for line: Callable in _lines:
		told.append(line.call())
	_message.text = " ".join(told)

# Tells everything anew in the language the player picked.
func _retell() -> void:
	if data != null:
		_title.text = tr(data.display_name)
	_end_turn.text = tr("End Turn")
	_show_all()
	_show_hint()
	_show_message()

func _build() -> void:
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(panel)
	var rows := VBoxContainer.new()
	panel.add_child(rows)
	var columns := HBoxContainer.new()
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rows.add_child(columns)
	var field := VBoxContainer.new()
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(field)
	_title = Label.new()
	field.add_child(_title)
	_foes = HBoxContainer.new()
	field.add_child(_foes)
	_player = Label.new()
	_player.clip_text = true
	_player.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	field.add_child(_player)
	# A screen reader speaks what the card in focus does, and what happens.
	_info = Label.new()
	_info.accessibility_live = AccessibilityServer.LIVE_POLITE
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.size_flags_vertical = Control.SIZE_EXPAND_FILL
	field.add_child(_info)
	# The side scrolls when the hand outgrows a short view (a phone's), so the
	# line under it stays in view.
	var side_scroll := ScrollContainer.new()
	side_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	side_scroll.follow_focus = true
	side_scroll.custom_minimum_size = Vector2(150.0, 0.0)
	columns.add_child(side_scroll)
	var side := VBoxContainer.new()
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side_scroll.add_child(side)
	_energy = Label.new()
	_energy.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	side.add_child(_energy)
	_hand = VBoxContainer.new()
	side.add_child(_hand)
	_end_turn = Button.new()
	_end_turn.text = tr("End Turn")
	_end_turn.focus_mode = Control.FOCUS_ALL
	_end_turn.focus_entered.connect(_show_info)
	_end_turn.pressed.connect(end_turn)
	side.add_child(_end_turn)
	_hint = Label.new()
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rows.add_child(_hint)
	_message = Label.new()
	_message.accessibility_live = AccessibilityServer.LIVE_POLITE
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message.max_lines_visible = 2
	_message.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	rows.add_child(_message)
	ReadableText.raise(self)
