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
## The grid covers x and z from centre - size/2 to centre + size/2 in cells
## of `cell` meters (`center`: the map needn't be centred on the origin).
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
## Open grass between these two (by a noise of the point), before GRASS_SHADE.
const GRASS := Color(0.36, 0.52, 0.3)
const GRASS_LIGHT := Color(0.42, 0.56, 0.31)
## How much a pond's bank is pulled toward DAMP_GRASS (0..1).
const POND_DAMP := 0.35
## Per-pixel shores (pond_shore_height, terrain.gdshader): meters past a
## pond's bank a vertex still carries its height over the surface (so every
## triangle with its middle on the bank has it at all three corners), the
## height given past the bank where the ground dips under the surface (a dry
## hollow: no water drawn, so no bed or sand either), and the height for
## "no pond near" (over every band).
const SHORE_REACH := 8.0
const SHORE_DRY := 1.0
const SHORE_NONE := 8.0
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
## Meters: the squares road segments are sorted into for road_distance's
## quick path, and how far around its road a segment is listed (the most a
## quick `within` may be).
const ROAD_GRID := 32.0
const ROAD_GRID_PAD := 8.0
## A fine cell is split into this many smaller cells along each side.
const FINE_SPLIT := 4
## Meters past a stream's bank that are still fine.
const FINE_MARGIN := 1.0

## Every grass colour (meadow, grassy slopes, damp banks) is multiplied by
## this (linear): 0.76 linear ≈ 0.88 on screen (sRGB), i.e. ~12% darker
## (session 77). Roads, flats, rock, sand and beds keep theirs.
const GRASS_SHADE := 0.76

## Meters along x (and z, unless size_z is set).
var size := 400.0
## Meters along z when the map isn't square (0 = `size`); see rows().
var size_z := 0.0
## The grid's centre (x, z; m). The edge mountains are measured from it.
var center := Vector2.ZERO
## Meters per grid cell.
var cell := 4.0
var noise_seed := 1
## Meters: the rolling noise goes from -amplitude to +amplitude (about).
var noise_amplitude := 4.0
## Meters between noise hills (roughly).
var noise_wavelength := 90.0
## Meters from the centre along x where the edge mountains start rising (the
## same strip along every side of a longer map), and how high they get at the edge.
var edge_start := 170.0
var edge_height := 40.0
## Ridges: [PackedVector2Array points (a line, m), height (m), width (m: from
## the crest to its foot on either side)]: a long mountain wall like the edge
## mountains (same profile and variation), e.g. between two regions. Where
## two overlap the higher wins. Passes cut through them.
var ridges: Array = []
## Passes: [Vector2 centre, radius (m: no ridge at all within it), blend (m
## over which the ridge comes back)]: gaps in the ridges (only the ridges:
## hills and the noise stay), where roads cross.
var passes: Array = []
## Hills: [Vector2 centre, radius (m), height (m; negative = a hollow)].
var hills: Array = []
## Flat areas: [Vector2 centre, radius (m), blend (m of slope around it),
## height (m; NAN = the ground's own height at its centre, before any flat),
## ground ("grass", "dirt" or "stone": its colour), strength (optional,
## 0..1, default 1: see flat_strength)].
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
## Streams with no water for now (set_stream_dry), by index.
var _dry_streams: Dictionary[int, bool] = {}

var _noise: FastNoiseLite
var _detail: FastNoiseLite
var _shore: FastNoiseLite
var _heights := PackedFloat32Array()
## Each flat's height (an automatic one worked out), by index.
var _levels := PackedFloat32Array()
## Each water's level ground height (the surface is WATER_DROP below), by index.
var _water_levels := PackedFloat32Array()
var _stream_edge: FastNoiseLite
## Road segments by ROAD_GRID square (Vector2i -> PackedInt32Array of
## road index * 4096 + segment index): every segment within ROAD_GRID_PAD m
## of the square (built by build(); road_distance's quick path).
var _road_grid := {}
## Flats by ROAD_GRID square (Vector2i -> PackedInt32Array of flat indices
## in order): every flat whose square around its circle reaches the square
## (built by build(); flat_at's quick path).
var _flat_grid := {}
## Per water: its centre x, z and water_reach (build()), for _beyond_water.
var _water_circles := PackedFloat64Array()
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
var _count_z := 0


