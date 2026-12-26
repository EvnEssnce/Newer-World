@tool
class_name Terrain
extends StaticBody3D
## A map's ground (layer 1, like every wall): a TerrainShape turned into a
## flat-shaded low-poly mesh and a matching collision shape, plus invisible
## walls around the edge. Built in code on every machine when the map loads
## (and in the editor: the Rebuild button after moving a marker).
##
## Shaped by marker children:
## - Hills/<Marker3D>: a hill (or a hollow) centred on the marker;
##   position.y = its height (m), metadata/radius (m).
## - Flats/<Marker3D>: a level area; metadata/radius (m), metadata/blend (m
##   of slope around it, default 8), metadata/ground ("grass", "dirt" or
##   "stone"). Its height is the ground's own at its centre, or position.y with
##   metadata/fixed_height = true. Spawn points, camps and the town sit on one;
##   an earlier flat wins where two overlap (its colour, and it's levelled last).
## - Ridges/<Node3D>/<Marker3D>...: a mountain ridge along its markers in
##   order, shaped like the edge mountains (e.g. between two regions);
##   metadata/height (m, default edge_height) and metadata/width (m from its
##   crest to its foot on either side, default 35) on the ridge node.
## - Passes/<Marker3D>: a gap through the ridges (where a road crosses);
##   metadata/radius (m with no ridge at all, default 14), metadata/blend (m
##   over which the ridge comes back, default 36).
## - Roads/<Node3D>/<Marker3D>...: a road through its markers in order
##   (colour only); metadata/width on the road node (m, default 4).
## - Waters/<Marker3D>: a pond or lake: its bed is carved into the ground
##   (MapWater draws the surface); metadata/radius (m, the shoreline on
##   average, default 10), metadata/depth (m of water at the deepest, default
##   1: wadeable, there's no swimming), metadata/bank (m of shore, default 4),
##   metadata/blend (m of slope to the natural ground, default 8),
##   metadata/wobble (how far the shoreline wanders, a fraction of the
##   radius, default 0.2). Its level is the lowest ground at its centre and
##   around its bank, or position.y with metadata/fixed_height = true. Keep it
##   off flats, roads and markers.
## - Streams/<Node3D>/<Marker3D>...: a shallow stream along its markers in
##   order, from the source down to the mouth (its surface only ever goes
##   down that way; into a pond, it ends at the pond's surface). On the
##   stream node: metadata/width (m of water, default 3), metadata/depth (m
##   in the middle, default 0.45: wadeable), metadata/bank (m, default 2),
##   metadata/blend (m, default 5), metadata/wobble (fraction of the half
##   width, default 0.3). The ground along it is split into 1 m cells.
##   Keep it off flats and markers; roads may cross it (fords).
##
## A region's palette (data/regions.cfg ground_tint, ground_tint_amount)
## shifts the ground's colours there (RegionRules.ground_color; visual only,
## the heights and collision don't change; not in the editor).
##
## Markers under the map's EnemySpawns, GatherNodes, Stations, PlayerSpawns and Towns
## are snapped onto this ground when the map loads (GameMap).

## Meters along x, and along z too unless `size_z` says otherwise.
@export var size := 400.0
## Meters along z (0 = square): a longer map keeps the same edge mountains.
@export var size_z := 0.0
## The ground's centre (x, z; m): the map needn't be centred on the origin
## (Ashvale stays where it was while the world grows north).
@export var center := Vector2.ZERO
## Meters per grid cell (bigger = coarser, more low-poly facets).
@export var cell := 4.0
@export var noise_seed := 1
## Meters: roughly how far the rolling noise goes up and down.
@export var noise_amplitude := 4.0
## Meters between noise hills (roughly).
@export var noise_wavelength := 90.0
## Meters from the centre along x where the edge mountains start (the same
## strip along every side of a map that isn't square), and their height.
@export var edge_start := 165.0
@export var edge_height := 40.0
## Meters: top of the invisible walls on the map's edge above the terrain's
## origin (0 = no walls). Raised when needed so the top stays at least
## EDGE_WALL_ABOVE m over the highest ground along the edge (edge_wall_span).
@export var boundary_wall_height := 80.0
@export_tool_button("Rebuild") var _rebuild_button := rebuild

## Meters the edge walls reach at least above the highest ground along the
## edge (a Vault launch peaks ~3.6 m), and below the lowest (no gap under them).
const EDGE_WALL_ABOVE := 6.0
const EDGE_WALL_BELOW := 2.0

var _shape: TerrainShape
var _built: Array[Node] = []
## True once the mesh carries texture weights and the texture material
## (TerrainTextures.wanted(): a client with a screen).
var _textured := false


func _ready() -> void:
	rebuild()


