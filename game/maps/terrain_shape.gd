@tool
class_name TerrainShape
extends RefCounted
## A map's ground: a square height grid built from rolling noise, hand-placed
## hills, mountains along the edge, flattened areas (town, camps, spawn
## points), the beds of ponds and lakes and the channels of streams, plus
## the colours of its low-poly triangles. Pure maths (Terrain
## turns it into a mesh and a collision shape), the same on every machine:
## no sin/cos/exp (library functions can differ by platform), and every
## vertex height is rounded to 1/64 m, so a server and its clients build the
## same triangles and prediction stays exact.
##
## The grid covers x and z from -size/2 to size/2 in cells of `cell` meters.
## Each cell is two triangles split along its (x0, z0)-(x1, z1) diagonal;
## surface_height interpolates exactly the triangle the collision shape has.
## A cell a stream's channel or bank reaches is "fine": split into
## FINE_SPLIT x FINE_SPLIT smaller cells, each two triangles the same way.
## Where a fine cell meets a coarse one, the fine cell's vertices along that
## side lie exactly on the coarse side (heights interpolated, multiples of
## 1/256 m), and the coarse triangle owning that side is cut into a fan
## through them (same plane, so its surface doesn't change): no T-junctions,
## no cracks.

## Vertex heights are multiples of this (meters).
const QUANTUM := 1.0 / 64.0
## Meters a water's surface lies below the level ground around it (its bank
## rises this much from the shoreline over `bank` m). A multiple of QUANTUM.
const WATER_DROP := 0.5
## A water's bed reaches its full depth this fraction of its radius in from
## the shoreline (a gentle, walkable slope).
const WATER_SHELF := 0.5
## Meters between the bumps of a shoreline's wobble (roughly).
const SHORE_WAVELENGTH := 18.0

## A water's ground colours (linear, like every vertex colour): its muddy
## bed (seen through the water), sand along the waterline, and the grass of
## its bank pulled toward a damp olive.
const BED := Color(0.2, 0.2, 0.12)
const BED_DARK := Color(0.16, 0.17, 0.1)
const SAND := Color(0.42, 0.37, 0.25)
const SAND_DARK := Color(0.37, 0.33, 0.22)
const DAMP_GRASS := Color(0.3, 0.36, 0.2)
## A stream's bed and gravel along its waterline (linear).
const STREAM_BED := Color(0.22, 0.21, 0.15)
const STREAM_BED_DARK := Color(0.17, 0.17, 0.12)
const GRAVEL := Color(0.38, 0.36, 0.3)
const GRAVEL_DARK := Color(0.32, 0.3, 0.25)

## Meters a stream's surface lies below its level ground (its banks rise this
## much from the waterline over `bank` m). A multiple of QUANTUM.
const STREAM_DROP := 0.375
## Meters (at most) between the samples of a stream's surface along its line.
const STREAM_SAMPLE := 2.0
## Meters between the bumps of a stream's wobbling edge (roughly).
const STREAM_EDGE_WAVELENGTH := 7.0
## A stream's blend is at least this many meters per meter its level ground
## is cut below (or raised over) the natural ground, on its line or a blend
## out to either side, so a cut through a rise or into a hillside gets gentle
## sides.
const STREAM_CUT_BLEND := 4.0
## Meters: parts of a stream's line within this much of the nearest part
## share in where along it a point is (stream_nearest).
const STREAM_BEND_BLEND := 6.0
## A fine cell is split into this many smaller cells along each side.
const FINE_SPLIT := 4
## Meters past a stream's bank that are still fine.
const FINE_MARGIN := 1.0

## Every grass colour (meadow, grassy slopes, damp banks) is multiplied by
## this (linear): 0.76 linear ≈ 0.88 on screen (sRGB), i.e. ~12% darker
## (session 77). Roads, flats, rock, sand and beds keep theirs.
const GRASS_SHADE := 0.76

