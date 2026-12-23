class_name RegionTestCase
extends TestCase
## Shared placement checks for a region of the ashvale map (F8 Coldmarch, F9
## Sunfall Vale; tests/test_<region>.gd): its outpost (a Towns marker, a spawn
## point and a Forge), markers on level open ground, camps at the region's
## gear scores (harder to the north) whose reach never touches a town, spawn
## or station, its nodes' tier, roads from the passes, water, a landmark seen
## from a pass, and everything reachable on an enemy navmesh baked from the
## map's colliders (Recast, like EnemyNavigation, but one mesh over the
## region). No test_ methods here: the runner only runs tests/test_*.gd.

## Meters a camp's leash + reach keeps clear of a town, spawn point or station.
const CAMP_MARGIN := 15.0


func region(id: String) -> RegionRules.Region:
	return RegionRules.for_map("ashvale").by_id(id)


func in_region(r: RegionRules.Region, node: Node3D) -> bool:
	return r.contains(Vector2(node.position.x, node.position.z))


func town_named(map: GameMap, town_name: String) -> Marker3D:
	for marker in map.markers("Towns"):
		if String(marker.get_meta("name", "")) == town_name:
			return marker
	return null


## Every marker of the map's groups inside `r`.
func markers_in(map: GameMap, r: RegionRules.Region) -> Array[Marker3D]:
	var out: Array[Marker3D] = []
	for group in GameMap.MARKER_GROUPS:
		for marker in map.markers(group):
			if in_region(r, marker):
				out.append(marker)
	return out


## A Towns marker named `town_name` in the region with a Forge and a spawn
## point at it, and Recall from each of `recall_from` going there.
func check_outpost(region_id: String, town_name: String, recall_from: Array) -> void:
	var map := GameMap.instantiate_map("ashvale")
	var r := region(region_id)
	assert_true(r != null, "data/regions.cfg has %s" % region_id)
	var town := town_named(map, town_name)
	assert_true(town != null, "a Towns marker named %s" % town_name)
	if r == null or town == null:
		map.free()
		return
	assert_true(in_region(r, town), "%s is in %s" % [town_name, r.name])
	var forge := false
	for marker in map.markers("Stations"):
		if String(marker.get_meta("kind", "")) == "forge" and marker.position.distance_to(town.position) < 20.0:
			forge = true
	assert_true(forge, "a Forge at %s" % town_name)
	var spawn := false
	for marker in map.markers("PlayerSpawns"):
		spawn = spawn or (in_region(r, marker) and marker.position.distance_to(town.position) < 10.0)
	assert_true(spawn, "a spawn point at %s" % town_name)
	var towns := PackedVector3Array()
	for marker in map.markers("Towns"):
		towns.append(marker.position)
	var index := map.markers("Towns").find(town)
	for p: Vector3 in recall_from:
		assert_eq(RecallRules.nearest_town(towns, p), index, "recall from %s" % p)
	assert_eq(RecallRules.nearest_town(towns, Vector3(0, 0, 60)), 0, "Ashvale recalls to Ashvale Hold")
	map.free()


