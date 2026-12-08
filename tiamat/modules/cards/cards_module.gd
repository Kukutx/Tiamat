class_name CardsModule
extends GameModule

## Wires the cards module into the core (see `GameModule`): card duels, the
## cards the player and their foes play in them (`CardData`), the foes
## (`DuelFoeData`) and the duels (`CardDuelData`), and the player's choice of
## how strong the foes are (`CardDuelGame.FOE_STRENGTH_OPTION`).

const OPTIONS: Array[String] = [
	"res://tiamat/modules/cards/options/foe_strength.tres",
]

func install() -> void:
	ContentDB.register_kind(CardData.KIND, CardData)
	ContentDB.register_kind(DuelFoeData.KIND, DuelFoeData)
	ContentDB.register_kind(CardDuelData.KIND, CardDuelData)

func get_options() -> Array[GameOption]:
	var options: Array[GameOption] = []
	for path: String in OPTIONS:
		options.append(load(path) as GameOption)
	return options