## Meters along each side.
var size := 400.0
## Meters per grid cell.
var cell := 4.0
var noise_seed := 1
## Meters: the rolling noise goes from -amplitude to +amplitude (about).
var noise_amplitude := 4.0
## Meters between noise hills (roughly).
var noise_wavelength := 90.0
## Meters from the centre (along x or z, whichever is farther) where the edge
## mountains start rising, and how high they get at the edge.
var edge_start := 170.0
var edge_height := 40.0
## Hills: [Vector2 centre, radius (m), height (m; negative = a hollow)].
var hills: Array = []
## Flat areas: [Vector2 centre, radius (m), blend (m of slope around it),
## height (m; NAN = the ground's own height at its centre, before any flat),
## ground ("grass", "dirt" or "stone": its colour)].
var flats: Array = []
## Roads (colour only): [PackedVector2Array points, width (m)].
var roads: Array = []
## Ponds and lakes: [Vector2 centre, radius (m: the shoreline, on average),
## depth (m of water at the deepest), bank (m of shore between the water and
## the level ground around it), blend (m of slope from there to the natural
## ground), level (m: that level ground's height; NAN = the lowest of the
## ground at its centre and 8 points around its bank (its reach + bank),
## before any water: it sits low, so the ground past it rarely dips below it),
## wobble (fraction: how far the shoreline wanders in and out)]. The ground is
## levelled out to radius + bank, the bed carved below it; the water surface
## (visual only, MapWater) is at water_surface(i). Keep them off flats, roads
## and markers (a test checks Ashvale's).
var waters: Array = []
## Streams: [PackedVector2Array points (its centre line, from the source down
## to the mouth), width (m of water, on average), depth (m of water in the
## middle), bank (m of shore between the waterline and its level ground),
## blend (m of slope from there to the natural ground, at least; more where
## it cuts deep: STREAM_CUT_BLEND), wobble (fraction: how far its edges
## wander in and out)]. Its surface (stream_surface, visual only) follows the
## ground down from the source, never rising along the flow, and ends at a
## pond's surface where it runs into one (inside a pond it only digs, never
## fills). The channel is carved along the line (the bed deepest in the
## middle), the banks rise STREAM_DROP to its level ground, which blends back
## to the natural ground. Keep them off flats and markers and apart from each
## other; roads may cross them (fords; a test checks Ashvale's).
var streams: Array = []

var _noise: FastNoiseLite
var _detail: FastNoiseLite
var _shore: FastNoiseLite
var _heights := PackedFloat32Array()
## Each flat's height (an automatic one worked out), by index.
var _levels := PackedFloat32Array()
## Each water's level ground height (the surface is WATER_DROP below), by index.
var _water_levels := PackedFloat32Array()
var _stream_edge: FastNoiseLite
## Per stream: the length along its line at each point, its surface every
## _stream_steps[i] m from the source, its blend there, and the box it shapes.
var _stream_starts: Array[PackedFloat32Array] = []
var _stream_levels: Array[PackedFloat32Array] = []
var _stream_blends: Array[PackedFloat32Array] = []
var _stream_steps := PackedFloat32Array()
var _stream_boxes: Array[Rect2] = []
## Fine cells: cell index (iz * cells() + ix) -> their (FINE_SPLIT + 1)^2
## vertex heights, row by row (z, then x).
var _fine := {}
var _count := 0


## Cells along each side.
func cells() -> int:
	return maxi(1, roundi(size / cell))


## Computes every vertex height. Call after setting the fields (again after
## changing them).
func build() -> void:
	_noise = FastNoiseLite.new()
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.seed = noise_seed
	_noise.frequency = 1.0 / maxf(noise_wavelength, 1.0)
	_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	_noise.fractal_octaves = 3
	_detail = FastNoiseLite.new()
	_detail.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_detail.seed = noise_seed + 7
	_detail.frequency = 1.0 / 23.0
	_shore = FastNoiseLite.new()
	_shore.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_shore.seed = noise_seed + 29
	_shore.frequency = 1.0 / SHORE_WAVELENGTH
	_stream_edge = FastNoiseLite.new()
	_stream_edge.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_stream_edge.seed = noise_seed + 41
	_stream_edge.frequency = 1.0 / STREAM_EDGE_WAVELENGTH
	_count = cells() + 1
	_levels.clear()
	for flat: Array in flats:
		var level := float(flat[3])
		if is_nan(level):
			var centre: Vector2 = flat[0]
			level = _unflattened(centre.x, centre.y)
		_levels.append(quantize(level))
	_water_levels.clear()
	for water: Array in waters:
		var level := float(water[5])
		if is_nan(level):
			var rim := float(water[1]) * (1.0 + float(water[6])) + float(water[3])
			level = _lowest_around(water[0], rim)
		_water_levels.append(quantize(level))
	_stream_starts.clear()
	_stream_levels.clear()
	_stream_blends.clear()
	_stream_steps.clear()
	_stream_boxes.clear()
	for i in streams.size():
		_build_stream(i)
	_heights.resize(_count * _count)
	for iz in _count:
		for ix in _count:
			var p := vertex_xz(ix, iz)
			_heights[iz * _count + ix] = quantize(raw_height(p.x, p.y))
	_fine.clear()
	for i in streams.size():
		_mark_fine(i)
	for key: int in _fine.keys():
		_fine[key] = _fine_heights(key % cells(), floori(float(key) / cells()))


## The x/z of grid vertex (ix, iz).
func vertex_xz(ix: int, iz: int) -> Vector2:
	var half := size / 2.0
	return Vector2(-half + ix * cell, -half + iz * cell)


