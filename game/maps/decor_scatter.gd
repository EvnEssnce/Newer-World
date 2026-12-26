@tool
class_name DecorScatter
extends RefCounted
## Where a map's trees and rocks stand: seeded, so every machine places the
## same ones (their trunks and rocks collide, so prediction needs them
## identical). Pure, unit tested. No trig: positions and sizes only (a model's
## turn around its trunk is cosmetic and left to the visual).
##
## Each result is a Vector4: x, y (the ground under it), z, scale.

## Meters: where a tree may grow, a noise above `threshold` makes forests;
## within `boost_radius` of a boost point (a wood node) the threshold drops by
## `boost`, so wood nodes stand in woods.
var forest_wavelength := 70.0
var threshold := 0.15
var boost_points := PackedVector2Array()
var boost_radius := 28.0
var boost := 0.5
## Keep-out circles: Vector3(x, z, radius) (camps, nodes, spawn points...).
var keep_out: Array[Vector3] = []
## Meters kept clear on each side of a road, beyond its edge.
var road_margin := 2.0
## Flats are kept clear out to radius + blend × this.
var flat_margin := 0.5
## Meters kept clear past a water's or stream's bank (its waterline + bank).
var water_margin := 1.5
## Steepest ground (the surface normal's y must be at least this).
var min_normal_y := 0.8
## Meters between two placed things (times the larger one's scale).
var spacing := 3.0
## Meters from the map's edge kept clear.
var edge_margin := 6.0
## The ground scatter() covers (no area = the whole map). A map that grows
## keeps its old scatter by keeping this at the old bounds.
var area_rect := Rect2()
## Rectangles scatter() leaves empty (regions placed by scatter_cover()).
var skip_rects: Array[Rect2] = []


## `count` trees (or as many as fit in count × 8 tries) on `shape`, seeded.
## With `use_forest` false, density is even (rocks).
func scatter(shape: TerrainShape, seed_value: int, count: int, min_scale: float,
		max_scale: float, use_forest := true) -> Array[Vector4]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var forest := FastNoiseLite.new()
	forest.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	forest.seed = seed_value
	forest.frequency = 1.0 / maxf(forest_wavelength, 1.0)
	var area := (area_rect if area_rect.has_area() else shape.bounds()).grow(-edge_margin)
	var out: Array[Vector4] = []
	# What's placed, by grid square (spacing × max_scale wide: a neighbour that
	# could be too near is in the 3 × 3 squares around), so a big map's
	# thousands of trees don't each check every other one. Same answers as
	# checking them all.
	var grid_size := maxf(spacing * max_scale, 0.5)
	var grid := {}
	var tries := count * 8
	while out.size() < count and tries > 0:
		tries -= 1
		var x := TerrainShape.quantize(rng.randf_range(area.position.x, area.end.x))
		var z := TerrainShape.quantize(rng.randf_range(area.position.y, area.end.y))
		var scale := TerrainShape.quantize(rng.randf_range(min_scale, max_scale))
		if use_forest and forest.get_noise_2d(x, z) < _threshold_at(x, z):
			continue
		if _skipped(x, z):
			continue
		var gx := floori(x / grid_size)
		var gz := floori(z / grid_size)
		var near: Array[Vector4] = []
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				var key := Vector2i(gx + dx, gz + dz)
				if grid.has(key):
					near.append_array(grid[key])
		if not allowed(shape, x, z, scale, near):
			continue
		var placed := Vector4(x, shape.surface_height(x, z), z, scale)
		out.append(placed)
		var own := Vector2i(gx, gz)
		if not grid.has(own):
			var square: Array[Vector4] = []
			grid[own] = square
		grid[own].append(placed)
	return out


## Things in `cover`'s rectangle at its density `per_kind` (per hectare by
## GroundCover.Kind), seeded: a try at (x, z) is kept with the chance
## density / the highest density, so forests fill and grassland stays open.
## `existing` (placed elsewhere) are kept clear of like each other.
func scatter_cover(shape: TerrainShape, seed_value: int, cover: GroundCover,
		per_kind: PackedFloat32Array, min_scale: float, max_scale: float,
		existing: Array[Vector4] = []) -> Array[Vector4]:
	var out: Array[Vector4] = []
	var top := 0.0
	for d in per_kind:
		top = maxf(top, d)
	if cover == null or top <= 0.0:
		return out
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var area := shape.bounds().grow(-edge_margin).intersection(cover.rect)
	var count := int(round(cover.expected(per_kind)))
	var grid_size := maxf(spacing * max_scale, 0.5)
	var grid := {}
	for other in existing:
		_grid_add(grid, other, grid_size)
	var tries := count * 10
	while out.size() < count and tries > 0:
		tries -= 1
		var x := TerrainShape.quantize(rng.randf_range(area.position.x, area.end.x))
		var z := TerrainShape.quantize(rng.randf_range(area.position.y, area.end.y))
		var scale := TerrainShape.quantize(rng.randf_range(min_scale, max_scale))
		if rng.randf() * top >= cover.density_at(per_kind, x, z):
			continue
		var near := _grid_near(grid, x, z, grid_size)
		if not allowed(shape, x, z, scale, near):
			continue
		var placed := Vector4(x, shape.surface_height(x, z), z, scale)
		out.append(placed)
		_grid_add(grid, placed, grid_size)
	return out


func _grid_add(grid: Dictionary, placed: Vector4, grid_size: float) -> void:
	var own := Vector2i(floori(placed.x / grid_size), floori(placed.z / grid_size))
	if not grid.has(own):
		var square: Array[Vector4] = []
		grid[own] = square
	grid[own].append(placed)


func _grid_near(grid: Dictionary, x: float, z: float, grid_size: float) -> Array[Vector4]:
	var gx := floori(x / grid_size)
	var gz := floori(z / grid_size)
	var near: Array[Vector4] = []
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var key := Vector2i(gx + dx, gz + dz)
			if grid.has(key):
				near.append_array(grid[key])
	return near


func _skipped(x: float, z: float) -> bool:
	for r in skip_rects:
		if r.has_point(Vector2(x, z)):
			return true
	return false


## Whether something of `scale` may stand at (x, z), given what's `placed`.
func allowed(shape: TerrainShape, x: float, z: float, scale: float,
		placed: Array[Vector4]) -> bool:
	if shape.surface_normal(x, z).y < min_normal_y:
		return false
	if shape.road_distance(x, z, road_margin) < road_margin:
		return false
	var p := Vector2(x, z)
	for i in shape.flats.size():
		if shape.flat_strength(i) < 1.0:
			continue
		var flat: Array = shape.flats[i]
		if (p - (flat[0] as Vector2)).length() < float(flat[1]) + float(flat[2]) * flat_margin:
			return false
	for i in shape.waters.size():
		if shape.shore_offset(i, x, z) < float(shape.waters[i][3]) + water_margin:
			return false
	for i in shape.streams.size():
		if shape.stream_box_has(i, x, z) \
				and shape.stream_offset(i, x, z) < float(shape.streams[i][3]) + water_margin:
			return false
	for circle in keep_out:
		if (p - Vector2(circle.x, circle.y)).length() < circle.z:
			return false
	for other in placed:
		if (p - Vector2(other.x, other.z)).length() < spacing * maxf(scale, other.w):
			return false
	return true


func _threshold_at(x: float, z: float) -> float:
	var p := Vector2(x, z)
	for point in boost_points:
		if (p - point).length() < boost_radius:
			return threshold - boost
	return threshold