## Cells along each side.
func cells() -> int:
	return maxi(1, roundi(size / cell))


## Cells along z (cells() along x).
func rows() -> int:
	return maxi(1, roundi(depth() / cell))


## Meters along z.
func depth() -> float:
	return size_z if size_z > 0.0 else size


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
	_count_z = rows() + 1
	_road_grid.clear()
	for r in roads.size():
		var points: PackedVector2Array = roads[r][0]
		for k in points.size() - 1:
			var box := Rect2(points[k], Vector2.ZERO).expand(points[k + 1]) \
					.grow(float(roads[r][1]) / 2.0 + ROAD_GRID_PAD)
			for gz in range(floori(box.position.y / ROAD_GRID), floori(box.end.y / ROAD_GRID) + 1):
				for gx in range(floori(box.position.x / ROAD_GRID), floori(box.end.x / ROAD_GRID) + 1):
					var key := Vector2i(gx, gz)
					var list: PackedInt32Array = _road_grid.get(key, PackedInt32Array())
					list.append(r * 4096 + k)
					_road_grid[key] = list
	_flat_grid.clear()
	for f in flats.size():
		var c: Vector2 = flats[f][0]
		var r := float(flats[f][1])
		for gz in range(floori((c.y - r) / ROAD_GRID), floori((c.y + r) / ROAD_GRID) + 1):
			for gx in range(floori((c.x - r) / ROAD_GRID), floori((c.x + r) / ROAD_GRID) + 1):
				var key := Vector2i(gx, gz)
				var list: PackedInt32Array = _flat_grid.get(key, PackedInt32Array())
				list.append(f)
				_flat_grid[key] = list
	_levels.clear()
	for flat: Array in flats:
		var level := float(flat[3])
		if is_nan(level):
			var centre: Vector2 = flat[0]
			level = _unflattened(centre.x, centre.y)
		_levels.append(quantize(level))
	_water_circles.clear()
	for i in waters.size():
		_water_circles.append_array([waters[i][0].x, waters[i][0].y, water_reach(i)])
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
	_heights.resize(_count * _count_z)
	for iz in _count_z:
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
	var o := origin()
	return Vector2(o.x + ix * cell, o.y + iz * cell)


## The grid's lowest x/z corner (vertex (0, 0)).
func origin() -> Vector2:
	return center - Vector2(size, depth()) / 2.0


## The map's ground, x/z (m).
func bounds() -> Rect2:
	return Rect2(origin(), Vector2(size, depth()))


## Whether (x, z) is on the grid (its edges included).
func has_point(x: float, z: float) -> bool:
	var o := origin()
	return x >= o.x and z >= o.y and x <= o.x + size and z <= o.y + depth()


## Height of grid vertex (ix, iz) (after build()).
func vertex_height(ix: int, iz: int) -> float:
	ix = clampi(ix, 0, _count - 1)
	iz = clampi(iz, 0, _count_z - 1)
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
		# Past radius + blend the weight is exactly 0 (h unchanged): a quick
		# box test skips it, the same heights on a big map with many flats.
		var reach := float(flat[1]) + maxf(float(flat[2]), 0.01) + 1.0
		var centre: Vector2 = flat[0]
		if absf(x - centre.x) > reach or absf(z - centre.y) > reach:
			continue
		var d: float = (Vector2(x, z) - flat[0]).length()
		var w := 1.0 - smooth((d - float(flat[1])) / maxf(float(flat[2]), 0.01))
		h = lerpf(h, _levels[i], w * flat_strength(i))
	return h


## How far flat i pulls the ground to its level, 0..1. Under 1 it only softens
## the ground (a fen's floor): no level place, so flat_at skips it and decor
## grows on it.
func flat_strength(i: int) -> float:
	return float(flats[i][5]) if (flats[i] as Array).size() > 5 else 1.0