## Height of grid vertex (ix, iz) (after build()).
func vertex_height(ix: int, iz: int) -> float:
	ix = clampi(ix, 0, _count - 1)
	iz = clampi(iz, 0, _count - 1)
	return _heights[iz * _count + ix]


static func quantize(h: float) -> float:
	return roundf(h / QUANTUM) * QUANTUM


static func smooth(t: float) -> float:
	t = clampf(t, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


## The height function before rounding: noise, hills, edge mountains, then
## the flats pulled level over it, then the waters' beds, then the streams'
## channels.
func raw_height(x: float, z: float) -> float:
	var h := _with_waters(x, z)
	for i in streams.size():
		h = _stream_bed(i, x, z, h)
	return h


func _with_waters(x: float, z: float) -> float:
	var h := _flattened(x, z)
	for i in waters.size():
		h = _water_bed(i, x, z, h)
	return h


func _flattened(x: float, z: float) -> float:
	var h := _unflattened(x, z)
	# Last to first: an earlier flat is levelled last, so it wins an overlap.
	for i in range(flats.size() - 1, -1, -1):
		var flat: Array = flats[i]
		var d: float = (Vector2(x, z) - flat[0]).length()
		var w := 1.0 - smooth((d - float(flat[1])) / maxf(float(flat[2]), 0.01))
		h = lerpf(h, _levels[i], w)
	return h


## Water i over ground `h` at (x, z): levelled out to its bank (blending back
## to `h` over `blend` m), the bank falling WATER_DROP to the shoreline, then
## the bed down to `depth` below the surface. Polynomials only (no smooth step
## at the shoreline: the ground keeps a slope through the waterline, so the
## shore is a clean line, not a wide strip at water level).
func _water_bed(i: int, x: float, z: float, h: float) -> float:
	var water: Array = waters[i]
	var e := shore_offset(i, x, z)
	var bank := maxf(float(water[3]), 0.01)
	var blend := maxf(float(water[4]), 0.01)
	if e >= bank + blend:
		return h
	var level := _water_levels[i]
	if e >= bank:
		return lerpf(h, level, 1.0 - smooth((e - bank) / blend))
	if e >= 0.0:
		var u := 1.0 - e / bank
		return level - WATER_DROP * u * u
	var v := 1.0 - minf(-e / maxf(float(water[1]) * WATER_SHELF, 0.01), 1.0)
	return level - WATER_DROP - float(water[2]) * (1.0 - v * v)


## The lowest ground (flats applied, no water) of `centre` and 8 points
## `radius` m around it.
func _lowest_around(centre: Vector2, radius: float) -> float:
	const DIAGONAL := 0.7071067811865476
	var lowest := _flattened(centre.x, centre.y)
	for dir: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1),
			Vector2(DIAGONAL, DIAGONAL), Vector2(-DIAGONAL, DIAGONAL),
			Vector2(DIAGONAL, -DIAGONAL), Vector2(-DIAGONAL, -DIAGONAL)]:
		var p := centre + dir * radius
		lowest = minf(lowest, _flattened(p.x, p.y))
	return lowest


## Meters from water i's shoreline at (x, z) (negative = in the water).
## The shoreline is `radius` from the centre, wobbled in and out by a noise
## of the point (after build()).
func shore_offset(i: int, x: float, z: float) -> float:
	var water: Array = waters[i]
	var d: float = (Vector2(x, z) - water[0]).length()
	var wobble := clampf(_shore.get_noise_2d(x, z), -1.0, 1.0) * float(water[6])
	return d - float(water[1]) * (1.0 + wobble)


## Water i's surface height (m; visual only: nothing collides with it).
func water_surface(i: int) -> float:
	return _water_levels[i] - WATER_DROP


## Water i's level ground height around it.
func water_level(i: int) -> float:
	return _water_levels[i]


## The farthest water i's shoreline gets from its centre (m).
func water_reach(i: int) -> float:
	return float(waters[i][1]) * (1.0 + float(waters[i][6]))


## The water whose shoreline is nearest (x, z), if (x, z) is within its
## bank + blend (the ground it shapes); else -1.
func water_index(x: float, z: float) -> int:
	var best := -1
	var best_offset := INF
	for i in waters.size():
		var e := shore_offset(i, x, z)
		if e < float(waters[i][3]) + float(waters[i][4]) and e < best_offset:
			best = i
			best_offset = e
	return best


## Meters from (x, z) to the nearest shoreline (negative = in the water).
## INF without waters.
func shore_distance(x: float, z: float) -> float:
	var best := INF
	for i in waters.size():
		best = minf(best, shore_offset(i, x, z))
	return best