## Nodes, spawns, stations, towns and camps on level ground away from water,
## props and decor colliders. Markers with
## metadata/wading stand in the water, on a narrow bank or indoors on purpose.
func check_level_open_ground(region_id: String, min_markers: int) -> void:
	var map := GameMap.instantiate_map("ashvale")
	var r := region(region_id)
	var s := (map.get_node("Terrain") as Terrain).shape()
	var decor := map.get_node("Decor") as MapDecor
	decor.rebuild()
	var markers := markers_in(map, r)
	assert_true(markers.size() >= min_markers, "%d markers in %s" % [markers.size(), r.name])
	for marker in markers:
		if marker.get_meta("wading", false):
			continue
		var p := marker.position
		var label := "%s at (%d, %d)" % [marker.name, p.x, p.z]
		for d: Vector2 in [Vector2.ZERO, Vector2(2.5, 0), Vector2(-2.5, 0), Vector2(0, 2.5), Vector2(0, -2.5)]:
			assert_true(s.surface_normal(p.x + d.x, p.z + d.y).y > 0.85, label + ": level ground around it")
		assert_true(s.shore_distance(p.x, p.z) > 6.0, label + ": out of the water")
		for i in s.streams.size():
			if marker.has_meta("on_stream"):  # it belongs there (the head gate): only on the bank
				assert_true(s.stream_offset(i, p.x, p.z) > float(s.streams[i][3]), label + ": off stream %d's bank" % i)
				continue
			assert_true(s.stream_offset(i, p.x, p.z) > 6.0, label + ": out of stream %d" % i)
		for prop: Node in map.get_node(GameMap.PROPS).get_children():
			var body := prop as Node3D
			if body == null or (body.position - p).length() > 30.0:
				continue
			var size: Vector3 = body.get("size") if body.get("size") is Vector3 else Vector3.ONE
			var local := body.transform.affine_inverse() * Vector3(p.x, body.position.y, p.z)
			var clear := absf(local.x) > size.x / 2.0 + 1.0 or absf(local.z) > size.z / 2.0 + 1.0
			# An outpost's spawn point and town stand on its brazier like Ashvale Hold's.
			if body is MapProp and (body as MapProp).kind == "brazier" and marker.get_parent().name in ["PlayerSpawns", "Towns"]:
				clear = true
			assert_true(clear, "%s: outside %s's collider" % [label, prop.name])
		for t in decor.trees:
			assert_true(Vector2(t.x - p.x, t.z - p.z).length() > 0.35 * t.w + 1.5, label + ": clear of a tree at (%d, %d)" % [t.x, t.z])
		for rock in decor.rocks:
			assert_true(Vector2(rock.x - p.x, rock.z - p.z).length() > 1.0 * rock.w + 1.5, label + ": clear of a rock at (%d, %d)" % [rock.x, rock.z])
	map.free()


## Tier gear scores (harder north of `north_z`: the northern camps' average
## at least 30 higher), at least `min_camps` camps of `min_kinds` kinds, and
## no camp's leash plus reach comes near a town, spawn point or station.
func check_camps(region_id: String, min_camps: int, min_kinds: int, north_z: float) -> void:
	var map := GameMap.instantiate_map("ashvale")
	var r := region(region_id)
	var camps := {}
	var kinds := {}
	for marker in map.markers("EnemySpawns"):
		if not in_region(r, marker):
			continue
		var label := String(marker.name)
		assert_true(marker.has_meta("gear_score"), label + ": its own gear score")
		var gs := int(marker.get_meta("gear_score", r.default_gear_score))
		assert_true(gs >= r.gs_min and gs <= r.gs_max, "%s: GS %d in %s's band" % [label, gs, r.name])
		var camp := String(marker.get_meta("camp", ""))
		assert_false(camp.is_empty(), label + ": in a camp")
		if not camps.has(camp):
			camps[camp] = []
		camps[camp].append([marker.position, gs])
		kinds[String(marker.get_meta("kind", ""))] = true
	assert_true(camps.size() >= min_camps, "%d camps" % camps.size())
	assert_true(kinds.size() >= min_kinds, "%d kinds" % kinds.size())
	var north := [0.0, 0]
	var south := [0.0, 0]
	for camp: String in camps:
		for entry: Array in camps[camp]:
			var side: Array = north if (entry[0] as Vector3).z < north_z else south
			side[0] += float(entry[1])
			side[1] += 1
	assert_true(north[1] > 0 and south[1] > 0, "camps north and south")
	if north[1] > 0 and south[1] > 0:
		assert_true(north[0] / north[1] > south[0] / south[1] + 30.0, "the north is harder")
	# No camp reaches a town, spawn point or station (this region's camps, and
	# any camp near it).
	var safe: Array[Marker3D] = map.markers("Towns") + map.markers("PlayerSpawns") + map.markers("Stations")
	for marker in map.markers("EnemySpawns"):
		if not in_region(r, marker) and marker.position.z > r.rect.end.y + 60.0:
			continue
		var params := EnemyParams.for_kind(String(marker.get_meta("kind", "husk")))
		if params.stationary:
			continue
		var reach := params.leash_range + maxf(params.aggro_range, params.attack_range) + CAMP_MARGIN
		for place in safe:
			var d := Vector2(place.position.x - marker.position.x, place.position.z - marker.position.z).length()
			assert_true(d > reach, "%s's leash and reach (%.0f m) clear of %s (%.0f m)" % [marker.name, reach, place.name, d])
	map.free()


