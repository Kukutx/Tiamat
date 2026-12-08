extends RefCounted

## Fixture content for the cards module's tests: a strike, a guard, a cleave
## that hits every foe, a flurry of three small hits, a focus that draws two
## once, a surge of energy, a mend, an ember that burns, the burn, the moves
## of the foes (a bite, a brace, a double bite), a wolf, a brute, a salamander
## the burn never takes, and a duel of a wolf.
##
##     const CardsFixture := preload("res://tiamat/modules/cards/test/cards_fixture.gd")

static func card(id: StringName, cost: int, damage := 0, block := 0, aim := CardData.Aim.FOE) -> CardData:
	var entry := CardData.new()
	entry.id = id
	entry.display_name = String(id).capitalize()
	entry.cost = cost
	entry.damage = damage
	entry.block = block
	entry.aim = aim
	return entry

## The burn: 2 health at the start of each of three turns.
static func burn() -> AfflictionData:
	var entry := AfflictionData.new()
	entry.id = &"fixture_burn"
	entry.display_name = "Fixture Burn"
	entry.seconds = 3.0
	entry.tick_seconds = 1.0
	entry.tick_damage = 2
	return entry

static func foe(id: StringName, health: int, move_ids: Array[StringName]) -> DuelFoeData:
	var entry := DuelFoeData.new()
	entry.id = id
	entry.display_name = String(id).capitalize()
	entry.max_health = health
	entry.move_ids = move_ids
	return entry

## A duel of `foe_ids`, the player at 30 health with 3 energy and a hand of 5,
## playing `deck`.
static func duel(id: StringName, deck: Array[StringName], foe_ids: Array[StringName]) -> CardDuelData:
	var entry := CardDuelData.new()
	entry.id = id
	entry.display_name = String(id).capitalize()
	entry.deck = deck
	entry.foe_ids = foe_ids
	entry.player_health = 30
	entry.energy = 3
	entry.hand_size = 5
	return entry

## The fixture's cards, foes and duel: a strike of 6 and a guard of 5 for 1
## energy, a cleave of 4 at every foe for 1, a flurry of three hits of 2 for 1,
## a focus that draws 2 for nothing and leaves the duel, a surge of 2 energy
## for nothing, a mend of 4 for 1 and an ember of 3 that burns for 1; a wolf
## of 12 that bites for 5 and then braces for 6, a brute of 30 that bites
## twice for 3 and then once for 5, and a salamander of 10 that only bites
## and never burns; the wolf's duel, of five strikes and five guards.
static func entries() -> Array:
	var cleave := card(&"fixture_cleave", 1, 4, 0, CardData.Aim.ALL_FOES)
	var flurry := card(&"fixture_flurry", 1, 2)
	flurry.hits = 3
	var focus := card(&"fixture_focus", 0, 0, 0, CardData.Aim.SELF)
	focus.draw = 2
	focus.single_use = true
	var surge := card(&"fixture_surge", 0, 0, 0, CardData.Aim.SELF)
	surge.energy = 2
	var mend := card(&"fixture_mend", 1, 0, 0, CardData.Aim.SELF)
	mend.heal = 4
	var ember := card(&"fixture_ember", 1, 3)
	ember.affliction_id = &"fixture_burn"
	var double_bite := card(&"fixture_double_bite", 0, 3)
	double_bite.hits = 2
	var salamander := foe(&"fixture_salamander", 10, [&"fixture_bite"])
	salamander.immune_to.assign([&"fixture_burn"])
	var strikes: Array[StringName] = []
	for _index: int in 5:
		strikes.append(&"fixture_strike")
		strikes.append(&"fixture_guard")
	return [
		card(&"fixture_strike", 1, 6),
		card(&"fixture_guard", 1, 0, 5, CardData.Aim.SELF),
		cleave, flurry, focus, surge, mend, ember, burn(),
		card(&"fixture_bite", 0, 5),
		card(&"fixture_brace", 0, 0, 6, CardData.Aim.SELF),
		double_bite,
		foe(&"fixture_wolf", 12, [&"fixture_bite", &"fixture_brace"]),
		foe(&"fixture_brute", 30, [&"fixture_double_bite", &"fixture_bite"]),
		salamander,
		duel(&"fixture_wolf_duel", strikes, [&"fixture_wolf"]),
	]

## A stream for a duel's shuffles, the same for the same `key`.
static func stream(key := "fixture_duel") -> GameRandomStream:
	return GameRandomStream.new(key.sha256_buffer())
