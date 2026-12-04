extends RefCounted

## A game's save edited by hand, for a run that plays the game
## (`random_play_soak.gd`): a player who opens the file in a text editor, or a
## file a sync half wrote, leaves a value of the wrong kind or none at all.
## Each value of a sample of the save's (a section's or the header's, at any
## depth) is made in turn another kind of value (none, text, a number, a
## number too large to use, true, a list, a dictionary) or taken out. Of each
## such save, what a slot picker reads (`GameSaveManager.summarize_save()`),
## and when it is still a save this build loads, the game reads it into its
## services as a load does (`read_snapshot()`) and writes it again
## (`build_snapshot()`): none of it may print an error, which fails the run.
## A save is read back as JSON gives it, every number a float, every list
## untyped. A few saves edited all over (`scrambled()`) the run loads in full,
## the place opened anew (`apply_snapshot()`), so what the place's own things
## read as they enter it (a chest, a crop, a creature) is edited too. The run
## loads the save it edited back as it was once done.

## The values a value is made in turn, besides taken out.
const WRONGS: Array = [null, "", "x", -7, 2.5, 1e300, true, [], ["x"], {}, {"x": 1}]
## How many times `scrambled()` draws for a save this build loads.
const TRIES := 8

## The save of where the game stands, as its file gives it back.
static func save_of(manager: Node) -> Dictionary:
	return JSON.parse_string(JSON.stringify(manager.call("build_snapshot")))

## The paths to the value under `key` of `save` (a section's id or a
## header's key) and to each value it holds, each a list of the keys and
## indexes to it from the save, outer ones first: at most `most` of them, a
## sample `random` draws when there are more.
static func paths_of(save: Dictionary, key: String, most: int, random: RandomNumberGenerator) -> Array[Array]:
	var paths: Array[Array] = []
	_collect(save[key], [key], paths)
	while paths.size() > most:
		paths.remove_at(random.randi_range(0, paths.size() - 1))
	return paths

## Reads `save` with the value at `path` made each of `WRONGS` in turn, then
## taken out (see above): how many of them were a save this build loads.
static func read_edited(manager: Node, save: Dictionary, path: Array) -> int:
	var loaded := 0
	for wrong: Variant in WRONGS:
		var edited: Dictionary = save.duplicate(true)
		_place(edited, path, wrong, false)
		loaded += _read(manager, edited)
	var taken: Dictionary = save.duplicate(true)
	_place(taken, path, null, true)
	return loaded + _read(manager, taken)

## `save` with the values its sections hold, at any depth, made another kind
## of value or taken out, each with a chance of one in `odds`: one this build
## still loads (see above), or {} when `random` drew none in `TRIES` draws.
static func scrambled(manager: Node, save: Dictionary, random: RandomNumberGenerator, odds := 4) -> Dictionary:
	for _try: int in TRIES:
		var data: Dictionary = save.duplicate(true)
		for key: Variant in data:
			data[key] = _scramble(data[key], random, odds)
		data = JSON.parse_string(JSON.stringify(data))
		if not (manager.call("summarize_save", data) as Dictionary).is_empty():
			return data
	return {}

static func _read(manager: Node, edited: Dictionary) -> int:
	var data: Dictionary = JSON.parse_string(JSON.stringify(edited))
	if (manager.call("summarize_save", data) as Dictionary).is_empty():
		return 0
	manager.call("read_snapshot", data)
	JSON.stringify(manager.call("build_snapshot"))
	return 1

static func _collect(value: Variant, at: Array, paths: Array[Array]) -> void:
	paths.append(at)
	if value is Dictionary:
		for key: Variant in value:
			_collect(value[key], at + [key], paths)
	elif value is Array:
		for index: int in (value as Array).size():
			_collect(value[index], at + [index], paths)

# `value` with each value it holds made another kind of value or taken out,
# one in `odds`, and the rest scrambled in turn.
static func _scramble(value: Variant, random: RandomNumberGenerator, odds: int) -> Variant:
	if value is Dictionary:
		for key: Variant in (value as Dictionary).keys():
			if random.randi_range(1, odds) > 1:
				value[key] = _scramble(value[key], random, odds)
			elif random.randi_range(0, WRONGS.size()) == WRONGS.size():
				(value as Dictionary).erase(key)
			else:
				value[key] = _wrong(random)
	elif value is Array:
		for index: int in range((value as Array).size() - 1, -1, -1):
			if random.randi_range(1, odds) > 1:
				value[index] = _scramble(value[index], random, odds)
			elif random.randi_range(0, WRONGS.size()) == WRONGS.size():
				(value as Array).remove_at(index)
			else:
				value[index] = _wrong(random)
	return value

static func _wrong(random: RandomNumberGenerator) -> Variant:
	var wrong: Variant = WRONGS[random.randi_range(0, WRONGS.size() - 1)]
	return wrong.duplicate(true) if wrong is Array or wrong is Dictionary else wrong

# Puts `wrong` at `path` in `save`, or takes out what is there.
static func _place(save: Dictionary, path: Array, wrong: Variant, take_out: bool) -> void:
	var holder: Variant = save
	for step: int in path.size() - 1:
		holder = holder[path[step]]
	var last: Variant = path[path.size() - 1]
	if not take_out:
		holder[last] = wrong.duplicate(true) if wrong is Array or wrong is Dictionary else wrong
	elif holder is Dictionary:
		(holder as Dictionary).erase(last)
	else:
		(holder as Array).remove_at(int(last))
