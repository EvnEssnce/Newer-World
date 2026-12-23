extends TestCase
## Ponds and lakes: the beds TerrainShape carves (whole 1/64 m heights, below
## the surface inside, banks above it, wadeable depth), the surface and plants
## WaterMeshes builds, decor kept out, and Ashvale's waters kept off its
## markers, props, flats and roads.


func _shape(level := NAN) -> TerrainShape:
	var s := TerrainShape.new()
	s.size = 120.0
	s.cell = 4.0
	s.noise_seed = 3
	s.edge_start = 50.0
	s.edge_height = 10.0
	s.flats.append([Vector2(30, 30), 6.0, 6.0, NAN, "stone"])
	# centre, radius, depth, bank, blend, level, wobble
	s.waters.append([Vector2(-10, -5), 14.0, 1.0, 4.0, 8.0, level, 0.25])
	s.build()
	return s


## Grid vertices within `reach` m of water i's centre: Vector3(x, height, z).
func _vertices_near(s: TerrainShape, i: int, reach: float) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var centre: Vector2 = s.waters[i][0]
	for iz in s.cells() + 1:
		for ix in s.cells() + 1:
			var p := s.vertex_xz(ix, iz)
			if (p - centre).length() <= reach:
				out.append(Vector3(p.x, s.vertex_height(ix, iz), p.y))
	return out


func test_bed_heights_are_whole_quanta() -> void:
	var s := _shape()
	var checked := 0
	for v in _vertices_near(s, 0, 30.0):
		assert_eq(v.y, TerrainShape.quantize(v.y), "vertex at %s" % v)
		checked += 1
	assert_true(checked > 100)
	assert_eq(s.water_surface(0), TerrainShape.quantize(s.water_surface(0)), "the surface too")


func test_the_bed_is_below_the_surface_and_the_bank_above_it() -> void:
	var s := _shape()
	var surface := s.water_surface(0)
	var under := 0
	for v in _vertices_near(s, 0, 30.0):
		var e := s.shore_offset(0, v.x, v.z)
		if e < -0.5:
			assert_true(v.y < surface, "in the water at %s" % v)
			assert_true(v.y >= surface - 1.0 - TerrainShape.QUANTUM, "never deeper than its depth at %s" % v)
			under += 1
		elif e >= 0.0 and e <= 4.0:
			assert_true(v.y >= surface, "the bank is dry at %s" % v)
			assert_true(v.y <= s.water_level(0), "and no higher than the level ground at %s" % v)
	assert_true(under > 20, "a real pond")
	assert_almost(s.surface_height(-10, -5), surface - 1.0, 0.02, "full depth in the middle")


func test_the_bed_slope_is_walkable() -> void:
	var s := _shape()
	for v in _vertices_near(s, 0, 30.0):
		var e := s.shore_offset(0, v.x, v.z)
		var n := s.surface_normal(v.x + 1.0, v.z + 0.5)
		if e < 0.0:
			assert_true(n.y > 0.9, "a gentle bed at %s (normal y %.2f)" % [v, n.y])
		elif e < 3.0:
			assert_true(n.y > 0.85, "a gentle bank at %s (normal y %.2f)" % [v, n.y])


func test_the_level_is_the_lowest_ground_around_unless_fixed() -> void:
	var dry := TerrainShape.new()
	dry.size = 120.0
	dry.noise_seed = 3
	dry.edge_start = 50.0
	dry.edge_height = 10.0
	dry.flats.append([Vector2(30, 30), 6.0, 6.0, NAN, "stone"])
	dry.build()
	var s := _shape()
	var level := s.water_level(0)
	for p: Vector2 in [Vector2(-10, -5), Vector2(8, -5), Vector2(-28, -5), Vector2(-10, 13)]:
		assert_true(level <= TerrainShape.quantize(dry.surface_height(p.x, p.y)) + 0.1, "not above the ground at %s" % p)
	assert_eq(_shape(2.5).water_level(0), 2.5)
	assert_eq(_shape(2.5).water_surface(0), 2.5 - TerrainShape.WATER_DROP)


