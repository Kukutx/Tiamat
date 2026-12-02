class_name CreatureForm
extends RefCounted

## How a creature (`HostileCreature`) stands and looks as its kind
## (`EnemyData`) and its elite form (`EliteData`) make it: the size of its
## body and of the hurtbox it is hit on, where its sprite sits and how large,
## its colours, tinted by its elite form and its rage (`CreatureRage`), and
## how much of its kind's speed, hit, health, size and worth its elite form
## gives it.

var _creature: HostileCreature

func _init(creature: HostileCreature) -> void:
	_creature = creature

## How much of its kind's speed, hit, health, size or worth (`field`, a scale
## of `EliteData`) it has: all of it without an elite form.
func scale_of(field: StringName) -> float:
	var elite := _creature.elite
	return float(elite.get(field)) if elite != null else 1.0

## Sizes its body, its hurtbox and its sprite as its kind and elite form say,
## gives the hurtbox its kind's side, knockback and immunities, and colours it
## (`paint()`).
func apply() -> void:
	var data := _creature.data
	var size := scale_of(&"size_scale")
	var shape := RectangleShape2D.new()
	shape.size = data.collision_size * size
	_creature.body_shape.shape = shape
	# It is hit where it stands.
	var hurtbox := _creature.hurtbox
	(hurtbox.get_node("CollisionShape2D") as CollisionShape2D).shape = shape
	hurtbox.faction = data.faction_id
	hurtbox.knockback_scale = data.knockback_scale
	hurtbox.immune_to = data.immune_to.duplicate()
	_creature.visual.position = data.visual_offset * size
	_creature.visual.scale = Vector2.ONE * data.visual_scale * size
	paint()

## Colours it its kind's colours, tinted by its elite form and its rage: its
## own, so the hit flash (`Hurtbox`) still tints it all.
func paint() -> void:
	var data := _creature.data
	var elite := _creature.elite
	var tint := (elite.tint if elite != null else Color.WHITE) * _creature.rage.get_tint()
	_creature.visual.self_modulate = data.sprite_tint * tint
	_creature.fallback.color = data.fallback_color * tint
