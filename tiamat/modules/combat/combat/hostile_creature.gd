class_name HostileCreature
extends CharacterBody2D

## A creature that attacks the player (`EnemyData`): it waits, strolling within
## its `wander_radius` of where it was placed (`CreatureRoam`), chases the
## player it sees within its `chase_radius` (`EnemyData.sight_mask`), or however far for its `provoked_seconds`
## after the player's side hurt it (`provoke()`, and so do the creatures of its
## side within its `call_radius`, `CreaturePursuit`), and strikes their hurtbox (`Hurtbox`) within
## its `attack_range`, or once its body touches theirs (`CreatureStrike`), every
## `attack_cooldown`, for its `contact_damage`, pushing them back, or with a
## `shot_speed` shoots at them from there (`Projectile`) and backs away from
## them nearer than its `keep_away`, or with a `charge_speed` rushes at them
## (`CreatureCharge`). One with a `windup_seconds` first stands
## and glows that long, and strikes only if the player is still in reach. Its
## own hurtbox takes the player's hits: each flashes it, pushes it back and
## stuns it for its kind's `EnemyData.stun_seconds` from that hit. Its strikes and shots lay its
## kind's affliction on the player (`EnemyData.affliction_id`) or its elite
## form's, and an affliction on it takes its health on its ticks, with no stun,
## unless its kind is immune to it (`EnemyData.immune_to`). At 0 health it is
## defeated, drops its loot (`CreatureLoot`), breaks into its kind's brood
## (`CreatureBrood`) and comes back after `respawn_days`. Hurt to its kind's
## `EnemyData.enrage_below` it rages, faster and fiercer (`CreatureRage`). A
## `StateMachine` runs it (idle, chase, windup, charge, hurt, defeated), and
## with a `persistent_id` its state saves with the world (`CreatureSave`).
## Chasing the player, winding up, charging or stunned, it hunts them, which makes a fight (`FightState`) and shows
## its `AlertMark` when it begins. It has the health of its kind times the
## player's foe strength (`STRENGTH_OPTION`, which `CombatModule` declares). An
## `elite` form makes it stronger, larger and tinted, and worth more.

## How near it walks up to the player, in its `attack_range`. One that shoots
## stops `KEEP_AWAY_BAND` past its `EnemyData.keep_away` if that is farther,
## so it stands in a band and does not dither on the line it backs off from.
const CLOSE_IN := 0.65
const KEEP_AWAY_BAND := 0.15
## How near where it last saw the player it stops to look for them, in pixels.
const ARRIVED := 2.0

## The player's option of how strong the creatures are: each choice gives
## them its number's share of their kinds' health (`GameOption.choice_scales`);
## one with none gives them all of it.
const STRENGTH_OPTION := &"foe_strength"
## The group every creature is in (its scene's).
const GROUP := &"enemy"
const STATE_IDLE := &"idle"
const STATE_CHASE := &"chase"
const STATE_HURT := &"hurt"
const STATE_WINDUP := &"windup"
const STATE_CHARGE := &"charge"
const STATE_DEFEATED := &"defeated"

@export var data: EnemyData
@export var persistent_id: StringName
## The stronger form it takes (`EliteData`), set before it enters the tree;
## null: its kind as it is.
@export var elite: EliteData
## How it glows while it winds up a strike (`EnemyData.windup_seconds`): a
## warm brightening that shows on art of any colour.
@export var windup_color := Color(2.2, 1.9, 1.5)

@onready var visual: Sprite2D = $Visual
@onready var fallback: Polygon2D = $Fallback
@onready var body_shape: CollisionShape2D = $CollisionShape2D
@onready var health_label: Label = $HealthLabel
@onready var hurtbox: Hurtbox = $Hurtbox
# Its sheet's frames on `visual`, or `fallback` while its kind has no art.
@onready var _look := SheetLook.new(visual, fallback)

var health := Health.new()
var is_defeated := false
var defeated_day := 0
## One of another's brood (`CreatureBrood`): once defeated it does not come
## back.
var is_brood := false
## Whether its defeat drops its loot and is worth its experience: not for one
## another called to its side (`CreatureSummons`).
var spoils := true
## What it dropped that the player's bag could not hold, waiting where it
## fell.
var drop := OverflowDrop.new()
## Its fury as the fight turns against it (`CreatureRage`).
var rage := CreatureRage.new(self)
## The name and health it shows over it (`CreatureTag`).
var tag := CreatureTag.new(self)