func test_the_shoreline_wobbles() -> void:
	var s := _shape()
	var near := INF
	var far := 0.0
	for k in 64:
		var dir := Vector2.from_angle(TAU * k / 64.0)
		var r := 2.0
		while s.shore_offset(0, -10 + dir.x * r, -5 + dir.y * r) < 0.0 and r < 40.0:
			r += 0.25
		near = minf(near, r)
		far = maxf(far, r)
	assert_true(far - near > 1.5, "%.1f to %.1f m" % [near, far])
	assert_true(far <= s.water_reach(0) + 0.3, "inside its reach")


func test_the_same_fields_carve_the_same_bed() -> void:
	assert_eq(_shape().faces(), _shape().faces())
	assert_eq(WaterMeshes.surface_triangles(_shape(), 0), WaterMeshes.surface_triangles(_shape(), 0))


func test_the_surface_covers_every_wet_vertex_at_water_height() -> void:
	var s := _shape()
	var tris := WaterMeshes.surface_triangles(s, 0)
	assert_true(tris.size() > 0 and tris.size() % 12 == 0, "whole cells' triangles, split in four")
	var covered := {}
	for p in tris:
		assert_eq(p.y, s.water_surface(0))
		covered[Vector2(p.x, p.z)] = true
	for v in _vertices_near(s, 0, 30.0):
		if v.y < s.water_surface(0):
			assert_true(covered.has(Vector2(v.x, v.z)), "wet vertex %s under the surface mesh" % v)
	for i in range(0, tris.size(), 3):
		assert_true(Plane(tris[i], tris[i + 1], tris[i + 2]).normal.y > 0.99, "wound like the ground")


func test_the_surface_is_clearer_at_the_shore() -> void:
	var shore := WaterMeshes.color_at_depth(0.0)
	var shallow := WaterMeshes.color_at_depth(0.3)
	var deep := WaterMeshes.color_at_depth(2.0)
	assert_true(shallow.a < deep.a, "deeper is more opaque")
	assert_true(shore.v > shallow.v and shallow.v > deep.v, "and darker")
	assert_true(WaterMeshes.color_at_depth(-1.0).a > 0.0, "never invisible (alpha 0 is the prewarm)")


func test_plants_are_seeded_and_where_they_belong() -> void:
	var s := _shape()
	var spots := WaterMeshes.plant_spots(s, 0, 9)
	assert_eq(spots, WaterMeshes.plant_spots(s, 0, 9), "same seed, same plants")
	assert_true(spots[0].size() >= 20, "reeds")
	assert_true(spots[1].size() >= 5, "lily pads")
	for reed in spots[0]:
		var e := s.shore_offset(0, reed.x, reed.z)
		assert_true(e >= -1.4 and e <= 0.4, "a reed at the shoreline (%.2f m)" % e)
		assert_almost(reed.y, s.surface_height(reed.x, reed.z), 0.0001, "on the ground")
	for pad in spots[1]:
		assert_true(s.shore_offset(0, pad.x, pad.z) <= -2.0, "a pad out in the water")
		assert_eq(pad.y, s.water_surface(0))
		assert_true(s.water_surface(0) - s.surface_height(pad.x, pad.z) >= 0.4, "over enough water")
	assert_true(WaterMeshes.plants(s, 0, 9) != null)


func test_decor_keeps_out_of_the_water() -> void:
	var s := _shape()
	var scatter := DecorScatter.new()
	scatter.threshold = -1.0
	var trees := scatter.scatter(s, 5, 80, 0.8, 1.2)
	assert_true(trees.size() > 20)
	for t in trees:
		assert_true(s.shore_offset(0, t.x, t.z) >= 4.0 + scatter.water_margin, "a tree at %s" % t)


func test_ground_colours_show_the_bed_and_the_shore() -> void:
	var s := _shape()
	var surface := s.water_surface(0)
	assert_eq(s.triangle_color(Vector3(-10, surface - 0.9, -5), Vector3.UP).r,
			TerrainShape.BED.lerp(TerrainShape.BED_DARK, s._variation(Vector3(-10, surface - 0.9, -5))).r)
	assert_eq(s.water_index(-10, -5), 0)
	assert_eq(s.water_index(50, 50), -1)
	assert_eq(TerrainShape.new().shore_distance(0, 0), INF)