## Stream i's centre line samples, surface profile and the box it shapes
## (after the waters' levels).
func _build_stream(i: int) -> void:
	var stream: Array = streams[i]
	var points: PackedVector2Array = stream[0]
	var starts := PackedFloat32Array([0.0])
	for k in range(1, points.size()):
		starts.append(starts[k - 1] + (points[k] - points[k - 1]).length())
	_stream_starts.append(starts)
	var length := starts[starts.size() - 1]
	var samples := maxi(1, ceili(length / STREAM_SAMPLE))
	var step := length / samples
	_stream_steps.append(step)
	# Where it runs into a pond, its surface comes down to the pond's (never below).
	var floor_level := -INF
	if not points.is_empty():
		var mouth := points[points.size() - 1]
		var pond := pond_at(mouth.x, mouth.y)
		if pond >= 0:
			floor_level = water_surface(pond)
	var refs := PackedFloat32Array()
	var levels := PackedFloat32Array()
	var running := INF
	for k in samples + 1:
		var p := stream_point(i, k * step)
		var ref := _with_waters(p.x, p.y)
		var pond := pond_at(p.x, p.y)
		if pond >= 0:
			ref = water_surface(pond) + STREAM_DROP
		refs.append(ref)
		running = minf(running, ref - STREAM_DROP)
		levels.append(quantize(maxf(running, floor_level)))
	# Its blend widens where its level ground is cut into (or raised over) the
	# natural ground: on its line, and its blend's width out to either side
	# (a hillside it runs across) and round its source.
	var blends := PackedFloat32Array()
	var widest := 0.0
	var out := float(stream[1]) / 2.0 + float(stream[3]) + float(stream[4])
	for k in levels.size():
		var level := levels[k] + STREAM_DROP
		var relief := absf(refs[k] - level)
		var t := k * step
		var along := stream_point(i, minf(t + 0.5, length)) - stream_point(i, maxf(t - 0.5, 0.0))
		var ahead := along.normalized() * out
		var side := Vector2(-ahead.y, ahead.x)
		var p := stream_point(i, t)
		var around: Array[Vector2] = [p + side, p - side]
		if k == 0:  # all round its spring
			around.append_array([p - ahead, p - ahead * 0.7071 + side * 0.7071,
					p - ahead * 0.7071 - side * 0.7071])
		for q: Vector2 in around:
			if pond_at(q.x, q.y) < 0:
				relief = maxf(relief, absf(_with_waters(q.x, q.y) - level))
		blends.append(maxf(float(stream[4]), relief * STREAM_CUT_BLEND))
		widest = maxf(widest, blends[k])
	_stream_levels.append(levels)
	_stream_blends.append(blends)
	var box := Rect2(points[0], Vector2.ZERO) if not points.is_empty() else Rect2()
	for p in points:
		box = box.expand(p)
	_stream_boxes.append(box.grow(stream_reach(i) + widest + 0.1))


## The pond (water index) whose shoreline + bank reaches (x, z), or -1.
func pond_at(x: float, z: float) -> int:
	for w in waters.size():
		if shore_offset(w, x, z) < float(waters[w][3]):
			return w
	return -1


## The point `t` m along stream i's centre line from its source.
func stream_point(i: int, t: float) -> Vector2:
	var points: PackedVector2Array = streams[i][0]
	var starts := _stream_starts[i]
	for k in points.size() - 1:
		if t <= starts[k + 1] or k == points.size() - 2:
			var span := maxf(starts[k + 1] - starts[k], 0.0001)
			return points[k].lerp(points[k + 1], clampf((t - starts[k]) / span, 0.0, 1.0))
	return points[0] if not points.is_empty() else Vector2.ZERO


## Stream i's centre line near (x, z): Vector2(the distance to it, meters
## along it from the source). The second is the nearest point's, blended with
## any other part of the line almost as near (within STREAM_BEND_BLEND m
## more), so it never jumps on the inside of a bend: the surface and banks
## stay continuous there.
func stream_nearest(i: int, x: float, z: float) -> Vector2:
	var points: PackedVector2Array = streams[i][0]
	var starts := _stream_starts[i]
	var p := Vector2(x, z)
	var best := INF
	var distances := PackedFloat32Array()
	var along := PackedFloat32Array()
	for k in points.size() - 1:
		var a := points[k]
		var ab := points[k + 1] - a
		var u := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		var d := (p - (a + ab * u)).length()
		distances.append(d)
		along.append(starts[k] + (starts[k + 1] - starts[k]) * u)
		best = minf(best, d)
	var total := 0.0
	var weighted := 0.0
	for k in distances.size():
		var w := maxf(0.0, 1.0 - (distances[k] - best) / STREAM_BEND_BLEND)
		total += w * w
		weighted += w * w * along[k]
	return Vector2(best, weighted / total if total > 0.0 else 0.0)


