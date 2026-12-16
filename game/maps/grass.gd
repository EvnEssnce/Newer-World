class_name MapGrass
extends Node3D
## Grass near the camera (G1d): low-poly tufts built in code, one MultiMesh
## per chunk of data/graphics.cfg [grass] chunk_size, only for the chunks
## within `radius` m of the camera, nearest first (at most chunks_per_frame
## started a frame, worked out on worker threads: WorkerThreadPool), freed
## as it moves. Where (GrassScatter, pure, unit tested) follows the
## ground's texture weights (TerrainShape.ground_weights: none on roads,
## stone or dirt flats, sand, mud, under water or on rock; less where
## frosted), never on slopes steeper than min_normal_y nor inside a
## house or prop. Tinted by the region's ground palette (RegionRules.
## ground_color), so Coldmarch's and Sunfall's grass match their ground.
##
## Client only and drawing only: GameMap adds it only on a client with a
## screen (`wanted`), never on the server, a headless client or in the
## editor; no colliders, no navmesh, nothing in PlayerState or snapshots. It
## draws on its own render layer (RENDER_LAYER), which MapImage's picture
## camera leaves out. The graphics preset turns it off (Low) or thins it
## (`set_quality`, from GraphicsQuality.apply).

## The render layer the grass draws on (layer 20): MapImage's camera skips it.
const RENDER_LAYER := 1 << 19
const SHADER := preload("res://game/maps/grass.gdshader")

## Palette (linear): the lush and the dry end of a blade's colour; the region
## palette tints both. A shade between, darker at the root.
const GRASS_LUSH := Color(0.27, 0.42, 0.2)
const GRASS_DRY := Color(0.36, 0.42, 0.21)
const ROOT_SHADE := 0.55
const TIP_SHADE := 1.15
## Blades per tuft, their lean outward (m per m of height) and how far from
## the tuft's centre they start (fraction of its width).
const BLADES := 5
const LEAN := 0.3
const SPREAD := 0.3
## Meters the roots sit below the ground (no gaps on slopes).
const SINK := 0.04

var _terrain: Terrain
var _shape: TerrainShape
var _scatter := GrassScatter.new()
var _regions: RegionRules
var _palette: RegionRules
var _bounds := Rect2()
var _frost_reach := Rect2()
var _height_offset := 0.0
## Houses and props: [inverse transform (map space → the prop's), half size x, half size z].
var _keep_out: Array = []
var _keep_out_grid := {}
var _mesh: ArrayMesh
var _material: ShaderMaterial
## Chunk → its MultiMeshInstance3D, or null for an empty one.
var _chunks := {}
## Chunk → its job on a worker thread ({chunk, scatter, result, task}).
var _pending := {}
## Jobs running at once at most.
const MAX_PENDING := 4
var _enabled := true
var _density := 1.0
var _radius := 50.0
var _per_frame := 2
var _min_normal_y := 0.8
var _frost_share := 0.35
var _tuning_version := -1
## Counters (perf notes): chunks built and the time their jobs took (µs,
## on worker threads).
var chunks_built := 0
var build_usec := 0
var max_build_usec := 0
## --perf-log: a "[client] grass" line every PERF_INTERVAL s.
var _perf_log := false
var _perf_next := 0.0
const PERF_INTERVAL := 5.0


## True on a machine that draws grass: a client with a screen, outside the
## editor, with [grass] enabled.
static func wanted() -> bool:
	if Engine.is_editor_hint() or DisplayServer.get_name() == "headless":
		return false
	return bool(Tuning.get_optional("graphics", "grass", "enabled", false))


## Sets the grass up over `terrain` (a sibling under World/Map).
func setup(terrain: Terrain) -> void:
	name = "Grass"
	_terrain = terrain
	_shape = terrain.shape()
	_bounds = _shape.bounds()
	_height_offset = terrain.position.y - SINK
	var map := get_parent() as GameMap
	if map and not map.map_id.is_empty():
		_regions = map.regions()
		if not _regions.palettes().is_empty():
			_palette = _regions
		var first := true
		for region in _regions.regions:
			if region.frost > 0.0:
				var r := region.rect.grow(_regions.palette_blend / 2.0 + 1.0)
				_frost_reach = r if first else _frost_reach.merge(r)
				first = false
		_collect_keep_out(map)
	_read_tuning()
	_perf_log = LaunchArgs.has_flag("perf-log")
	var values := GraphicsQuality.current_values()
	set_quality(bool(values.get("grass", true)), float(values.get("grass_density", 1.0)))


