class_name BossLine
extends HudLine

## A line of the HUD with the boss that hunts the player (a creature whose
## kind is one, `EnemyData.boss`): its name and health ("Ember Warden 42/90")
## over a bar of the health it has left, in `rage_color` while it rages
## (`CreatureRage`). Of several, it follows the one that began to hunt them
## first (`FightService.get_hunters()`); it is told again as one begins or
## stops, as the boss's health changes and as it rages, and hides while none
## hunts them. Meanwhile its boss shows no name and health over it
## (`CreatureTag.shown_elsewhere`). Place it near the bottom of the screen
## with a `TouchClearance`, as wide as the bar should be: the bar runs along
## the line's bottom edge.

## How tall the bar is, in pixels.
@export_range(1.0, 16.0, 1.0) var bar_height := 3.0
## The colour of the health the boss has left.
@export var bar_color := Color(0.86, 0.26, 0.22)
## Its colour while the boss rages.
@export var rage_color := Color(1.0, 0.64, 0.2)
## The colour of the health it lost, behind.
@export var bar_back_color := Color(0.04, 0.03, 0.05, 0.7)

var _boss: HostileCreature

func _init() -> void:
	hides_when_empty = true

func _watch() -> void:
	watch(FightState.hunters_changed)
	watch(CombatEvents.enemy_enraged)

func _exit_tree() -> void:
	_follow(null)

## The boss that hunts the player now, or null.
func get_boss() -> HostileCreature:
	for hunter in FightState.get_hunters():
		var creature := hunter as HostileCreature
		if creature != null and creature.data != null and creature.data.boss and not creature.is_defeated:
			return creature
	return null

## Where the line draws the bar of the health its boss has left, in its own
## pixels, and in which colour; an empty rect while no boss shows.
func get_bar() -> Dictionary:
	if not _shows_boss():
		return {"rect": Rect2(), "color": bar_color}
	var rect := Rect2(0.0, size.y - bar_height, size.x * _boss.health.get_fraction(), bar_height)
	return {"rect": rect, "color": rage_color if _boss.rage.is_raging() else bar_color}

func refresh() -> void:
	super()
	queue_redraw()

func _get_parts() -> PackedStringArray:
	_follow(get_boss())
	if not _shows_boss():
		return PackedStringArray()
	return PackedStringArray(["%s %d/%d" % [_boss.get_display_name(), _boss.health.current, _boss.health.maximum]])

func _draw() -> void:
	if not _shows_boss():
		return
	draw_rect(Rect2(0.0, size.y - bar_height, size.x, bar_height).grow(1.0), bar_back_color)
	var bar := get_bar()
	draw_rect(bar.rect, bar.color)

# Follows `boss`'s health from now on, in its stead, and the last one's no
# more.
func _follow(boss: HostileCreature) -> void:
	if boss == _boss:
		return
	if is_instance_valid(_boss):
		_boss.tag.shown_elsewhere = false
		if _boss.health.changed.is_connected(_on_watched):
			_boss.health.changed.disconnect(_on_watched)
	_boss = boss
	if _boss != null:
		_boss.tag.shown_elsewhere = true
		_boss.health.changed.connect(_on_watched)

func _shows_boss() -> bool:
	return is_instance_valid(_boss)