func test_ashvale_waters_keep_clear() -> void:
	var map := GameMap.instantiate_map("ashvale")
	var terrain := map.get_node("Terrain") as Terrain
	var s := terrain.shape()
	assert_true(s.waters.size() >= 3, "Ashvale has ponds")
	var points: Array[Node3D] = []
	for group in GameMap.MARKER_GROUPS:
		points.append_array(map.markers(group))
	for prop: Node in map.get_node(GameMap.PROPS).get_children():
		points.append(prop as Node3D)
	for i in s.waters.size():
		var water: Array = s.waters[i]
		var centre: Vector2 = water[0]
		var bank := float(water[3])
		var outer := s.water_reach(i) + bank + float(water[4])
		var label := "water %d at %s" % [i, centre]
		assert_true(float(water[2]) <= 1.3, label + ": wadeable")
		for node in points:
			if node.get_meta("wading", false):  # built in the water on purpose (Drowsmere)
				continue
			var p := node.position
			var clearance := 6.0 if node.get_parent().name != GameMap.PROPS else 4.0
			if node.get_meta("kind", "") == "campfire":
				clearance = 1.0 # meant for the shore: only off the bank itself
			if node is Palisade:
				clearance = (node as Palisade).radius + 4.0
			assert_true(s.shore_offset(i, p.x, p.z) > bank + clearance, "%s: clear of %s" % [label, node.name])
		for f in s.flats.size():
			var flat: Array = s.flats[f]
			if s.flat_strength(f) < 1.0:  # a softened fen floor lies under its ponds
				continue
			var gap: float = (centre - (flat[0] as Vector2)).length() - float(flat[1]) - float(flat[2])
			assert_true(gap > outer, "%s: clear of the flat at %s" % [label, flat[0]])
		# Its levelled ground and bank: off every road; walkable all the way
		# out (players and the enemies' navmesh: under 40 degrees). Drowsmere's
		# reed causeway runs along the bank between its fens, out of the water.
		var road_clear := bank + 2.0 if centre.y > -600.0 else 1.0
		for v in _vertices_near(s, i, outer):
			var e := s.shore_offset(i, v.x, v.z)
			if e <= road_clear:
				assert_true(s.road_distance(v.x, v.z) > 1.0, "%s: off the road at %s" % [label, v])
			var n := s.surface_normal(v.x + 1.0, v.z + 0.5)
			assert_true(n.y > 0.77, "%s: walkable at %s (normal y %.2f)" % [label, v, n.y])
		# The surface is only drawn over ground corners below it inside the
		# shoreline (none over a dry hollow past the bank).
		for p in WaterMeshes.surface_triangles(s, i):
			var corner := fposmod(p.x + s.size / 2.0, s.cell) == 0.0 and fposmod(p.z + s.size / 2.0, s.cell) == 0.0
			if corner and s.surface_height(p.x, p.z) < s.water_surface(i):
				var in_stream := false  # a stream's channel cut through the bank
				for j in s.streams.size():
					in_stream = in_stream or s.stream_offset(j, p.x, p.z) < 0.0
				assert_true(s.shore_offset(i, p.x, p.z) < 1.0 or in_stream, "%s: water over dry ground at %s" % [label, p])
	map.free()


func test_shader_params_defaults_follow_the_vertex_curve() -> void:
	var p := MapWater.shader_params({})
	assert_eq(p["use_depth"], true)
	assert_eq(p["foam_depth"], WaterMeshes.FOAM_DEPTH)
	assert_eq(p["full_depth"], WaterMeshes.FULL_DEPTH)
	var foam: Color = WaterMeshes.FOAM
	assert_eq(p["foam_color"], Vector4(foam.r, foam.g, foam.b, foam.a))
	var shallow: Color = WaterMeshes.SHALLOW
	assert_eq(p["shallow_color"], Vector4(shallow.r, shallow.g, shallow.b, shallow.a))
	var deep: Color = WaterMeshes.DEEP
	assert_eq(p["deep_color"], Vector4(deep.r, deep.g, deep.b, deep.a))
	assert_true(p["edge_fade"] >= 0.0)


