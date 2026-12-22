extends GutTest

## The box a conversation shows in (`DialogueBalloon`): it types a line out at
## the player's text speed, shows the rest of it and then the next line at a
## press or a click, offers the responses and takes one pick of them, moves on
## by itself when the player turns on auto-advance, skips to the next question
## at Back and ends at Back there, fits the game's view and frees itself at the
## end.

const MenuFit := preload("res://tiamat/core/test/menu_fit.gd")
const DIALOGUE_TEXT := """~ start
Fixture: Good morning, it is a fine day to walk along the river.
Fixture: Will you help me?
- Yes
	Fixture: Thank you!
- No
	Fixture: Maybe tomorrow.
=> END

~ long
Fixture: %s
=> END

~ gift
Fixture: Here, take this.
do give()
do wait(0.2)
Fixture: Use it well.
=> END

~ timed
Fixture: Hi. [next=0.05]
do wait(0.4)
do give()
Fixture: Use it well.
=> END

~ asks_later
do wait(0.2)
Fixture: Ready?
- Yes
	Fixture: Good.
=> END

~ inline
Fixture: Hi, [do give()]take this.
Fixture: And [wait=5][do give()]this.
Fixture: Anything else?
- No
	Fixture: Bye.
=> END

~ blocking
Fixture: Hi, [do give_later()]take this[do give()].
if given_later > 0
	Fixture: Got it?
	- Yes
		Fixture: Good.
else
	Fixture: Too soon?
	- Yes
		Fixture: Hm.
=> END

~ late
Fixture: Here.[do give_later()]
if given_later > 0
	Fixture: Got it?
	- Yes
		Fixture: Good.
else
	Fixture: Too soon?
	- Yes
		Fixture: Hm.
=> END

~ twice
Fixture: Hi, [do give_later()]take [do give_later()]this.
if given_later > 1
	Fixture: Got both?
	- Yes
		Fixture: Good.
else
	Fixture: Too soon?
	- Yes
		Fixture: Hm.
=> END

~ round
Fixture: Again, [do give()]and again.
=> round

~ choose
Fixture: Pick one.
- Slow
	do wait(0.2)
	Fixture: That took a while.
- Quick
	Fixture: Quick it is.
=> END
"""

# A menu that opens over the conversation.
const MENU_LOCK := &"test_menu_over_dialogue"

# What the fixture's lines change: `do give()`, and `give_later()`, a gift
# that takes a moment.
class Gifts extends RefCounted:
	var given := 0
	var given_later := 0
	var giving := false

	func give() -> void:
		given += 1

	func give_later() -> void:
		giving = true
		await (Engine.get_main_loop() as SceneTree).create_timer(0.2).timeout
		given_later += 1
		giving = false

var _text_speed: GameSettingsService.TextSpeed

func before_each() -> void:
	_text_speed = GameSettings.text_speed

func after_each() -> void:
	GameSettings.text_speed = _text_speed
	GameSettings.set_option(DialogueBalloon.AUTO_ADVANCE_OPTION, false)
	InputLock.unlock(MENU_LOCK)
	InputLock.unlock(DialogueService.LOCK)

func test_a_line_types_out_at_the_text_speed_and_a_press_shows_the_rest_then_the_next() -> void:
	GameSettings.text_speed = GameSettingsService.TextSpeed.SLOW
	var balloon := await _start("start")
	var first := balloon.get_line()
	assert_eq(first.text, "Good morning, it is a fine day to walk along the river.")
	assert_true(balloon.is_typing(), "a slow line is still typing")
	balloon.advance()
	assert_false(balloon.is_typing(), "a press shows the rest of the line")
	assert_same(balloon.get_line(), first)
	await wait_process_frames(1)
	balloon.advance()
	await wait_until(func() -> bool: return balloon.get_line() != first, 1.0)
	assert_eq(balloon.get_line().text, "Will you help me?", "the next press shows the next line")

