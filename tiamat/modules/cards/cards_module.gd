class_name CardsModule
extends GameModule

## Wires the cards module into the core (see `GameModule`): card duels, the
## cards the player and their foes play in them (`CardData`), the foes
## (`DuelFoeData`) and the duels (`CardDuelData`).

func install() -> void:
	ContentDB.register_kind(CardData.KIND, CardData)
	ContentDB.register_kind(DuelFoeData.KIND, DuelFoeData)
	ContentDB.register_kind(CardDuelData.KIND, CardDuelData)
