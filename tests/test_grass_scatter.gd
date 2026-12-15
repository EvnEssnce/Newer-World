extends TestCase


func _scatter() -> GrassScatter:
	var s := GrassScatter.new()
	s.chunk_size = 16.0
	s.tufts_per_m2 = 2.0
	s.sample_step = 1.0
	s.height_min = 0.2
	s.height_max = 0.5
	s.width_min = 0.3
	s.width_max = 0.4
	s.seed_value = 5
	return s


func _const(value: float) -> Callable:
	return func(_x: float, _z: float) -> float: return value


func _flat(x: float, _z: float) -> float:
	return 2.0 + x * 0.0


func test_same_chunk_and_seed_give_the_same_tufts() -> void:
	var s := _scatter()
	var a := s.blades(Vector2i(3, -2), _const(0.7), _flat)
	var b := s.blades(Vector2i(3, -2), _const(0.7), _flat)
	assert_true(a.size() > 0)
	assert_eq(a, b)


func test_other_chunks_and_seeds_differ() -> void:
	var s := _scatter()
	var a := s.blades(Vector2i(0, 0), _const(1.0), _flat)
	var b := s.blades(Vector2i(1, 0), _const(1.0), _flat)
	var a_local := Vector2(a[0], a[2])
	var b_local := Vector2(b[0] - 16.0, b[2])
	assert_true(a_local.distance_to(b_local) > 0.001)
	s.seed_value = 6
	var c := s.blades(Vector2i(0, 0), _const(1.0), _flat)
	assert_true(Vector2(c[0], c[2]).distance_to(a_local) > 0.001)


func test_chunk_seed_is_stable_and_spread() -> void:
	assert_eq(GrassScatter.chunk_seed(7, Vector2i(2, -3)), GrassScatter.chunk_seed(7, Vector2i(2, -3)))
	var seen := {}
	for x in range(-5, 5):
		for z in range(-5, 5):
			seen[GrassScatter.chunk_seed(7, Vector2i(x, z))] = true
	assert_eq(seen.size(), 100)


func test_every_tuft_is_inside_its_chunk_on_the_ground() -> void:
	var s := _scatter()
	for chunk: Vector2i in [Vector2i(0, 0), Vector2i(-4, 7), Vector2i(12, -9)]:
		var tufts := s.blades(chunk, _const(1.0), _flat)
		var o := GrassScatter.chunk_origin(chunk, 16.0)
		for i in range(0, tufts.size(), GrassScatter.STRIDE):
			assert_true(tufts[i] >= o.x and tufts[i] < o.x + 16.0)
			assert_true(tufts[i + 2] >= o.z and tufts[i + 2] < o.z + 16.0)
			assert_eq(GrassScatter.chunk_of(tufts[i], tufts[i + 2], 16.0), chunk)
			assert_almost(tufts[i + 1], 2.0, 0.0001)
			assert_true(tufts[i + 4] >= 0.2 and tufts[i + 4] <= 0.5)
			assert_true(tufts[i + 5] >= 0.3 and tufts[i + 5] <= 0.4)


func test_no_density_no_tufts() -> void:
	var s := _scatter()
	assert_eq(s.blades(Vector2i(1, 1), _const(0.0), _flat).size(), 0)


func test_count_scales_with_density() -> void:
	var s := _scatter()
	var full := s.blades(Vector2i(2, 2), _const(1.0), _flat).size() / GrassScatter.STRIDE
	var half := s.blades(Vector2i(2, 2), _const(0.5), _flat).size() / GrassScatter.STRIDE
	# Full density keeps every candidate (bar the far-edge ones, almost never).
	assert_true(full >= s.candidates() - 2 and full <= s.candidates())
	assert_true(absf(float(half) / full - 0.5) < 0.08, "half %d of %d" % [half, full])
	s.density_multiplier = 0.5
	var thin := s.blades(Vector2i(2, 2), _const(1.0), _flat).size() / GrassScatter.STRIDE
	assert_true(absf(float(thin) / full - 0.5) < 0.02, "thin %d of %d" % [thin, full])


func test_a_sparser_chunk_is_a_subset_of_a_denser_one() -> void:
	var s := _scatter()
	var dense := s.blades(Vector2i(0, 0), _const(0.8), _flat)
	var sparse := s.blades(Vector2i(0, 0), _const(0.3), _flat)
	var places := {}
	for i in range(0, dense.size(), GrassScatter.STRIDE):
		places[Vector2(dense[i], dense[i + 2])] = true
	for i in range(0, sparse.size(), GrassScatter.STRIDE):
		assert_true(places.has(Vector2(sparse[i], sparse[i + 2])))


func test_a_road_stripe_gets_no_tufts() -> void:
	var s := _scatter()
	# A road along x 4..8 of the chunk (density 0 there, sampled every 1 m).
	var road := func(x: float, _z: float) -> float: return 0.0 if x >= 3.0 and x <= 9.0 else 1.0
	var tufts := s.blades(Vector2i(0, 0), road, _flat)
	assert_true(tufts.size() > 0)
	for i in range(0, tufts.size(), GrassScatter.STRIDE):
		assert_false(tufts[i] > 4.0 and tufts[i] < 8.0, "a tuft on the road at x %f" % tufts[i])