## Water i over ground `h` at (x, z): levelled out to its bank (blending back
## to `h` over `blend` m), the bank falling WATER_DROP to the shoreline, then
## the bed down to `depth` below the surface. Polynomials only (no smooth step
## at the shoreline: the ground keeps a slope through the waterline, so the
## shore is a clean line, not a wide strip at water level).
func _water_bed(i: int, x: float, z: float, h: float) -> float:
	var water: Array = waters[i]
	var bank := maxf(float(water[3]), 0.01)
	var blend := maxf(float(water[4]), 0.01)
	if _beyond_water(i, x, z, bank + blend):
		return h
	var e := shore_offset(i, x, z)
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


## Whether (x, z) is surely `margin` m or more past water i's shoreline
## (shore_offset >= margin), without its noise: the shoreline never reaches
## past water_reach. A quick test for big maps.
func _beyond_water(i: int, x: float, z: float, margin: float) -> bool:
	if _water_circles.size() != waters.size() * 3:
		return false
	var reach := _water_circles[i * 3 + 2] + margin
	var dx := x - _water_circles[i * 3]
	var dz := z - _water_circles[i * 3 + 1]
	return dx * dx + dz * dz >= reach * reach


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
		if _beyond_water(i, x, z, float(waters[i][3]) + float(waters[i][4])):
			continue
		var e := shore_offset(i, x, z)
		if e < float(waters[i][3]) + float(waters[i][4]) and e < best_offset:
			best = i
			best_offset = e
	return best


## Whether water i's surface is drawn over (x, z): within its shoreline +
## bank. The one "is there pond water here" test: WaterMeshes draws a
## pond's surface over the ground triangles whose middle passes it (and that
## dip below the surface), and water_height_at (wading, the camera clamp,
## things drawn at the surface) gives the surface only where it passes. Past
## the bank the ground blends back to the land around (water_index's reach),
## which may dip below the pond's level: a dry hollow, no water drawn.
func pond_drawn_at(i: int, x: float, z: float) -> bool:
	var bank := float(waters[i][3])
	if _beyond_water(i, x, z, bank + 0.01):
		return false
	return shore_offset(i, x, z) <= bank


## The pond whose surface is drawn over (x, z) (pond_drawn_at), the nearest
## shoreline first, or -1.
func drawn_pond_at(x: float, z: float) -> int:
	var best := -1
	var best_offset := INF
	for i in waters.size():
		if not pond_drawn_at(i, x, z):
			continue
		var e := shore_offset(i, x, z)
		if e < best_offset:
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


## The stream whose surface is drawn over (x, z), or -1: within its bank,
## outside every pond's drawn water (a pond's shoreline + bank is the
## pond's). The one "is there stream water here" test, shared by
## WaterMeshes.stream_triangles (on a triangle's middle) and water_height_at.
func drawn_stream_at(x: float, z: float) -> int:
	var stream := stream_index(x, z)
	if stream < 0 or stream_offset(stream, x, z) > float(streams[stream][3]):
		return -1
	return stream if drawn_pond_at(x, z) < 0 else -1


## The water surface over (x, z) (m), or NAN: a pond's or stream's where its
## surface is drawn (drawn_pond_at, drawn_stream_at). Wading, the camera clamp
## and things drawn at the surface all read it, so none of them finds water
## over dry ground (a hollow past a pond's bank, below its level).
func water_height_at(x: float, z: float) -> float:
	var pond := drawn_pond_at(x, z)
	if pond >= 0:
		return water_surface(pond)
	var stream := drawn_stream_at(x, z)
	if stream >= 0 and not _dry_streams.has(stream):
		return stream_surface(stream, x, z)
	return NAN


## Client: stream `i`'s bed is dry for this player now (StoryWorld): no water
## surface over it. The ground is the same either way.
func set_stream_dry(i: int, dry: bool) -> void:
	if dry:
		_dry_streams[i] = true
	else:
		_dry_streams.erase(i)


## Client: whether stream `i` is dry for this player now.
func is_stream_dry(i: int) -> bool:
	return _dry_streams.has(i)


