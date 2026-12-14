extends TestCase
## Coldmarch (build order F8), the tier 2 region north of Ashvale on the
## ashvale map (data/regions.cfg [region_coldmarch]): its outpost (Coldmarch
## Watch: a Towns marker, a spawn point and a Forge), camps of today's kinds at
## tier 2 gear scores, tier 2 nodes, water, roads and a landmark. Placement
## rules: markers on level, open ground; camps' reach never touching the
## outpost; everything reachable on an enemy navmesh baked from the map's
## colliders (Recast, like EnemyNavigation, but one mesh over the region).

const TOWN_NAME := "Coldmarch Watch"
## Meters a camp's leash + reach keeps clear of a town, spawn point or station.
const CAMP_MARGIN := 15.0


func _region() -> RegionRules.Region:
	return RegionRules.for_map("ashvale").by_id("coldmarch")


func _in(region: RegionRules.Region, node: Node3D) -> bool:
	return region.contains(Vector2(node.position.x, node.position.z))


func _town(map: GameMap) -> Marker3D:
	for marker in map.markers("Towns"):
		if String(marker.get_meta("name", "")) == TOWN_NAME:
			return marker
	return null


## Every marker of the map's groups inside `region`.
func _markers_in(map: GameMap, region: RegionRules.Region) -> Array[Marker3D]:
	var out: Array[Marker3D] = []
	for group in GameMap.MARKER_GROUPS:
		for marker in map.markers(group):
			if _in(region, marker):
				out.append(marker)
	return out


func test_coldmarch_has_its_outpost() -> void:
	var map := GameMap.instantiate_map("ashvale")
	var region := _region()
	assert_true(region != null, "data/regions.cfg has Coldmarch")
	var town := _town(map)
	assert_true(town != null, "a Towns marker named %s" % TOWN_NAME)
	if region == null or town == null:
		map.free()
		return
	assert_true(_in(region, town), "the Watch is in Coldmarch")
	var forge := false
	for marker in map.markers("Stations"):
		if String(marker.get_meta("kind", "")) == "forge" and marker.position.distance_to(town.position) < 20.0:
			forge = true
	assert_true(forge, "a Forge at the Watch")
	var spawn := false
	for marker in map.markers("PlayerSpawns"):
		spawn = spawn or (_in(region, marker) and marker.position.distance_to(town.position) < 10.0)
	assert_true(spawn, "a spawn point at the Watch")
	# Recall goes to the Watch from anywhere in Coldmarch's south, and still to
	# Ashvale Hold from Ashvale.
	var towns := PackedVector3Array()
	for marker in map.markers("Towns"):
		towns.append(marker.position)
	var watch := map.markers("Towns").find(town)
	for p: Vector3 in [Vector3(-200, 0, -450), Vector3(40, 0, -300), Vector3(-110, 0, -260)]:
		assert_eq(RecallRules.nearest_town(towns, p), watch, "recall from %s" % p)
	assert_eq(RecallRules.nearest_town(towns, Vector3(0, 0, 60)), 0, "Ashvale recalls to Ashvale Hold")
	map.free()