func test_a_screen_reader_is_told_a_line_whole_as_it_starts_to_type() -> void:
	var balloon := await _start("start")
	assert_true(balloon.is_typing())
	assert_eq(balloon.find_children("*", "SpokenLine", true, false).map(func(line: SpokenLine) -> String: return line.text),
			["Fixture: Good morning, it is a fine day to walk along the river."])

func test_instant_text_shows_a_line_at_once_and_waits_for_a_press() -> void:
	GameSettings.text_speed = GameSettingsService.TextSpeed.INSTANT
	var balloon := await _start("start")
	await wait_until(func() -> bool: return balloon.get_node("%More").visible, 1.0)
	assert_false(balloon.is_typing())
	assert_true(balloon.get_node("%More").visible, "the cue to go on")

func test_the_chosen_response_leads_on_and_the_end_frees_the_balloon() -> void:
	GameSettings.text_speed = GameSettingsService.TextSpeed.INSTANT
	var balloon := await _start("start")
	# Shown in full, so the press moves on rather than ends the typing.
	await wait_until(func() -> bool: return balloon.get_node("%More").visible, 1.0)
	balloon.advance()
	await wait_until(func() -> bool: return balloon.get_node("%Responses").visible, 1.0)
	var line := balloon.get_line()
	assert_eq(line.responses.size(), 2)
	var responses := balloon.get_node("%Responses") as DialogueResponsesMenu
	assert_eq(responses.get_menu_items().size(), 2, "a button for each response")
	responses.response_selected.emit(line.responses[1])
	await wait_until(func() -> bool: return balloon.get_line() != line, 1.0)
	assert_eq(balloon.get_line().text, "Maybe tomorrow.")
	await wait_process_frames(1)
	var gone := [false]
	balloon.tree_exited.connect(func() -> void: gone[0] = true)
	balloon.advance()
	await wait_until(func() -> bool: return gone[0], 1.0)
	assert_true(gone[0], "the end of the dialogue frees it")

func test_a_press_moves_on_only_while_the_conversation_s_lock_is_on_top() -> void:
	GameSettings.text_speed = GameSettingsService.TextSpeed.INSTANT
	var balloon := await _start("start")
	await wait_until(func() -> bool: return balloon.get_node("%More").visible, 1.0)
	var first := balloon.get_line()
	var press := InputEventAction.new()
	press.action = &"ui_accept"
	press.pressed = true
	balloon._unhandled_input(press)
	await wait_process_frames(2)
	assert_same(balloon.get_line(), first, "without the lock the balloon does not read keys")
	InputLock.lock(DialogueService.LOCK, false, balloon)
	balloon._unhandled_input(press)
	await wait_until(func() -> bool: return balloon.get_line() != first, 1.0)
	assert_eq(balloon.get_line().text, "Will you help me?")

func test_a_click_on_the_panel_moves_on() -> void:
	GameSettings.text_speed = GameSettingsService.TextSpeed.INSTANT
	var balloon := await _start("start")
	await wait_until(func() -> bool: return balloon.get_node("%More").visible, 1.0)
	InputLock.lock(DialogueService.LOCK, false, balloon)
	var first := balloon.get_line()
	var panel := balloon.get_node("%Panel") as Control
	assert_eq(panel.mouse_filter, Control.MOUSE_FILTER_STOP, "a click on the box does not reach the world")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	# The click as the panel receives it: GUT's own panel would take one pushed
	# through the viewport.
	panel.gui_input.emit(click)
	await wait_until(func() -> bool: return balloon.get_line() != first, 1.0)
	assert_eq(balloon.get_line().text, "Will you help me?")

func test_a_response_is_picked_once_even_while_its_branch_waits() -> void:
	GameSettings.text_speed = GameSettingsService.TextSpeed.INSTANT
	var balloon := await _start("choose")
	await wait_until(func() -> bool: return balloon.get_node("%Responses").visible, 1.0)
	var line := balloon.get_line()
	var responses := balloon.get_node("%Responses") as DialogueResponsesMenu
	responses.response_selected.emit(line.responses[0])
	assert_false(responses.visible, "the responses hide once one is picked")
	responses.response_selected.emit(line.responses[1])
	await wait_until(func() -> bool: return balloon.get_line() != line, 1.0)
	assert_eq(balloon.get_line().text, "That took a while.", "the second pick, made while the first branch waited, is ignored")

