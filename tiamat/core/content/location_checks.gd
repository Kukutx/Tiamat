class_name LocationChecks
extends RefCounted

## The checks of the locations' scenes that `ContentRegistry.find_problems()`
## runs: each location's scene exists and is its own, holds at most one
## player, spawn points with ids of their own (its default one among them) and
## portals that lead to spawn points that exist, and its nodes find no
## problems with themselves (`ContentRegistry.find_scene_problems()`); no two
## nodes of any locations save the same world state, and a tally's total is
## as many as the locations hold to count toward it.

## The problems of the locations `registry` indexes, as sentences (see the
## class description). Each location's spawn points, as its scene's nodes
## hold them (spawn id -> how many), go into `spawn_ids` under its id.
static func find_problems(registry: ContentRegistry, spawn_ids: Dictionary = {}) -> PackedStringArray:
	var problems := PackedStringArray()
	# First pass: load every scene once and record its spawn points, so portals
	# can be checked against any target location in the second pass.
	var scene_paths: Dictionary = {}
	var roots: Dictionary = {}
	var locations: Array[WorldLocationData] = []
	locations.assign(registry.get_entries(WorldLocationData.KIND))
	for location: WorldLocationData in locations:
		if location.scene_path.is_empty() or not ResourceLoader.exists(location.scene_path):
			problems.append("location '%s' references missing scene '%s'" % [location.id, location.scene_path])
			continue
		var packed := load(location.scene_path) as PackedScene
		if packed == null:
			problems.append("location '%s' scene '%s' is not a PackedScene" % [location.id, location.scene_path])
			continue
		if scene_paths.has(location.scene_path):
			problems.append("locations '%s' and '%s' share scene path '%s'" % [scene_paths[location.scene_path], location.id, location.scene_path])
		else:
			scene_paths[location.scene_path] = String(location.id)
		var root := packed.instantiate()
		if root == null:
			continue
		roots[String(location.id)] = root
		var spawn_counts := spawn_counts_in(root)
		# Travel reads the spawn points from the node list; it must see these.
		if ContentRegistry.count_scene_spawns(packed) != spawn_counts:
			problems.append("location '%s' scene '%s' has spawn points its node list does not show; place each as a WorldSpawnPoint node of its own, with its spawn_id set there rather than overridden from an inheriting or instancing scene" % [location.id, location.scene_path])
		spawn_ids[String(location.id)] = spawn_counts
	# persistent key -> "location 'x' node 'y'"
	var key_owners: Dictionary = {}
	# flag -> how many count toward it; flag -> {total: who shows it}.
	var tally_counts: Dictionary = {}
	var tally_totals: Dictionary = {}
	for location: WorldLocationData in locations:
		if not roots.has(String(location.id)):
			continue
		var root: Node = roots[String(location.id)]
		var spawn_counts: Dictionary = spawn_ids[String(location.id)]
		# One player walks a location, or none in a game nobody walks (cards, a
		# desk pet), whose save keeps the location alone (`SavePlace`).
		var player_count := count_in_group(root, &"player")
		if player_count > 1:
			problems.append("location '%s' scene must contain at most one player node, found %d" % [location.id, player_count])
		for raw_spawn_id: Variant in spawn_counts.keys():
			var spawn_id := String(raw_spawn_id)
			if spawn_id.is_empty():
				problems.append("location '%s' scene has a spawn point with an empty id" % location.id)
			elif int(spawn_counts[raw_spawn_id]) > 1:
				problems.append("location '%s' scene has duplicate spawn id '%s'" % [location.id, spawn_id])
		if location.default_spawn_id == &"":
			problems.append("location '%s' has an empty default spawn id" % location.id)
		elif not spawn_counts.has(String(location.default_spawn_id)):
			problems.append("location '%s' default spawn '%s' is missing from scene '%s'" % [location.id, location.default_spawn_id, location.scene_path])
		for portal: ScenePortal in portals_in(root):
			_check_portal(registry, spawn_ids, location, portal, problems)
		for problem: String in registry.find_scene_problems(root, location):
			problems.append("location '%s' %s" % [location.id, problem])
		_collect_persistent_keys(root, location, key_owners, problems)
		_collect_tallies(root, location, tally_counts, tally_totals)
	for flag: Variant in tally_totals:
		var held := int(tally_counts.get(flag, 0))
		for total: int in tally_totals[flag]:
			if held > 0 and held != total:
				problems.append("%s counts '%s' out of %d, but the locations hold %d to count toward it" % [tally_totals[flag][total], flag, total, held])
	for root: Node in roots.values():
		root.free()
	return problems