## Stream i's half width at (x, z): half its width, wobbled in and out by a
## noise of the point.
func _stream_half(i: int, x: float, z: float) -> float:
	var wobble := clampf(_stream_edge.get_noise_2d(x, z), -1.0, 1.0) * float(streams[i][5])
	return float(streams[i][1]) / 2.0 * (1.0 + wobble)


## Meters from stream i's waterline at (x, z) (negative = in the water).
func stream_offset(i: int, x: float, z: float) -> float:
	return stream_nearest(i, x, z).x - _stream_half(i, x, z)


## Stream i's surface height `t` m along it (m; visual only).
func stream_surface_at(i: int, t: float) -> float:
	return _along(_stream_levels[i], _stream_steps[i], t)


## Stream i's surface height at the point of its line nearest (x, z).
func stream_surface(i: int, x: float, z: float) -> float:
	return stream_surface_at(i, stream_nearest(i, x, z).y)


## Meters along stream i's centre line, source to mouth.
func stream_length(i: int) -> float:
	var starts := _stream_starts[i]
	return starts[starts.size() - 1]


## Stream i's surface samples, from the source down (never rising).
func stream_levels(i: int) -> PackedFloat32Array:
	return _stream_levels[i]


## The farthest stream i's water and bank get from its centre line (m).
func stream_reach(i: int) -> float:
	return float(streams[i][1]) / 2.0 * (1.0 + float(streams[i][5])) + float(streams[i][3])


## Whether (x, z) is in the box stream i shapes (a quick test before the
## exact one).
func stream_box_has(i: int, x: float, z: float) -> bool:
	return _stream_boxes[i].has_point(Vector2(x, z))


static func _along(values: PackedFloat32Array, step: float, t: float) -> float:
	if values.size() == 1:
		return values[0]
	var f := clampf(t / maxf(step, 0.0001), 0.0, values.size() - 1.0)
	var k := mini(int(f), values.size() - 2)
	return lerpf(values[k], values[k + 1], f - k)


## Stream i over ground `h` at (x, z): its level ground (its surface +
## STREAM_DROP) blended in over its blend, the bank falling STREAM_DROP to
## the waterline, the bed a parabola down to `depth` at the centre line.
## Inside a pond's shoreline + bank it only digs (the pond's bed stays).
func _stream_bed(i: int, x: float, z: float, h: float) -> float:
	if not _stream_boxes[i].has_point(Vector2(x, z)):
		return h
	var stream: Array = streams[i]
	var near := stream_nearest(i, x, z)
	var half := _stream_half(i, x, z)
	var e := near.x - half
	var bank := maxf(float(stream[3]), 0.01)
	var blend := _along(_stream_blends[i], _stream_steps[i], near.y)
	if e >= bank + blend:
		return h
	var surface := stream_surface_at(i, near.y)
	var level := surface + STREAM_DROP
	var out: float
	if e >= bank:
		out = lerpf(h, level, 1.0 - smooth((e - bank) / blend))
	elif e >= 0.0:
		var u := 1.0 - e / bank
		out = level - STREAM_DROP * u * u
	else:
		var v := near.x / maxf(half, 0.01)
		out = surface - float(stream[2]) * (1.0 - v * v)
	if pond_at(x, z) >= 0:
		return minf(h, out)
	return out


## The stream whose waterline is nearest (x, z), if (x, z) is within its
## bank + its smallest blend; else -1.
func stream_index(x: float, z: float) -> int:
	var best := -1
	var best_offset := INF
	for i in streams.size():
		if not _stream_boxes[i].has_point(Vector2(x, z)):
			continue
		var e := stream_offset(i, x, z)
		if e < float(streams[i][3]) + float(streams[i][4]) and e < best_offset:
			best = i
			best_offset = e
	return best


## The water surface over (x, z) (m), or NAN: a pond's whose ground (bank
## and blend) reaches there, else a stream's within its bank.
func water_height_at(x: float, z: float) -> float:
	var pond := water_index(x, z)
	if pond >= 0:
		return water_surface(pond)
	var stream := stream_index(x, z)
	if stream >= 0 and stream_offset(stream, x, z) < float(streams[stream][3]):
		return stream_surface(stream, x, z)
	return NAN


