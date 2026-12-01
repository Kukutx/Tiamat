class_name GridBattleBoard
extends Control

## The grid of a grid battle as the player sees it (`GridBattleGame`): the
## cells, scaled to fit the board's size, with tufts of brush where they give
## cover (`cover_color`) and ripples on rough ground (`rough_color`), a
## pennant on a goal cell in the colour of the side that takes it, a ring
## where a unit on its way will arrive (`AtbBattle.arrivals`), in its side's
## colour with the seconds of battle time left, the cells a command may pick,
## the cells the foes could strike next (`danger`), the cursor, the units with
## their health and gauges, a crown on a side's leader (`leader_color`) and an
## arrow, up or down, on a unit its boosts make stronger or weaker
## (`GridUnit.get_boost()`, `heal_color` and `damage_color`), the numbers of
## what an action took or gave back, the unit whose turn it is, and the units
## whose turns come next, numbered in their order (`turns_shown`). Units walk
## the path they took, unless the player asked for reduced motion. It reports
## the cell under the mouse and the cell clicked.

signal cell_hovered(cell: Vector2i)
signal cell_clicked(cell: Vector2i)

# The corners (top left 0, top right 1, bottom right 2, bottom left 3) that
# end a cell's side toward each neighbour.
const _EDGE_CORNERS: Dictionary[Vector2i, Vector2i] = {
	Vector2i.UP: Vector2i(0, 1), Vector2i.RIGHT: Vector2i(1, 2), Vector2i.DOWN: Vector2i(2, 3), Vector2i.LEFT: Vector2i(3, 0),
}

@export var ground_color := Color(0.33, 0.43, 0.29)
@export var ground_alt_color := Color(0.3, 0.4, 0.27)
@export var blocked_color := Color(0.17, 0.23, 0.31)
## The tufts drawn on a cell that gives cover.
@export var cover_color := Color(0.18, 0.3, 0.16)
## The ripples drawn on rough ground.
@export var rough_color := Color(0.55, 0.68, 0.78, 0.8)
@export var choice_color := Color(0.45, 0.7, 1.0, 0.45)
@export var reach_color := Color(1.0, 0.45, 0.35, 0.22)
## The cells the foes could strike on their next turns: filled lightly, and
## the edge of the whole zone drawn in it at full strength, so it shows under
## the cells to pick too.
@export var danger_color := Color(0.9, 0.12, 0.1, 0.2)
@export var area_color := Color(1.0, 0.65, 0.25, 0.5)
@export var cursor_color := Color(1.0, 1.0, 1.0, 0.95)
@export var turn_color := Color(1.0, 0.86, 0.35)
@export var player_side_color := Color(0.95, 0.92, 0.78)
@export var foe_side_color := Color(0.6, 0.14, 0.14)
@export var health_color := Color(0.4, 0.85, 0.45)
@export var gauge_color := Color(0.98, 0.82, 0.3)
@export var damage_color := Color(1.0, 0.45, 0.4)
@export var heal_color := Color(0.5, 1.0, 0.6)
@export var order_color := Color(1.0, 1.0, 1.0)
@export var order_back_color := Color(0.08, 0.08, 0.1, 0.85)
## The crown on the top right corner of a side's leader (`GridUnit.leader`).
@export var leader_color := Color(1.0, 0.8, 0.25)
## How many of the turns to come the board numbers, each on its unit's top
## left corner, 1 the next (a unit's first among them); 0: none.
@export_range(0, 9, 1) var turns_shown := 3
## How long a number of an action's hit shows, rising a little (with reduced
## motion only fading), and how many cells a second a unit walks on the
## board (with reduced motion it stands where it went at once).
@export_range(0.1, 5.0, 0.05, "suffix:s") var float_seconds := 0.9
@export_range(1.0, 60.0, 0.5) var walk_cells_per_second := 8.0

var battle: AtbBattle
var cursor := Vector2i.ZERO
var show_cursor := false
## The cells a command may pick now, drawn in `choice_color`.
var choices: Array[Vector2i] = []
## The cells an action reaches from its user, in `reach_color`.
var reach: Array[Vector2i] = []
## The cells the foes could strike next (`AtbBattle.get_danger()`), in
## `danger_color`.
var danger: Array[Vector2i] = []
## The cells the action aimed at the cursor would reach, in `area_color`.
var area: Array[Vector2i] = []
## The unit whose turn it is, outlined.
var turn_unit: GridUnit

# Where each unit shows, in cells, and the cells it still walks through.
var _shown: Dictionary[GridUnit, Vector2] = {}
var _routes: Dictionary[GridUnit, Array] = {}
var _floats: Array[Dictionary] = []

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP

## Shows `battle_to_show` and follows what happens in it.
func show_battle(battle_to_show: AtbBattle) -> void:
	battle = battle_to_show
	_shown.clear()
	_routes.clear()
	for unit: GridUnit in battle.units:
		_shown[unit] = Vector2(unit.cell)
	battle.unit_moved.connect(_on_unit_moved)
	battle.move_undone.connect(func(unit: GridUnit) -> void: _routes.erase(unit))
	battle.unit_acted.connect(_on_unit_acted)
	queue_redraw()

## The side of a cell, in pixels, that fits the grid in the board.
func get_cell_size() -> float:
	if battle == null:
		return 1.0
	return maxf(floorf(minf(size.x / battle.grid.size.x, size.y / battle.grid.size.y)), 1.0)

## Where the grid's top left corner is on the board.
func get_origin() -> Vector2:
	return ((size - Vector2(battle.grid.size) * get_cell_size()) * 0.5).floor()

## The cell at `point` on the board, which may lie outside the grid.
func cell_at(point: Vector2) -> Vector2i:
	return Vector2i(((point - get_origin()) / get_cell_size()).floor())

## The units whose turns come next, each with its place among the next
## `turns_shown` turns (1 the next; a unit that comes twice, its first), as
## the board numbers them; none once the battle is over
## (`AtbBattle.get_turn_order()`).
func get_turn_marks() -> Dictionary[GridUnit, int]:
	var marks: Dictionary[GridUnit, int] = {}
	if battle == null or battle.is_over() or turns_shown <= 0:
		return marks
	var order := battle.get_turn_order(turns_shown)
	for index in order.size():
		if not marks.has(order[index]):
			marks[order[index]] = index + 1
	return marks

## Whether the units have walked where they went and the numbers have faded.
func is_settled() -> bool:
	return _routes.is_empty() and _floats.is_empty()

func _process(delta: float) -> void:
	if battle == null:
		return
	var steps := walk_cells_per_second * delta
	for unit: GridUnit in battle.units:
		var route: Array = _routes.get(unit, [])
		if GameSettings.reduced_motion:
			route.clear()
		var at: Vector2 = _shown.get(unit, Vector2(unit.cell))
		var left := steps
		# A step that reaches a cell of the route carries on to the next, so a
		# unit walks as fast however often the board draws.
		while not route.is_empty() and at.distance_to(Vector2(route[0])) <= left:
			left -= at.distance_to(Vector2(route[0]))
			at = Vector2(route.pop_front())
		var goal := Vector2(route[0] if not route.is_empty() else unit.cell)
		at = goal if GameSettings.reduced_motion else at.move_toward(goal, left)
		_shown[unit] = at
		if route.is_empty():
			_routes.erase(unit)
	for index in range(_floats.size() - 1, -1, -1):
		_floats[index]["age"] = float(_floats[index]["age"]) + delta
		if float(_floats[index]["age"]) >= float_seconds:
			_floats.remove_at(index)
	queue_redraw()

func _gui_input(event: InputEvent) -> void:
	if battle == null:
		return
	var motion := event as InputEventMouseMotion
	if motion != null:
		var hovered := cell_at(motion.position)
		if battle.grid.has_cell(hovered):
			cell_hovered.emit(hovered)
		return
	var click := event as InputEventMouseButton
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		var clicked := cell_at(click.position)
		if battle.grid.has_cell(clicked):
			accept_event()
			cell_clicked.emit(clicked)

func _draw() -> void:
	if battle == null:
		return
	var side := get_cell_size()
	var origin := get_origin()
	for y in battle.grid.size.y:
		for x in battle.grid.size.x:
			var cell := Vector2i(x, y)
			var color := blocked_color if battle.grid.is_blocked(cell) else (ground_color if (x + y) % 2 == 0 else ground_alt_color)
			draw_rect(_cell_rect(cell, origin, side), color)
			if battle.grid.is_cover(cell):
				_draw_cover(cell, origin, side)
			if battle.grid.is_rough(cell):
				_draw_rough(cell, origin, side)
			if battle.goal_cells.has(cell):
				_draw_goal(cell, origin, side)
	for cell: Vector2i in reach:
		draw_rect(_cell_rect(cell, origin, side), reach_color)
	for cell: Vector2i in danger:
		draw_rect(_cell_rect(cell, origin, side), danger_color)
	for cell: Vector2i in choices:
		draw_rect(_cell_rect(cell, origin, side), choice_color)
	_draw_danger_edge(origin, side)
	for cell: Vector2i in area:
		draw_rect(_cell_rect(cell, origin, side), area_color)
	_draw_arrivals(origin, side)
	for unit: GridUnit in battle.units:
		if unit.is_alive():
			_draw_unit(unit, origin, side)
	var marks := get_turn_marks()
	for unit: GridUnit in marks:
		_draw_turn_mark(unit, marks[unit], origin, side)
	if turn_unit != null and turn_unit.is_alive():
		draw_rect(Rect2(origin + _shown.get(turn_unit, Vector2(turn_unit.cell)) * side, Vector2(side, side)).grow(-0.5), turn_color, false, 1.0)
	if show_cursor:
		draw_rect(_cell_rect(cursor, origin, side).grow(-0.5), cursor_color, false, 1.0)
	var font := get_theme_default_font()
	var font_size := maxi(roundi(side * 0.45), 8)
	for entry: Dictionary in _floats:
		var age: float = entry["age"]
		var rise := 0.0 if GameSettings.reduced_motion else age / float_seconds * 0.6
		var at := origin + (Vector2(entry["cell"] as Vector2i) + Vector2(0.0, 0.25 - rise)) * side
		var color: Color = entry["color"]
		color.a = 1.0 - age / float_seconds * 0.6
		draw_string(font, at, String(entry["text"]), HORIZONTAL_ALIGNMENT_CENTER, side, font_size, color)

