class_name EnemyData
extends ContentEntry

## A kind of creature that fights the player in real time (`HostileCreature`,
## which a scene places with its id): how it looks and moves, how hard it
## hits and how it is hurt, what it lays on the player, the side it is on, and
## what it drops, breaks into and is worth once defeated. An `EliteData` form
## makes one stronger.

const KIND := &"enemy"

## What it is doing, for the frames of its sheet that play: standing, moving
## or falling.
enum Pose {
	IDLE,
	MOVE,
	DEATH,
}

## The name the player reads (the bestiary, where an item comes from).
@export var display_name: String = "Enemy"
## Its sprite sheet, cells of `frame_size` in rows (`SheetAnimator`); empty or
## missing, it is drawn as a shape of its `fallback_color`.
@export var sprite_path: String
## Multiplies the colours of the `sprite_path` art: one sheet in another
## palette serves another enemy (a cave slime from a green slime's sheet).
@export var sprite_tint := Color.WHITE
## The colour of the shape an enemy is drawn as while it has no `sprite_path`
## art, and of the ring it leaves where it falls (`BurstRing`).
@export var fallback_color := Color(0.35, 0.75, 0.38)
## The size of a cell of its sheet, in pixels.
@export var frame_size := Vector2i(32, 32)
## How fast its frames play.
@export_range(1, 60, 1) var animation_fps := 12
## The first and last frames, counted from 0 along the rows of its sheet, it
## plays standing, moving and once when defeated (that long it lies there).
@export_range(0, 999, 1) var idle_from := 0
@export_range(0, 999, 1) var idle_to := 0
@export_range(0, 999, 1) var move_from := 0
@export_range(0, 999, 1) var move_to := 0
@export_range(0, 999, 1) var death_from := 0
@export_range(0, 999, 1) var death_to := 0
## Its health, before the player's foe strength scales it.
@export_range(1, 999, 1) var max_health := 30
## How fast it moves, in pixels a second.
@export_range(1.0, 300.0, 1.0) var move_speed := 36.0
## How far apart it keeps from the other creatures, though their bodies pass
## through each other (`CreatureCrowd`), in their bodies' sizes: 1 turns it
## aside from one its body would overlap and steps it aside from one it stands
## on, so a pack round the player spreads round them and a brood fans out; 0
## walks through and over them, as a swarm does.
@export_range(0.0, 3.0, 0.05) var spacing := 1.0
## How near the player must come, where it sees them (`sight_mask`), for it
## to chase them; farther, it gives up, unless they hurt it
## (`provoked_seconds`).
@export_range(8.0, 400.0, 1.0) var chase_radius := 110.0
## The layers of the bodies it cannot see through: the games' walls (layer
## 1). Within its `chase_radius` it notices the player only where none of them
## stands between them, and chasing them it keeps on round a corner for its
## `lose_sight_seconds`. None: it senses the player through anything.
@export_flags_2d_physics var sight_mask := 1
## How long it keeps after the player it lost sight of within its
## `chase_radius`, in seconds, making for where it saw them last; then it
## gives up.
@export_range(0.0, 10.0, 0.1, "suffix:s") var lose_sight_seconds := 1.5
## How long after the player's side hurts it that it goes after the player
## however far they are, in seconds: shot from beyond its `chase_radius`, it
## does not stand there and take it. 0 leaves them be past its `chase_radius`.
@export_range(0.0, 30.0, 0.5, "suffix:s") var provoked_seconds := 5.0
## How far its cry carries when the player's side hurts it, in pixels: the
## creatures of its side within it (`faction_id`) go after the player too,
## each for its own `provoked_seconds` (a patrol of skeletons); 0 fights alone.
@export_range(0.0, 400.0, 1.0) var call_radius := 0.0
## How far from where it was placed it strolls while the player is not near,
## in pixels (`CreatureRoam`); back from a chase, it strolls home. 0 stands
## where it is (a guardian at its post).
@export_range(0.0, 400.0, 1.0) var wander_radius := 0.0
## How fast it strolls, in its `move_speed`: a lumbering guard slow, a
## skittish critter near its full speed.
@export_range(0.05, 1.0, 0.05) var roam_pace := 0.4
## The shortest and longest it rests between strolls, drawn anew each time:
## 0 and 0 never stops moving (a restless wisp).
@export_range(0.0, 30.0, 0.1, "suffix:s") var rest_from := 1.0
@export_range(0.0, 30.0, 0.1, "suffix:s") var rest_to := 3.0
## How near the player must be for it to strike, or to shoot (`shot_speed`);
## pushing against the player, it strikes them however short this is.
@export_range(4.0, 320.0, 1.0) var attack_range := 16.0
## The damage of each strike or shot.
@export_range(0, 999, 1) var contact_damage := 8
## How long it waits after a strike or a shot before the next.
@export_range(0.1, 10.0, 0.1, "suffix:s") var attack_cooldown := 1.2
## How long it winds up a strike once the player is in reach, standing still
## and glowing (`HostileCreature.windup_color`), so the player sees it coming:
## a step out of reach or a hit that stuns it (`stun_seconds`) before it
## lands spares them.
## 0 strikes at once (a slime that hurts at a touch).
@export_range(0.0, 2.0, 0.05) var windup_seconds := 0.0
## With a speed, it strikes by charging (`CreatureCharge`): winding up, it
## eyes where the player stands, then rushes there at this speed, in pixels a
## second, and on past it, striking the player it runs into; whatever else it
## runs into stops it, and a step or a roll aside dodges it (a warden's
## charge). It winds up once the player is within its `attack_range`. 0
## strikes where it stands.
@export_range(0.0, 600.0, 1.0) var charge_speed := 0.0
## How far a charge runs from where it set off, in its `attack_range`: past
## where the player stood, so one who stays put is still struck.
@export_range(1.0, 4.0, 0.05) var charge_reach := 1.5
## With a speed, it strikes from afar: it throws a shot (`Projectile`) that
## flies this fast, in pixels a second, at where the player stands, for its
## `contact_damage`, and fades past its `shot_reach`; a wall stops it and a
## step aside dodges it. It backs away from a player who comes nearer than
## its `keep_away`. 0 strikes in reach.
@export_range(0.0, 600.0, 1.0) var shot_speed := 0.0
## How far its shots fly before they fade, in its `attack_range`: past half
## again its reach, a player who steps back as it shoots is still hit.
@export_range(1.0, 4.0, 0.05) var shot_reach := 1.5
## How many shots it throws at once, in a fan as wide as its `shot_spread`
## around the way to the player: a step aside that dodges one shot meets the
## next. Each hurts for its `contact_damage`, but a hit leaves the player a
## moment in which nothing else hurts them, so a fan hurts once. 1 throws one.
@export_range(1, 9, 1) var shot_count := 1
## How wide its fan of shots spreads, in degrees from the first shot to the
## last, evenly between.
@export_range(0.0, 180.0, 1.0, "suffix:°") var shot_spread := 0.0
## How near one that shoots lets the player come before it backs away, in its
## `attack_range`; 0 stands its ground (a turret), 0.85 keeps to the edge of
## its reach. It walks closer only from past this and
## `HostileCreature.KEEP_AWAY_BAND` more, which must lie within its reach.
@export_range(0.0, 0.85, 0.05) var keep_away := 0.4
## The colour its shots glow in.
@export var shot_color := Color(1.0, 0.62, 0.25)
## How large its shots are, in pixels of radius, drawn and touching: a boss's
## orb is larger and harder to step aside from.
@export_range(1.0, 24.0, 0.5) var shot_radius := 3.5
## How long a streak its shots draw behind them, in pixels, so the player
## sees which way one flies (`Projectile.trail`): an arrow's shaft, a
## fireball's tail; 0 a ball alone.
@export_range(0.0, 64.0, 1.0) var shot_trail := 0.0
## A scene of the game's own that draws its shots instead of a ball and
## streak (a bone arrow's sprite), its root a `Node2D` turned the way a shot
## flies (`Projectile.show_look()`); empty, the ball.
@export_file("*.tscn", "*.scn") var shot_scene_path: String
## What its strikes and shots lay on the player they hurt besides
## (`AfflictionData`): an ember wisp's embers burn; empty, nothing.
@export var affliction_id: StringName
## The afflictions that never take hold of it (`Hurtbox.immune_to`): an ember
## wisp does not burn.
@export var immune_to: Array[StringName] = []
## The side it fights on (`FactionData`): it hurts and is hurt by the others.
@export var faction_id: StringName = FactionData.MONSTERS
## How hard its strike pushes the player, in pixels a second.
@export_range(0.0, 600.0, 1.0) var knockback := 90.0
## How far a hit pushes it: 0 for not at all, 1 for the hit's full push.
@export_range(0.0, 4.0, 0.05) var knockback_scale := 1.0
## How long a hit stops it, from that hit: it stands, and a strike it winds
## up is undone (`windup_seconds`). 0 shrugs hits off and presses on, mid
## strike too (a guardian a sword does not stagger).
@export_range(0.0, 2.0, 0.05, "suffix:s") var stun_seconds := 0.2
## The box it stands in and is hit in, in pixels.
@export var collision_size := Vector2(16, 12)
## Where its sprite is drawn from where it stands, in pixels.
@export var visual_offset := Vector2(0, -5)
## How large its sprite is drawn.
@export_range(0.1, 4.0, 0.05) var visual_scale := 1.0
## The item (`ItemData`) it drops when defeated; empty, none.
@export var drop_item_id: StringName
## How many of it it drops, before the player's loot stat and an elite's
## extra.
@export_range(0, 99, 1) var drop_quantity := 1
## The kind it breaks into where it falls (`CreatureBrood`), as many as its
## `split_count`, which go after the player at once and do not come back once
## defeated: a slime king's brood. Empty: none.
@export var split_into_id: StringName
@export_range(1, 8, 1) var split_count := 2
## The kind it calls to its side while it chases the player
## (`CreatureSummons`): after each `summon_every` seconds of the chase,
## `summon_count` of it round it, never more than `summon_most` of those it
## called standing at once. They go after the player at once, are not saved,
## drop nothing and are worth no experience. Empty: none.
@export var summon_id: StringName
@export_range(1.0, 60.0, 0.5, "suffix:s") var summon_every := 8.0
@export_range(1, 8, 1) var summon_count := 2
@export_range(1, 16, 1) var summon_most := 4
## The share of its full health at or below which it rages until it falls
## (`CreatureRage`): it moves `enrage_speed_scale` as fast, strikes again
## after `enrage_cooldown_scale` of its `attack_cooldown` and is drawn in its
## `enrage_tint`; as a hit sets it raging a ring bursts from it and
## `CombatEvents.enemy_enraged` lets the game roar. A boss's last stand; 0
## never rages.
@export_range(0.0, 0.9, 0.05) var enrage_below := 0.0
@export_range(1.0, 3.0, 0.05) var enrage_speed_scale := 1.3
@export_range(0.2, 1.0, 0.05) var enrage_cooldown_scale := 0.6
@export var enrage_tint := Color(1.0, 0.6, 0.55)
## The share of its full health at or below which it runs from the player
## it would go after, striking no more till it is cornered, until it falls or
## comes back whole (`CreatureFlight`): a timid beast that bolts once hurt. A
## kind that also rages there rages instead; 0 never flees.
@export_range(0.0, 0.9, 0.05) var flee_below := 0.0
## Whether it is a boss: while it hunts the player, the HUD shows its name and
## the health it has left as a bar (`BossLine`).
@export var boss := false
## How many days after its defeat it comes back.
@export_range(1, 28, 1) var respawn_days := 1
## Combat experience a defeat is worth, which `CombatEvents.enemy_defeated`
## passes on for the game to award (0: none).
@export_range(0, 9999, 1) var combat_xp := 20

