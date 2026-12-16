class_name EnemyNavigation
extends Node
## World/EnemyNav (server only): the walkable area enemies path on, Godot
## navigation meshes on the world's navigation map.
##
## Baked in square tiles (NavTiles; data/navigation.cfg [navmesh] tile_size):
## one NavigationMesh and one navigation region per tile, each baked from the
## tile's square plus a border (`filter_baking_aabb`, `border_size`), so its
## mesh reaches the tile's edges exactly and the map joins neighbours into one
## walkable area. All tiles are baked once at startup (bake_static) from the
## map's static colliders on the world layer (ground, crates; players, enemies
## and summoned walls are on other layers). A summoned wall that blocks enemies
## (Shield Wall: ZoneSystem._add_wall_body) is added with add_wall and taken out
## with remove_wall: only the tiles its footprint (+ agent_radius) touches are
## baked again, in the background (Recast on worker threads) from the cached
## static geometry plus every wall's footprint, and swapped in together once
## all are done. `version` follows the map's iteration id, so every EnemyPath
## asks for a new path once the swapped map is live. Until the first map sync
## find_path returns nothing (enemies walk straight). Baked without Recast's
## detail mesh ([navmesh] detail_heights): its overlapping triangle edges were
## Godot's "edge error(s)" warning; find_path moves its ends straight onto the
## surface (NavHeight) since that surface can sit off the ground.
##
## Tuning in data/navigation.cfg [navmesh] and [paths].

const FILE := "navigation"
## Below the wall's base, so its footprint reaches the ground surface.
const WALL_SINK := 0.3
## Cells of border past agent_radius around each tile's baking area (Recast's
## tile samples use 3).
const BORDER_EXTRA_CELLS := 3
## Recast's edge simplification must stay at or under 1 cell for tiles to meet.
const TILE_EDGE_MAX_ERROR := 1.0
## detail_sample_max_error (cell heights) when [navmesh] detail_heights is off:
## more than any height on the map, so Recast's detail mesh adds no sample
## points and each tile's triangles are its polygons' own corners only.
const NO_DETAIL_MAX_ERROR := 10000.0

## The navigation map's iteration id (changes when a new mesh is live).
var version := 0

# Counters (SUMMARY nav)
## Bake batches: the startup bake and every wall's rebake (one or more tiles).
var bakes := 0
## Tiles baked, startup included.
var tile_bakes := 0
var path_queries := 0
var walls_added := 0
var startup_bake_ms := 0.0
## Longest wall rebake (from its start to its tiles going live), ms.
var max_wall_bake_ms := 0.0
## Most tiles one wall rebake baked.
var max_wall_tiles := 0
var polygons := 0
## find_path's ends moved vertically onto the walkable area (NavHeight), and
## those left to Godot's nearest point (no surface within snap_height).
var snapped_ends := 0
var unsnapped_ends := 0

var _map := RID()
var _tiles: NavTiles
## Per tile (NavTiles.index_of): its region and its live mesh.
var _regions: Array[RID] = []
var _meshes: Array[NavigationMesh] = []
var _template: NavigationMesh
var _static_source: NavigationMeshSourceGeometryData3D
## The y range every tile bakes (the map's geometry, a little more).
var _bake_y := Vector2.ZERO
var _border := 0.0
## zone id -> [outline: PackedVector3Array, base y, height]
var _walls: Dictionary[int, Array] = {}
var _wall_padding := 0.0
## Tile index -> [vertices, polygons] of its live mesh, for NavHeight (built
## when first needed, dropped when the tile's mesh is swapped).
var _surfaces: Dictionary[int, Array] = {}
var _snap_height := 0.0
## Tile index -> mesh baking in the background (the current batch).
var _baking: Dictionary[int, NavigationMesh] = {}
var _bake_started_usec := 0
## Tiles a wall changed since the current batch started: baked next.
var _dirty: Dictionary[int, bool] = {}