## The ground's maths (built on first use).
func shape() -> TerrainShape:
	if _shape == null:
		_shape = make_shape()
	return _shape


## The ground height at a point (map x/z: the terrain node sits at the map's origin).
func surface_height(x: float, z: float) -> float:
	return shape().surface_height(x, z) + position.y


## A fresh TerrainShape from the exports and marker children.
func make_shape() -> TerrainShape:
	var s := TerrainShape.new()
	s.size = size
	s.size_z = size_z
	s.center = center
	s.cell = cell
	s.noise_seed = noise_seed
	s.noise_amplitude = noise_amplitude
	s.noise_wavelength = noise_wavelength
	s.edge_start = edge_start
	s.edge_height = edge_height
	for marker in _markers("Hills"):
		s.hills.append([Vector2(marker.position.x, marker.position.z),
				float(marker.get_meta("radius", 20.0)), marker.position.y])
	for marker in _markers("Flats"):
		s.flats.append([Vector2(marker.position.x, marker.position.z),
				float(marker.get_meta("radius", 10.0)), float(marker.get_meta("blend", 8.0)),
				TerrainShape.quantize(marker.position.y) if marker.get_meta("fixed_height", false) else NAN,
				String(marker.get_meta("ground", "grass")),
				clampf(float(marker.get_meta("strength", 1.0)), 0.0, 1.0)])
	for marker in _markers("Waters"):
		s.waters.append([Vector2(marker.position.x, marker.position.z),
				float(marker.get_meta("radius", 10.0)), float(marker.get_meta("depth", 1.0)),
				float(marker.get_meta("bank", 4.0)), float(marker.get_meta("blend", 8.0)),
				TerrainShape.quantize(marker.position.y) if marker.get_meta("fixed_height", false) else NAN,
				float(marker.get_meta("wobble", 0.2))])
	for marker in _markers("Passes"):
		s.passes.append([Vector2(marker.position.x, marker.position.z),
				float(marker.get_meta("radius", 14.0)), float(marker.get_meta("blend", 36.0))])
	var ridges := get_node_or_null("Ridges")
	if ridges:
		for ridge: Node in ridges.get_children():
			var points := _line(ridge)
			if points.size() >= 2:
				s.ridges.append([points, float(ridge.get_meta("height", edge_height)),
						float(ridge.get_meta("width", 35.0))])
	var roads := get_node_or_null("Roads")
	if roads:
		for road: Node in roads.get_children():
			var points := _line(road)
			if points.size() >= 2:
				s.roads.append([points, float(road.get_meta("width", 4.0))])
	for stream in stream_nodes():
		s.streams.append([_line(stream), float(stream.get_meta("width", 3.0)),
				float(stream.get_meta("depth", 0.45)), float(stream.get_meta("bank", 2.0)),
				float(stream.get_meta("blend", 5.0)), float(stream.get_meta("wobble", 0.3))])
	s.build()
	return s


## The Streams nodes in the order of the shape's streams.
func stream_nodes() -> Array[Node]:
	var out: Array[Node] = []
	var streams := get_node_or_null("Streams")
	if streams:
		for stream: Node in streams.get_children():
			if _line(stream).size() >= 2:
				out.append(stream)
	return out


## The x/z of a road's or stream's markers, in order (map coordinates).
func _line(node: Node) -> PackedVector2Array:
	var points := PackedVector2Array()
	for marker: Node in node.get_children():
		if marker is Node3D:
			var p: Vector3 = (node as Node3D).position + (marker as Node3D).position \
					if node is Node3D else (marker as Node3D).position
			points.append(Vector2(p.x, p.z))
	return points


func _markers(group: String) -> Array[Node3D]:
	var out: Array[Node3D] = []
	var node := get_node_or_null(group)
	if node:
		for child: Node in node.get_children():
			if child is Node3D:
				out.append(child)
	return out


## Builds (again) the mesh, the collision and the edge walls.
func rebuild() -> void:
	for node in _built:
		if is_instance_valid(node):
			node.queue_free()
	_built.clear()
	_shape = make_shape()
	var faces := _shape.faces()
	var collision := CollisionShape3D.new()
	collision.name = "GroundCollision"
	var concave := ConcavePolygonShape3D.new()
	concave.backface_collision = true
	concave.set_faces(faces)
	collision.shape = concave
	_add(collision)
	_build_ground(faces)
	if boundary_wall_height > 0.0:
		var half := size / 2.0
		var depth := _shape.depth()
		var half_z := depth / 2.0
		var span := edge_wall_span()
		var tall := span.y - span.x
		var middle := Vector3(center.x, 0.0, center.y)
		for side: Vector3 in [Vector3(half + 0.5, 0, 0), Vector3(-half - 0.5, 0, 0),
				Vector3(0, 0, half_z + 0.5), Vector3(0, 0, -half_z - 0.5)]:
			var wall := CollisionShape3D.new()
			wall.name = "EdgeWall"
			var box := BoxShape3D.new()
			box.size = Vector3(1.0, tall, depth + 2.0) if side.x != 0.0 \
					else Vector3(size + 2.0, tall, 1.0)
			wall.shape = box
			wall.position = middle + side + Vector3.UP * (span.x + span.y) / 2.0
			_add(wall)