## Marks every cell a stream's channel or bank (+ FINE_MARGIN) may reach as fine.
func _mark_fine(i: int) -> void:
	var points: PackedVector2Array = streams[i][0]
	var reach := stream_reach(i) + FINE_MARGIN + cell * 0.7072
	var box := Rect2(points[0], Vector2.ZERO)
	for p in points:
		box = box.expand(p)
	box = box.grow(reach + cell)
	var half := size / 2.0
	var n := cells()
	var x0 := clampi(floori((box.position.x + half) / cell), 0, n - 1)
	var x1 := clampi(floori((box.end.x + half) / cell), 0, n - 1)
	var z0 := clampi(floori((box.position.y + half) / cell), 0, n - 1)
	var z1 := clampi(floori((box.end.y + half) / cell), 0, n - 1)
	for iz in range(z0, z1 + 1):
		for ix in range(x0, x1 + 1):
			var centre := vertex_xz(ix, iz) + Vector2(cell, cell) / 2.0
			if stream_nearest(i, centre.x, centre.y).x < reach:
				_fine[iz * n + ix] = true


## Whether cell (ix, iz) is split fine (false outside the grid).
func is_fine(ix: int, iz: int) -> bool:
	var n := cells()
	if ix < 0 or iz < 0 or ix >= n or iz >= n:
		return false
	return _fine.has(iz * n + ix)


## How many cells are fine.
func fine_count() -> int:
	return _fine.size()


## The x/z of fine vertex (sx, sz) (0..FINE_SPLIT) of cell (ix, iz).
func fine_xz(ix: int, iz: int, sx: int, sz: int) -> Vector2:
	return vertex_xz(ix, iz) + Vector2(sx, sz) * (cell / FINE_SPLIT)


## Fine cell (ix, iz)'s vertex heights: its corners are the grid's; a side
## it shares with a coarse cell (or the map's edge) lies on that side's
## straight line; the rest is the height function, quantized.
func _fine_heights(ix: int, iz: int) -> PackedFloat32Array:
	const K := FINE_SPLIT
	var out := PackedFloat32Array()
	out.resize((K + 1) * (K + 1))
	for sz in K + 1:
		for sx in K + 1:
			var h: float
			if (sx == 0 or sx == K) and (sz == 0 or sz == K):
				h = vertex_height(ix + (1 if sx == K else 0), iz + (1 if sz == K else 0))
			elif sz == 0 and not is_fine(ix, iz - 1):
				h = _side_height(ix, iz, ix + 1, iz, sx)
			elif sz == K and not is_fine(ix, iz + 1):
				h = _side_height(ix, iz + 1, ix + 1, iz + 1, sx)
			elif sx == 0 and not is_fine(ix - 1, iz):
				h = _side_height(ix, iz, ix, iz + 1, sz)
			elif sx == K and not is_fine(ix + 1, iz):
				h = _side_height(ix + 1, iz, ix + 1, iz + 1, sz)
			else:
				var p := fine_xz(ix, iz, sx, sz)
				h = quantize(raw_height(p.x, p.y))
			out[sz * (K + 1) + sx] = h
	return out


## The height `j` / FINE_SPLIT of the way from grid vertex a to b along a
## cell side (a the lower index): on the side's straight line, the same
## sum on both cells that share it.
func _side_height(ax: int, az: int, bx: int, bz: int, j: int) -> float:
	var ha := vertex_height(ax, az)
	return ha + (vertex_height(bx, bz) - ha) * (float(j) / FINE_SPLIT)