func _draw_unit(unit: GridUnit, origin: Vector2, side: float) -> void:
	var rect := Rect2(origin + _shown.get(unit, Vector2(unit.cell)) * side, Vector2(side, side))
	var center := rect.get_center() - Vector2(0.0, side * 0.08)
	var ring := player_side_color if battle.is_on_player_side(unit) else foe_side_color
	if unit.data.texture != null:
		draw_texture_rect(unit.data.texture, rect.grow(-1.0), false)
	else:
		var radius := side * 0.34
		draw_circle(center, radius, unit.data.color)
		draw_arc(center, radius, 0.0, TAU, 20, ring, maxf(side * 0.06, 1.0))
		var font := get_theme_default_font()
		var font_size := maxi(roundi(side * 0.4), 8)
		var initial := TranslationServer.translate(unit.data.display_name).left(1).to_upper()
		draw_string(font, Vector2(rect.position.x, center.y + font_size * 0.35), initial, HORIZONTAL_ALIGNMENT_CENTER, side, font_size, ring)
	if unit.leader:
		_draw_crown(Rect2(rect.end.x - side * 0.4, rect.position.y + side * 0.03, side * 0.36, side * 0.24))
	var boosted := unit.get_boost(GridUnit.ATTACK) + unit.get_boost(GridUnit.DEFENSE)
	if boosted != 0:
		# An arrow at the left edge, up for a boost, down for a curse.
		var tip := 1.0 if boosted < 0 else -1.0
		var mid := Vector2(rect.position.x + side * 0.14, center.y)
		draw_colored_polygon(PackedVector2Array([mid + Vector2(0.0, tip * side * 0.14), mid + Vector2(side * 0.1, -tip * side * 0.04), mid + Vector2(-side * 0.1, -tip * side * 0.04)]), heal_color if boosted > 0 else damage_color)
	var bar := maxf(side * 0.08, 1.0)
	var width := side - 4.0
	var bottom := rect.end.y - 1.0
	draw_rect(Rect2(rect.position.x + 2.0, bottom - bar * 2.0 - 1.0, width, bar * 2.0 + 1.0), Color(0.0, 0.0, 0.0, 0.6))
	draw_rect(Rect2(rect.position.x + 2.0, bottom - bar * 2.0 - 1.0, width * unit.health.get_fraction(), bar), health_color if battle.is_on_player_side(unit) else damage_color)
	draw_rect(Rect2(rect.position.x + 2.0, bottom - bar, width * unit.get_gauge_fraction(), bar), gauge_color)

# A crown filling `box`: three points over a band.
func _draw_crown(box: Rect2) -> void:
	var x := box.position.x
	var y := box.position.y
	var w := box.size.x
	var h := box.size.y
	var crown := PackedVector2Array([
		Vector2(x, y + h), Vector2(x, y), Vector2(x + w * 0.25, y + h * 0.45),
		Vector2(x + w * 0.5, y), Vector2(x + w * 0.75, y + h * 0.45), Vector2(x + w, y),
		Vector2(x + w, y + h),
	])
	draw_colored_polygon(crown, leader_color)
	crown.append(crown[0])
	draw_polyline(crown, order_back_color, maxf(w * 0.08, 1.0))

