class_name GrassScatter
extends RefCounted
## Where the grass tufts of one chunk stand (MapGrass draws them near the
## camera). Pure, unit tested (tests/test_grass_scatter.gd): the same chunk,
## seed and ground always give the same tufts, from a RandomNumberGenerator
## seeded by the chunk's coordinates (never the global one), so walking away
## and back rebuilds a chunk exactly as it was.
##
## A chunk is a square `chunk_size` m wide (edges at whole multiples of it).
## Its density (0..1: the grass share of the ground, `density_from_weights`)
## is sampled every `sample_step` m and read between samples bilinearly. Each
## of the chunk's `candidates()` draws the same seven numbers (place, keep
## roll, turn, height, width, shade) whatever the ground, and stands where its
## keep roll is under the density there: so a denser chunk holds every tuft a
## sparser one would, plus more. Drawing only: nothing here collides or
## reaches the sim.

## Floats per tuft in `blades`' output: x, ground y, z, yaw (radians), height
## (m), width (m), shade (0..1, a colour variation).
const STRIDE := 7

## Meters along a chunk's side.
var chunk_size := 16.0
## Tufts per square meter where the ground is all grass (density 1).
var tufts_per_m2 := 3.0
## Multiplies tufts_per_m2 (the graphics preset's grass_density).
var density_multiplier := 1.0
## Meters between density samples.
var sample_step := 1.0
## A tuft's height and width ranges (m).
var height_min := 0.25
var height_max := 0.55
var width_min := 0.25
var width_max := 0.45
## The map's grass seed (mixed with each chunk's coordinates).
var seed_value := 7


## The chunk a point at (x, z) is in.
static func chunk_of(x: float, z: float, size: float) -> Vector2i:
	return Vector2i(floori(x / size), floori(z / size))


## A chunk's north-west corner (its smallest x and z; y 0).
static func chunk_origin(chunk: Vector2i, size: float) -> Vector3:
	return Vector3(chunk.x * size, 0.0, chunk.y * size)


## The chunk's own seed: `seed_value` and its coordinates mixed in turn (a
## 32-bit integer hash; neighbours get unrelated sequences).
static func chunk_seed(seed_value: int, chunk: Vector2i) -> int:
	var h := _mix(seed_value & 0xffffffff)
	h = _mix(h ^ (chunk.x & 0xffffffff))
	return _mix(h ^ (chunk.y & 0xffffffff))


## A 32-bit integer mix (bijective on 0..2^32-1).
static func _mix(h: int) -> int:
	h = ((h ^ (h >> 16)) * 0x7feb352d) & 0xffffffff
	h = ((h ^ (h >> 15)) * 0x846ca68b) & 0xffffffff
	return h ^ (h >> 16)


## How much grass grows (0..1) on ground with the texture layer weights `w`
## (TerrainWeights: none on roads, dirt and stone flats, sand, mud under or by
## water, rock), on a face whose normal.y is `normal_y` (none under
## `min_normal_y`: too steep), keeping `frost_share` of the frosted grass
## (frost reduces it).
static func density_from_weights(w: PackedFloat32Array, normal_y: float,
		min_normal_y: float, frost_share: float) -> float:
	if normal_y < min_normal_y or w.size() < TerrainWeights.LAYERS:
		return 0.0
	return clampf(w[TerrainWeights.GRASS] + clampf(frost_share, 0.0, 1.0) * w[TerrainWeights.FROST],
			0.0, 1.0)


## Tufts the chunk tries (before the density): its area × tufts_per_m2 ×
## density_multiplier, rounded.
func candidates() -> int:
	return maxi(roundi(chunk_size * chunk_size * tufts_per_m2 * maxf(density_multiplier, 0.0)), 0)


## Samples per side of a chunk's density grid (both edges included).
func samples_per_side() -> int:
	return maxi(ceili(chunk_size / maxf(sample_step, 0.01)), 1) + 1


## The chunk's density grid: `density_at.call(x, z) -> float` at every
## sample point, row by row (z outer), samples_per_side() squared.
func density_grid(chunk: Vector2i, density_at: Callable) -> PackedFloat32Array:
	var n := samples_per_side()
	var step := chunk_size / float(n - 1)
	var origin := chunk_origin(chunk, chunk_size)
	var out := PackedFloat32Array()
	out.resize(n * n)
	for iz in n:
		for ix in n:
			out[iz * n + ix] = clampf(float(density_at.call(origin.x + ix * step, origin.z + iz * step)), 0.0, 1.0)
	return out


