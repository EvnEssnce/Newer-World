@tool
class_name WaterMeshes
extends RefCounted
## The look of a map's ponds, lakes and streams (MapWater), from its
## TerrainShape:
## the surface (flat triangles at the water's height over every ground
## triangle that dips below it, each split in four so the shader's waves
## facet it; vertex colours from the depth under each corner: lighter and
## clearer at the shore, dark and opaque in the middle) and the plants
## (reed clumps with cattails along the shoreline, lily pads, some with a
## bud); a stream's surface slopes down along it (each vertex at the stream's
## surface where it is), its UV (x = meters along the stream, y = 1) lets the
## shader run waves downstream, and reed clumps stand along some of its
## banks. Visual only: nothing here collides, so it may use trig and an RNG
## (seeded, so a pond looks the same every time). Colours are linear, like
## every vertex colour.

## Water tint and opacity (alpha) by depth.
const FOAM := Color(0.55, 0.66, 0.64, 0.75)
const SHALLOW := Color(0.13, 0.3, 0.29, 0.5)
const DEEP := Color(0.025, 0.085, 0.11, 0.9)
## Meters of depth over which the shore's foam fades, and where it's darkest.
const FOAM_DEPTH := 0.12
const FULL_DEPTH := 1.1

const REEDS := [Color(0.18, 0.3, 0.07), Color(0.24, 0.34, 0.08), Color(0.3, 0.33, 0.1)]
const REED_DRY := Color(0.42, 0.36, 0.16)
const CATTAIL := Color(0.17, 0.08, 0.035)
const PADS := [Color(0.09, 0.24, 0.05), Color(0.12, 0.29, 0.06)]
const PAD_RIM := Color(0.2, 0.16, 0.05)
const BLOSSOMS := [Color(0.85, 0.75, 0.8), Color(0.9, 0.45, 0.6), Color(0.95, 0.85, 0.5)]
## Meters a lily pad floats above the still surface (over the shader's waves).
const PAD_LIFT := 0.05
## A lily pad's radius (m), seeded between these (session 77: 75% of 0.3-0.6).
const PAD_RADIUS_MIN := 0.225
const PAD_RADIUS_MAX := 0.45
## Reed clumps per meter of radius, lily pads per meter of radius.
const REEDS_PER_METER := 2.2
const PADS_PER_METER := 0.7
## Reed clumps per meter of a stream's length (at most), and how much of its
## banks get them: where a noise is above this (-1 = everywhere, 1 = nowhere).
const STREAM_REEDS_PER_METER := 0.3
const STREAM_REED_PATCHES := 0.05