## Every node in the region is of `tier`; ore, wood and fiber, at least
## `min_each` of each.
func check_nodes(region_id: String, tier: int, min_each: int) -> void:
	var map := GameMap.instantiate_map("ashvale")
	var r := region(region_id)
	var by_kind := {}
	for marker in map.markers("GatherNodes"):
		if not in_region(r, marker):
			continue
		var kind := GatherNodeParams.get_kind(String(marker.get_meta("kind", "")))
		assert_true(kind != null and kind.tier == tier, "%s: a tier %d node" % [marker.name, tier])
		if kind:
			by_kind[kind.id] = int(by_kind.get(kind.id, 0)) + 1
	assert_eq(by_kind.size(), 3, "ore, wood and fiber")
	for id: String in by_kind:
		assert_true(int(by_kind[id]) >= min_each, "%d %s nodes" % [by_kind[id], id])
	map.free()


## A road through each of `passes` (Terrain/Passes markers) that reaches the
## town, a road within 45 m of every camp, at least `min_ponds` ponds, and a
## prop at least `landmark_height` m tall whose top is seen (no ground in the
## way) from eye height at each of `eyes` (x/z points on the pass roads).
## `off_road`: camps no road leads to on purpose.
func check_roads_water_landmark(region_id: String, town_name: String, passes: Array,
		min_ponds: int, eyes: Array, landmark_height: float, off_road: Array = []) -> void:
	var map := GameMap.instantiate_map("ashvale")
	var r := region(region_id)
	var s := (map.get_node("Terrain") as Terrain).shape()
	var town := town_named(map, town_name)
	var outpost := Vector2(town.position.x, town.position.z)
	for pass_name: String in passes:
		var gap := map.get_node("Terrain/Passes/" + pass_name) as Node3D
		var through := Vector2(gap.position.x, gap.position.z)
		var found := false
		for road: Array in s.roads:
			var points: PackedVector2Array = road[0]
			var at_pass := TerrainShape._line_distance(points, through) < 3.0
			var at_town := false
			for p in points:
				at_town = at_town or p.distance_to(outpost) < 3.0
			found = found or (at_pass and at_town)
		assert_true(found, "a road from %s to %s" % [pass_name, town_name])
	for marker in map.markers("EnemySpawns"):
		if in_region(r, marker) and not String(marker.get_meta("camp", "")) in off_road:
			assert_true(s.road_distance(marker.position.x, marker.position.z) < 45.0, "%s: a road leads near" % marker.name)
	var ponds := 0
	for water: Array in s.waters:
		ponds += 1 if r.contains(water[0]) else 0
	assert_true(ponds >= min_ponds, "%d ponds in %s" % [ponds, r.name])
	for eye_xz: Vector2 in eyes:
		var eye := Vector3(eye_xz.x, s.surface_height(eye_xz.x, eye_xz.y) + 1.7, eye_xz.y)
		var seen := false
		for prop: Node in map.get_node(GameMap.PROPS).get_children():
			var body := prop as MapProp
			if body == null or body.size.y < landmark_height or not in_region(r, body):
				continue
			var base := Vector3(body.position.x, s.surface_height(body.position.x, body.position.z), body.position.z)
			var top := base + Vector3.UP * body.size.y * 0.9
			var clear := true
			for k in range(1, 200):
				var p := eye.lerp(top, k / 200.0)
				clear = clear and s.surface_height(p.x, p.z) < p.y - 0.5
			seen = seen or clear
		assert_true(seen, "a landmark %.0f m or taller seen from %s" % [landmark_height, eye_xz])
	map.free()