## Marks every cell a stream's channel or bank (+ FINE_MARGIN) may reach as fine.
func _mark_fine(i: int) -> void:
	var points: PackedVector2Array = streams[i][0]
	var reach := stream_reach(i) + FINE_MARGIN + cell * 0.7072
	var box := Rect2(points[0], Vector2.ZERO)
	for p in points:
		box = box.expand(p)
	box = box.grow(reach + cell)
	var o := origin()
	var n := cells()
	var x0 := clampi(floori((box.position.x - o.x) / cell), 0, n - 1)
	var x1 := clampi(floori((box.end.x - o.x) / cell), 0, n - 1)
	var z0 := clampi(floori((box.position.y - o.y) / cell), 0, rows() - 1)
	var z1 := clampi(floori((box.end.y - o.y) / cell), 0, rows() - 1)
	for iz in range(z0, z1 + 1):
		for ix in range(x0, x1 + 1):
			var centre := vertex_xz(ix, iz) + Vector2(cell, cell) / 2.0
			if stream_nearest(i, centre.x, centre.y).x < reach:
				_fine[iz * n + ix] = true


## Whether cell (ix, iz) is split fine (false outside the grid).
func is_fine(ix: int, iz: int) -> bool:
	var n := cells()
	if ix < 0 or iz < 0 or ix >= n or iz >= rows():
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
	for iz in _count_z:
		for ix in _count:
			if mini(mini(ix, iz), mini(_count - 1 - ix, _count_z - 1 - iz)) >= rings:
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
		# Past its radius a hill adds exactly 0: skipped by a box test.
		var centre: Vector2 = hill[0]
		var r := maxf(float(hill[1]), 0.01) + 1.0
		if absf(x - centre.x) > r or absf(z - centre.y) > r:
			continue
		var d: float = (Vector2(x, z) - hill[0]).length()
		h += float(hill[2]) * smooth(1.0 - d / maxf(float(hill[1]), 0.01))
	# How far out, as if the map were square: both ends of a longer map get
	# the same mountains as its sides.
	var edge := maxf(absf(x - center.x), absf(z - center.y) - (depth() - size) / 2.0)
	var rise := smooth((edge - edge_start) / maxf(size / 2.0 - edge_start, 0.01))
	var ridge := ridge_height(x, z)
	if rise > 0.0 or ridge > 0.0:
		var variation := 0.7 + 0.3 * (_detail.get_noise_2d(x, z) + 1.0)
		h += maxf(edge_height * rise, ridge) * variation
	return h


## The ridges' height at (x, z) before the edge mountains' variation (m): the
## highest ridge's rise toward its crest (the edge mountains' profile, over
## its width), lowered to nothing in a pass.
func ridge_height(x: float, z: float) -> float:
	var best := 0.0
	var p := Vector2(x, z)
	for ridge: Array in ridges:
		var width := maxf(float(ridge[2]), 0.01)
		var d := _line_distance(ridge[0], p)
		if d < width:
			best = maxf(best, float(ridge[1]) * smooth(1.0 - d / width))
	if best > 0.0:
		best *= pass_factor(x, z)
	return best


## How much of the ridges stands at (x, z): 0 inside a pass, rising back to
## 1 over its blend.
func pass_factor(x: float, z: float) -> float:
	var f := 1.0
	for gap: Array in passes:
		var d: float = (Vector2(x, z) - gap[0]).length()
		f = minf(f, smooth((d - float(gap[1])) / maxf(float(gap[2]), 0.01)))
	return f


## Meters from p to the nearest point of a line through `points`.
static func _line_distance(points: PackedVector2Array, p: Vector2) -> float:
	var best := INF
	if points.size() == 1:
		return (p - points[0]).length()
	for i in points.size() - 1:
		var a := points[i]
		var ab := points[i + 1] - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		best = minf(best, (p - (a + ab * t)).length())
	return best


## The ground height at (x, z): exactly the collision surface (the triangle
## the point is over). Outside the grid: the nearest edge vertex row.
func surface_height(x: float, z: float) -> float:
	var o := origin()
	var gx := clampf((x - o.x) / cell, 0.0, float(_count - 1))
	var gz := clampf((z - o.y) / cell, 0.0, float(_count_z - 1))
	var ix := mini(int(gx), _count - 2)
	var iz := mini(int(gz), _count_z - 2)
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
	for iz in rows():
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
	if not _flat_grid.is_empty():
		for i: int in _flat_grid.get(Vector2i(floori(x / ROAD_GRID), floori(z / ROAD_GRID)), PackedInt32Array()):
			var centre: Vector2 = flats[i][0]
			if (Vector2(x, z) - centre).length() <= float(flats[i][1]) and flat_strength(i) >= 1.0:
				return i
		return -1
	for i in flats.size():
		var centre: Vector2 = flats[i][0]
		var r := float(flats[i][1])
		if absf(x - centre.x) > r or absf(z - centre.y) > r:
			continue
		if (Vector2(x, z) - centre).length() <= r and flat_strength(i) >= 1.0:
			return i
	return -1