## The density at (x, z) inside `chunk` from its `grid` (bilinear).
func grid_density(chunk: Vector2i, grid: PackedFloat32Array, x: float, z: float) -> float:
	var n := samples_per_side()
	var step := chunk_size / float(n - 1)
	var origin := chunk_origin(chunk, chunk_size)
	var fx := clampf((x - origin.x) / step, 0.0, n - 1.0)
	var fz := clampf((z - origin.z) / step, 0.0, n - 1.0)
	var ix := mini(floori(fx), n - 2) if n > 1 else 0
	var iz := mini(floori(fz), n - 2) if n > 1 else 0
	var tx := fx - ix
	var tz := fz - iz
	var a := lerpf(grid[iz * n + ix], grid[iz * n + ix + 1], tx)
	var b := lerpf(grid[(iz + 1) * n + ix], grid[(iz + 1) * n + ix + 1], tx)
	return lerpf(a, b, tz)


## The chunk's tufts, STRIDE floats each (see STRIDE), in map coordinates:
## `density_at.call(x, z) -> float` (0..1) on the sample grid,
## `height_at.call(x, z) -> float` (the ground's height) for each tuft kept.
## Every point is inside the chunk (its far edges excluded).
func blades(chunk: Vector2i, density_at: Callable, height_at: Callable) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var grid := density_grid(chunk, density_at)
	var any := false
	for d in grid:
		if d > 0.0:
			any = true
			break
	if not any:
		return out
	var rng := RandomNumberGenerator.new()
	rng.seed = chunk_seed(seed_value, chunk)
	var origin := chunk_origin(chunk, chunk_size)
	for i in candidates():
		var x := origin.x + rng.randf() * chunk_size
		var z := origin.z + rng.randf() * chunk_size
		var keep := rng.randf()
		var yaw := rng.randf() * TAU
		var height := lerpf(height_min, height_max, rng.randf())
		var width := lerpf(width_min, width_max, rng.randf())
		var shade := rng.randf()
		# randf() is [0, 1]: keep the far edges in the next chunk.
		if x >= origin.x + chunk_size or z >= origin.z + chunk_size:
			continue
		var density := grid_density(chunk, grid, x, z)
		if keep >= density:
			continue
		var y := float(height_at.call(x, z))
		out.append_array(PackedFloat32Array([x, y, z, yaw, height, width, shade]))
	return out


## `blades` as a MultiMesh buffer (TRANSFORM_3D with colours: 16 floats per
## tuft) relative to `offset` (the chunk node's position): each tuft turned by
## its yaw, `width` wide and `height` tall (the tuft mesh is 1 m each way),
## its colour `color_of.call(shade) -> Color`.
static func buffer(tufts: PackedFloat32Array, offset: Vector3, color_of: Callable) -> PackedFloat32Array:
	var count := tufts.size() / STRIDE
	var out := PackedFloat32Array()
	out.resize(count * 16)
	for i in count:
		var b := i * STRIDE
		var basis := Basis(Vector3.UP, tufts[b + 3]).scaled(Vector3(tufts[b + 5], tufts[b + 4], tufts[b + 5]))
		var o := Vector3(tufts[b], tufts[b + 1], tufts[b + 2]) - offset
		var c: Color = color_of.call(tufts[b + 6])
		var k := i * 16
		out[k] = basis.x.x
		out[k + 1] = basis.y.x
		out[k + 2] = basis.z.x
		out[k + 3] = o.x
		out[k + 4] = basis.x.y
		out[k + 5] = basis.y.y
		out[k + 6] = basis.z.y
		out[k + 7] = o.y
		out[k + 8] = basis.x.z
		out[k + 9] = basis.y.z
		out[k + 10] = basis.z.z
		out[k + 11] = o.z
		out[k + 12] = c.r
		out[k + 13] = c.g
		out[k + 14] = c.b
		out[k + 15] = c.a
	return out


## The chunks (nearest first) whose square comes within `radius` m (on x/z) of
## `center`.
static func chunks_near(center: Vector2, radius: float, size: float) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var lo := chunk_of(center.x - radius, center.y - radius, size)
	var hi := chunk_of(center.x + radius, center.y + radius, size)
	var dist := {}
	for cz in range(lo.y, hi.y + 1):
		for cx in range(lo.x, hi.x + 1):
			var c := Vector2i(cx, cz)
			var d := chunk_distance(c, center, size)
			if d <= radius:
				out.append(c)
				dist[c] = d
	out.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return dist[a] < dist[b])
	return out


## Meters from `point` (x/z) to the nearest point of chunk `chunk`'s square
## (0 inside it).
static func chunk_distance(chunk: Vector2i, point: Vector2, size: float) -> float:
	var o := chunk_origin(chunk, size)
	var dx := maxf(maxf(o.x - point.x, point.x - (o.x + size)), 0.0)
	var dz := maxf(maxf(o.z - point.y, point.y - (o.z + size)), 0.0)
	return Vector2(dx, dz).length()