var _hurt_left := 0.0
var _windup_left := 0.0
var _death_time_left := 0.0
# When it goes after the player (`chase_radius`, `provoked_seconds`).
var _pursuit := CreaturePursuit.new(self)
var _player: Node2D
var _machine := StateMachine.new()
# Its blows and shots, and the cooldown between them.
var _strikes := CreatureStrike.new(self)
# Its rush at the player, for a kind that charges.
var _charge := CreatureCharge.new(self, _strikes)
var _summons := CreatureSummons.new(self)
# How it keeps out of the other creatures' way.
var _crowd := CreatureCrowd.new(self)
var _loot := CreatureLoot.new(self)
# Its state in the world's, with a `persistent_id`.
var _save := CreatureSave.new(self)
# Where it strolls while idle; made on its first physics frame, so around where
# it was placed, chase or not.
var _roam: CreatureRoam
# Its scene's body layers and mask, which a fall clears (`_set_solid()`).
var _layers := Vector2i.ZERO

func _ready() -> void:
	_layers = Vector2i(collision_layer, collision_mask)
	_machine.add_state(STATE_IDLE, _idle) \
		.add_state(STATE_CHASE, _chase) \
		.add_state(STATE_HURT, _hurt, _stop) \
		.add_state(STATE_WINDUP, _windup, _start_windup, _end_windup) \
		.add_state(STATE_CHARGE, _charging, _begin_charge, _stop) \
		.add_state(STATE_DEFEATED, _rest, _stop)
	_machine.state_changed.connect(_on_state_changed)
	_load_state()
	_apply_data()
	hurtbox.hurt.connect(_on_hurt)
	hurtbox.ailed.connect(_on_ailed)
	drop.changed.connect(_save.persist)
	WorldClock.day_changed.connect(_on_day_changed)
	GameSettings.locale_changed.connect(tag.refresh.unbind(1))
	if is_defeated:
		_set_defeated_visual()
		# Nothing of a defeated creature moves until it comes back.
		set_physics_process(false)
		_machine.start(STATE_DEFEATED)
	else:
		# Loading may have set it up as defeated before it came back.
		_set_alive_visual()
		set_physics_process(true)
		_machine.start(STATE_IDLE)
	tag.refresh()
	_loot.show.call_deferred()

func _exit_tree() -> void:
	FightState.set_hunting(self, false)

func _physics_process(delta: float) -> void:
	_advance_animation(delta)
	tag.advance(delta)
	if data == null:
		return
	_strikes.advance(delta)
	_pursuit.advance(delta, _find_player())
	if _roam == null and data.wander_radius > 0.0:
		_roam = CreatureRoam.new(global_position, data.wander_radius, GameRandom.stream("roam:%s" % get_path()), data.rest_from, data.rest_to)
	_machine.update(delta)

func _on_state_changed(_from: StringName, _to: StringName) -> void:
	FightState.set_hunting(self, is_hunting())
	tag.refresh()

## Whether it hunts the player (`FightState`): chasing them, winding up a
## strike, charging or stunned by their hit.
func is_hunting() -> bool:
	return get_state() in [STATE_CHASE, STATE_WINDUP, STATE_CHARGE, STATE_HURT]

## Where it strolls around (`EnemyData.wander_radius`): where it first stood.
func get_home() -> Vector2:
	return _roam.home if _roam != null else global_position

## The state its `StateMachine` is in: `STATE_IDLE`, `STATE_CHASE`,
## `STATE_WINDUP`, `STATE_CHARGE`, `STATE_HURT` or `STATE_DEFEATED`.
func get_state() -> StringName:
	return _machine.get_state()

func _idle(delta: float) -> void:
	var player := _find_player()
	if _pursuit.goes_after(player):
		_machine.change(STATE_CHASE)
		return
	var way := _roam.step(global_position, delta, _speed() * data.roam_pace) if _roam != null else Vector2.ZERO
	if way.is_zero_approx():
		velocity = Vector2.ZERO
		_set_animation(EnemyData.Pose.IDLE)
	else:
		_walk(way, way, data.roam_pace)