## Every surface triangle of water `index` (three vertices each, wound like
## TerrainShape.faces()), at its surface height, in the shape's coordinates.
static func surface_triangles(shape: TerrainShape, index: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	var water: Array = shape.waters[index]
	var centre: Vector2 = water[0]
	var bank := float(water[3])
	var reach := shape.water_reach(index) + bank + shape.cell
	var surface := shape.water_surface(index)
	var half := shape.size / 2.0
	var n := shape.cells()
	var x0 := clampi(floori((centre.x - reach + half) / shape.cell), 0, n - 1)
	var x1 := clampi(ceili((centre.x + reach + half) / shape.cell), 0, n - 1)
	var z0 := clampi(floori((centre.y - reach + half) / shape.cell), 0, n - 1)
	var z1 := clampi(ceili((centre.y + reach + half) / shape.cell), 0, n - 1)
	for iz in range(z0, z1 + 1):
		for ix in range(x0, x1 + 1):
			var cell := shape.cell_triangles(ix, iz)
			for k in range(0, cell.size(), 3):
				var a := cell[k]
				var b := cell[k + 1]
				var c := cell[k + 2]
				if minf(a.y, minf(b.y, c.y)) >= surface:
					continue
				var mid := (a + b + c) / 3.0
				if shape.shore_offset(index, mid.x, mid.z) > bank:
					continue
				a.y = surface
				b.y = surface
				c.y = surface
				var ab := (a + b) / 2.0
				var bc := (b + c) / 2.0
				var ca := (c + a) / 2.0
				out.append_array(PackedVector3Array([a, ab, ca, ab, b, bc, ca, bc, c, ab, bc, ca]))
	return out


## Every surface triangle of stream `index` (three vertices each, wound
## like the ground), each vertex at the stream's surface where it is: over
## every fine ground triangle within its bank that dips below it (a pond's
## shoreline + bank is the pond's), each split in four.
static func stream_triangles(shape: TerrainShape, index: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	var stream: Array = shape.streams[index]
	var points: PackedVector2Array = stream[0]
	var bank := float(stream[3])
	var box := Rect2(points[0], Vector2.ZERO)
	for p in points:
		box = box.expand(p)
	box = box.grow(shape.stream_reach(index) + shape.cell)
	var half := shape.size / 2.0
	var n := shape.cells()
	var x0 := clampi(floori((box.position.x + half) / shape.cell), 0, n - 1)
	var x1 := clampi(floori((box.end.x + half) / shape.cell), 0, n - 1)
	var z0 := clampi(floori((box.position.y + half) / shape.cell), 0, n - 1)
	var z1 := clampi(floori((box.end.y + half) / shape.cell), 0, n - 1)
	var heights := {}
	for iz in range(z0, z1 + 1):
		for ix in range(x0, x1 + 1):
			if not shape.is_fine(ix, iz):
				continue
			var cell := shape.cell_triangles(ix, iz)
			for k in range(0, cell.size(), 3):
				var a := cell[k]
				var b := cell[k + 1]
				var c := cell[k + 2]
				var mid := (a + b + c) / 3.0
				if shape.stream_index(mid.x, mid.z) != index \
						or shape.stream_offset(index, mid.x, mid.z) > bank \
						or shape.pond_at(mid.x, mid.z) >= 0:
					continue
				var sa := _stream_height(shape, index, a, heights)
				var sb := _stream_height(shape, index, b, heights)
				var sc := _stream_height(shape, index, c, heights)
				if a.y >= sa and b.y >= sb and c.y >= sc:
					continue
				var ab := (a + b) / 2.0
				var bc := (b + c) / 2.0
				var ca := (c + a) / 2.0
				ab.y = _stream_height(shape, index, ab, heights)
				bc.y = _stream_height(shape, index, bc, heights)
				ca.y = _stream_height(shape, index, ca, heights)
				a.y = sa
				b.y = sb
				c.y = sc
				out.append_array(PackedVector3Array([a, ab, ca, ab, b, bc, ca, bc, c, ab, bc, ca]))
	return out


## Stream `index`'s surface over `p` (remembered by x/z: shared corners get
## the very same height).
static func _stream_height(shape: TerrainShape, index: int, p: Vector3, memo: Dictionary) -> float:
	var key := Vector2(p.x, p.z)
	if not memo.has(key):
		memo[key] = shape.stream_surface(index, p.x, p.z)
	return memo[key]


## Stream `index`'s surface mesh (for the water shader; UV x = meters along
## it, y = 1: the shader's downstream waves), or null if no ground dips below it.
static func stream_surface(shape: TerrainShape, index: int) -> ArrayMesh:
	var verts := stream_triangles(shape, index)
	if verts.is_empty():
		return null
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	normals.resize(verts.size())
	colors.resize(verts.size())
	uvs.resize(verts.size())
	for i in verts.size():
		var p := verts[i]
		normals[i] = Vector3.UP
		colors[i] = color_at_depth(p.y - shape.surface_height(p.x, p.z))
		uvs[i] = Vector2(shape.stream_nearest(index, p.x, p.z).y, 1.0)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Where stream `index`'s reed clumps stand, seeded: bases on the ground
## from 0.4 m into the water to 0.5 m up the bank, only along the stretches
## a noise picks (some banks, not all), never at a ford (a road) or in a
## pond (the pond has its own).
static func stream_reed_spots(shape: TerrainShape, index: int, seed_value: int) -> PackedVector3Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var patches := FastNoiseLite.new()
	patches.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	patches.seed = seed_value
	patches.frequency = 1.0 / 24.0
	var stream: Array = shape.streams[index]
	var length := shape.stream_length(index)
	var half := float(stream[1]) / 2.0
	var reeds := PackedVector3Array()
	var count := roundi(length * STREAM_REEDS_PER_METER)
	var tries := count * 30
	while tries > 0 and reeds.size() < count:
		tries -= 1
		var t := rng.randf_range(0.0, length)
		var along := shape.stream_point(index, minf(t + 0.5, length)) - shape.stream_point(index, maxf(t - 0.5, 0.0))
		var side := Vector2(-along.y, along.x).normalized() * (1.0 if rng.randf() < 0.5 else -1.0)
		var p := shape.stream_point(index, t) + side * rng.randf_range(half * 0.6, half * 1.8)
		if patches.get_noise_2d(p.x, p.y) < STREAM_REED_PATCHES:
			continue
		var e := shape.stream_offset(index, p.x, p.y)
		if e < -0.4 or e > 0.5 or shape.pond_at(p.x, p.y) >= 0 or shape.road_distance(p.x, p.y) < 1.0:
			continue
		if _near(reeds, p, 1.2):
			continue
		reeds.append(Vector3(p.x, shape.surface_height(p.x, p.y), p.y))
	return reeds


## Stream `index`'s reed clumps, one vertex-colour mesh (or null).
static func stream_plants(shape: TerrainShape, index: int, seed_value: int) -> ArrayMesh:
	var spots := stream_reed_spots(shape, index, seed_value)
	if spots.is_empty():
		return null
	var b := MeshBuilder.new(seed_value + 3)
	b.color_jitter = 0.1
	for base in spots:
		_reed_clump(b, base)
	return b.to_mesh()


## The surface's tint and opacity where the ground is `depth` m below it.
static func color_at_depth(depth: float) -> Color:
	if depth < FOAM_DEPTH:
		return FOAM.lerp(SHALLOW, clampf(depth / FOAM_DEPTH, 0.0, 1.0))
	return SHALLOW.lerp(DEEP, clampf((depth - FOAM_DEPTH) / (FULL_DEPTH - FOAM_DEPTH), 0.0, 1.0))


## Water `index`'s surface mesh (for the water shader), or null if no
## ground dips below it.
static func surface(shape: TerrainShape, index: int) -> ArrayMesh:
	var verts := surface_triangles(shape, index)
	if verts.is_empty():
		return null
	var level := shape.water_surface(index)
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	normals.resize(verts.size())
	colors.resize(verts.size())
	for i in verts.size():
		var p := verts[i]
		normals[i] = Vector3.UP
		colors[i] = color_at_depth(level - shape.surface_height(p.x, p.z))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## One tiny invisible triangle (alpha 0) to compile the water shader before
## a pond first comes into view (MapWater's prewarm).
static func prewarm_mesh() -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(0, 0, 0), Vector3(0.05, 0, 0), Vector3(0, 0.05, 0)])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK])
	arrays[Mesh.ARRAY_COLOR] = PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0, 0, 0, 0)])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Where water `index`'s plants stand, seeded: [reeds, pads], each a
