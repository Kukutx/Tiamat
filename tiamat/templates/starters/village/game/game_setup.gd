class_name GameSetup
extends GameModule

## The game's own module, installed with the modules it enables
## (`GameModules`): what only this game knows, such as the kinds of content of
## its own (`ContentDB.register_kind()`), the tool actions and buff stats its
## code handles, its new-game steps, and the data a module reads from a slot
## the game fills. Here, the ways to get items that only its world knows: the
## wildflowers of the meadow by the start. See games/farm1/game/game_setup.gd.

func install() -> void:
	ItemSources.register(&"village", find_item_sources)

## The wildflowers the player picks in the meadow, as a way to get them.
static func find_item_sources(_registry: ContentRegistry, sources: ItemSources) -> void:
	sources.add(&"wildflower", TranslationServer.translate("Picked in the meadow by the start"))
