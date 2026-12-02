class_name CreatureCharge
extends RefCounted

## How a creature whose kind charges (`EnemyData.charge_speed`) strikes: as
## it winds up it eyes where the player stands (`aim()`), then rushes at that
## spot and on past it, as far as its `charge_reach` of its `attack_range`
## from where it set off, and strikes the player it runs into, once
## (`CreatureStrike.strike()`). Whatever it runs into stops it where it
## meets it, the player too, struck or not, and a wall met aslant too, so it
## does not slide along it; a step or a roll aside dodges it. While it winds up,
## the lane it will rush along shows on the ground (`ChargeLane`).

## The way it rushes, once it set off.
var direction := Vector2.ZERO

var _creature: HostileCreature
var _strikes: CreatureStrike
var _spot := Vector2.ZERO
var _left := 0.0
var _lane: ChargeLane

func _init(creature: HostileCreature, strikes: CreatureStrike) -> void:
	_creature = creature
	_strikes = strikes

## Eyes `spot`, where the player stands as it winds up: where it will rush,
## along the lane it lays toward it.
func aim(spot: Vector2) -> void:
	_spot = spot
	var data := _creature.data
	if data == null or data.charge_speed <= 0.0:
		return
	if _lane == null:
		_lane = ChargeLane.new()
		_lane.name = "ChargeLane"
		_creature.add_child(_lane)
		# Under the creature's own look.
		_creature.move_child(_lane, 0)
	_lay_lane()

## Lays its lane again from where it stands now toward the spot it eyed, which
## stays where it was: a hit that pushed it without stunning it (a kind with
## no `stun_seconds`) turns the lane the way it will now rush, and one off
## the very spot, where it showed no way, shows it again.
func follow_aim() -> void:
	if _lane != null:
		_lay_lane()

# As wide as its body sweeps across the way it rushes.
func _lay_lane() -> void:
	var data := _creature.data
	var way := (_spot - _creature.global_position).normalized()
	var body := _creature.body_shape.shape as RectangleShape2D
	var width := absf(way.y) * body.size.x + absf(way.x) * body.size.y if body != null else 0.0
	_lane.lay(way, data.attack_range * data.charge_reach, width, CombatSettings.current().charge_lane_color)

## Takes the lane up: it rushes, or a hit stunned it out of its windup.
func clear_lane() -> void:
	if _lane != null:
		_lane.visible = false

## Sets off toward the spot it eyed.
func begin() -> void:
	var data := _creature.data
	direction = (_spot - _creature.global_position).normalized()
	_left = data.attack_range * data.charge_reach if not direction.is_zero_approx() else 0.0

## Rushes on for `delta` seconds at `speed`, in pixels a second, striking
## `player` if it runs into them; false once the charge is over.
func run(delta: float, speed: float, player: Node2D) -> bool:
	if _left <= 0.0 or delta <= 0.0:
		return false
	var step := minf(speed * delta, _left)
	_left -= step
	_creature.velocity = direction * step / delta
	# Moved without sliding: a wall met aslant ends it where it meets it,
	# before it could slide along into the player.
	var contact := _creature.move_and_collide(direction * step)
	if contact == null:
		return _left > 0.0
	if player != null and contact.get_collider() == player:
		_strikes.strike(player, direction)
	_left = 0.0
	return false