func test_density_from_weights() -> void:
	var grass := TerrainWeights.weights(TerrainWeights.KIND_LAND, 0.0, INF, 1.0, 2.0, 0.0)
	assert_almost(GrassScatter.density_from_weights(grass, 1.0, 0.8, 0.35), 1.0, 0.0001)
	var road := TerrainWeights.weights(TerrainWeights.KIND_LAND, 0.0, -2.0, 1.0, 2.0, 0.0)
	assert_almost(GrassScatter.density_from_weights(road, 1.0, 0.8, 0.35), 0.0, 0.0001)
	for kind in [TerrainWeights.KIND_BED, TerrainWeights.KIND_SHORE, TerrainWeights.KIND_STREAM_BED,
			TerrainWeights.KIND_GRAVEL, TerrainWeights.KIND_STONE_FLAT, TerrainWeights.KIND_DIRT_FLAT]:
		var w := TerrainWeights.weights(kind, 0.0, INF, 1.0, 2.0, 0.0)
		assert_almost(GrassScatter.density_from_weights(w, 1.0, 0.8, 0.35), 0.0, 0.0001)
	var damp := TerrainWeights.weights(TerrainWeights.KIND_LAND, 1.0, INF, 1.0, 2.0, 0.0)
	assert_almost(GrassScatter.density_from_weights(damp, 1.0, 0.8, 0.35), 0.5, 0.0001)
	var frosted := TerrainWeights.weights(TerrainWeights.KIND_LAND, 0.0, INF, 1.0, 2.0, 1.0)
	assert_almost(GrassScatter.density_from_weights(frosted, 1.0, 0.8, 0.35), 0.35, 0.0001)
	# Too steep: none, whatever the weights.
	assert_eq(GrassScatter.density_from_weights(grass, 0.7, 0.8, 0.35), 0.0)


func _shape() -> TerrainShape:
	var s := TerrainShape.new()
	s.size = 120.0
	s.cell = 4.0
	s.noise_seed = 3
	s.noise_amplitude = 0.5
	s.edge_start = 50.0
	s.edge_height = 10.0
	s.flats.append([Vector2(30, 30), 6.0, 6.0, NAN, "stone"])
	s.waters.append([Vector2(-10, -5), 14.0, 1.0, 4.0, 8.0, NAN, 0.25])
	s.roads.append([PackedVector2Array([Vector2(20, -40), Vector2(20, 10)]), 4.0])
	s.build()
	return s


func _shape_density(shape: TerrainShape, x: float, z: float) -> float:
	var n := shape.surface_normal(x, z)
	var p := Vector3(x, shape.surface_height(x, z), z)
	return GrassScatter.density_from_weights(shape.ground_weights(p, n), n.y, 0.8, 0.35)


func test_terrain_roads_water_and_stone_flats_get_none() -> void:
	var shape := _shape()
	assert_almost(_shape_density(shape, 20.0, -20.0), 0.0, 0.0001)  # road centre
	assert_almost(_shape_density(shape, -10.0, -5.0), 0.0, 0.0001)  # under the pond
	assert_almost(_shape_density(shape, 30.0, 30.0), 0.0, 0.0001)  # stone flat
	assert_true(_shape_density(shape, 0.0, 30.0) > 0.5)  # open land


func test_buffer_puts_each_tuft_where_it_stands() -> void:
	var tufts := PackedFloat32Array([10.0, 2.0, 20.0, 0.0, 0.5, 0.3, 0.25])
	var buf := GrassScatter.buffer(tufts, Vector3(8, 0, 16), func(shade: float) -> Color:
		return Color(shade, 1.0, 0.0))
	assert_eq(buf.size(), 16)
	assert_almost(buf[3], 2.0, 0.0001)
	assert_almost(buf[7], 2.0, 0.0001)
	assert_almost(buf[11], 4.0, 0.0001)
	assert_almost(buf[0], 0.3, 0.0001)  # width on x
	assert_almost(buf[5], 0.5, 0.0001)  # height on y
	assert_almost(buf[12], 0.25, 0.0001)


func test_chunks_near_are_nearest_first_and_within_the_radius() -> void:
	var chunks := GrassScatter.chunks_near(Vector2(5, 5), 40.0, 16.0)
	assert_eq(chunks[0], Vector2i(0, 0))
	var last := 0.0
	for c in chunks:
		var d := GrassScatter.chunk_distance(c, Vector2(5, 5), 16.0)
		assert_true(d <= 40.0)
		assert_true(d >= last)
		last = d
	assert_false(chunks.has(Vector2i(4, 0)))  # x 64..80: 59 m away
	assert_true(chunks.has(Vector2i(2, 0)))  # x 32..48: 27 m away


func test_tuft_mesh_has_heights_from_root_to_tip() -> void:
	var mesh := MapGrass.tuft_mesh()
	var arrays := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	assert_eq(verts.size(), MapGrass.BLADES * 9)
	var top := 0.0
	for v in verts:
		assert_true(v.y >= 0.0 and v.y <= 1.0)
		top = maxf(top, v.y)
	assert_almost(top, 1.0, 0.0001)
