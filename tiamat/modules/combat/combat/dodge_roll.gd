class_name DodgeRoll
extends Node

## The player's dodge: on `action`, a child of a `TopDownPlayer` rolls it
## `distance` pixels in `seconds` the way the player moves, or faces when
## standing (`TopDownPlayer.dash()`), and no hit hurts it on the way (the
## player's hurtbox, `Hurtbox.make_invincible()`); the player shows faded while
## it rolls. It rolls again only after `cooldown_seconds`, never while the
## controls are held or a hit staggers the player, and costs `cost` of the
## game's attack vital (`CombatSettings.attack_vital_id`; none, and rolls are
## free). A boon, a perk or an upgrade shortens or lengthens that wait through
## the `COOLDOWN_STAT` stat. Each roll is announced as
## `CombatEvents.player_dodged`. A roll that slips a hit (one that reaches the
## player's hurtbox while the roll keeps it safe, `Hurtbox.evaded`) bursts a
## ring from the player (`riposte_color`), is told as
## `CombatEvents.player_evaded` and, with `riposte_seconds`, has the player's
## next attack within that time land critical: a riposte
## (`WeaponUse.CRITICAL_CHANCE_STAT`, of which it is a source while it lasts).

## The stat the wait between rolls is changed by (`GameStats`): 0.5 halves it.
const COOLDOWN_STAT := &"dodge_cooldown"

## The input action that rolls.
@export var action: StringName = &"dodge"
## How far a roll carries the player, in pixels.
@export_range(8.0, 200.0, 1.0) var distance := 56.0
## How long a roll takes, all of it safe from hits.
@export_range(0.05, 1.0, 0.01) var seconds := 0.2
## Seconds after a roll before the next.
@export_range(0.0, 5.0, 0.05) var cooldown_seconds := 0.6
## How much of the attack vital a roll costs (0: none).
@export_range(0, 100, 1) var cost := 0
## How faded the player shows while it rolls.
@export_range(0.0, 1.0, 0.05) var roll_alpha := 0.45
## How long after a roll slips a hit the player's next attack lands critical,
## in seconds; 0: never, though the slip is still told.
@export_range(0.0, 5.0, 0.05) var riposte_seconds := 0.0
## The colour of the ring that bursts from the player as a roll slips a hit,
## and its size, in pixels of radius; it grows and fades as a creature's does
## where it falls (`CombatSettings.defeat_burst_seconds`).
@export var riposte_color := Color(1.0, 0.8, 0.3)
@export_range(0.0, 64.0, 1.0) var riposte_ring_radius := 12.0

var _cooldown_left := 0.0
var _fade: Tween
# How long the last roll keeps the player safe yet, whether it slipped a hit
# already, and how long the riposte it earned lasts yet.
var _rolling_left := 0.0
var _slipped := false
var _riposte_left := 0.0

func _ready() -> void:
	set_physics_process(false)

func _unhandled_input(event: InputEvent) -> void:
	if not InputLock.is_player_press(event, action):
		return
	if roll():
		get_viewport().set_input_as_handled()

func _enter_tree() -> void:
	CombatEvents.attack_swung.connect(_on_attack_swung)

func _exit_tree() -> void:
	CombatEvents.attack_swung.disconnect(_on_attack_swung)
	_end_riposte()

func _physics_process(delta: float) -> void:
	_cooldown_left = maxf(_cooldown_left - delta, 0.0)
	_rolling_left = maxf(_rolling_left - delta, 0.0)
	if _riposte_left > 0.0:
		_riposte_left = maxf(_riposte_left - delta, 0.0)
		if _riposte_left <= 0.0:
			_end_riposte()
	if _cooldown_left <= 0.0 and _riposte_left <= 0.0:
		set_physics_process(false)

## Rolls the player. False while the last roll still keeps this one back, the
## player cannot act or reels from a hit, or the attack vital falls short.
func roll() -> bool:
	var player := get_parent() as TopDownPlayer
	if player == null or is_cooling_down() or player.is_input_locked() or player.is_staggered() or player.is_dashing():
		return false
	if not Vitals.try_spend(CombatSettings.current().attack_vital_id, cost):
		return false
	var direction := Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
	if direction.length_squared() < 0.01:
		direction = player.facing
	player.dash(direction.normalized() * distance / seconds, seconds)
	var hurtbox := Hurtbox.of(player)
	if hurtbox != null:
		hurtbox.make_invincible(seconds)
		if not hurtbox.evaded.is_connected(_on_evaded):
			hurtbox.evaded.connect(_on_evaded)
	_rolling_left = seconds
	_slipped = false
	_cooldown_left = seconds + get_cooldown()
	set_physics_process(true)
	_fade_while_rolling(player)
	CombatEvents.player_dodged.emit()
	return true

## Whether the last roll still keeps the next one back.
func is_cooling_down() -> bool:
	return _cooldown_left > 0.0

## Whether the player's next attack lands critical, a roll having slipped a
## hit a moment ago (`riposte_seconds`).
func has_riposte() -> bool:
	return _riposte_left > 0.0

## Its changes to the player's stats while a riposte lasts (`GameStats`): none
## but every attack landing critical.
func get_stat_multiplier(_stat: StringName) -> float:
	return 1.0

func get_stat_bonus(stat: StringName) -> float:
	return 100.0 if stat == WeaponUse.CRITICAL_CHANCE_STAT and has_riposte() else 0.0

# A hit reached the player's hurtbox while it was safe: once a roll, while it
# rolls, the roll slipped it.
func _on_evaded(_damage: Damage) -> void:
	if _rolling_left <= 0.0 or _slipped:
		return
	_slipped = true
	var player := get_parent() as Node2D
	if player != null:
		var settings := CombatSettings.current()
		BurstRing.leave(player, riposte_ring_radius, riposte_color, settings.defeat_burst_seconds, settings.defeat_burst_scale)
	if riposte_seconds > 0.0:
		_riposte_left = riposte_seconds
		set_physics_process(true)
		GameStats.register_source(self)
	CombatEvents.player_evaded.emit()

# The player attacked: the riposte goes into this attack, which rolls its
# chances as it swings or shoots, so it ends once that is done.
func _on_attack_swung(_weapon_item_id: StringName) -> void:
	if has_riposte():
		_end_riposte.call_deferred()

func _end_riposte() -> void:
	_riposte_left = 0.0
	GameStats.unregister_source(self)

## The wait after a roll before the next: `cooldown_seconds` changed by the
## `COOLDOWN_STAT` stat, never below none.
func get_cooldown() -> float:
	return maxf(GameStats.apply(COOLDOWN_STAT, cooldown_seconds), 0.0)

func _fade_while_rolling(player: CanvasItem) -> void:
	if _fade != null and _fade.is_valid():
		_fade.kill()
	player.modulate.a = roll_alpha
	_fade = create_tween()
	_fade.tween_property(player, "modulate:a", 1.0, seconds).set_ease(Tween.EASE_IN)