static func _check_portal(registry: ContentRegistry, spawn_ids: Dictionary, source_location: WorldLocationData, portal: ScenePortal, problems: PackedStringArray) -> void:
	var portal_name := String(portal.name)
	if portal.target_location_id == &"":
		problems.append("location '%s' portal '%s' must use a stable target location id" % [source_location.id, portal_name])
		return
	var target_location := registry.get_entry(WorldLocationData.KIND, portal.target_location_id) as WorldLocationData
	if target_location == null:
		problems.append("location '%s' portal '%s' references unknown target location '%s'" % [source_location.id, portal_name, portal.target_location_id])
		return
	if not spawn_ids.has(String(target_location.id)):
		problems.append("location '%s' portal '%s' target location '%s' has no valid PackedScene" % [source_location.id, portal_name, portal.target_location_id])
		return
	var resolved_spawn := portal.target_spawn_id if portal.target_spawn_id != &"" else target_location.default_spawn_id
	var target_spawns: Dictionary = spawn_ids[String(target_location.id)]
	if resolved_spawn == &"" or not target_spawns.has(String(resolved_spawn)):
		problems.append("location '%s' portal '%s' target spawn '%s' is missing from location '%s'" % [source_location.id, portal_name, resolved_spawn, portal.target_location_id])

static func _collect_persistent_keys(node: Node, location: WorldLocationData, key_owners: Dictionary, problems: PackedStringArray) -> void:
	if node.has_method(&"get_persistent_keys"):
		var holder := "location '%s' node '%s'" % [location.id, node.name]
		for key: String in node.call(&"get_persistent_keys"):
			if key_owners.has(key):
				problems.append("persistent state key '%s' is shared by %s and %s" % [key, key_owners[key], holder])
			else:
				key_owners[key] = holder
	for child: Node in node.get_children():
		_collect_persistent_keys(child, location, key_owners, problems)

static func _collect_tallies(node: Node, location: WorldLocationData, counts: Dictionary, totals: Dictionary) -> void:
	if node.has_method(&"get_tally_counts"):
		var added: Dictionary = node.call(&"get_tally_counts")
		for flag: Variant in added:
			counts[flag] = int(counts.get(flag, 0)) + int(added[flag])
	if node.has_method(&"get_tally_totals"):
		var shown: Dictionary = node.call(&"get_tally_totals")
		for flag: Variant in shown:
			var by_total: Dictionary = totals.get_or_add(flag, {})
			by_total.get_or_add(int(shown[flag]), "location '%s' node '%s'" % [location.id, node.name])
	for child: Node in node.get_children():
		_collect_tallies(child, location, counts, totals)

## The spawn points under `root` (`WorldSpawnPoint`), as spawn id -> how
## many.
static func spawn_counts_in(root: Node) -> Dictionary:
	var counts: Dictionary = {}
	_collect_spawn_counts(root, counts)
	return counts

## The portals under `root` (`ScenePortal`), in the tree's order.
static func portals_in(root: Node) -> Array[ScenePortal]:
	var portals: Array[ScenePortal] = []
	_collect_portals(root, portals)
	return portals

## How many nodes under `root`, itself among them, are in `group`.
static func count_in_group(root: Node, group: StringName) -> int:
	var count := 1 if root.is_in_group(group) else 0
	for child: Node in root.get_children():
		count += count_in_group(child, group)
	return count

static func _collect_spawn_counts(node: Node, counts: Dictionary) -> void:
	if node is WorldSpawnPoint:
		var key := String((node as WorldSpawnPoint).spawn_id)
		counts[key] = int(counts.get(key, 0)) + 1
	for child: Node in node.get_children():
		_collect_spawn_counts(child, counts)

static func _collect_portals(node: Node, portals: Array[ScenePortal]) -> void:
	if node is ScenePortal:
		portals.append(node as ScenePortal)
	for child: Node in node.get_children():
		_collect_portals(child, portals)