## Turns the grass on or off and sets its density multiplier (the graphics
## preset); a change rebuilds every chunk.
func set_quality(on: bool, density: float) -> void:
	density = maxf(density, 0.0)
	if on == _enabled and is_equal_approx(density, _density) \
			and not (_chunks.is_empty() and _pending.is_empty()):
		return
	_enabled = on
	_density = density
	_clear()
	set_process(on)


## Tufts drawn now (every built chunk's instances).
func instance_count() -> int:
	var n := 0
	for chunk: Vector2i in _chunks:
		var node: MultiMeshInstance3D = _chunks[chunk]
		if node:
			n += node.multimesh.instance_count
	return n


func chunk_count() -> int:
	return _chunks.size()


func _read_tuning() -> void:
	_tuning_version = Tuning.version
	var value := func(key: String, default: Variant) -> Variant:
		return Tuning.get_optional("graphics", "grass", key, default)
	_scatter.chunk_size = maxf(float(value.call("chunk_size", 16.0)), 2.0)
	_scatter.tufts_per_m2 = maxf(float(value.call("tufts_per_m2", 3.0)), 0.0)
	_scatter.sample_step = maxf(float(value.call("sample_step", 1.0)), 0.25)
	_scatter.height_min = float(value.call("height_min", 0.25))
	_scatter.height_max = maxf(float(value.call("height_max", 0.55)), _scatter.height_min)
	_scatter.width_min = float(value.call("width_min", 0.25))
	_scatter.width_max = maxf(float(value.call("width_max", 0.45)), _scatter.width_min)
	_scatter.seed_value = int(value.call("seed", 7))
	_radius = maxf(float(value.call("radius", 50.0)), 1.0)
	_per_frame = maxi(int(value.call("chunks_per_frame", 2)), 1)
	_min_normal_y = float(value.call("min_normal_y", 0.8))
	_frost_share = float(value.call("frost_share", 0.35))
	var fade := clampf(float(value.call("fade", 10.0)), 0.0, _radius)
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = SHADER
	_material.set_shader_parameter("wind_strength", float(value.call("wind_strength", 0.12)))
	_material.set_shader_parameter("wind_speed", float(value.call("wind_speed", 1.6)))
	_material.set_shader_parameter("wind_scale", float(value.call("wind_scale", 0.18)))
	_material.set_shader_parameter("fade_start", _radius - fade)
	_material.set_shader_parameter("fade_end", _radius)
	if _mesh == null:
		_mesh = tuft_mesh()
	_mesh.surface_set_material(0, _material)


func _process(_delta: float) -> void:
	if not _enabled or _shape == null:
		return
	if _tuning_version != Tuning.version:
		_read_tuning()
		_clear()
	_collect_finished()
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var at := Vector2(camera.global_position.x, camera.global_position.z)
	var size := _scatter.chunk_size
	# Free chunks a chunk past the radius (so standing on an edge doesn't
	# rebuild one back and forth).
	for chunk: Vector2i in _chunks.keys():
		if GrassScatter.chunk_distance(chunk, at, size) > _radius + size:
			var node: MultiMeshInstance3D = _chunks[chunk]
			if node:
				node.queue_free()
			_chunks.erase(chunk)
	# Start the nearest missing chunks on worker threads (at most
	# _per_frame a frame, MAX_PENDING at once).
	var started := 0
	for chunk in GrassScatter.chunks_near(at, _radius, size):
		if started >= _per_frame or _pending.size() >= MAX_PENDING:
			break
		if _chunks.has(chunk) or _pending.has(chunk):
			continue
		var job := {"chunk": chunk, "scatter": _job_scatter(), "result": {}}
		job["task"] = WorkerThreadPool.add_task(_compute.bind(job), false, "Grass chunk")
		_pending[chunk] = job
		started += 1
	if _perf_log and Time.get_ticks_msec() / 1000.0 >= _perf_next:
		_perf_next = Time.get_ticks_msec() / 1000.0 + PERF_INTERVAL
		print("[client] grass at (%d, %d): chunks=%d tufts=%d built=%d build_ms_avg=%.2f build_ms_max=%.2f (worker threads)"
				% [at.x, at.y, chunk_count(), instance_count(), chunks_built,
				build_usec / 1000.0 / maxi(chunks_built, 1), max_build_usec / 1000.0])