## Nodes, spawns, stations, towns and camps on level ground away from water,
## props and decor colliders.
func test_coldmarch_markers_stand_on_level_open_ground() -> void:
	var map := GameMap.instantiate_map("ashvale")
	var region := _region()
	var s := (map.get_node("Terrain") as Terrain).shape()
	var decor := map.get_node("Decor") as MapDecor
	decor.rebuild()
	var markers := _markers_in(map, region)
	assert_true(markers.size() >= 40, "%d markers in Coldmarch" % markers.size())
	for marker in markers:
		var p := marker.position
		var label := "%s at (%d, %d)" % [marker.name, p.x, p.z]
		for d: Vector2 in [Vector2.ZERO, Vector2(2.5, 0), Vector2(-2.5, 0), Vector2(0, 2.5), Vector2(0, -2.5)]:
			assert_true(s.surface_normal(p.x + d.x, p.z + d.y).y > 0.85, label + ": level ground around it")
		assert_true(s.shore_distance(p.x, p.z) > 6.0, label + ": out of the water")
		for prop: Node in map.get_node(GameMap.PROPS).get_children():
			var body := prop as Node3D
			if body == null or (body.position - p).length() > 30.0:
				continue
			var size: Vector3 = body.get("size") if body.get("size") is Vector3 else Vector3.ONE
			var local := body.transform.affine_inverse() * Vector3(p.x, body.position.y, p.z)
			var clear := absf(local.x) > size.x / 2.0 + 1.0 or absf(local.z) > size.z / 2.0 + 1.0
			# The Watch's spawn point and town stand on its brazier like Ashvale Hold's.
			if body is MapProp and (body as MapProp).kind == "brazier" and marker.get_parent().name in ["PlayerSpawns", "Towns"]:
				clear = true
			assert_true(clear, "%s: outside %s's collider" % [label, prop.name])
		for t in decor.trees:
			assert_true(Vector2(t.x - p.x, t.z - p.z).length() > 0.35 * t.w + 1.5, label + ": clear of a tree at (%d, %d)" % [t.x, t.z])
		for r in decor.rocks:
			assert_true(Vector2(r.x - p.x, r.z - p.z).length() > 1.0 * r.w + 1.5, label + ": clear of a rock at (%d, %d)" % [r.x, r.z])
	map.free()


## Tier 2 gear scores (harder to the north), several kinds, and no camp's
## leash plus reach comes near a town, spawn point or station.
func test_coldmarch_camps() -> void:
	var map := GameMap.instantiate_map("ashvale")
	var region := _region()
	var camps := {}
	var kinds := {}
	for marker in map.markers("EnemySpawns"):
		if not _in(region, marker):
			continue
		var label := String(marker.name)
		assert_true(marker.has_meta("gear_score"), label + ": its own gear score")
		var gs := int(marker.get_meta("gear_score", region.default_gear_score))
		assert_true(gs >= region.gs_min and gs <= region.gs_max, "%s: GS %d in Coldmarch's band" % [label, gs])
		var camp := String(marker.get_meta("camp", ""))
		assert_false(camp.is_empty(), label + ": in a camp")
		if not camps.has(camp):
			camps[camp] = []
		camps[camp].append([marker.position, gs])
		kinds[String(marker.get_meta("kind", ""))] = true
	assert_true(camps.size() >= 6, "%d camps" % camps.size())
	assert_true(kinds.size() >= 4, "every camp kind")
	# Harder further north: the northern camps' average gear score is higher.
	var north := [0.0, 0]
	var south := [0.0, 0]
	for camp: String in camps:
		for entry: Array in camps[camp]:
			var side: Array = north if (entry[0] as Vector3).z < -420.0 else south
			side[0] += float(entry[1])
			side[1] += 1
	assert_true(north[1] > 0 and south[1] > 0, "camps north and south")
	if north[1] > 0 and south[1] > 0:
		assert_true(north[0] / north[1] > south[0] / south[1] + 30.0, "the north is harder")
	# No camp reaches a town, spawn point or station (Coldmarch's camps, and
	# any camp near Coldmarch's own).
	var safe: Array[Marker3D] = map.markers("Towns") + map.markers("PlayerSpawns") + map.markers("Stations")
	for marker in map.markers("EnemySpawns"):
		if not _in(region, marker) and marker.position.z > region.rect.end.y + 60.0:
			continue
		var params := EnemyParams.for_kind(String(marker.get_meta("kind", "husk")))
		if params.stationary:
			continue
		var reach := params.leash_range + maxf(params.aggro_range, params.attack_range) + CAMP_MARGIN
		for place in safe:
			var d := Vector2(place.position.x - marker.position.x, place.position.z - marker.position.z).length()
			assert_true(d > reach, "%s's leash and reach (%.0f m) clear of %s (%.0f m)" % [marker.name, reach, place.name, d])
	map.free()