func test_shader_params_reads_and_clamps_the_section() -> void:
	var p := MapWater.shader_params({"enabled": false, "foam_depth": 0.2, "full_depth": 0.1,
			"edge_fade": -1, "foam_line_width": 0.5, "foam_line_strength": 3.0})
	assert_eq(p["use_depth"], false)
	assert_eq(p["foam_depth"], 0.2)
	assert_true(p["full_depth"] > p["foam_depth"], "full depth kept past the foam")
	assert_eq(p["edge_fade"], 0.0)
	assert_eq(p["foam_line_width"], 0.5)
	assert_eq(p["foam_line_strength"], 1.0)


func test_shader_params_ignore_wrong_types() -> void:
	var p := MapWater.shader_params({"enabled": "yes", "foam_depth": "deep", "edge_fade": 2})
	assert_eq(p["use_depth"], true)
	assert_eq(p["foam_depth"], WaterMeshes.FOAM_DEPTH)
	assert_eq(p["edge_fade"], 2.0)


func test_pond_shore_height_for_the_per_pixel_shore() -> void:
	var s := _shape()
	var surface := s.water_surface(0)
	# In the water and on the bank: the height over the surface, exactly.
	for v in _vertices_near(s, 0, 40.0):
		var e := s.shore_offset(0, v.x, v.z)
		var h := s.pond_shore_height(v)
		if e <= 4.0:
			assert_almost(h, clampf(v.y - surface, -TerrainShape.SHORE_NONE, TerrainShape.SHORE_NONE),
					0.00001, "on the pond's ground at %s" % v)
		elif e < 4.0 + TerrainShape.SHORE_REACH:
			assert_true(h >= TerrainShape.SHORE_DRY, "past the bank: never bed or sand at %s" % v)
		else:
			assert_eq(h, TerrainShape.SHORE_NONE, "far from the pond at %s" % v)
	assert_eq(s.pond_shore_height(Vector3(50, 0, 50)), TerrainShape.SHORE_NONE)
	assert_eq(s.shore_sand_color(Vector3(1, 0, 2)),
			TerrainShape.SAND.lerp(TerrainShape.SAND_DARK, s._variation(Vector3(1, 0, 2))))


func test_per_pixel_shore_leaves_the_pond_out_of_the_triangle_colours() -> void:
	var s := _shape()
	var surface := s.water_surface(0)
	var bed := Vector3(-10, surface - 0.9, -5)
	assert_eq(int(s.ground_kind(bed).x), TerrainWeights.KIND_BED, "per triangle: the bed")
	assert_eq(s.ground_kind(bed, true), Vector2(TerrainWeights.KIND_LAND, 0.0), "per pixel: plain land")
	var shore := Vector3(-10, surface + 0.1, -5)
	assert_eq(int(s.ground_kind(shore).x), TerrainWeights.KIND_SHORE)
	assert_eq(s.ground_kind(shore, true), Vector2(TerrainWeights.KIND_LAND, 0.0))
	var grass := s.triangle_color(bed, Vector3.UP, true)
	assert_true(grass.g > grass.r, "grass-coloured, the shader paints the bed")


func test_shore_colors_match_the_triangle_colours() -> void:
	var c := TerrainTextures.shore_colors()
	var sand := (TerrainShape.SAND + TerrainShape.SAND_DARK) / 2.0
	var bed := (TerrainShape.BED + TerrainShape.BED_DARK) / 2.0
	var ratio: Vector3 = c["shore_bed_ratio"]
	assert_almost(sand.r * ratio.x, bed.r, 0.0001)
	assert_almost(sand.g * ratio.y, bed.g, 0.0001)
	assert_almost(sand.b * ratio.z, bed.b, 0.0001)
	var grass := (TerrainShape.GRASS + TerrainShape.GRASS_LIGHT) / 2.0
	var damp: Vector3 = c["shore_damp_ratio"]
	assert_almost(grass.g * damp.y, TerrainShape.DAMP_GRASS.g, 0.0001)
	assert_eq(c["shore_damp"], TerrainShape.POND_DAMP)
	assert_eq(c["shore_damp_mud"], TerrainWeights.DAMP_MUD)