## PackedVector3Array of (x, y, z): a reed clump's base on the ground (from
## 1.4 m into the water to 0.4 m up the bank), a pad on the still surface
## (2 m or more from the shore, over 0.4 m of water or more).
static func plant_spots(shape: TerrainShape, index: int, seed_value: int) -> Array[PackedVector3Array]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var water: Array = shape.waters[index]
	var centre: Vector2 = water[0]
	var radius := float(water[1])
	var reach := shape.water_reach(index) + 1.0
	var surface := shape.water_surface(index)
	var reeds := PackedVector3Array()
	var pads := PackedVector3Array()
	var reed_count := roundi(radius * REEDS_PER_METER)
	var pad_count := roundi(radius * PADS_PER_METER)
	var tries := (reed_count + pad_count) * 30
	while tries > 0 and (reeds.size() < reed_count or pads.size() < pad_count):
		tries -= 1
		var p := centre + Vector2(rng.randf_range(-reach, reach), rng.randf_range(-reach, reach))
		var e := shape.shore_offset(index, p.x, p.y)
		var ground := shape.surface_height(p.x, p.y)
		if e >= -1.4 and e <= 0.4 and reeds.size() < reed_count:
			if not _near(reeds, p, 1.2):
				reeds.append(Vector3(p.x, ground, p.y))
		elif e <= -2.0 and surface - ground >= 0.4 and pads.size() < pad_count:
			if not _near(pads, p, 1.6):
				pads.append(Vector3(p.x, surface, p.y))
	return [reeds, pads]