## A copy of the scatter settings for one job (a preset change mid-build
## can't reach a running thread).
func _job_scatter() -> GrassScatter:
	var s := GrassScatter.new()
	s.chunk_size = _scatter.chunk_size
	s.tufts_per_m2 = _scatter.tufts_per_m2
	s.density_multiplier = _density
	s.sample_step = _scatter.sample_step
	s.height_min = _scatter.height_min
	s.height_max = _scatter.height_max
	s.width_min = _scatter.width_min
	s.width_max = _scatter.width_max
	s.seed_value = _scatter.seed_value
	return s


## Makes the nodes of finished jobs (main thread).
func _collect_finished() -> void:
	for chunk: Vector2i in _pending.keys():
		var job: Dictionary = _pending[chunk]
		if not WorkerThreadPool.is_task_completed(job["task"]):
			continue
		WorkerThreadPool.wait_for_task_completion(job["task"])
		_pending.erase(chunk)
		_chunks[chunk] = _make_node(chunk, job["result"])


## Waits for every running job and drops its result.
func _drop_pending() -> void:
	for chunk: Vector2i in _pending:
		WorkerThreadPool.wait_for_task_completion(_pending[chunk]["task"])
	_pending.clear()


func _exit_tree() -> void:
	_drop_pending()


func _clear() -> void:
	_drop_pending()
	for chunk: Vector2i in _chunks:
		var node: MultiMeshInstance3D = _chunks[chunk]
		if node:
			node.queue_free()
	_chunks.clear()


## A worker thread: the chunk's tufts as a MultiMesh buffer (job "result":
## buffer, count, centre, usec). Reads only what setup() built (the terrain's
## shape, the regions, the keep-out boxes): nothing here changes after it.
func _compute(job: Dictionary) -> void:
	var start := Time.get_ticks_usec()
	var chunk: Vector2i = job["chunk"]
	var scatter: GrassScatter = job["scatter"]
	var size := scatter.chunk_size
	var result: Dictionary = job["result"]
	var origin := GrassScatter.chunk_origin(chunk, size)
	result["count"] = 0
	if _bounds.intersects(Rect2(origin.x, origin.z, size, size)):
		var tufts := scatter.blades(chunk, _density_at, _height_at)
		if not tufts.is_empty():
			var centre := origin + Vector3(size / 2.0, 0.0, size / 2.0)
			var lush := GRASS_LUSH
			var dry := GRASS_DRY
			if _palette:
				var xz := Vector2(centre.x, centre.z)
				lush = _palette.ground_color(xz, lush, _bounds)
				dry = _palette.ground_color(xz, dry, _bounds)
			result["centre"] = centre
			result["count"] = tufts.size() / GrassScatter.STRIDE
			result["buffer"] = GrassScatter.buffer(tufts, centre,
					func(shade: float) -> Color: return lush.lerp(dry, shade))
	result["usec"] = Time.get_ticks_usec() - start