func test_interact_picks_the_response_in_focus() -> void:
	GameSettings.text_speed = GameSettingsService.TextSpeed.INSTANT
	var balloon := await _start("start")
	# Shown in full, so the press moves on rather than ends the typing.
	await wait_until(func() -> bool: return balloon.get_node("%More").visible, 1.0)
	balloon.advance()
	await wait_until(func() -> bool: return balloon.get_node("%Responses").visible, 1.0)
	InputLock.lock(DialogueService.LOCK, false, balloon)
	var line := balloon.get_line()
	((balloon.get_node("%Responses") as DialogueResponsesMenu).get_menu_items()[1] as Control).grab_focus()
	var press := InputEventAction.new()
	press.action = &"interact"
	press.pressed = true
	balloon._unhandled_input(press)
	await wait_until(func() -> bool: return balloon.get_line() != line, 1.0)
	assert_eq(balloon.get_line().text, "Maybe tomorrow.")

func test_auto_advance_is_the_player_s_choice_and_off_at_first() -> void:
	var ids := GameSettings.options.get_declared().map(func(option: GameOption) -> StringName: return option.id)
	assert_has(ids, DialogueBalloon.AUTO_ADVANCE_OPTION, "the dialogue module declares it, so the settings offer it")
	assert_false(GameSettings.get_option(DialogueBalloon.AUTO_ADVANCE_OPTION), "a conversation waits for the player until they choose")
	GameSettings.text_speed = GameSettingsService.TextSpeed.INSTANT
	var balloon := await _start("start")
	await wait_until(func() -> bool: return balloon.get_node("%More").visible, 1.0)
	assert_true((balloon.get("_line_timer") as Timer).is_stopped(), "no line moves on by itself")

func test_auto_advance_moves_a_read_line_on_but_waits_for_a_pick_and_under_a_menu() -> void:
	GameSettings.text_speed = GameSettingsService.TextSpeed.INSTANT
	GameSettings.set_option(DialogueBalloon.AUTO_ADVANCE_OPTION, true)
	var balloon := await _start("start")
	InputLock.lock(DialogueService.LOCK, false, balloon)
	await wait_until(func() -> bool: return balloon.get_node("%More").visible, 1.0)
	var first := balloon.get_line()
	var timer := balloon.get("_line_timer") as Timer
	assert_false(timer.is_stopped(), "the line's reading time runs")
	assert_almost_eq(timer.wait_time, DialogueBalloon.auto_advance_seconds(first.text), 0.01, "longer for a longer line")
	assert_gt(DialogueBalloon.auto_advance_seconds(first.text), 3.0, "time to read its 56 characters")
	assert_gt(DialogueBalloon.auto_advance_seconds("今天天气不错，我们去钓鱼吧。"), 3.0, "and as long for a line of fourteen Chinese characters")
	InputLock.lock(MENU_LOCK, false, self)
	timer.timeout.emit()
	await wait_process_frames(2)
	assert_same(balloon.get_line(), first, "a menu over the conversation holds it")
	assert_false(timer.is_stopped(), "and it tries again later")
	InputLock.unlock(MENU_LOCK)
	timer.timeout.emit()
	await wait_until(func() -> bool: return balloon.get_line() != first, 1.0)
	assert_eq(balloon.get_line().text, "Will you help me?")
	await wait_until(func() -> bool: return balloon.get_node("%Responses").visible, 1.0)
	assert_true(timer.is_stopped(), "a line with responses waits for the player's pick")

