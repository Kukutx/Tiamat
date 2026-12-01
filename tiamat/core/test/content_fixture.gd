extends RefCounted

## Content for a test of the foundation, which must not depend on any game's
## content: a registry with the running game's kinds of content that indexes
## only the entries the test builds. `use()` makes it what the content classes'
## `find()` and `find_all()` read for the rest of the test; when the test ends
## and GUT frees it, `ContentDB` is the active registry again. `add_stat()`
## lets fixture content change a stat no module registers, `use_calendar()`
## counts the days by a calendar whatever the game's is, `use_weather()`
## rolls weather of the test's own whatever the game's is (a game may have
## none), `use_settings()` stands in for its module settings, and
## `with_definition()` starts a service on a fixture `GameDefinition`.
##
## GUT runs `after_each()` before it frees the registry, so a test that
## restores a service from its snapshot in `after_each()` makes `ContentDB`
## active first; otherwise the service would load its snapshot against the
## fixture content and drop what the game defines.
##
##     const ContentFixture := preload("res://tiamat/core/test/content_fixture.gd")
##
##     func before_each() -> void:
##         _saved = WorldState.to_save_data()
##         ContentFixture.use(self, [_fixture_location()])
##
##     func after_each() -> void:
##         ContentRegistry.active = ContentDB
##         WorldState.load_save_data(_saved)

## The clear weather of `use_weather()`: a `WeatherData` of `weathers()`.
const CLEAR_WEATHER := &"fixture_clear"

# The game's definition while `use_calendar()` stands in for it.
static var _running_definition: GameDefinition

## Makes `entries` the running game's only content until the test ends;
## returns their registry.
static func use(test: GutTest, entries: Array) -> ContentRegistry:
	var registry := ContentRegistry.new()
	for kind: StringName in ContentDB.get_kinds():
		registry.register_kind(kind, ContentDB.get_kind_script(kind))
	var pack := ContentPack.new()
	pack.entries.assign(entries)
	registry.packs = [pack]
	var problems := registry.index()
	test.assert_eq(problems, PackedStringArray(), "the fixture content indexes")
	# Outside the tree until now, the registry does not take the place of the
	# active one when it enters; it gives the place back to ContentDB when GUT
	# frees it (after its own _exit_tree() has cleared it).
	test.add_child_autofree(registry)
	registry.tree_exiting.connect(func() -> void: ContentRegistry.active = ContentDB)
	ContentRegistry.active = registry
	return registry

## Registers `stat` with `GameStats` until the test ends, so fixture content
## (a food buff, a skill perk) may change it.
static func add_stat(test: GutTest, stat: StringName) -> void:
	if GameStats.has_stat(stat):
		return
	GameStats.register_stat(stat)
	# Stats are registered for good when modules install; only a test takes
	# one back, when GUT frees this node.
	var holder := Node.new()
	test.add_child_autofree(holder)
	holder.tree_exiting.connect(func() -> void: GameStats._stats.erase(stat))

## Makes `calendar` the running game's calendar (`GameCalendar.current()`)
## until the test ends, for a test that counts by its seasons whatever calendar
## the game it runs in has.
## A test may call it again for another calendar.
static func use_calendar(test: GutTest, calendar: GameCalendar) -> void:
	_stand_in(test).calendar = calendar

## Makes the running game roll weather of the test's own until the test ends
## (`WeatherState`): `chances` by season name, each a weather id -> its chance
## (`{"Spring": {&"fixture_storm": 1.0}}`, `WeatherOdds`), and
## `CLEAR_WEATHER` on a day they give no other. The days rolled already are
## rolled again, and once more by the game's odds when the test ends. The
## test's content holds the `WeatherData` it names (`weathers()`).
static func use_weather(test: GutTest, chances: Dictionary) -> void:
	var definition := _stand_in(test)
	var odds: Array[WeatherOdds] = []
	for season: String in chances:
		var season_odds := WeatherOdds.new()
		season_odds.season = season
		season_odds.chances.assign(chances[season])
		odds.append(season_odds)
	definition.weather_odds = odds
	definition.clear_weather_id = CLEAR_WEATHER
	WeatherState.roll_again()
	var holder := Node.new()
	test.add_child_autofree(holder)
	holder.tree_exiting.connect(func() -> void:
		restore_definition()
		WeatherState.roll_again())

## Weather of fixture content (`WeatherData`), named after its ids:
## `CLEAR_WEATHER` and each of `ids`.
static func weathers(ids: Array[StringName] = []) -> Array[WeatherData]:
	var result: Array[WeatherData] = []
	var all: Array[StringName] = [CLEAR_WEATHER]
	all.append_array(ids)
	for id: StringName in all:
		var weather := WeatherData.new()
		weather.id = id
		weather.display_name = String(id).trim_prefix("fixture_").capitalize()
		result.append(weather)
	return result

## A copy of the game's definition that is the running one until the test
## ends, for a test to change (`definition(self).location_music_delay = ...`);
## the same copy again while it is.
static func definition(test: GutTest) -> GameDefinition:
	return _stand_in(test)

# A copy of the game's definition that is the running one until the test ends;
# the same copy again while it is.
static func _stand_in(test: GutTest) -> GameDefinition:
	if _running_definition != null:
		return GameDefinition._current
	_running_definition = GameDefinition.current()
	var definition := _running_definition.duplicate() as GameDefinition
	GameDefinition._current = definition
	var holder := Node.new()
	test.add_child_autofree(holder)
	holder.tree_exiting.connect(restore_definition)
	return definition

## Makes `settings` (`ModuleSettings`) the running game's module settings
## until the test ends: what `GameDefinition.get_settings()` returns, and the
## defaults for every kind the list leaves out. Calling `use_calendar()`
## afterwards keeps them.
static func use_settings(test: GutTest, settings: Array) -> void:
	var definition := _stand_in(test)
	var listed: Array[Resource] = []
	listed.assign(settings)
	definition.module_settings = listed

## A vital (`VitalData`) of fixture content, named after its id.
static func vital(id: StringName, maximum := 100, refill_on_sleep := true) -> VitalData:
	var made := VitalData.new()
	made.id = id
	made.display_name = String(id).trim_prefix("fixture_").capitalize()
	made.maximum = maximum
	made.refill_on_sleep = refill_on_sleep
	return made

## Calls `create` while `definition` is the running game's definition
## (`GameDefinition.current()`) and returns what it returns: for a service
## that reads the definition when it is created or enters the tree.
static func with_definition(definition: GameDefinition, create: Callable) -> Variant:
	var running := GameDefinition.current()
	GameDefinition._current = definition
	var result: Variant = create.call()
	GameDefinition._current = running
	return result

## Makes the running game's definition current again before the test ends
## (`use_settings()`, `use_calendar()`): for an `after_each()` that loads a
## service's snapshot the game's settings bound, which the stand-in's would
## cut or pad.
static func restore_definition() -> void:
	if _running_definition != null:
		GameDefinition._current = _running_definition
		_running_definition = null
