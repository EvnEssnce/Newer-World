extends TestCase
## The ground's texture layer weights (TerrainWeights, TerrainShape.
## ground_kind / ground_weights, RegionRules.frost_at): six weights summing
## to 1, roads dirt, under water mud, waterlines sand, steep or high ground
## rock, a frosted region's frost, and the 8-byte mesh encoding. Params built
## by hand (no data/).

const W := preload("res://game/maps/terrain_weights.gd")


func _sum(w: PackedFloat32Array) -> float:
	var total := 0.0
	for x in w:
		total += x
	return total


## A small map: a pond, a road, a stone flat and a dirt flat.
func _shape() -> TerrainShape:
	var s := TerrainShape.new()
	s.size = 120.0
	s.cell = 4.0
	s.noise_seed = 3
	s.edge_start = 50.0
	s.edge_height = 10.0
	s.flats.append([Vector2(30, 30), 6.0, 6.0, NAN, "stone"])
	s.flats.append([Vector2(-30, 30), 6.0, 6.0, NAN, "dirt"])
	# centre, radius, depth, bank, blend, level, wobble
	s.waters.append([Vector2(-10, -5), 14.0, 1.0, 4.0, 8.0, NAN, 0.25])
	s.roads.append([PackedVector2Array([Vector2(20, -40), Vector2(20, 10)]), 4.0])
	s.build()
	return s


func test_weights_always_sum_to_one() -> void:
	var checked := 0
	for kind in range(W.KIND_LAND, W.KIND_DIRT_FLAT + 1):
		for road: float in [-3.0, -0.2, 0.0, 0.3, 2.0, INF]:
			for ny: float in [1.0, 0.92, 0.85, 0.78, 0.6]:
				for h: float in [0.0, 17.5, 30.0]:
					for frost: float in [0.0, 0.5, 1.0]:
						for damp: float in [0.0, 0.35]:
							var w := W.weights(kind, damp, road, ny, h, frost)
							assert_eq(w.size(), W.LAYERS)
							assert_almost(_sum(w), 1.0, 0.0001, "kind %d road %s ny %s" % [kind, road, ny])
							for x in w:
								assert_true(x >= 0.0, "never negative")
							checked += 1
	assert_true(checked > 1000)


func test_open_land_is_grass() -> void:
	var w := W.weights(W.KIND_LAND, 0.0, INF, 1.0, 2.0, 0.0)
	assert_almost(w[W.GRASS], 1.0)


func test_roads_are_dirt_with_a_soft_edge() -> void:
	assert_almost(W.weights(W.KIND_LAND, 0.0, -2.0, 1.0, 2.0, 0.0)[W.DIRT], 1.0, 0.0001, "on the road")
	assert_almost(W.weights(W.KIND_LAND, 0.0, 0.0, 1.0, 2.0, 0.0)[W.DIRT], 0.5, 0.0001, "on its edge")
	assert_almost(W.weights(W.KIND_LAND, 0.0, 0.6, 1.0, 2.0, 0.0)[W.DIRT], 0.0, 0.0001, "past the blend")
	var edge := W.weights(W.KIND_LAND, 0.0, 0.2, 1.0, 2.0, 0.0)
	assert_true(edge[W.DIRT] > 0.0 and edge[W.GRASS] > 0.0, "a mix just off it")
	assert_almost(W.weights(W.KIND_DIRT_FLAT, 0.0, INF, 1.0, 2.0, 0.0)[W.DIRT], 1.0, 0.0001, "dirt flats")


func test_water_beds_are_mud_and_waterlines_sand() -> void:
	assert_almost(W.weights(W.KIND_BED, 0.0, INF, 1.0, 0.0, 0.0)[W.MUD], 1.0)
	assert_almost(W.weights(W.KIND_STREAM_BED, 0.0, INF, 1.0, 0.0, 0.0)[W.MUD], 1.0)
	assert_almost(W.weights(W.KIND_SHORE, 0.0, INF, 1.0, 0.0, 0.0)[W.SAND], 1.0)
	var gravel := W.weights(W.KIND_GRAVEL, 0.0, INF, 1.0, 0.0, 0.0)
	assert_true(gravel[W.SAND] > 0.0 and gravel[W.ROCK] > 0.0, "gravel: sand and rock")
	var bank := W.weights(W.KIND_LAND, 0.35, INF, 1.0, 0.0, 0.0)
	assert_true(bank[W.MUD] > 0.0 and bank[W.MUD] < 0.5 and bank[W.GRASS] > 0.5, "a damp bank: some mud")


func test_steep_and_high_ground_is_rock() -> void:
	assert_almost(W.weights(W.KIND_LAND, 0.0, INF, 0.7, 2.0, 0.0)[W.ROCK], 1.0, 0.0001, "steep")
	assert_almost(W.weights(W.KIND_LAND, 0.0, INF, 1.0, 25.0, 0.0)[W.ROCK], 1.0, 0.0001, "high")
	var mid := W.weights(W.KIND_LAND, 0.0, INF, 0.84, 2.0, 0.0)
	assert_true(mid[W.ROCK] > 0.2 and mid[W.ROCK] < 0.8, "a moderate slope mixes")
	assert_true(W.weights(W.KIND_LAND, 0.0, INF, 0.78, 2.0, 0.0)[W.ROCK] > 0.5,
			"mostly rock where the colours turn rock")
	assert_almost(W.weights(W.KIND_STONE_FLAT, 0.0, INF, 1.0, 2.0, 0.0)[W.ROCK], 1.0, 0.0001, "paving")