func test_a_press_before_auto_advance_moves_on_once() -> void:
	GameSettings.text_speed = GameSettingsService.TextSpeed.INSTANT
	GameSettings.set_option(DialogueBalloon.AUTO_ADVANCE_OPTION, true)
	var balloon := await _start("start")
	await wait_until(func() -> bool: return balloon.get_node("%More").visible, 1.0)
	var timer := balloon.get("_line_timer") as Timer
	balloon.advance()
	assert_true(timer.is_stopped(), "the press ends the line's reading time, so it does not move on twice")

func test_back_runs_on_to_the_next_question_and_shows_it_whole() -> void:
	GameSettings.text_speed = GameSettingsService.TextSpeed.SLOW
	var balloon := await _start("start")
	InputLock.lock(DialogueService.LOCK, false, balloon)
	assert_true(balloon.is_typing(), "the first line, still typing")
	_back()
	await wait_until(func() -> bool: return balloon.get_node("%Responses").visible, 1.0)
	assert_eq(balloon.get_line().text, "Will you help me?", "on to the question")
	assert_false(balloon.is_typing(), "shown whole, slow text or not")
	assert_true(balloon.get_node("%Responses").visible, "its responses offered")

func test_back_at_a_question_ends_the_conversation_unanswered() -> void:
	GameSettings.text_speed = GameSettingsService.TextSpeed.INSTANT
	var balloon := await _start("choose")
	await wait_until(func() -> bool: return balloon.get_node("%Responses").visible, 1.0)
	InputLock.lock(DialogueService.LOCK, false, balloon)
	var gone := [false]
	balloon.tree_exited.connect(func() -> void: gone[0] = true)
	_back()
	await wait_until(func() -> bool: return gone[0], 1.0)
	assert_true(gone[0], "the conversation ends, its question unanswered")

func test_back_with_no_question_ahead_runs_every_line_through_and_ends() -> void:
	GameSettings.text_speed = GameSettingsService.TextSpeed.SLOW
	var gifts := Gifts.new()
	var balloon := await _start("gift", "", [gifts])
	InputLock.lock(DialogueService.LOCK, false, balloon)
	var gone := [false]
	balloon.tree_exited.connect(func() -> void: gone[0] = true)
	balloon.skip()
	# Pressed again while it runs through, it starts over nothing.
	balloon.skip()
	balloon.advance()
	await wait_until(func() -> bool: return gone[0], 1.0)
	assert_true(gone[0], "the conversation ends")
	assert_eq(gifts.given, 1, "what its lines do happened, once")

func test_back_does_what_the_lines_it_runs_through_do_within_them() -> void:
	GameSettings.text_speed = GameSettingsService.TextSpeed.SLOW
	var gifts := Gifts.new()
	var balloon := await _start("inline", "", [gifts])
	assert_eq(gifts.given, 0, "the first line has not typed to its gift yet")
	balloon.skip()
	await wait_until(func() -> bool: return balloon.get_line() != null and balloon.get_line().text == "Anything else?", 1.0)
	assert_eq(balloon.get_line().text, "Anything else?", "on to the question, past a pause within a line")
	assert_eq(gifts.given, 2, "the gifts within the line on show and the line run through are given, once each")

func test_back_waits_for_what_a_line_does_within_it_and_what_follows_reads_it() -> void:
	GameSettings.text_speed = GameSettingsService.TextSpeed.SLOW
	var gifts := Gifts.new()
	var balloon := await _start("blocking", "", [gifts])
	await wait_until(func() -> bool: return gifts.giving, 1.0)
	assert_true(gifts.giving, "the line waits within it for its gift")
	balloon.skip()
	await wait_until(func() -> bool: return balloon.get_node("%Responses").visible, 2.0)
	assert_eq(balloon.get_line().text, "Got it?", "the question that follows reads the gift given")
	assert_eq(gifts.given_later, 1)
	assert_eq(gifts.given, 1, "the rest of the line gives its gift, once")