## The chunk's node from its job's result (null if it has no tufts).
func _make_node(chunk: Vector2i, result: Dictionary) -> MultiMeshInstance3D:
	var spent: int = result.get("usec", 0)
	chunks_built += 1
	build_usec += spent
	max_build_usec = maxi(max_build_usec, spent)
	if int(result.get("count", 0)) == 0:
		return null
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _mesh
	mm.instance_count = result["count"]
	mm.buffer = result["buffer"]
	var node := MultiMeshInstance3D.new()
	node.name = "Chunk_%d_%d" % [chunk.x, chunk.y]
	node.multimesh = mm
	node.position = result["centre"]
	node.layers = RENDER_LAYER
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The shader shrinks tufts over the last `fade` m; past the radius (plus
	# the chunk's half diagonal) the chunk isn't drawn at all.
	node.visibility_range_end = _radius + _scatter.chunk_size * 0.71
	add_child(node)
	return node


## The grass density (0..1) at (x, z): the ground's grass weight (frost
## reduced), none on steep faces or in a house or prop.
func _density_at(x: float, z: float) -> float:
	if not _shape.has_point(x, z) or _in_keep_out(x, z):
		return 0.0
	var normal := _shape.surface_normal(x, z)
	if normal.y < _min_normal_y:
		return 0.0
	var p := Vector3(x, _shape.surface_height(x, z), z)
	var frost := 0.0
	if _regions and _frost_reach.has_point(Vector2(x, z)):
		frost = _regions.frost_at(Vector2(x, z), _bounds)
	return GrassScatter.density_from_weights(_shape.ground_weights(p, normal, frost),
			normal.y, _min_normal_y, _frost_share)


func _height_at(x: float, z: float) -> float:
	return _shape.surface_height(x, z) + _height_offset


## Houses (BlockoutBuilding), props (MapProp) and crafting stations (their
## colliders' footprint): no grass inside their box (plus a hand's width),
## looked up through a coarse grid.
func _collect_keep_out(map: Node) -> void:
	const MARGIN := 0.1
	var props := map.get_node_or_null(GameMap.PROPS)
	for prop: Node in props.get_children() if props else []:
		var size := Vector3.ZERO
		if prop is BlockoutBuilding:
			size = (prop as BlockoutBuilding).size
		elif prop is MapProp:
			size = (prop as MapProp).size
		else:
			continue
		_add_keep_out((prop as Node3D).transform, Vector2(size.x / 2.0 + MARGIN, size.z / 2.0 + MARGIN))
	# Crafting stations: their colliders' footprint (data/stations.cfg).
	var stations := map.get_node_or_null("Stations")
	if stations == null:
		return
	var defs := RecipeDefs.current()
	for marker: Node in stations.get_children():
		var def := defs.get_station(str(marker.get_meta("kind", ""))) if marker is Marker3D else null
		if def == null or def.colliders.is_empty():
			continue
		var area := CraftingStation.footprint(def.colliders)
		var xform := (marker as Node3D).transform
		var middle := area.get_center()
		xform.origin = xform * Vector3(middle.x, 0.0, middle.y)
		_add_keep_out(xform, area.size / 2.0 + Vector2.ONE * MARGIN)


## One keep-out box: `xform` at its middle, `half` its half sizes (x, z).
func _add_keep_out(xform: Transform3D, half: Vector2) -> void:
	const GRID := 16.0
	var index := _keep_out.size()
	_keep_out.append([xform.affine_inverse(), half.x, half.y])
	var reach := half.length()
	var lo := GrassScatter.chunk_of(xform.origin.x - reach, xform.origin.z - reach, GRID)
	var hi := GrassScatter.chunk_of(xform.origin.x + reach, xform.origin.z + reach, GRID)
	for gz in range(lo.y, hi.y + 1):
		for gx in range(lo.x, hi.x + 1):
			var key := Vector2i(gx, gz)
			if not _keep_out_grid.has(key):
				_keep_out_grid[key] = PackedInt32Array()
			(_keep_out_grid[key] as PackedInt32Array).append(index)


func _in_keep_out(x: float, z: float) -> bool:
	var cell: Variant = _keep_out_grid.get(GrassScatter.chunk_of(x, z, 16.0))
	if cell == null:
		return false
	for i: int in cell:
		var entry: Array = _keep_out[i]
		var local: Vector3 = (entry[0] as Transform3D) * Vector3(x, 0.0, z)
		if absf(local.x) <= entry[1] and absf(local.z) <= entry[2]:
			return true
	return false


## One tuft, 1 m wide and 1 m tall (instances scale it): BLADES blades, each
## a tapered quad and a tip triangle leaning outward, flat-shaded low-poly,
## vertex colour a grey shade from ROOT_SHADE to TIP_SHADE, UV.y = height
## (the shader's wind and fade). Fixed angles (no randomness): every machine
## builds the same.
static func tuft_mesh() -> ArrayMesh:
	var verts := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var normals := PackedVector3Array()
	# Per blade: angle (fraction of a turn), height (fraction), width (m per 1 m tuft).
	const SHAPE := [[0.0, 1.0, 0.16], [0.21, 0.78, 0.14], [0.43, 0.92, 0.15],
			[0.6, 0.7, 0.13], [0.79, 0.86, 0.15]]
	for i in BLADES:
		var spec: Array = SHAPE[i % SHAPE.size()]
		var a := float(spec[0]) * TAU
		var h := float(spec[1])
		var w := float(spec[2])
		var out := Vector3(sin(a), 0.0, cos(a))
		var side := Vector3(out.z, 0.0, -out.x)
		var base := out * SPREAD * 0.5
		var mid_h := h * 0.5
		var b0 := base - side * w / 2.0
		var b1 := base + side * w / 2.0
		var mid := base + out * LEAN * mid_h * 0.6 + Vector3.UP * mid_h
		var m0 := mid - side * w * 0.35
		var m1 := mid + side * w * 0.35
		var t := base + out * LEAN * h + Vector3.UP * h
		for p: Vector3 in [b0, b1, m1, b0, m1, m0, m0, m1, t]:
			verts.append(p)
			var shade := lerpf(ROOT_SHADE, TIP_SHADE, p.y)
			colors.append(Color(shade, shade, shade))
			uvs.append(Vector2(0.0, p.y))
			normals.append(Vector3.UP)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