func test_coldmarch_has_tier_2_nodes() -> void:
	var map := GameMap.instantiate_map("ashvale")
	var region := _region()
	var by_kind := {}
	for marker in map.markers("GatherNodes"):
		if not _in(region, marker):
			continue
		var kind := GatherNodeParams.get_kind(String(marker.get_meta("kind", "")))
		assert_true(kind != null and kind.tier == 2, "%s: a tier 2 node" % marker.name)
		if kind:
			by_kind[kind.id] = int(by_kind.get(kind.id, 0)) + 1
	assert_eq(by_kind.size(), 3, "ore, wood and fiber")
	for id: String in by_kind:
		assert_true(int(by_kind[id]) >= 5, "%d %s nodes" % [by_kind[id], id])
	map.free()


## Roads from both northern passes to the Watch and on to every camp, a pond,
## and a landmark tall enough to see from the North Pass.
func test_coldmarch_roads_water_and_landmark() -> void:
	var map := GameMap.instantiate_map("ashvale")
	var region := _region()
	var s := (map.get_node("Terrain") as Terrain).shape()
	var town := _town(map)
	var watch := Vector2(town.position.x, town.position.z)
	for pass_name in ["NorthPass", "NorthWestPass"]:
		var gap := map.get_node("Terrain/Passes/" + pass_name) as Node3D
		var through := Vector2(gap.position.x, gap.position.z)
		var found := false
		for road: Array in s.roads:
			var points: PackedVector2Array = road[0]
			var at_pass := TerrainShape._line_distance(points, through) < 3.0
			var at_watch := false
			for p in points:
				at_watch = at_watch or p.distance_to(watch) < 3.0
			found = found or (at_pass and at_watch)
		assert_true(found, "a road from %s to the Watch" % pass_name)
	for marker in map.markers("EnemySpawns"):
		if _in(region, marker):
			assert_true(s.road_distance(marker.position.x, marker.position.z) < 45.0, "%s: a road leads near" % marker.name)
	var ponds := 0
	for water: Array in s.waters:
		ponds += 1 if region.contains(water[0]) else 0
	assert_true(ponds >= 1, "a pond in Coldmarch")
	# The landmark: a prop 8 m or taller whose top the North Pass sees (no
	# ground in the way of a line from eye height on the pass road).
	var eye_xz := Vector2(20, -215)
	var eye := Vector3(eye_xz.x, s.surface_height(eye_xz.x, eye_xz.y) + 1.7, eye_xz.y)
	var seen := false
	for prop: Node in map.get_node(GameMap.PROPS).get_children():
		var body := prop as MapProp
		if body == null or body.size.y < 8.0 or not _in(region, body):
			continue
		var base := Vector3(body.position.x, s.surface_height(body.position.x, body.position.z), body.position.z)
		var top := base + Vector3.UP * body.size.y * 0.9
		var clear := true
		for k in range(1, 200):
			var p := eye.lerp(top, k / 200.0)
			clear = clear and s.surface_height(p.x, p.z) < p.y - 0.5
		seen = seen or clear
	assert_true(seen, "a tall landmark seen from the North Pass")
	map.free()


## Every marker in Coldmarch is on one connected enemy navmesh with the
## Watch's spawn point. A real Recast bake of the map's layer-1 colliders over
## the region (0.5 m cells rather than the game's 0.25 m, to keep the test
## around a second; the agent radius rounds up to 1 m, a little stricter).
## Gathering nodes' own colliders aren't in it (GatheringSystem adds them), so
## a node counts as reached when the mesh comes within 3 m.
func test_coldmarch_is_reachable_on_the_navmesh() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var map := GameMap.instantiate_map("ashvale")
	tree.root.add_child(map)
	var region := _region()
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
	var area := region.rect.intersection((map.get_node("Terrain") as Terrain).shape().bounds().grow(-30.0))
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
	var town := _town(map)
	var home := _piece_near(mesh, vertices, parent, grid, town.position, 4.0)
	assert_true(home >= 0, "the mesh reaches the Watch")
	var markers := _markers_in(map, region)
	for marker in markers:
		var within := 3.0 if marker.get_parent().name == "GatherNodes" else 2.0
		var piece := _piece_near(mesh, vertices, parent, grid, marker.position, within, home)
		assert_eq(piece, home, "%s at (%d, %d) reachable from the Watch" % [marker.name, marker.position.x, marker.position.z])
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