func test_back_before_what_a_line_does_within_it_starts_waits_for_it_too() -> void:
	GameSettings.text_speed = GameSettingsService.TextSpeed.SLOW
	var gifts := Gifts.new()
	var balloon := await _start("blocking", "", [gifts])
	assert_false(gifts.giving, "the line has not typed to its gift yet")
	balloon.skip()
	await wait_until(func() -> bool: return balloon.get_node("%Responses").visible, 2.0)
	assert_eq(balloon.get_line().text, "Got it?", "the question that follows reads the gift given")
	assert_eq(gifts.given_later, 1)
	assert_eq(gifts.given, 1)

func test_back_waits_for_a_second_slow_effect_after_the_one_running() -> void:
	GameSettings.text_speed = GameSettingsService.TextSpeed.SLOW
	var gifts := Gifts.new()
	var balloon := await _start("twice", "", [gifts])
	await wait_until(func() -> bool: return gifts.giving, 1.0)
	balloon.skip()
	await wait_until(func() -> bool: return balloon.get_node("%Responses").visible, 2.0)
	assert_eq(balloon.get_line().text, "Got both?", "the question reads both gifts given")
	assert_eq(gifts.given_later, 2, "each given once")

func test_what_follows_a_line_reads_an_effect_at_its_end() -> void:
	for skips: bool in [false, true]:
		GameSettings.text_speed = GameSettingsService.TextSpeed.INSTANT
		var gifts := Gifts.new()
		var balloon := await _start("late", "", [gifts])
		await wait_until(func() -> bool: return balloon.get_node("%More").visible, 1.0)
		assert_true(gifts.giving, "the line has typed out while its last effect still runs")
		if skips:
			balloon.skip()
		else:
			balloon.advance()
		await wait_until(func() -> bool: return balloon.get_node("%Responses").visible, 2.0)
		assert_eq(balloon.get_line().text, "Got it?", "the question reads the gift given (%s)" % ("Back" if skips else "a press"))
		assert_eq(gifts.given_later, 1)

func test_back_in_a_talk_that_goes_round_stops_and_does_each_line_once() -> void:
	GameSettings.text_speed = GameSettingsService.TextSpeed.SLOW
	var gifts := Gifts.new()
	var balloon := await _start("round", "", [gifts])
	balloon.skip()
	await wait_until(func() -> bool: return balloon.get_node("%More").visible, 10.0)
	assert_true(balloon.get_node("%More").visible, "it stops at a line, which waits for a press")
	# The line on show, every line read past, and the line it stops at.
	assert_eq(gifts.given, DialogueBalloon.SKIP_MOST + 1, "each line's gift is given once")

func test_back_while_the_next_line_is_on_its_way_runs_on_from_it() -> void:
	GameSettings.text_speed = GameSettingsService.TextSpeed.INSTANT
	var gifts := Gifts.new()
	var balloon := await _start("gift", "", [gifts])
	await wait_until(func() -> bool: return balloon.get_node("%More").visible, 1.0)
	var gone := [false]
	balloon.tree_exited.connect(func() -> void: gone[0] = true)
	balloon.advance()
	# The gift is given and the next line waits a moment to come: Back then
	# runs on from it rather than ask for it again.
	await wait_until(func() -> bool: return gifts.given == 1, 1.0)
	balloon.skip()
	await wait_until(func() -> bool: return gone[0], 1.0)
	assert_true(gone[0], "the conversation ends")
	assert_eq(gifts.given, 1, "the gift is given once")

func test_back_on_a_line_that_moves_on_by_itself_runs_on_once() -> void:
	GameSettings.text_speed = GameSettingsService.TextSpeed.SLOW
	var gifts := Gifts.new()
	var balloon := await _start("timed", "", [gifts])
	assert_true(balloon.is_typing(), "the timed line still types")
	var gone := [false]
	balloon.tree_exited.connect(func() -> void: gone[0] = true)
	balloon.skip()
	# The line types to its end while the skip waits for the next: its own
	# timer must not ask for that line again.
	await wait_until(func() -> bool: return gone[0], 2.0)
	assert_true(gone[0], "the conversation ends, nothing left stuck")
	assert_eq(gifts.given, 1, "the gift is given once")