## The enemy with `entry_id` in the running game's content, or null.
static func find(entry_id: StringName) -> EnemyData:
	return ContentRegistry.active.get_entry(KIND, entry_id) as EnemyData

## The running game's enemies, sorted by id.
static func find_all() -> Array[EnemyData]:
	var result: Array[EnemyData] = []
	result.assign(ContentRegistry.active.get_entries(KIND))
	return result

## The ways its shots fly at once, each turned from the way to the player by
## so many radians: its `shot_count` evenly across its `shot_spread`.
func shot_turns() -> PackedFloat32Array:
	var turns := PackedFloat32Array()
	for index in shot_count:
		turns.append(deg_to_rad(shot_spread) * (float(index) / (shot_count - 1) - 0.5) if shot_count > 1 else 0.0)
	return turns

## The first and last frames of its sheet it plays in `pose`.
func frames_of(pose: Pose) -> Vector2i:
	match pose:
		Pose.MOVE:
			return Vector2i(move_from, move_to)
		Pose.DEATH:
			return Vector2i(death_from, death_to)
		_:
			return Vector2i(idle_from, idle_to)

func has_valid_animation_ranges() -> bool:
	return idle_from <= idle_to and move_from <= move_to and death_from <= death_to

func find_problems(registry: ContentRegistry) -> PackedStringArray:
	var problems := PackedStringArray()
	if not has_valid_animation_ranges():
		problems.append("has invalid animation ranges")
	if keep_away + HostileCreature.KEEP_AWAY_BAND > 1.0:
		problems.append("keeps so far away that it stands out of its reach (keep_away %s)" % keep_away)
	if not shot_scene_path.is_empty():
		if not ResourceLoader.exists(shot_scene_path):
			problems.append("references missing shot scene '%s'" % shot_scene_path)
		elif not Projectile.can_look(load(shot_scene_path) as PackedScene):
			problems.append("shot scene '%s' has no Node2D root" % shot_scene_path)
	if charge_speed > 0.0 and shot_speed > 0.0:
		problems.append("both charges and shoots")
	if shot_count > 1 and is_zero_approx(shot_spread):
		problems.append("throws %d shots along one line (shot_spread 0)" % shot_count)
	if rest_from > rest_to:
		problems.append("rests at least %s seconds but at most %s" % [rest_from, rest_to])
	if drop_item_id != &"" and not registry.has_entry(ItemData.KIND, drop_item_id):
		problems.append("references unknown drop '%s'" % drop_item_id)
	if affliction_id != &"" and not registry.has_entry(AfflictionData.KIND, affliction_id):
		problems.append("lays unknown affliction '%s'" % affliction_id)
	for immune: StringName in immune_to:
		if not registry.has_entry(AfflictionData.KIND, immune):
			problems.append("is immune to unknown affliction '%s'" % immune)
	if split_into_id != &"":
		if not registry.has_entry(KIND, split_into_id):
			problems.append("breaks into unknown enemy '%s'" % split_into_id)
		elif _breaks_into_itself(registry):
			problems.append("breaks into '%s', whose brood in the end is of its kind again, without end" % split_into_id)
	if summon_id != &"":
		var summoned := registry.get_entry(KIND, summon_id) as EnemyData
		if summoned == null:
			problems.append("summons unknown enemy '%s'" % summon_id)
		elif summoned.summon_id != &"":
			problems.append("summons '%s', which summons in turn" % summon_id)
		elif _calls_back_its_own(registry):
			problems.append("summons '%s', whose kind in the end calls or hatches its own again, without end" % summon_id)
	if faction_id == &"":
		problems.append("has no faction")
	elif not FactionData.are_hostile(faction_id, FactionData.PLAYER):
		problems.append("fights on the player's side")
	return problems

# Whether its brood, or theirs in turn, is of a kind met before on the way:
# one whose fall would hatch creatures without end.
func _breaks_into_itself(registry: ContentRegistry) -> bool:
	var seen := {id: true}
	var next := split_into_id
	while next != &"":
		if seen.has(next):
			return true
		seen[next] = true
		var kind := registry.get_entry(KIND, next) as EnemyData
		next = kind.split_into_id if kind != null else &""
	return false

# Whether the kinds it summons or breaks into, or theirs in turn, come back
# to its own kind: a fight that would grow without end, whatever each limit.
func _calls_back_its_own(registry: ContentRegistry) -> bool:
	var seen := {}
	var ahead: Array[StringName] = [summon_id, split_into_id]
	while not ahead.is_empty():
		var next: StringName = ahead.pop_back()
		if next == id:
			return true
		if next == &"" or seen.has(next):
			continue
		seen[next] = true
		var kind := registry.get_entry(KIND, next) as EnemyData
		if kind != null:
			ahead.append_array([kind.summon_id, kind.split_into_id])
	return false