## Bakes the walkable area from root's static colliders (synchronously, once).
func bake_static(root: Node3D) -> void:
	_map = root.get_world_3d().navigation_map
	# Tiles share their edges exactly, so the map joins them by those edges.
	# Edge connections (joining nearby, unshared edges) aren't needed, and
	# with ~170 regions they made every map update ~0.3 s slower on Ashvale.
	NavigationServer3D.map_set_use_edge_connections(_map, false)
	_template = NavigationMesh.new()
	# Must match the map's cells or the map refuses the mesh.
	_template.cell_size = NavigationServer3D.map_get_cell_size(_map)
	_template.cell_height = NavigationServer3D.map_get_cell_height(_map)
	# Whole cells, as Recast uses them (it warns about anything else).
	var cell := _template.cell_size
	var cell_y := _template.cell_height
	_template.agent_radius = ceilf(Tuning.get_value(FILE, "navmesh", "agent_radius") / cell - 0.001) * cell
	_template.agent_height = ceilf(Tuning.get_value(FILE, "navmesh", "agent_height") / cell_y - 0.001) * cell_y
	_template.agent_max_climb = floorf(Tuning.get_value(FILE, "navmesh", "agent_max_climb") / cell_y + 0.001) * cell_y
	_template.agent_max_slope = Tuning.get_value(FILE, "navmesh", "agent_max_slope")
	_template.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	_template.geometry_collision_mask = 1
	_template.edge_max_error = minf(_template.edge_max_error, TILE_EDGE_MAX_ERROR)
	if not Tuning.get_value(FILE, "navmesh", "detail_heights"):
		# Recast's detail triangles overlapped or nearly repeated an edge on
		# steep banks, which Godot's region sync reports as "edge error(s)"
		# (such an edge joins nothing). Without them the triangles are the
		# polygons' own, which never do.
		_template.detail_sample_max_error = NO_DETAIL_MAX_ERROR
	_snap_height = Tuning.get_value(FILE, "paths", "snap_height")
	_border = _template.agent_radius + BORDER_EXTRA_CELLS * cell
	_template.border_size = _border
	_wall_padding = Tuning.get_value(FILE, "navmesh", "wall_padding")
	_static_source = NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(_template, _static_source, root)
	var bounds := _static_source.get_bounds()
	_bake_y = Vector2(bounds.position.y - 1.0, bounds.end.y + 1.0)
	_tiles = NavTiles.make(Rect2(bounds.position.x, bounds.position.z, bounds.size.x, bounds.size.z),
			Tuning.get_value(FILE, "navmesh", "tile_size"), cell)
	var start := Time.get_ticks_usec()
	for row in _tiles.rows:
		for column in _tiles.columns:
			var tile := Vector2i(column, row)
			var mesh := _tile_mesh(tile)
			NavigationServer3D.bake_from_source_geometry_data(mesh, _static_source)
			var region := NavigationServer3D.region_create()
			NavigationServer3D.region_set_map(region, _map)
			NavigationServer3D.region_set_navigation_mesh(region, mesh)
			_regions.append(region)
			_meshes.append(mesh)
			polygons += mesh.get_polygon_count()
	startup_bake_ms = (Time.get_ticks_usec() - start) / 1000.0
	bakes += 1
	tile_bakes += _tiles.count()
	if LaunchArgs.has_flag("verbose"):
		print("[server] navigation mesh baked: %d tiles of %.1f m, %d polygons, %.1f ms" % [
				_tiles.count(), _tiles.tile_size, polygons, startup_bake_ms])


## A wall that blocks enemies went up: a box of `size` (x = width, z = depth)
## standing on `base`, turned `yaw` around Y. Bakes its tiles again.
func add_wall(id: int, base: Vector3, yaw: float, size: Vector3) -> void:
	var basis := Basis(Vector3.UP, yaw)
	var hx := size.x / 2.0 + _wall_padding
	var hz := size.z / 2.0 + _wall_padding
	var outline := PackedVector3Array()
	for corner: Vector2 in [Vector2(-hx, -hz), Vector2(hx, -hz), Vector2(hx, hz), Vector2(-hx, hz)]:
		outline.append(base + basis * Vector3(corner.x, 0.0, corner.y))
	_walls[id] = [outline, base.y - WALL_SINK, size.y + WALL_SINK]
	walls_added += 1
	_request_bake(outline)


## The wall `id` came down: bakes its tiles again without it.
func remove_wall(id: int) -> void:
	if _walls.has(id):
		var outline: PackedVector3Array = _walls[id][0]
		_walls.erase(id)
		_request_bake(outline)


## Corners of a walkable path from `from` to `to` (or the nearest walkable
## point to it). Empty before the first bake is live: walk straight.
func find_path(from: Vector3, to: Vector3) -> PackedVector3Array:
	if not _map.is_valid() or version == 0:
		return PackedVector3Array()
	path_queries += 1
	return NavigationServer3D.map_get_path(_map, _on_surface(from), _on_surface(to), true)


## `point` moved straight up or down onto the walkable area (the surface nearest
## its height within snap_height), else as it is (off the walkable area: Godot
## takes the nearest point).
func _on_surface(point: Vector3) -> Vector3:
	if _snap_height <= 0.0 or _tiles == null:
		return point
	var best := NAN
	for tile in _tiles.touching(Rect2(point.x, point.z, 0.0, 0.0)):
		var surface := _surface(_tiles.index_of(tile))
		var y := NavHeight.height_at(surface[0], surface[1], point.x, point.z, point.y, _snap_height)
		if not is_nan(y) and (is_nan(best) or absf(y - point.y) < absf(best - point.y)):
			best = y
	if is_nan(best):
		unsnapped_ends += 1
		return point
	snapped_ends += 1
	return Vector3(point.x, best, point.z)