func test_back_while_the_first_line_is_on_its_way_shows_its_question_whole() -> void:
	GameSettings.text_speed = GameSettingsService.TextSpeed.SLOW
	var resource := DialogueManager.create_resource_from_text(DIALOGUE_TEXT % "") as DialogueResource
	var balloon := DialogueService.BALLOON_SCENE.instantiate() as DialogueBalloon
	add_child_autofree(balloon)
	InputLock.lock(DialogueService.LOCK, false, balloon)
	balloon.start(resource, "asks_later", [])
	assert_null(balloon.get_line(), "the first line is on its way")
	_back()
	await wait_until(func() -> bool: return balloon.get_line() != null, 1.0)
	assert_eq(balloon.get_line().text, "Ready?")
	assert_false(balloon.is_typing(), "Back, pressed before it came, shows it whole as it comes")
	assert_true(balloon.get_node("%Responses").visible, "its responses offered")

func test_back_on_a_question_still_typing_shows_it_whole_and_stays_on_it() -> void:
	GameSettings.text_speed = GameSettingsService.TextSpeed.SLOW
	var balloon := await _start("choose")
	assert_true(balloon.is_typing())
	balloon.skip()
	assert_false(balloon.is_typing(), "Back shows the question whole")
	await wait_until(func() -> bool: return balloon.get_node("%Responses").visible, 1.0)
	assert_eq(balloon.get_line().text, "Pick one.", "and stays on it, to be answered or left")

func test_the_balloon_fits_the_view_and_grows_upwards_for_a_long_line() -> void:
	GameSettings.text_speed = GameSettingsService.TextSpeed.INSTANT
	var view := get_viewport().get_visible_rect()
	var balloon := await _start("start")
	await wait_process_frames(2)
	var panel := balloon.get_node("%Panel") as Control
	var short_height := panel.size.y
	assert_eq(await MenuFit.find_overflow_in_views(balloon), PackedStringArray())
	assert_almost_eq(panel.get_global_rect().end.y, view.end.y - 6.0, 0.5, "along the bottom")
	balloon.queue_free()

	var long := await _start("long", "The river runs past the mill. ".repeat(8).strip_edges())
	await wait_process_frames(2)
	var long_panel := long.get_node("%Panel") as Control
	assert_gt(long_panel.size.y, short_height, "a long line makes the panel taller")
	assert_eq(await MenuFit.find_overflow_in_views(long), PackedStringArray())

func test_a_dialogue_that_ran_is_freed_once_nothing_holds_it() -> void:
	var resource := DialogueManager.create_resource_from_text(DIALOGUE_TEXT % "") as DialogueResource
	var line: DialogueLine = await resource.get_next_dialogue_line("start")
	assert_not_null(line)
	var held: WeakRef = weakref(resource)
	resource = null
	line = null
	# The addon hands each line over on the next frame.
	await wait_process_frames(1)
	assert_null(held.get_ref(), "its lines do not hold it (the addon's get_line works on a copy of the line data)")

# A balloon showing the fixture dialogue from `cue`, once its first line shows;
# its lines read and change `states`.
func _start(cue: String, long_line := "", states: Array = []) -> DialogueBalloon:
	var resource := DialogueManager.create_resource_from_text(DIALOGUE_TEXT % long_line) as DialogueResource
	var balloon := DialogueService.BALLOON_SCENE.instantiate() as DialogueBalloon
	add_child_autofree(balloon)
	balloon.start(resource, cue, states)
	await wait_until(func() -> bool: return balloon.get_line() != null, 1.0)
	return balloon

# Presses and lets go of Back as a device does.
static func _back() -> void:
	Input.parse_input_event(_press(DialogueBalloon.SKIP_ACTION))
	var release := _press(DialogueBalloon.SKIP_ACTION)
	release.pressed = false
	Input.parse_input_event(release)

static func _press(action: StringName) -> InputEventAction:
	var press := InputEventAction.new()
	press.action = action
	press.pressed = true
	return press