## Water `index`'s reeds and lily pads, one vertex-colour mesh (or null).
static func plants(shape: TerrainShape, index: int, seed_value: int) -> ArrayMesh:
	var spots := plant_spots(shape, index, seed_value)
	if spots[0].is_empty() and spots[1].is_empty():
		return null
	var b := MeshBuilder.new(seed_value + 3)
	b.color_jitter = 0.1
	for base in spots[0]:
		_reed_clump(b, base)
	for at in spots[1]:
		_lily_pad(b, at + Vector3.UP * PAD_LIFT)
	return b.to_mesh()


static func _near(points: PackedVector3Array, p: Vector2, distance: float) -> bool:
	for q in points:
		if Vector2(q.x - p.x, q.z - p.y).length() < distance:
			return true
	return false


## 5-9 thin leaning blades from a little below the ground; a few carry a
## cattail head, some are dry.
static func _reed_clump(b: MeshBuilder, base: Vector3) -> void:
	var rng := b.rng
	var blades := rng.randi_range(5, 9)
	for i in blades:
		var foot := base + Vector3(rng.randf_range(-0.3, 0.3), -0.15, rng.randf_range(-0.3, 0.3))
		var height := rng.randf_range(0.9, 1.7)
		var lean := Vector3(rng.randf_range(-0.3, 0.3), 0.0, rng.randf_range(-0.3, 0.3)) * height
		var tip := foot + Vector3.UP * height + lean
		var color: Color = REED_DRY if rng.randf() < 0.15 else REEDS[rng.randi() % REEDS.size()]
		b.cone(foot, tip, rng.randf_range(0.03, 0.05), 3, color, rng.randf_range(0.0, TAU))
		if rng.randf() < 0.3:
			# A cattail: a brown head a little below the tip.
			var along := (tip - foot)
			var head_low := foot + along * 0.72
			var head_high := foot + along * 0.88
			b.cylinder(head_low, head_high, 0.055, 0.055, 5, CATTAIL)
			b.cone(head_high, head_high + along.normalized() * 0.04, 0.055, 5, CATTAIL)
			b.cone(head_low, head_low - along.normalized() * 0.04, 0.055, 5, CATTAIL)


## A flat round leaf with a notch cut in it, sometimes a bud on it.
static func _lily_pad(b: MeshBuilder, at: Vector3) -> void:
	var rng := b.rng
	var radius := rng.randf_range(PAD_RADIUS_MIN, PAD_RADIUS_MAX)
	var sides := 9
	var turn := rng.randf_range(0.0, TAU)
	var color: Color = PADS[rng.randi() % PADS.size()]
	var below := at + Vector3.DOWN
	for i in sides - 1:  # the missing wedge is the notch
		var a0 := turn + TAU * i / sides
		var a1 := turn + TAU * (i + 1) / sides
		var r0 := radius * rng.randf_range(0.92, 1.0)
		var p0 := at + Vector3(cos(a0) * r0, 0.0, sin(a0) * r0)
		var p1 := at + Vector3(cos(a1) * radius, 0.0, sin(a1) * radius)
		b.tri(at, p0, p1, color if i % 3 else color.lerp(PAD_RIM, 0.25), below)
	if rng.randf() < 0.3:
		var blossom: Color = BLOSSOMS[rng.randi() % BLOSSOMS.size()]
		var bud := at + Vector3(rng.randf_range(-0.075, 0.075), 0.0, rng.randf_range(-0.075, 0.075))
		b.cone(bud, bud + Vector3.UP * 0.12, 0.07, 5, blossom, turn)
