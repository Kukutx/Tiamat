class_name CardDuelText
extends RefCounted

## The words a view of a card duel (`CardDuel`) shows, translated: what a card
## does ("Deal 2 x3, Block 5"), what a foe shows it will do next, how a
## fighter stands ("18/24, Block 6, Burning 2") and what a play or a move
## did ("Raider takes 6."). `CardDuelGame` shows them; another view of a duel
## can as well.

## What `card` does, its effects in the order it does them, joined as a list:
## "Deal 6", "Deal 2 x3", "Deal 4 to all", "Block 5", "Heal 4", "Draw 2",
## "Energy +1", the affliction it lays, and "Once" when it leaves the duel.
func describe_card(card: CardData) -> String:
	var parts := PackedStringArray()
	if card.damage > 0:
		var deal := tr("Deal %d") % card.damage if card.hits == 1 else tr("Deal %d x%d") % [card.damage, card.hits]
		parts.append(tr("%s to all") % deal if card.aim == CardData.Aim.ALL_FOES else deal)
	if card.block > 0:
		parts.append(tr("Block %d") % card.block)
	if card.heal > 0:
		parts.append(tr("Heal %d") % card.heal)
	if card.draw > 0:
		parts.append(tr("Draw %d") % card.draw)
	if card.energy > 0:
		parts.append(tr("Energy +%d") % card.energy)
	var affliction := AfflictionData.find(card.affliction_id) if not card.affliction_id.is_empty() else null
	if affliction != null:
		parts.append(tr(affliction.display_name))
	if card.single_use:
		parts.append(tr("Once"))
	return GameText.list(parts)

## The line of a card in the hand: its cost, its name and what it does.
func describe_hand_card(card: CardData) -> String:
	return tr("%d: %s (%s)") % [card.cost, tr(card.display_name), describe_card(card)]

## Whom `fighter` is: the foe's name, or "You".
func name_of(fighter: DuelFighter) -> String:
	return tr("You") if fighter.is_player() else tr(fighter.data.display_name)

## How `fighter` stands: its health of its most, its block when it has any,
## and each affliction on it with the turns it has left.
func describe_fighter(fighter: DuelFighter) -> String:
	var parts := PackedStringArray(["%d/%d" % [fighter.health, fighter.max_health]])
	if fighter.block > 0:
		parts.append(tr("Block %d") % fighter.block)
	for affliction_id: StringName in fighter.afflictions:
		var affliction := AfflictionData.find(affliction_id)
		if affliction != null:
			parts.append("%s %d" % [tr(affliction.display_name), fighter.afflictions[affliction_id]])
	return GameText.list(parts)

## What a foe shows it will do on its next turn: its intent's name and what it
## does, or nothing once it is down.
func describe_intent(foe: DuelFighter) -> String:
	if foe.is_down() or foe.intent == null:
		return ""
	return tr("Next: %s (%s)") % [tr(foe.intent.display_name), describe_card(foe.intent)]

## What a card played or a foe's move did, from its hits (`CardDuel.card_played`,
## `CardDuel.foe_moved`): "Raider takes 6.", "You block 4 and take 2.",
## "Raider is defeated.", "You block 5.", "You heal 4."
func describe_hits(hits: Array[Dictionary]) -> String:
	var lines := PackedStringArray()
	for hit: Dictionary in hits:
		var fighter: DuelFighter = hit["fighter"]
		var you := fighter.is_player()
		var who := name_of(fighter)
		if hit.has("taken"):
			var taken: int = hit["taken"]
			var blocked: int = hit["blocked"]
			if blocked > 0:
				lines.append(tr("You block %d and take %d.") % [blocked, taken] if you else tr("%s blocks %d and takes %d.") % [who, blocked, taken])
			else:
				lines.append(tr("You take %d.") % taken if you else tr("%s takes %d.") % [who, taken])
			if hit.has("affliction"):
				var affliction := tr((hit["affliction"] as AfflictionData).display_name)
				lines.append(tr("You suffer %s.") % affliction if you else tr("%s suffers %s.") % [who, affliction])
			if hit.get("defeated", false):
				lines.append(tr("You are defeated.") if you else tr("%s is defeated.") % who)
			continue
		var block := int(hit.get("block", 0))
		if block > 0:
			lines.append(tr("You block %d.") % block if you else tr("%s blocks %d.") % [who, block])
		var healed := int(hit.get("healed", 0))
		if healed > 0:
			lines.append(tr("You heal %d.") % healed if you else tr("%s heals %d.") % [who, healed])
	return " ".join(lines)