## Meters from (x, z) to the nearest road's centre line minus half its width
## (negative = on a road). INF without roads.
## With `within` (m, at most ROAD_GRID_PAD, after build()) it's quicker on a
## big map: exact when under `within`, else only some value at least
## `within` (INF far from every road).
func road_distance(x: float, z: float, within := INF) -> float:
	var best := INF
	var p := Vector2(x, z)
	if within <= ROAD_GRID_PAD and (roads.is_empty() or not _road_grid.is_empty()):
		var key := Vector2i(floori(x / ROAD_GRID), floori(z / ROAD_GRID))
		for id: int in _road_grid.get(key, PackedInt32Array()):
			var road: Array = roads[id / 4096]
			var points: PackedVector2Array = road[0]
			best = minf(best, _segment_distance(p, points[id % 4096], points[id % 4096 + 1]) - float(road[1]) / 2.0)
		return best
	for road: Array in roads:
		var points: PackedVector2Array = road[0]
		for i in points.size() - 1:
			best = minf(best, _segment_distance(p, points[i], points[i + 1]) - float(road[1]) / 2.0)
	return best


## Meters from p to the segment a-b.
static func _segment_distance(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	return (p - (a + ab * t)).length()


## What the ground is at `p` (a point on it): Vector2(TerrainWeights.KIND_*,
## damp 0..1). A water's muddy bed and sandy waterline, a stream's bed and
## gravel (their banks damp), a stone or dirt flat, else open land (grass,
## rock or road: the slope, height and road distance decide). Pure; the
## colours (triangle_color) and the texture weights (ground_weights) both
## come from it.
##
## `pond_shore_per_pixel`: a pond's bed, sand and damp bank are left out
## (plain land there, never a stream's), because terrain.gdshader paints them
## per pixel from the height over the pond's surface (pond_shore_height):
## the textured ground on a client. Per triangle (the plain material, grass
## scatter) they follow the triangles' 4 m steps.
func ground_kind(p: Vector3, pond_shore_per_pixel := false) -> Vector2:
	var water := water_index(p.x, p.z)
	var damp := 0.0
	if water >= 0 and shore_offset(water, p.x, p.z) < float(waters[water][3]) \
			and not pond_shore_per_pixel:
		var surface := water_surface(water)
		if p.y < surface - 0.3:
			return Vector2(TerrainWeights.KIND_BED, 0.0)
		if p.y < surface + 0.2:
			return Vector2(TerrainWeights.KIND_SHORE, 0.0)
		damp = POND_DAMP
	elif water < 0 and not streams.is_empty():
		var stream := stream_index(p.x, p.z)
		if stream >= 0 and stream_offset(stream, p.x, p.z) < float(streams[stream][3]):
			var surface := stream_surface(stream, p.x, p.z)
			if p.y < surface - 0.12:
				return Vector2(TerrainWeights.KIND_STREAM_BED, 0.0)
			if p.y < surface + 0.12:
				return Vector2(TerrainWeights.KIND_GRAVEL, 0.0)
			damp = 0.35
	var flat := flat_at(p.x, p.z)
	if flat >= 0:
		match String(flats[flat][4]):
			"stone":
				return Vector2(TerrainWeights.KIND_STONE_FLAT, 0.0)
			"dirt":
				return Vector2(TerrainWeights.KIND_DIRT_FLAT, 0.0)
	return Vector2(TerrainWeights.KIND_LAND, damp)


## For the per-pixel shore (terrain.gdshader): the ground at `p` (a mesh
## vertex) in meters over the surface of the pond whose shoreline is nearest,
## for vertices within its bank + SHORE_REACH; SHORE_DRY at least past the
## bank (pond_drawn_at: no water drawn there, so never bed or sand); else
## SHORE_NONE. Linear over a flat triangle, so the shader's bands (bed under
## the surface, sand along the waterline, a damp bank) follow the real
## waterline, not the triangles. Clamped to +-SHORE_NONE.
func pond_shore_height(p: Vector3) -> float:
	var best := SHORE_NONE
	var best_offset := INF
	for i in waters.size():
		var bank := float(waters[i][3])
		if _beyond_water(i, p.x, p.z, bank + SHORE_REACH):
			continue
		var e := shore_offset(i, p.x, p.z)
		if e >= bank + SHORE_REACH or e >= best_offset:
			continue
		var h := p.y - water_surface(i)
		if e > bank:
			h = maxf(h, SHORE_DRY)
		best = clampf(h, -SHORE_NONE, SHORE_NONE)
		best_offset = e
	return best


## The sand colour of a pond's waterline at `p` (linear, before any region
## palette): SAND to SAND_DARK by a noise of the point.
func shore_sand_color(p: Vector3) -> Color:
	return SAND.lerp(SAND_DARK, _variation(p))


## The texture layer weights (TerrainWeights, sum 1) at `p` on a face with
## normal `normal`, in a region frosted by `frost` (0..1). `kind` is
## ground_kind(p) when the caller already has it.
func ground_weights(p: Vector3, normal: Vector3, frost := 0.0, kind := Vector2(-1, 0)) -> PackedFloat32Array:
	if kind.x < 0.0:
		kind = ground_kind(p)
	var road := INF
	if int(kind.x) == TerrainWeights.KIND_LAND:
		road = road_distance(p.x, p.z, TerrainWeights.ROAD_BLEND)
	return TerrainWeights.weights(int(kind.x), kind.y, road, normal.y, p.y, frost)


## The colour of a triangle centred on `c` with face normal `normal`: a
## water's muddy bed, wet shore and sandy bank, a stream's bed and gravel
## (its banks damp), rock on steep slopes and high
## up, dirt on roads and dirt flats, paving on stone flats, else grass with a
## little variation.
## `pond_shore_per_pixel`: see ground_kind.
func triangle_color(c: Vector3, normal: Vector3, pond_shore_per_pixel := false) -> Color:
	var kind := ground_kind(c, pond_shore_per_pixel)
	match int(kind.x):
		TerrainWeights.KIND_BED:
			return BED.lerp(BED_DARK, _variation(c))
		TerrainWeights.KIND_SHORE:
			return SAND.lerp(SAND_DARK, _variation(c))
		TerrainWeights.KIND_STREAM_BED:
			return STREAM_BED.lerp(STREAM_BED_DARK, _variation(c))
		TerrainWeights.KIND_GRAVEL:
			return GRAVEL.lerp(GRAVEL_DARK, _variation(c))
		TerrainWeights.KIND_STONE_FLAT:
			return Color(0.47, 0.45, 0.42).lerp(Color(0.41, 0.39, 0.37), _variation(c))
		TerrainWeights.KIND_DIRT_FLAT:
			return Color(0.5, 0.42, 0.3).lerp(Color(0.45, 0.38, 0.27), _variation(c))
	var damp := kind.y
	if road_distance(c.x, c.z, 0.5) <= 0.0:
		return Color(0.52, 0.44, 0.32).lerp(Color(0.47, 0.4, 0.29), _variation(c))
	if normal.y < 0.78 or c.y > 18.0:
		return Color(0.4, 0.39, 0.37).lerp(Color(0.33, 0.32, 0.31), _variation(c))
	var grass := GRASS.lerp(GRASS_LIGHT, _variation(c))
	if normal.y < 0.9:
		grass = grass.lerp(Color(0.45, 0.44, 0.38), 0.4)
	grass = grass.lerp(DAMP_GRASS, damp)
	return Color(grass.r * GRASS_SHADE, grass.g * GRASS_SHADE, grass.b * GRASS_SHADE)


func _variation(c: Vector3) -> float:
	return (_detail.get_noise_2d(c.x * 3.1, c.z * 3.1) + 1.0) / 2.0