## The edge walls' bottom and top (x, y; m above the terrain's origin): from
## EDGE_WALL_BELOW under the lowest ground along the edge (0 at most) up to
## boundary_wall_height, or EDGE_WALL_ABOVE over the highest edge ground if
## that's higher. Quantized heights only, so every machine gets the same.
func edge_wall_span() -> Vector2:
	var edge := shape().edge_height_range()
	return Vector2(minf(0.0, edge.x - EDGE_WALL_BELOW),
			maxf(boundary_wall_height, edge.y + EDGE_WALL_ABOVE))


func _add(node: Node) -> void:
	add_child(node)
	_built.append(node)


## Draws the ground: one mesh per cell of data/graphics.cfg [ground]
## cell_size, so what's off screen (and, for each layer of the sun's
## shadows, outside it) isn't drawn. The same triangles as one mesh for the
## whole map (cell_size 0, the editor, a headless run). Drawing only: the
## collision above is always whole.
func _build_ground(faces: PackedVector3Array) -> void:
	var cell_size := 0.0
	if not Engine.is_editor_hint() and DisplayServer.get_name() != "headless":
		cell_size = float(Tuning.get_optional("graphics", "ground", "cell_size", 0.0))
	var cells := GroundCells.split(faces, cell_size)
	var meshes := _meshes(cells.values())
	var keys := cells.keys()
	for i in keys.size():
		var cell: Vector2i = keys[i]
		var node := MeshInstance3D.new()
		node.name = "GroundMesh_%d_%d" % [cell.x, cell.y]
		node.mesh = meshes[i]
		_add(node)


## The map's regions if any has a ground tint (never in the editor: no tuning).
func _palette() -> RegionRules:
	var map := get_parent() as GameMap
	if Engine.is_editor_hint() or map == null or map.map_id.is_empty():
		return null
	var rules := map.regions()
	for region in rules.regions:
		if region.ground_tint_amount > 0.0:
			return rules
	return null


## Astra's Ashvale ground pass: the "ashvale" region's rect and the Plaza
## marker (Flats/Plaza; else the map's middle default) for the shader.
func _set_ashvale_area(regions: RegionRules) -> void:
	var rect := Rect2()
	if regions:
		for region in regions.regions:
			if region.id == "ashvale":
				rect = region.rect
	var town := Vector2(0.0, 105.0)
	var plaza := get_node_or_null("Flats/Plaza") as Node3D
	if plaza:
		town = Vector2(plaza.position.x, plaza.position.z)
	TerrainTextures.set_ashvale_area(rect, town)


## Turns the ground's textures on or off (GraphicsQuality, the preset's
## terrain_textures); nothing without the texture material.
func set_textures_enabled(on: bool) -> void:
	if _textured:
		TerrainTextures.set_enabled(on)


static func _near_any(boxes: Array[Rect2], p: Vector3) -> bool:
	for box in boxes:
		if box.has_point(Vector2(p.x, p.z)):
			return true
	return false


## A vertex's per-pixel shore data: rgb = its pond shore's sand colour (with
## the region palette there), a = its height over that pond's surface
## (TerrainShape.pond_shore_height; SHORE_NONE away from ponds).
func _shore_vertex(p: Vector3, palette: RegionRules, reach: Rect2, bounds: Rect2) -> Color:
	var height := _shape.pond_shore_height(p)
	if height >= TerrainShape.SHORE_NONE:
		return Color(0.0, 0.0, 0.0, height)
	var sand := _shape.shore_sand_color(p)
	if palette and reach.has_point(Vector2(p.x, p.z)):
		sand = palette.ground_color(Vector2(p.x, p.z), sand, bounds)
	return Color(sand.r, sand.g, sand.b, height)


