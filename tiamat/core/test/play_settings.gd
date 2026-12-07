extends RefCounted

## The settings a run of the random-play soak (`random_play_soak.gd`) plays
## under, drawn from its stream as a player sets them in the settings menu:
## each switch of `SWITCHES` turned from what it is with a chance of
## `TURNED`, a text speed and a size and opacity of the touch controls at
## random, each of the game's options (`GameOptions`: its own and its
## modules') at random too, a switch turned with the same chance, and, half
## the time, the fades the game sets (`Transition.fade_seconds`), which a
## smoke otherwise plays without, and, half the time too, a clock that
## passes the day in `DAY_SECONDS`, as a long play passes it, where the
## game's clock runs at all and slower than that: so a run meets the evening,
## the late night and the next day in whatever it has open. So each seed
## plays under settings of its own, and what only a setting away from its
## default shows (a fade a travel waits for, text that types out slowly, a
## difficulty that scales a foe, a day that ends in a menu) comes up in a
## sweep. The volumes, the window and the language stay as the
## smoke sets them: no run sees what the first two change, and the run sets
## the language itself.

## The chance a switch is turned.
const TURNED := 1.0 / 3.0
## The switches of the settings a run may turn, each with its setter.
const SWITCHES: Dictionary[StringName, StringName] = {
	&"reduced_motion": &"set_reduced_motion",
	&"hints": &"set_hints",
	&"weather_effects": &"set_weather_effects",
	&"autosave": &"set_autosave",
	&"pause_on_focus_loss": &"set_pause_on_focus_loss",
	&"battery_saver": &"set_battery_saver",
	&"vibration": &"set_vibration",
	&"touch_stick_right": &"set_touch_stick_right",
}
## The script of a game's option, whose kinds it reads.
const GAME_OPTION := "res://tiamat/core/settings/game_option.gd"
## The real seconds a day of the game's clock takes in a run that hurries it.
const DAY_SECONDS := 60.0
## The script of the game's calendar, which sets how fast its clock runs.
const GAME_CALENDAR := "res://tiamat/core/time/game_calendar.gd"
## The script of the game's clock, which counts the minutes of a day.
const GAME_CLOCK := "res://tiamat/core/time/game_clock.gd"

## Sets the settings of the running game (`root`'s `GameSettings`) from
## `random`, and the game's fades, `game_fade_seconds` a fade, half the time;
## what it set, for the run to tell.
static func draw(root: Window, random: RandomNumberGenerator, game_fade_seconds: float) -> PackedStringArray:
	var settings := root.get_node("GameSettings")
	var told := PackedStringArray()
	for setting: StringName in SWITCHES:
		if random.randf() < TURNED:
			var turned := not bool(settings.get(setting))
			settings.call(SWITCHES[setting], turned)
			told.append("%s %s" % [setting, "on" if turned else "off"])
	var constants: Dictionary = settings.get_script().get_script_constant_map()
	var speeds: Array = constants["TEXT_SPEED_NAMES"]
	var speed := random.randi_range(0, speeds.size() - 1)
	settings.call("set_text_speed", speed)
	told.append("text %s" % speeds[speed])
	var sizes: Array = constants["TOUCH_SIZE_NAMES"]
	var size := random.randi_range(0, sizes.size() - 1)
	settings.call("set_touch_size", size)
	settings.call("set_touch_opacity", random.randf_range(float(constants["TOUCH_OPACITY_MIN"]), 1.0))
	told.append("touch %s, opacity %.2f" % [sizes[size], float(settings.get("touch_opacity"))])
	var kinds: Dictionary = load(GAME_OPTION).get_script_constant_map()["Kind"]
	for option: Resource in (settings.get("options") as Object).call("get_declared"):
		var id: StringName = option.get("id")
		var kind := int(option.get("kind"))
		var value: Variant
		if kind == int(kinds["SWITCH"]):
			if random.randf() >= TURNED:
				continue
			value = not bool(settings.call("get_option", id))
		elif kind == int(kinds["CHOICE"]):
			var choices: PackedStringArray = option.get("choices")
			if choices.is_empty():
				continue
			value = choices[random.randi_range(0, choices.size() - 1)]
		else:
			value = random.randf_range(float(option.get("min_value")), float(option.get("max_value")))
		settings.call("set_option", id, value)
		told.append("%s %s" % [id, settings.call("get_option", id)])
	if game_fade_seconds > 0.0 and random.randf() < 0.5:
		root.get_node("Transition").set("fade_seconds", game_fade_seconds)
		told.append("fades of %.2f s" % game_fade_seconds)
	if random.randf() < 0.5:
		_hurry_clock(told)
	return told

# Makes the game's clock pass a day in `DAY_SECONDS`, where it runs and runs
# slower: its calendar is the one resource of the game, which the run keeps.
static func _hurry_clock(told: PackedStringArray) -> void:
	var calendar: Resource = load(GAME_CALENDAR).call("current")
	var minute := float(calendar.get("real_seconds_per_game_minute"))
	var hurried := DAY_SECONDS / float(load(GAME_CLOCK).get_script_constant_map()["MINUTES_PER_DAY"])
	if minute > hurried:
		calendar.set("real_seconds_per_game_minute", hurried)
		told.append("a day in %d s" % roundi(DAY_SECONDS))