## Every marker in the region is on one connected enemy navmesh with the
## outpost's spawn point. A real Recast bake of the map's layer-1 colliders
## over the region (0.5 m cells rather than the game's 0.25 m, to keep the
## test around a second; the agent radius rounds up to 1 m, a little
## stricter). Gathering nodes' own colliders aren't in it (GatheringSystem
## adds them), so a node counts as reached when the mesh comes within 3 m.
func check_reachable(region_id: String, town_name: String) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var map := GameMap.instantiate_map("ashvale")
	tree.root.add_child(map)
	var r := region(region_id)
	var mesh := NavigationMesh.new()
	mesh.cell_size = 0.5
	mesh.cell_height = 0.25
	mesh.agent_radius = ceilf(Tuning.get_value("navigation", "navmesh", "agent_radius") / mesh.cell_size - 0.001) * mesh.cell_size
	mesh.agent_height = ceilf(Tuning.get_value("navigation", "navmesh", "agent_height") / mesh.cell_height - 0.001) * mesh.cell_height
	mesh.agent_max_climb = floorf(Tuning.get_value("navigation", "navmesh", "agent_max_climb") / mesh.cell_height + 0.001) * mesh.cell_height
	mesh.agent_max_slope = Tuning.get_value("navigation", "navmesh", "agent_max_slope")
	mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	mesh.geometry_collision_mask = 1
	var source := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(mesh, source, map)
	var area := r.rect.intersection((map.get_node("Terrain") as Terrain).shape().bounds().grow(-30.0))
	mesh.filter_baking_aabb = AABB(Vector3(area.position.x, -60.0, area.position.y), Vector3(area.size.x, 160.0, area.size.y))
	NavigationServer3D.bake_from_source_geometry_data(mesh, source)
	var vertices := mesh.get_vertices()
	var count := mesh.get_polygon_count()
	assert_true(count > 100, "%d polygons" % count)
	# Polygons joined through shared vertices: one id per connected piece.
	var parent := PackedInt32Array()
	parent.resize(vertices.size())
	for i in vertices.size():
		parent[i] = i
	for i in count:
		var polygon := mesh.get_polygon(i)
		for k in range(1, polygon.size()):
			_union(parent, polygon[0], polygon[k])
	# Polygons by 8 m grid square, for the nearest-mesh lookups.
	var grid := {}
	for i in count:
		var polygon := mesh.get_polygon(i)
		var box := Rect2(Vector2(vertices[polygon[0]].x, vertices[polygon[0]].z), Vector2.ZERO)
		for index in polygon:
			box = box.expand(Vector2(vertices[index].x, vertices[index].z))
		for gx in range(floori(box.position.x / 8.0), floori(box.end.x / 8.0) + 1):
			for gz in range(floori(box.position.y / 8.0), floori(box.end.y / 8.0) + 1):
				var key := Vector2i(gx, gz)
				if not grid.has(key):
					grid[key] = []
				(grid[key] as Array).append(i)
	var town := town_named(map, town_name)
	var home := _piece_near(mesh, vertices, parent, grid, town.position, 4.0)
	assert_true(home >= 0, "the mesh reaches %s" % town_name)
	for marker in markers_in(map, r):
		var within := 3.0 if marker.get_parent().name == "GatherNodes" else 2.0
		var piece := _piece_near(mesh, vertices, parent, grid, marker.position, within, home)
		assert_eq(piece, home, "%s at (%d, %d) reachable from %s" % [marker.name, marker.position.x, marker.position.z, town_name])
	map.free()


func _find(parent: PackedInt32Array, i: int) -> int:
	while parent[i] != i:
		parent[i] = parent[parent[i]]
		i = parent[i]
	return i


func _union(parent: PackedInt32Array, a: int, b: int) -> void:
	var ra := _find(parent, a)
	var rb := _find(parent, b)
	if ra != rb:
		parent[ra] = rb


## The piece (root vertex) of a polygon within `within` m of `point`
## (horizontally, at about its height): `prefer`'s if one is, else any; -1 if none.
func _piece_near(mesh: NavigationMesh, vertices: PackedVector3Array, parent: PackedInt32Array,
		grid: Dictionary, point: Vector3, within: float, prefer := -1) -> int:
	var p := Vector2(point.x, point.z)
	var found := -1
	for gx in range(floori((p.x - within) / 8.0), floori((p.x + within) / 8.0) + 1):
		for gz in range(floori((p.y - within) / 8.0), floori((p.y + within) / 8.0) + 1):
			for i: int in grid.get(Vector2i(gx, gz), []):
				var polygon := mesh.get_polygon(i)
				var outline := PackedVector2Array()
				var height := 0.0
				for index in polygon:
					outline.append(Vector2(vertices[index].x, vertices[index].z))
					height += vertices[index].y / polygon.size()
				if absf(height - point.y) > 2.5:
					continue
				if not _within(outline, p, within):
					continue
				var piece := _find(parent, polygon[0])
				if piece == prefer:
					return piece
				found = piece
	return found


static func _within(outline: PackedVector2Array, p: Vector2, distance: float) -> bool:
	if Geometry2D.is_point_in_polygon(p, outline):
		return true
	for k in outline.size():
		var a := outline[k]
		var b := outline[(k + 1) % outline.size()]
		if Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p) <= distance:
			return true
	return false
