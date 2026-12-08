class_name CardsEventBus
extends Node

## What happened in the cards module, for higher modules and the game to react
## to (quests, achievements, sounds). Only the cards module emits these. An
## argument named `<kind>_id` (or ending in `_<kind>_id`) is the id of an
## entry of that kind of content (`GameEvent`).

## A card duel of `card_duel_id` ended: won, or lost or given up.
signal duel_ended(card_duel_id: StringName, won: bool)
## The player felled a foe of kind `duel_foe_id` in a card duel.
signal foe_defeated(duel_foe_id: StringName)
