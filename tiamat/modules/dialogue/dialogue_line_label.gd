class_name DialogueLineLabel
extends DialogueLabel

## The label a conversation's line types out in (`DialogueBalloon`): the
## addon's `DialogueLabel`, which does what a line does within it (`[do …]`,
## `[set …]` in its text) as it types to it, made to see each of those through
## to its end. The addon starts the rest at once and goes on when a line shows
## whole (instant text, `skip_typing()`), and goes on from one at the line's
## end too; here each runs in order to its end, none twice, and
## `wait_for_effects()` waits until none runs, so what follows the line reads
## what it did.

var _effects_running := 0
var _showing_whole := false

## Whether the line still types out, waiting within it for an effect or not.
func is_typing_out() -> bool:
	return _is_typing

## Waits until no effect the line does within it runs.
func wait_for_effects() -> void:
	while _effects_running > 0:
		await get_tree().process_frame

## Shows the line whole once what it does within it is done: an effect it waits
## for runs to its end, then each it has not started runs in order, each to
## its end; then it has typed out (`finished_typing`), and returns once no
## effect of it runs.
func show_whole() -> void:
	if _showing_whole:
		while _showing_whole:
			await get_tree().process_frame
		return
	_showing_whole = true
	while _is_typing and _is_awaiting_mutation:
		await get_tree().process_frame
	if _is_typing:
		var line: Variant = dialogue_line
		# The label types no further on its own meanwhile, as while it waits.
		_is_awaiting_mutation = true
		await _mutate_remaining_mutations()
		_is_awaiting_mutation = false
		if dialogue_line == line:
			visible_characters = get_total_character_count()
			is_typing = false
			skipped_typing.emit()
	_showing_whole = false
	await wait_for_effects()

## Runs `inline_mutations` (a line's, [index, mutation] each) in order, each to
## its end, against `game_states`, as a label does typing to them; pauses
## (`[wait=…]`, a mutation that waits) it leaves out.
static func run_effects(inline_mutations: Array, game_states: Array) -> void:
	for inline_mutation: Array in inline_mutations:
		var mutation: Dictionary = inline_mutation[1]
		var head: Dictionary = mutation.expression[0]
		if head.type == DMConstants.TOKEN_FUNCTION and String(head.function).to_lower() == "wait":
			continue
		# The way the addon's label runs one.
		await DialogueManager._mutate(mutation, game_states, true)

# The addon's, counted while it runs.
func _mutate_inline_mutations(index: int) -> void:
	_effects_running += 1
	await super(index)
	_effects_running -= 1

# Does the effects the label has not started yet (from those at the index it
# last stopped at to run some), each to its end, where the addon starts them
# all at once; none of them again afterwards.
func _mutate_remaining_mutations() -> void:
	var line := dialogue_line as DialogueLine
	if line == null:
		return
	var left := line.inline_mutations.filter(func(inline_mutation: Array) -> bool: return int(inline_mutation[0]) > _last_mutation_index)
	_last_mutation_index = get_total_character_count()
	for index: int in range(0, get_total_character_count() + 1):
		_already_mutated_indices.append(index)
	_effects_running += 1
	await run_effects(left, line.extra_game_states)
	_effects_running -= 1
