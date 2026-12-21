extends TestCase
## Ground cover (Evan 2026-12-21): open grassland, groves and forests in the
## shares a region asks for, densities that follow them, Decor filling a
## covered region from it, and Ashvale's nodes where the cover puts them.


func test_shares_come_out_as_asked() -> void:
	var cover := GroundCover.new(Rect2(-200, -100, 400, 200), 3, 0.2, 0.5)
	var shares := cover.shares()
	assert_almost(shares[GroundCover.Kind.FOREST], 0.2, 0.01)
	assert_almost(shares[GroundCover.Kind.GROVE], 0.5, 0.01)
	assert_almost(shares[GroundCover.Kind.OPEN], 0.3, 0.01)


func test_density_follows_the_kind() -> void:
	var cover := GroundCover.new(Rect2(-200, -100, 400, 200), 3, 0.2, 0.5)
	cover.trees = PackedFloat32Array([2.0, 100.0, 300.0])
	var sums := [0.0, 0.0, 0.0]
	var counts := [0, 0, 0]
	for z in range(-96, 100, 8):
		for x in range(-196, 200, 8):
			var kind := cover.kind_at(x, z)
			sums[kind] += cover.density_at(cover.trees, x, z)
			counts[kind] += 1
			assert_true(cover.density_at(cover.trees, x, z) >= 2.0)
	assert_true(sums[0] / counts[0] < 20.0, "grassland stays open")
	assert_true(sums[1] / counts[1] > 50.0 and sums[1] / counts[1] <= 100.0, "groves")
	assert_true(sums[2] / counts[2] > 150.0, "forests")
	assert_almost(cover.expected(cover.trees) / (8.0 * 8.0 * counts.reduce(func(a, b): return a + b) / 10000.0),
			(sums[0] + sums[1] + sums[2]) / float(counts.reduce(func(a, b): return a + b)), 0.5)


func test_no_cover_keys_no_cover() -> void:
	assert_true(GroundCover.from_config({}, Rect2(0, 0, 10, 10), 1) == null)


func test_ashvale_is_filled_by_its_cover() -> void:
	var map := GameMap.instantiate_map("ashvale")
	var cover: GroundCover = map.regions().by_id("ashvale").cover
	assert_true(cover != null)
	var decor := map.get_node("Decor")
	decor.rebuild()
	var by_kind := [0, 0, 0]
	for t: Vector4 in decor.trees:
		if cover.rect.has_point(Vector2(t.x, t.z)):
			by_kind[cover.kind_at(t.x, t.z)] += 1
	assert_true(by_kind[0] + by_kind[1] + by_kind[2] > 2000, "a lot more trees: %s" % [by_kind])
	assert_true(by_kind[2] > by_kind[0] * 5, "forests are thick, grassland open: %s" % [by_kind])
	map.free()


func test_ashvale_nodes_sit_in_their_cover() -> void:
	var map := GameMap.instantiate_map("ashvale")
	var cover: GroundCover = map.regions().by_id("ashvale").cover
	var counts := {}
	var wooded := 0
	for marker in map.markers("GatherNodes"):
		var p := marker.position
		if not cover.rect.has_point(Vector2(p.x, p.z)):
			continue
		var kind := String(marker.get_meta("kind", ""))
		counts[kind] = int(counts.get(kind, 0)) + 1
		if kind == "wood" and cover.kind_at(p.x, p.z) != GroundCover.Kind.OPEN:
			wooded += 1
	assert_true(int(counts.get("wood", 0)) >= 29, "wood nodes: %s" % [counts])
	assert_true(int(counts.get("ore", 0)) >= 18, "ore nodes: %s" % [counts])
	assert_true(int(counts.get("fiber", 0)) >= 20, "fiber nodes: %s" % [counts])
	assert_true(wooded >= 18, "the new wood nodes stand among trees")
	map.free()