func _chase(delta: float) -> void:
	var player := _find_player()
	if not _pursuit.goes_after(player):
		_machine.change(STATE_IDLE)
		return
	_summons.advance(delta)
	var offset := player.global_position - global_position
	var distance := offset.length()
	var shoots := data.shot_speed > 0.0
	var close_in := maxf(CLOSE_IN, data.keep_away + KEEP_AWAY_BAND) if shoots else CLOSE_IN
	# It stands to strike or shoot only where it sees them (`CreaturePursuit.heading()`).
	var way := _pursuit.heading(player) - global_position
	var in_sight := distance <= data.attack_range * close_in and _pursuit.in_sight(player)
	if not in_sight and way.length() > ARRIVED:
		_walk(way, way)
	elif in_sight and shoots and distance < data.attack_range * data.keep_away:
		_walk(-offset, offset)
	else:
		_stand(offset)
	# Its step, aside too, may have taken it into reach or out of it.
	offset = player.global_position - global_position
	if _strikes.reaches(player, offset):
		if data.windup_seconds <= 0.0 and data.charge_speed <= 0.0:
			_strikes.strike(player, offset)
		elif _strikes.is_ready():
			_machine.change(STATE_WINDUP)

# Walks along `direction` at `pace` of its speed, facing along `facing`,
# turning aside from the creatures in its way (`CreatureCrowd`).
func _walk(direction: Vector2, facing: Vector2, pace := 1.0) -> void:
	_step((direction.normalized() + _crowd.push()).limit_length(1.0) * pace, facing)

# Stands facing along `facing`, stepping aside from the creatures it stands on.
func _stand(facing: Vector2) -> void:
	var aside := _crowd.push()
	if aside.is_zero_approx():
		velocity = Vector2.ZERO
		_set_animation(EnemyData.Pose.IDLE)
	else:
		_step(aside.limit_length(1.0) * CreatureCrowd.ASIDE_PACE, facing)

# Moves `way` times its speed, facing along `facing`.
func _step(way: Vector2, facing: Vector2) -> void:
	velocity = way * _speed()
	move_and_slide()
	_set_animation(EnemyData.Pose.MOVE)
	_look.face(facing)

# Its speed: its kind's, an elite form's share of it, slowed by what ails it,
# quickened by its rage.
func _speed(of := data.move_speed) -> float:
	return of * _elite_scale(&"speed_scale") * hurtbox.get_speed_scale() * rage.get_speed_scale()

func _start_windup() -> void:
	velocity = Vector2.ZERO
	_windup_left = data.windup_seconds
	_set_animation(EnemyData.Pose.IDLE)
	_look.set_glow(windup_color)
	var player := _find_player()
	if player != null:
		_charge.aim(player.global_position)

# Once wound up it strikes where the player is then, if still in reach, or
# charges where they stood.
func _windup(delta: float) -> void:
	_windup_left -= delta
	if _windup_left > 0.0:
		_charge.follow_aim()
		return
	if data.charge_speed > 0.0:
		_machine.change(STATE_CHARGE)
		return
	var player := _find_player()
	if player != null and _strikes.reaches(player, player.global_position - global_position):
		_strikes.strike(player, player.global_position - global_position)
	_end_strike()

# Hit or missed, the next strike waits for its cooldown.
func _end_strike() -> void:
	_strikes.cooldown_left = maxf(_strikes.cooldown_left, _strikes.get_cooldown())
	_machine.change(STATE_CHASE)

func _begin_charge() -> void:
	_charge.begin()
	_set_animation(EnemyData.Pose.MOVE)
	_look.face(_charge.direction)

func _charging(delta: float) -> void:
	if not _charge.run(delta, _speed(data.charge_speed), _find_player()):
		_end_strike()

func _end_windup() -> void:
	_look.set_glow(Color.WHITE)
	_charge.clear_lane()

func _hurt(delta: float) -> void:
	_hurt_left -= delta
	if _hurt_left <= 0.0:
		_machine.change(STATE_CHASE)

