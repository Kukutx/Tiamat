class_name CombatSettings
extends ModuleSettings

## What a game sets for the combat module (`GameDefinition.module_settings`):
## which vitals a fight takes and spends, what a defeat costs, the music of a
## fight, how hard a critical hit lands, how the numbers a hit pops up look
## (`DamageNumbers`) and the rings a
## shot leaves where it ends and a creature where it falls (`BurstRing`), the
## lane a creature winding up a charge lays (`ChargeLane`), when a
## creature's name and health show over it (`CreatureTag`) and the layers of
## the hurtboxes its shots and hazards touch.

## The vital hits take (`PlayerHurtbox`); the player is defeated when it runs
## out (`PlayerDefeat`). Empty: hits hurt nothing.
@export var health_vital_id: StringName
## The vital a swing spends (`MeleeAttack.cost`); empty: swings are free.
@export var attack_vital_id: StringName
## The physics layers of the hurtboxes a shot (`Projectile`) or a hazard the
## module makes itself (`Hazard`, unless its scene says otherwise) touches: by
## default the games' layers 2 and 3, the player's and the creatures'. A game
## whose creatures stand on layers of their own names theirs.
@export_flags_2d_physics var hurtbox_layers := 2 | 4
## How much of their money, in percent, a defeated player loses (`Wallet`).
@export_range(0, 100) var defeat_money_loss_percent := 0
## The music a fight plays over the location's (`FightState`); empty: the
## location's plays on.
@export var fight_music_cue_id: StringName = &""
## How long after the last creature stops hunting the player the fight ends.
@export_range(0.0, 30.0, 0.5) var fight_calm_seconds := 3.0

@export_group("Critical hits")
## How many times as hard a critical hit of the player's lands
## (`WeaponUse.make_critical()`); how often one does is the chance in percent
## of the `WeaponUse.CRITICAL_CHANCE_STAT` stat, none until something raises
## it.
@export_range(1.0, 10.0, 0.05) var critical_scale := 2.0

@export_group("Hit numbers")
## How far over the player's position the health they lost pops up, in
## pixels: over their head, however tall the game draws them.
@export_range(0.0, 200.0, 1.0) var player_number_lift := 22.0
## The color of the health a creature lost, of the health the player lost,
## and of the outline round both.
@export var enemy_number_color := Color(1.0, 0.95, 0.82)
@export var player_number_color := Color(1.0, 0.42, 0.38)
@export var number_outline_color := Color(0.1, 0.06, 0.05)
## The color of a critical hit's number, and how many times as large as the
## others it draws.
@export var critical_number_color := Color(1.0, 0.78, 0.25)
@export_range(1.0, 3.0, 0.05) var critical_number_scale := 1.4
## How thick that outline is, in pixels of the world: thicker for a larger
## font, 0 for none.
@export_range(0, 16, 1) var number_outline_size := 3
## Their font size, in pixels of the world, raised where it would draw too
## small to read on a phone (`ReadableText`).
@export_range(4, 48, 1) var number_font_size := 10
## How far a number rises as it shows, in pixels of the world (none with
## reduced motion), and how long it shows, in seconds: it fades over the last
## two fifths.
@export_range(0.0, 100.0, 0.5) var number_rise := 10.0
@export_range(0.1, 5.0, 0.05) var number_seconds := 0.7

@export_group("Shot bursts")
## How long the ring a shot leaves where it ends shows, fading, in seconds
## (0: none), and how much larger than the shot it grows (not at all with
## reduced motion).
@export_range(0.0, 1.0, 0.01) var shot_burst_seconds := 0.18
@export_range(1.0, 4.0, 0.05) var shot_burst_scale := 2.2

@export_group("Defeat bursts")
## How long the ring a creature leaves where it falls shows, fading, in
## seconds (0: none), and how much larger than the creature it grows (not at
## all with reduced motion): it marks the fall of one drawn as a shape too,
## which is gone at once.
@export_range(0.0, 2.0, 0.01) var defeat_burst_seconds := 0.35
@export_range(1.0, 4.0, 0.05) var defeat_burst_scale := 1.8

@export_group("Charge lanes")
## The colour of the lane a creature winding up a charge lays on the ground
## toward the player (`ChargeLane`), faint so the ground shows through;
## clear for none.
@export var charge_lane_color := Color(1.0, 0.36, 0.2, 0.22)

@export_group("Name tags")
## Whether a creature's name and health show over it only while it hunts the
## player (`HostileCreature.is_hunting()`: chasing them, winding up, charging
## or stunned by their hit), so a crowd standing by shows none; off, each
## creature standing shows its own.
@export var tags_while_hunting := false
## How fast a tag rises out of the way of another it would cover, and comes
## back down, in pixels of the world a second (`CreatureTag`); 0: at once, as
## with reduced motion.
@export_range(0.0, 1000.0, 1.0) var tag_glide_speed := 120.0
## How far above its own place a tag may rise to stand clear of those in front
## of it, in pixels of the world (`CreatureTag`): one that would rise further
## hides until there is room, so a crowd shows the tags of those in front
## rather than a tower of them; 0: none rises, and each that would cover
## another hides.
@export_range(0.0, 1000.0, 1.0) var tag_most_rise := 32.0

## The running game's combat settings.
static func current() -> CombatSettings:
	return GameDefinition.current().get_settings(CombatSettings) as CombatSettings

func find_problems(registry: ContentRegistry) -> PackedStringArray:
	var problems := VitalData.find_reference_problems(registry, "health vital", health_vital_id)
	problems.append_array(VitalData.find_reference_problems(registry, "attack vital", attack_vital_id))
	if defeat_money_loss_percent < 0 or defeat_money_loss_percent > 100:
		problems.append("defeat money loss %d is not a percentage" % defeat_money_loss_percent)
	problems.append_array(AudioCueData.find_reference_problems(registry, "the fight music", fight_music_cue_id, AudioCueData.CueType.MUSIC))
	if fight_calm_seconds < 0.0:
		problems.append("a fight calms down in negative time")
	if number_seconds <= 0.0:
		problems.append("hit numbers show for no time")
	return problems