# The edge of the danger zone: each side of a cell in it whose neighbour is
# not, a hair inside the cell.
func _draw_danger_edge(origin: Vector2, side: float) -> void:
	var inside: Dictionary[Vector2i, bool] = {}
	for cell: Vector2i in danger:
		inside[cell] = true
	var color := Color(danger_color, 1.0)
	var width := maxf(side * 0.06, 1.0)
	for cell: Vector2i in danger:
		var rect := _cell_rect(cell, origin, side).grow(-width * 0.5)
		var corners: Array[Vector2] = [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]
		for direction: Vector2i in BattleGrid.DIRECTIONS:
			if not inside.has(cell + direction):
				var ends := _EDGE_CORNERS[direction]
				draw_line(corners[ends.x], corners[ends.y], color, width)

# Its place among the turns to come, on its top left corner.
func _draw_turn_mark(unit: GridUnit, place: int, origin: Vector2, side: float) -> void:
	var radius := maxf(side * 0.2, 6.0)
	var at: Vector2 = _shown.get(unit, Vector2(unit.cell))
	var center := origin + at * side + Vector2(radius, radius)
	draw_circle(center, radius, order_back_color)
	var font_size := maxi(roundi(radius * 1.4), 8)
	draw_string(get_theme_default_font(), Vector2(center.x - radius, center.y + font_size * 0.35), str(place), HORIZONTAL_ALIGNMENT_CENTER, radius * 2.0, font_size, order_color)

# Three tufts of brush on a cell that gives cover.
func _draw_cover(cell: Vector2i, origin: Vector2, side: float) -> void:
	var corner := origin + Vector2(cell) * side
	for spot: Vector2 in [Vector2(0.3, 0.35), Vector2(0.7, 0.4), Vector2(0.5, 0.72)]:
		draw_circle(corner + spot * side, side * 0.17, cover_color)

# Two ripples across rough ground.
func _draw_rough(cell: Vector2i, origin: Vector2, side: float) -> void:
	var corner := origin + Vector2(cell) * side
	for row: float in [0.38, 0.66]:
		draw_line(corner + Vector2(0.2, row) * side, corner + Vector2(0.8, row) * side, rough_color, maxf(side * 0.06, 1.0))

# A pennant on a goal cell, and its edge, in the colour of the side that
# takes it, so the edge shows under a unit standing there.
func _draw_goal(cell: Vector2i, origin: Vector2, side: float) -> void:
	var color := foe_side_color if FactionData.are_hostile(battle.goal_faction, battle.player_faction) else player_side_color
	var corner := origin + Vector2(cell) * side
	var line := maxf(side * 0.06, 1.0)
	draw_rect(_cell_rect(cell, origin, side).grow(-line), color, false, line)
	draw_line(corner + Vector2(0.38, 0.84) * side, corner + Vector2(0.38, 0.16) * side, color, line)
	draw_colored_polygon(PackedVector2Array([corner + Vector2(0.38, 0.16) * side, corner + Vector2(0.76, 0.29) * side, corner + Vector2(0.38, 0.42) * side]), color)

# A ring in each cell a unit on its way arrives in, the soonest there, in the
# colour of its side, with the whole seconds of battle time until it comes.
func _draw_arrivals(origin: Vector2, side: float) -> void:
	var drawn: Array[Vector2i] = []
	var font_size := maxi(roundi(side * 0.36), 8)
	for arrival: GridArrivals.Arrival in battle.arrivals.get_all():
		if drawn.has(arrival.cell):
			continue
		drawn.append(arrival.cell)
		var color := foe_side_color if FactionData.are_hostile(arrival.faction, battle.player_faction) else player_side_color
		var center := origin + (Vector2(arrival.cell) + Vector2(0.5, 0.5)) * side
		draw_arc(center, side * 0.36, 0.0, TAU, 24, color, maxf(side * 0.06, 1.0))
		draw_string(get_theme_default_font(), Vector2(center.x - side * 0.5, center.y + font_size * 0.35), str(ceili(arrival.seconds - battle.time)), HORIZONTAL_ALIGNMENT_CENTER, side, font_size, color)

func _cell_rect(cell: Vector2i, origin: Vector2, side: float) -> Rect2:
	return Rect2(origin + Vector2(cell) * side, Vector2(side, side))

func _on_unit_moved(unit: GridUnit, path: Array[Vector2i]) -> void:
	_routes[unit] = path.duplicate()

func _on_unit_acted(_unit: GridUnit, action: BattleActionData, _cell: Vector2i, hits: Array[Dictionary]) -> void:
	var heals := action.effect == BattleActionData.Effect.HEAL
	for hit: Dictionary in hits:
		var target: GridUnit = hit["unit"]
		_floats.append({
			"cell": target.cell,
			"text": ("+%d" if heals else "-%d") % int(hit["amount"]),
			"color": heal_color if heals else damage_color,
			"age": 0.0,
		})