func _rest(delta: float) -> void:
	_death_time_left -= delta
	if _death_time_left <= 0.0:
		_look.set_shown(false)
		set_physics_process(false)

func _stop() -> void:
	velocity = Vector2.ZERO

# The location's player, looked up again only when it left the tree.
func _find_player() -> Node2D:
	if not is_instance_valid(_player) or not _player.is_inside_tree():
		_player = get_tree().get_first_node_in_group("player") as Node2D
	return _player

## Takes `amount` of its health without a hit (no flash, stun or
## `CombatEvents.enemy_hurt`); false when it is defeated already or takes
## none. At 0 it is defeated; hurt to its kind's `enrage_below` it rages.
func take_damage(amount: int) -> bool:
	if is_defeated or data == null or health.take(amount) <= 0:
		return false
	_save.persist()
	tag.refresh()
	if health.is_depleted():
		_die()
	_check_rage(true)
	return true

## Its full health: its kind's at the player's foe strength, and its elite
## form's share of that.
func get_max_health() -> int:
	return maxi(1, roundi(max_health_of(data) * _elite_scale(&"health_scale"))) if data != null else 1

## Its name as the player reads it: its kind's, in its elite form ("Hulking
## Slime").
func get_display_name() -> String:
	if data == null:
		return ""
	return elite.name_of(data) if elite != null else tr(data.display_name)

# How much of its kind's speed, hit or health (`field`, a scale of
# `EliteData`) it has: all of it without an elite form.
func _elite_scale(field: StringName) -> float:
	return float(elite.get(field)) if elite != null else 1.0

## The full health of kind `enemy` at the player's foe strength.
static func max_health_of(enemy: EnemyData) -> int:
	return maxi(1, roundi(enemy.max_health * GameSettings.options.scale_of(STRENGTH_OPTION)))

## The state it saves with the world (`CreatureSave.get_data()`).
func get_state_data() -> Dictionary:
	return _save.get_data()

## Takes up `state` as saved (`CreatureSave.load_data()`), and saves it so
## when `persist`.
func load_state_data(state: Dictionary, persist := true) -> void:
	_save.load_data(state)
	_check_rage()
	# `_ready` sets up a creature that loads as it enters the tree.
	if is_node_ready():
		_death_time_left = 0.0
		if is_defeated:
			_set_defeated_visual()
		else:
			_set_alive_visual()
		_machine.change(STATE_DEFEATED if is_defeated else STATE_IDLE)
		set_physics_process(not is_defeated)
	if persist:
		_save.persist()
	tag.refresh()

func _apply_data() -> void:
	if data == null:
		return
	if health.is_depleted() and not is_defeated:
		health.reset(get_max_health())
	var size := _elite_scale(&"size_scale")
	var shape := RectangleShape2D.new()
	shape.size = data.collision_size * size
	body_shape.shape = shape
	# It is hit where it stands.
	(hurtbox.get_node("CollisionShape2D") as CollisionShape2D).shape = shape
	hurtbox.faction = data.faction_id
	hurtbox.knockback_scale = data.knockback_scale
	hurtbox.immune_to = data.immune_to.duplicate()
	visual.position = data.visual_offset * size
	visual.scale = Vector2.ONE * data.visual_scale * size
	rage.update()
	_paint()
	_look.load_sheet(data.sprite_path, data.frame_size, data.animation_fps)

# Its own colours, so the hit flash (`Hurtbox`) still tints it all: its kind's,
# tinted by its elite form and its rage.
func _paint() -> void:
	var tint := (elite.tint if elite != null else Color.WHITE) * rage.get_tint()
	visual.self_modulate = data.sprite_tint * tint
	fallback.color = data.fallback_color * tint

# Rages or calms as its health says (`CreatureRage`), coloured for it once set up.
func _check_rage(announce := false) -> void:
	if rage.update(announce) and is_node_ready():
		_paint()

func _on_hurt(damage: Damage) -> void:
	if is_defeated or data == null:
		return
	CombatEvents.enemy_hurt.emit(data.id, mini(damage.amount, health.current), global_position, damage.critical)
	take_damage(damage.amount)
	if not FactionData.are_hostile(damage.faction, FactionData.PLAYER):
		provoke()
		_pursuit.call_pack()
	if not is_defeated and data.stun_seconds > 0.0:
		# A hit while it is still stunned stuns it again from now.
		_hurt_left = data.stun_seconds
		_machine.change(STATE_HURT)