## [vertices, polygons] of tile `index`'s live mesh.
func _surface(index: int) -> Array:
	if not _surfaces.has(index):
		var mesh := _meshes[index]
		var polygons: Array[PackedInt32Array] = []
		for i in mesh.get_polygon_count():
			polygons.append(mesh.get_polygon(i))
		_surfaces[index] = [mesh.get_vertices(), polygons]
	return _surfaces[index]


## A new EnemyPath on this navigation, with params' following tuning.
func new_path(params: EnemyParams) -> EnemyPath:
	return EnemyPath.new(find_path, params.repath_ticks, params.repath_distance,
			params.waypoint_reach, Tuning.get_value(FILE, "paths", "straight_tolerance"))


## True while a wall's tiles are baking or waiting to.
func is_rebaking() -> bool:
	return not _baking.is_empty() or not _dirty.is_empty()


func _physics_process(_delta: float) -> void:
	if not _map.is_valid():
		return
	version = NavigationServer3D.map_get_iteration_id(_map)
	if _baking.is_empty():
		return
	for mesh: NavigationMesh in _baking.values():
		if NavigationServer3D.is_baking_navigation_mesh(mesh):
			return
	# Every tile of the batch is done: swap them in together.
	var ms := (Time.get_ticks_usec() - _bake_started_usec) / 1000.0
	max_wall_bake_ms = maxf(max_wall_bake_ms, ms)
	max_wall_tiles = maxi(max_wall_tiles, _baking.size())
	for index: int in _baking:
		_meshes[index] = _baking[index]
		_surfaces.erase(index)
		NavigationServer3D.region_set_navigation_mesh(_regions[index], _baking[index])
	_baking.clear()
	if not _dirty.is_empty():
		_start_bake()


func _exit_tree() -> void:
	for region in _regions:
		NavigationServer3D.free_rid(region)
	_regions.clear()


## Marks the tiles a wall's outline touches (with agent_radius around it: the
## walkable area keeps that far from it) and bakes them, now or after the
## batch under way.
func _request_bake(outline: PackedVector3Array) -> void:
	if _template == null:
		return
	var margin := _template.agent_radius + _template.cell_size
	for tile in _tiles.touching(NavTiles.outline_rect(outline), margin):
		_dirty[_tiles.index_of(tile)] = true
	if _baking.is_empty() and not _dirty.is_empty():
		_start_bake()


func _start_bake() -> void:
	var source := _source_with_walls()
	_bake_started_usec = Time.get_ticks_usec()
	for index: int in _dirty:
		var mesh := _tile_mesh(_tiles.tile_of(index))
		_baking[index] = mesh
		tile_bakes += 1
		NavigationServer3D.bake_from_source_geometry_data_async(mesh, source)
	bakes += 1
	_dirty.clear()


## An empty mesh with the tuning, baking only `tile`'s square and its border.
func _tile_mesh(tile: Vector2i) -> NavigationMesh:
	var mesh := _template.duplicate() as NavigationMesh
	var area := _tiles.baking_rect(tile, _border)
	mesh.filter_baking_aabb = AABB(Vector3(area.position.x, _bake_y.x, area.position.y),
			Vector3(area.size.x, _bake_y.y - _bake_y.x, area.size.y))
	return mesh


## The static geometry plus every wall's footprint (cut out with the agent
## radius around it, like a crate).
func _source_with_walls() -> NavigationMeshSourceGeometryData3D:
	var source := NavigationMeshSourceGeometryData3D.new()
	# merge, not set_vertices/set_indices: set_indices refuses a mesh with more
	# indices than vertex floats (shared vertices: a big terrain).
	source.merge(_static_source)
	for wall: Array in _walls.values():
		source.add_projected_obstruction(wall[0], wall[1], wall[2], false)
	return source


func print_summary() -> void:
	print("SUMMARY nav bakes=%d tiles=%d tile_bakes=%d polygons=%d startup_bake_ms=%.1f max_wall_bake_ms=%.1f max_wall_tiles=%d walls=%d path_queries=%d snapped_ends=%d unsnapped_ends=%d version=%d" % [
			bakes, _tiles.count() if _tiles else 0, tile_bakes, polygons, startup_bake_ms,
			max_wall_bake_ms, max_wall_tiles, walls_added, path_queries, snapped_ends,
			unsnapped_ends, version])