## One mesh per entry of `parts` (each a triangle list: PackedVector3Array),
## all on one material. What the ground is at a vertex is worked out once for
## all of them.
func _meshes(parts: Array) -> Array[ArrayMesh]:
	var palette := _palette()
	var bounds := _shape.bounds()
	_textured = not Engine.is_editor_hint() and TerrainTextures.wanted()
	var regions: RegionRules = null
	# Only triangles near a tinted (or frosted) region look it up (most of a
	# map has none).
	var reach := Rect2()
	var frost_reach := Rect2()
	if palette:
		var first := true
		for region in palette.regions:
			if region.ground_tint_amount > 0.0:
				var r := region.rect.grow(palette.palette_blend / 2.0 + 1.0)
				reach = r if first else reach.merge(r)
				first = false
	if _textured:
		var map := get_parent() as GameMap
		if map and not map.map_id.is_empty():
			regions = map.regions()
			var first := true
			for region in regions.regions:
				if region.frost > 0.0:
					var r := region.rect.grow(regions.palette_blend / 2.0 + 1.0)
					frost_reach = r if first else frost_reach.merge(r)
					first = false
	var shores := {}
	var pond_boxes: Array[Rect2] = []
	for w in _shape.waters.size():
		var r := _shape.water_reach(w) + float(_shape.waters[w][3]) + TerrainShape.SHORE_REACH + 1.0
		pond_boxes.append(Rect2(_shape.waters[w][0] - Vector2(r, r), Vector2(r, r) * 2.0))
	# A vertex shared by up to six triangles: what the ground is there (and
	# its frost) is worked out once, and its weights once for all its level
	# faces (only slope rock depends on the face).
	var kinds := {}
	var level := {}
	var material: Material
	if _textured:
		material = TerrainTextures.material()
		_set_ashvale_area(regions)
	else:
		var plain := StandardMaterial3D.new()
		plain.vertex_color_use_as_albedo = true
		plain.roughness = 1.0
		material = plain
	var out: Array[ArrayMesh] = []
	for faces: PackedVector3Array in parts:
		var normals := PackedVector3Array()
		var colors := PackedColorArray()
		normals.resize(faces.size())
		colors.resize(faces.size())
		var custom0 := PackedInt32Array()
		var custom1 := PackedInt32Array()
		# The per-pixel pond shore (terrain.gdshader): each vertex's height over
		# the nearest pond's surface and that shore's sand colour (palette
		# included), four floats a vertex.
		var custom2 := PackedFloat32Array()
		if _textured:
			custom0.resize(faces.size())
			custom1.resize(faces.size())
			custom2.resize(faces.size() * 4)
		for i in range(0, faces.size(), 3):
			var a := faces[i]
			var b := faces[i + 1]
			var c := faces[i + 2]
			var normal := Plane(a, b, c).normal
			var centre := (a + b + c) / 3.0
			var color := _shape.triangle_color(centre, normal, _textured)
			if palette and reach.has_point(Vector2(centre.x, centre.z)):
				color = palette.ground_color(Vector2(centre.x, centre.z), color, bounds)
			var flat := TerrainWeights.is_level(normal.y)
			for k in 3:
				normals[i + k] = normal
				colors[i + k] = color
				if _textured:
					var p := faces[i + k]
					var packed: Variant = level.get(p) if flat else null
					if packed == null:
						var known: Variant = kinds.get(p)
						if known == null:
							var frost := 0.0
							if regions and frost_reach.has_point(Vector2(p.x, p.z)):
								frost = regions.frost_at(Vector2(p.x, p.z), bounds)
							var kind := _shape.ground_kind(p, true)
							var road := INF
							if int(kind.x) == TerrainWeights.KIND_LAND:
								road = _shape.road_distance(p.x, p.z, TerrainWeights.ROAD_BLEND)
							known = Vector4(kind.x, kind.y, frost, road)
							kinds[p] = known
						packed = TerrainWeights.pack(TerrainWeights.encode(TerrainWeights.weights(
								int(known.x), known.y, known.w, normal.y, p.y, known.z)))
						if flat:
							level[p] = packed
					custom0[i + k] = (packed as Vector2i).x
					custom1[i + k] = (packed as Vector2i).y
					var j := (i + k) * 4
					if not _near_any(pond_boxes, p):
						custom2[j] = TerrainShape.SHORE_NONE
						continue
					var shore: Variant = shores.get(p)
					if shore == null:
						shore = _shore_vertex(p, palette, reach, bounds)
						shores[p] = shore
					custom2[j] = (shore as Color).a
					custom2[j + 1] = (shore as Color).r
					custom2[j + 2] = (shore as Color).g
					custom2[j + 3] = (shore as Color).b
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = faces
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colors
		var mesh := ArrayMesh.new()
		if _textured:
			arrays[Mesh.ARRAY_CUSTOM0] = custom0.to_byte_array()
			arrays[Mesh.ARRAY_CUSTOM1] = custom1.to_byte_array()
			arrays[Mesh.ARRAY_CUSTOM2] = custom2
			var format := (Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) \
					| (Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT) \
					| (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT)
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, format)
		else:
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(0, material)
		out.append(mesh)
	return out