## Has it go after the player however far they are for its kind's
## `EnemyData.provoked_seconds`, as a hit from the player's side does, or for
## `seconds` when given.
func provoke(seconds := -1.0) -> void:
	_pursuit.provoke(seconds)

# An affliction's tick takes its health, without the stun of a hit.
func _on_ailed(damage: Damage) -> void:
	if is_defeated or data == null:
		return
	CombatEvents.enemy_hurt.emit(data.id, mini(damage.amount, health.current), global_position, false)
	take_damage(damage.amount)

func _die() -> void:
	is_defeated = true
	defeated_day = WorldClock.day
	_pursuit.calm()
	_set_solid(false)
	_save.persist()
	if spoils:
		_loot.give()
	CombatEvents.enemy_defeated.emit(data.id, roundi(data.combat_xp * _elite_scale(&"xp_scale")) if spoils else 0, global_position)
	if elite != null:
		CombatEvents.elite_defeated.emit(elite.id, data.id, global_position)
	_set_animation(EnemyData.Pose.DEATH)
	_death_time_left = float(data.death_to - data.death_from + 1) / float(maxi(data.animation_fps, 1))
	# A ring where it fell in its colour, so its fall shows even where it is
	# drawn as a shape that is gone at once.
	var settings := CombatSettings.current()
	leave_ring(fallback.color, settings.defeat_burst_seconds, settings.defeat_burst_scale)
	# Like its drop, its brood enters the world once the frame's queries are done.
	_hatch_brood.call_deferred()
	_machine.change(STATE_DEFEATED)
	tag.refresh()

## Leaves a ring round it as large as it stands, in `color`, growing to
## `scale` times that over `seconds` (`BurstRing`): where it fell, as it
## begins to rage.
func leave_ring(color: Color, seconds: float, scale: float) -> void:
	BurstRing.leave(self, data.collision_size.length() * 0.5 * _elite_scale(&"size_scale"), color, seconds, scale)

## How many of its drop it leaves now (`CreatureLoot.get_quantity()`).
func get_drop_quantity() -> int:
	return _loot.get_quantity()

func _hatch_brood() -> void:
	CreatureBrood.hatch(self)

func _on_day_changed(day: int) -> void:
	if not is_defeated or data == null or is_brood or not CreatureSave.is_back(data, defeated_day, day):
		return
	_come_back()
	_check_rage()
	_set_alive_visual()
	_machine.change(STATE_IDLE)
	set_physics_process(true)
	_save.persist()
	tag.refresh()

func _set_defeated_visual() -> void:
	_set_solid(false)
	_look.set_shown(false)

func _set_alive_visual() -> void:
	_set_solid(true)
	_look.set_shown(true)
	_set_animation(EnemyData.Pose.IDLE)

# Whether its body and hurtbox meet the world (its scene's layers) or not.
func _set_solid(solid: bool) -> void:
	collision_layer = _layers.x if solid else 0
	collision_mask = _layers.y if solid else 0
	hurtbox.enabled = solid

func _set_animation(next: EnemyData.Pose) -> void:
	if data != null:
		_look.play(data.frames_of(next), next != EnemyData.Pose.DEATH)

func _advance_animation(delta: float) -> void:
	# A fallen creature's last frame stays until it is hidden.
	if not (is_defeated and _death_time_left <= 0.0):
		_look.advance(delta)

func _load_state() -> void:
	if data == null:
		return
	health.reset(get_max_health())
	var saved := _save.read()
	if not saved.is_empty():
		load_state_data(saved, false)
	if is_defeated and CreatureSave.is_back(data, defeated_day, WorldClock.day):
		_come_back()
		_save.persist()

# Back from its defeat, at full health.
func _come_back() -> void:
	is_defeated = false
	defeated_day = 0
	health.reset(get_max_health())

## The world state the node saves, for `ContentRegistry`'s check that no two
## nodes share it.
func get_persistent_keys() -> PackedStringArray:
	return _save.get_keys()