## The FINE_SPLIT - 1 points inside the side from grid vertex a to b (a the
## lower index), from a to b.
func _side_points(ax: int, az: int, bx: int, bz: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	var a := vertex_xz(ax, az)
	var b := vertex_xz(bx, bz)
	for j in range(1, FINE_SPLIT):
		var xz := a + (b - a) * (float(j) / FINE_SPLIT)
		out.append(Vector3(xz.x, _side_height(ax, az, bx, bz, j), xz.y))
	return out


## Cell (ix, iz)'s triangles (three vertices each, wound so the top faces
## up): a fine cell's small ones, else its two, each cut into a fan where a
## fine neighbour shares one of its sides.
func cell_triangles(ix: int, iz: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	if is_fine(ix, iz):
		const K := FINE_SPLIT
		var heights: PackedFloat32Array = _fine[iz * cells() + ix]
		for sz in K:
			for sx in K:
				var p00 := _fine_vertex(ix, iz, sx, sz, heights)
				var p10 := _fine_vertex(ix, iz, sx + 1, sz, heights)
				var p01 := _fine_vertex(ix, iz, sx, sz + 1, heights)
				var p11 := _fine_vertex(ix, iz, sx + 1, sz + 1, heights)
				out.append_array(PackedVector3Array([p00, p10, p11, p00, p11, p01]))
		return out
	var p00 := _vertex(ix, iz)
	var p10 := _vertex(ix + 1, iz)
	var p01 := _vertex(ix, iz + 1)
	var p11 := _vertex(ix + 1, iz + 1)
	var none := PackedVector3Array()
	# (p00, p10, p11) owns the south (z = iz) and east sides.
	var south := _side_points(ix, iz, ix + 1, iz) if is_fine(ix, iz - 1) else none
	var east := _side_points(ix + 1, iz, ix + 1, iz + 1) if is_fine(ix + 1, iz) else none
	_fan(out, p00, p10, p11, south, east)
	# (p11, p01, p00) owns the north and west sides (walked backwards).
	var north := _reversed(_side_points(ix, iz + 1, ix + 1, iz + 1)) if is_fine(ix, iz + 1) else none
	var west := _reversed(_side_points(ix, iz, ix, iz + 1)) if is_fine(ix - 1, iz) else none
	_fan(out, p11, p01, p00, north, west)
	return out


func _fine_vertex(ix: int, iz: int, sx: int, sz: int, heights: PackedFloat32Array) -> Vector3:
	var p := fine_xz(ix, iz, sx, sz)
	return Vector3(p.x, heights[sz * (FINE_SPLIT + 1) + sx], p.y)


static func _reversed(points: PackedVector3Array) -> PackedVector3Array:
	var out := points.duplicate()
	out.reverse()
	return out


## Triangle (a, b, c) with extra points along its sides a-b (`ab`, from a)
## and b-c (`bc`, from b), cut into triangles that use every point.
static func _fan(out: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3,
		ab: PackedVector3Array, bc: PackedVector3Array) -> void:
	var prev := a
	for p in ab:
		out.append_array(PackedVector3Array([prev, p, c]))
		prev = p
	if bc.is_empty():
		out.append_array(PackedVector3Array([prev, b, c]))
		return
	var apex := prev
	prev = b
	for p in bc:
		out.append_array(PackedVector3Array([apex, prev, p]))
		prev = p
	out.append_array(PackedVector3Array([apex, prev, c]))


## The lowest and highest vertex (x, y) of the outer `rings` rows of the grid
## on every side (after build()): the ground along the map's edge walls.
func edge_height_range(rings: int = 2) -> Vector2:
	var low := INF
	var high := -INF
	for iz in _count:
		for ix in _count:
			if mini(mini(ix, iz), mini(_count - 1 - ix, _count - 1 - iz)) >= rings:
				continue
			var h := _heights[iz * _count + ix]
			low = minf(low, h)
			high = maxf(high, h)
	return Vector2(low, high)


## A flat's height (after build()).
func flat_height(index: int) -> float:
	return _levels[index]


func _unflattened(x: float, z: float) -> float:
	var h := _noise.get_noise_2d(x, z) * noise_amplitude * 1.6
	for hill: Array in hills:
		var d: float = (Vector2(x, z) - hill[0]).length()
		h += float(hill[2]) * smooth(1.0 - d / maxf(float(hill[1]), 0.01))
	var edge := maxf(absf(x), absf(z))
	var rise := smooth((edge - edge_start) / maxf(size / 2.0 - edge_start, 0.01))
	h += edge_height * rise * (0.7 + 0.3 * (_detail.get_noise_2d(x, z) + 1.0))
	return h


## The ground height at (x, z): exactly the collision surface (the triangle
## the point is over). Outside the grid: the nearest edge vertex row.
func surface_height(x: float, z: float) -> float:
	var half := size / 2.0
	var gx := clampf((x + half) / cell, 0.0, float(_count - 1))
	var gz := clampf((z + half) / cell, 0.0, float(_count - 1))
	var ix := mini(int(gx), _count - 2)
	var iz := mini(int(gz), _count - 2)
	var fx := gx - ix
	var fz := gz - iz
	var h00: float
	var h10: float
	var h01: float
	var h11: float
	var fine: Variant = _fine.get(iz * (_count - 1) + ix)
	if fine != null:
		const K := FINE_SPLIT
		var heights: PackedFloat32Array = fine
		var sx := mini(int(fx * K), K - 1)
		var sz := mini(int(fz * K), K - 1)
		fx = fx * K - sx
		fz = fz * K - sz
		h00 = heights[sz * (K + 1) + sx]
		h10 = heights[sz * (K + 1) + sx + 1]
		h01 = heights[(sz + 1) * (K + 1) + sx]
		h11 = heights[(sz + 1) * (K + 1) + sx + 1]
	else:
		h00 = vertex_height(ix, iz)
		h10 = vertex_height(ix + 1, iz)
		h01 = vertex_height(ix, iz + 1)
		h11 = vertex_height(ix + 1, iz + 1)
	if fx >= fz:
		return h00 + (h10 - h00) * fx + (h11 - h10) * fz
	return h00 + (h11 - h01) * fx + (h01 - h00) * fz


## The up-facing normal of the triangle under (x, z).
func surface_normal(x: float, z: float) -> Vector3:
	var e := 0.05
	var dx := surface_height(x + e, z) - surface_height(x - e, z)
	var dz := surface_height(x, z + e) - surface_height(x, z - e)
	return Vector3(-dx, 2.0 * e, -dz).normalized()


## Every triangle, three vertices each, wound so the top faces up (Godot's
## front faces): for the collision shape and the mesh. Cell by cell
## (cell_triangles).
func faces() -> PackedVector3Array:
	var out := PackedVector3Array()
	var n := cells()
	for iz in n:
		for ix in n:
			if is_fine(ix, iz) or is_fine(ix - 1, iz) or is_fine(ix + 1, iz) \
					or is_fine(ix, iz - 1) or is_fine(ix, iz + 1):
				out.append_array(cell_triangles(ix, iz))
				continue
			var p00 := _vertex(ix, iz)
			var p10 := _vertex(ix + 1, iz)
			var p01 := _vertex(ix, iz + 1)
			var p11 := _vertex(ix + 1, iz + 1)
			out.append_array(PackedVector3Array([p00, p10, p11, p00, p11, p01]))
	return out


func _vertex(ix: int, iz: int) -> Vector3:
	var p := vertex_xz(ix, iz)
	return Vector3(p.x, vertex_height(ix, iz), p.y)


## Which flat (index) covers (x, z) at its full height, or -1.
func flat_at(x: float, z: float) -> int:
	for i in flats.size():
		if (Vector2(x, z) - flats[i][0]).length() <= float(flats[i][1]):
			return i
	return -1


## Meters from (x, z) to the nearest road's centre line minus half its width
## (negative = on a road). INF without roads.
func road_distance(x: float, z: float) -> float:
	var best := INF
	var p := Vector2(x, z)
	for road: Array in roads:
		var points: PackedVector2Array = road[0]
		for i in points.size() - 1:
			var a := points[i]
			var b := points[i + 1]
			var ab := b - a
			var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
			best = minf(best, (p - (a + ab * t)).length() - float(road[1]) / 2.0)
	return best


## The colour of a triangle centred on `c` with face normal `normal`: a
## water's muddy bed, wet shore and sandy bank, a stream's bed and gravel
## (its banks damp), rock on steep slopes and high
## up, dirt on roads and dirt flats, paving on stone flats, else grass with a
## little variation.
func triangle_color(c: Vector3, normal: Vector3) -> Color:
	var water := water_index(c.x, c.z)
	var damp := 0.0
	if water >= 0 and shore_offset(water, c.x, c.z) < float(waters[water][3]):
		var surface := water_surface(water)
		if c.y < surface - 0.3:
			return BED.lerp(BED_DARK, _variation(c))
		if c.y < surface + 0.2:
			return SAND.lerp(SAND_DARK, _variation(c))
		damp = 0.35
	elif water < 0 and not streams.is_empty():
		var stream := stream_index(c.x, c.z)
		if stream >= 0 and stream_offset(stream, c.x, c.z) < float(streams[stream][3]):
			var surface := stream_surface(stream, c.x, c.z)
			if c.y < surface - 0.12:
				return STREAM_BED.lerp(STREAM_BED_DARK, _variation(c))
			if c.y < surface + 0.12:
				return GRAVEL.lerp(GRAVEL_DARK, _variation(c))
			damp = 0.35
	var flat := flat_at(c.x, c.z)
	if flat >= 0:
		match String(flats[flat][4]):
			"stone":
				return Color(0.47, 0.45, 0.42).lerp(Color(0.41, 0.39, 0.37), _variation(c))
			"dirt":
				return Color(0.5, 0.42, 0.3).lerp(Color(0.45, 0.38, 0.27), _variation(c))
	if road_distance(c.x, c.z) <= 0.0:
		return Color(0.52, 0.44, 0.32).lerp(Color(0.47, 0.4, 0.29), _variation(c))
	if normal.y < 0.78 or c.y > 18.0:
		return Color(0.4, 0.39, 0.37).lerp(Color(0.33, 0.32, 0.31), _variation(c))
	var grass := Color(0.36, 0.52, 0.3).lerp(Color(0.42, 0.56, 0.31), _variation(c))
	if normal.y < 0.9:
		grass = grass.lerp(Color(0.45, 0.44, 0.38), 0.4)
	grass = grass.lerp(DAMP_GRASS, damp)
	return Color(grass.r * GRASS_SHADE, grass.g * GRASS_SHADE, grass.b * GRASS_SHADE)


func _variation(c: Vector3) -> float:
	return (_detail.get_noise_2d(c.x * 3.1, c.z * 3.1) + 1.0) / 2.0