func test_frost_covers_grass_and_less_of_rock() -> void:
	var grass := W.weights(W.KIND_LAND, 0.0, INF, 1.0, 2.0, 0.6)
	assert_almost(grass[W.FROST], 0.6)
	assert_almost(grass[W.GRASS], 0.4)
	var rock := W.weights(W.KIND_LAND, 0.0, INF, 0.6, 2.0, 0.6)
	assert_almost(rock[W.FROST], 0.6 * W.FROST_ON_ROCK)
	assert_almost(W.weights(W.KIND_LAND, 0.0, -2.0, 1.0, 2.0, 1.0)[W.FROST], 0.0, 0.0001, "roads stay dirt")
	assert_almost(W.weights(W.KIND_BED, 0.0, INF, 1.0, 0.0, 1.0)[W.FROST], 0.0, 0.0001, "beds stay mud")


func test_encode_sums_to_255_and_decodes() -> void:
	var cases: Array[PackedFloat32Array] = [
		PackedFloat32Array([1, 0, 0, 0, 0, 0]),
		PackedFloat32Array([1.0 / 3.0, 1.0 / 3.0, 1.0 / 3.0, 0, 0, 0]),
		PackedFloat32Array([0.1, 0.2, 0.15, 0.05, 0.3, 0.2]),
		PackedFloat32Array([0.001, 0.001, 0.001, 0.001, 0.001, 0.995]),
		W.weights(W.KIND_LAND, 0.35, 0.1, 0.83, 17.8, 0.4),
	]
	for w in cases:
		var bytes := W.encode(w)
		assert_eq(bytes.size(), 8)
		var total := 0
		for i in W.LAYERS:
			total += bytes[i]
		assert_eq(total, 255, "exactly 255 for %s" % w)
		assert_eq(bytes[6], 0)
		assert_eq(bytes[7], 0)
		var back := W.decode(bytes)
		for i in W.LAYERS:
			assert_almost(back[i], w[i] / _sum(w), 1.0 / 255.0, "layer %d" % i)
	assert_eq(W.encode(PackedFloat32Array([0, 0, 0, 0, 0, 0]))[W.GRASS], 255, "all zero = grass")


func test_shape_ground_kinds_and_weights() -> void:
	var s := _shape()
	var surface := s.water_surface(0)
	var up := Vector3.UP
	var middle := Vector3(-10, s.surface_height(-10, -5), -5)
	assert_eq(int(s.ground_kind(middle).x), W.KIND_BED, "the pond's middle")
	assert_almost(s.ground_weights(middle, up)[W.MUD], 1.0, 0.0001, "under water: mud")
	assert_true(middle.y < surface)
	var road := Vector3(20, s.surface_height(20, -20), -20)
	assert_almost(s.ground_weights(road, up)[W.DIRT], 1.0, 0.0001, "the road's middle: dirt")
	var stone := Vector3(30, s.surface_height(30, 30), 30)
	assert_eq(int(s.ground_kind(stone).x), W.KIND_STONE_FLAT)
	assert_almost(s.ground_weights(stone, up)[W.ROCK], 1.0, 0.0001, "stone flat: rock")
	var dirt := Vector3(-30, s.surface_height(-30, 30), 30)
	assert_almost(s.ground_weights(dirt, up)[W.DIRT], 1.0, 0.0001, "dirt flat: dirt")
	var field := Vector3(-35, s.surface_height(-35, -35), -35)
	assert_almost(s.ground_weights(field, up, 0.5)[W.FROST], 0.5, 0.0001, "frosted grass")


func test_every_terrain_vertex_has_weights_summing_to_one() -> void:
	var s := _shape()
	var faces := s.faces()
	var sand := 0
	var mud := 0
	for i in range(0, faces.size(), 3):
		var normal := Plane(faces[i], faces[i + 1], faces[i + 2]).normal
		for k in 3:
			var w := s.ground_weights(faces[i + k], normal)
			assert_almost(_sum(w), 1.0, 0.0001)
			sand += 1 if w[W.SAND] > 0.5 else 0
			mud += 1 if w[W.MUD] > 0.5 else 0
	assert_true(sand > 10 and mud > 10, "the pond has a sandy waterline and a muddy bed")


func test_triangle_colours_follow_the_ground_kinds() -> void:
	var s := _shape()
	var middle := Vector3(-10, s.surface_height(-10, -5), -5)
	var bed := s.triangle_color(middle, Vector3.UP)
	assert_true(bed.r <= TerrainShape.BED.r + 0.001 and bed.r >= TerrainShape.BED_DARK.r - 0.001,
			"the bed keeps its muddy colour")


func test_region_frost_fades_in_across_its_border() -> void:
	var rules := RegionRules.new()
	rules.palette_blend = 40.0
	var cold := RegionRules.Region.new("cold", "Cold", Rect2(-200, -400, 400, 200))
	cold.frost = 0.6
	rules.regions.append(RegionRules.Region.new("warm", "Warm", Rect2(-200, -200, 400, 400)))
	rules.regions.append(cold)
	var bounds := Rect2(-200, -400, 400, 600)
	assert_almost(rules.frost_at(Vector2(0, -350), bounds), 0.6, 0.0001, "deep inside")
	assert_almost(rules.frost_at(Vector2(0, -200), bounds), 0.3, 0.0001, "half on the border")
	assert_almost(rules.frost_at(Vector2(0, 0), bounds), 0.0, 0.0001, "none outside")


func test_pack_is_the_little_endian_bytes() -> void:
	var bytes := PackedByteArray([255, 0, 1, 200, 7, 248, 0, 0])
	var packed := W.pack(bytes)
	var ints := PackedInt32Array([packed.x, packed.y])
	assert_eq(ints.to_byte_array(), bytes, "two int32s give back the 8 bytes")
	assert_true(W.is_level(1.0) and W.is_level(W.ROCK_START))
	assert_false(W.is_level(0.85))
