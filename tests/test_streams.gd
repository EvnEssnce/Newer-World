extends TestCase
## Streams: the channels TerrainShape carves (whole 1/64 m heights, a surface
## that never rises downstream and meets the pond it runs into, wadeable,
## walkable banks), the fine cells along them (no cracks against the coarse
## grid, surface_height on the exact triangles), the surface and reeds
## WaterMeshes builds, decor and the camera kept out of the water, and
## Ashvale's streams kept off its markers, props and flats.

const STREAM_SOURCE := Vector2(-22, -22)


## A hill, a pond, and a stream from the hill's flank into the pond with a
## sharp bend on the way.
func _shape() -> TerrainShape:
	var s := TerrainShape.new()
	s.size = 120.0
	s.cell = 4.0
	s.noise_seed = 3
	s.edge_start = 50.0
	s.edge_height = 10.0
	s.hills.append([Vector2(-30, -30), 25.0, 5.0])
	s.flats.append([Vector2(-30, 30), 6.0, 6.0, NAN, "stone"])
	# centre, radius, depth, bank, blend, level, wobble
	s.waters.append([Vector2(22, 22), 10.0, 1.0, 4.0, 8.0, NAN, 0.2])
	# points, width, depth, bank, blend, wobble
	s.streams.append([PackedVector2Array([STREAM_SOURCE, Vector2(-4, -16), Vector2(-2, 4),
			Vector2(16, 17)]), 3.0, 0.45, 2.0, 5.0, 0.3])
	s.build()
	return s


static func _key(p: Vector3) -> String:
	return "%d,%d,%d" % [roundi(p.x * 64.0), roundi(p.y * 4096.0), roundi(p.z * 64.0)]


func test_heights_are_whole_quanta() -> void:
	var s := _shape()
	assert_true(s.fine_count() > 30, "fine cells along the stream")
	var faces := s.faces()
	var fine_interior := 0
	for p in faces:
		var steps := p.y / (TerrainShape.QUANTUM / TerrainShape.FINE_SPLIT)
		assert_eq(steps, roundf(steps), "vertex at %s" % p)
		if fposmod(p.x, s.cell) != 0.0 and fposmod(p.z, s.cell) != 0.0:
			fine_interior += 1
			assert_eq(p.y, TerrainShape.quantize(p.y), "inside a fine cell: whole 1/64 m at %s" % p)
	assert_true(fine_interior > 100)
	for level in s.stream_levels(0):
		assert_eq(level, TerrainShape.quantize(level))


func test_the_surface_never_rises_and_meets_the_pond() -> void:
	var s := _shape()
	var levels := s.stream_levels(0)
	assert_true(levels.size() > 10)
	for k in range(1, levels.size()):
		assert_true(levels[k] <= levels[k - 1], "sample %d: %.3f after %.3f" % [k, levels[k], levels[k - 1]])
	assert_eq(levels[levels.size() - 1], s.water_surface(0), "ends at the pond's surface")
	assert_true(levels[0] > levels[levels.size() - 1] + 1.0, "it runs downhill")
	var t := 0.0
	while t < s.stream_length(0):
		assert_true(s.stream_surface_at(0, t + 1.0) <= s.stream_surface_at(0, t), "at %.0f m" % t)
		t += 1.0


func test_no_cracks_every_inner_edge_has_two_triangles() -> void:
	var s := _shape()
	var faces := s.faces()
	var edges := {}
	for i in range(0, faces.size(), 3):
		var tri := [faces[i], faces[i + 1], faces[i + 2]]
		assert_true(Plane(tri[0], tri[1], tri[2]).normal.y > 0.0, "triangle %d faces up" % (i / 3))
		assert_true((tri[1] - tri[0]).cross(tri[2] - tri[0]).length() > 0.0001, "triangle %d isn't flat" % (i / 3))
		for k in 3:
			var a := _key(tri[k])
			var b := _key(tri[(k + 1) % 3])
			var key := a + "|" + b if a < b else b + "|" + a
			edges[key] = int(edges.get(key, 0)) + 1
	var half := s.size / 2.0
	var outer := 0
	for key: String in edges:
		var ends := key.split("|")
		var a := ends[0].split(",")
		var b := ends[1].split(",")
		var on_edge := false
		for k in [0, 2]:
			on_edge = on_edge or (float(a[k]) == float(b[k]) and absf(float(a[k]) / 64.0) == half)
		if on_edge:
			assert_eq(edges[key], 1, "map edge %s" % key)
			outer += 1
		else:
			assert_eq(edges[key], 2, "inner edge %s" % key)
	assert_eq(outer, s.cells() * 4)


func test_surface_height_is_the_triangle_under_the_point() -> void:
	var s := _shape()
	var faces := s.faces()
	for i in range(0, faces.size(), 3 * 7):
		var a := faces[i]
		var b := faces[i + 1]
		var c := faces[i + 2]
		var centre := (a + b + c) / 3.0
		assert_almost(s.surface_height(centre.x, centre.z), centre.y, 0.0001, "triangle %d" % (i / 3))


func test_fine_cells_cover_the_channel_and_bank() -> void:
	var s := _shape()
	var half := s.size / 2.0
	var bank := float(s.streams[0][3])
	for x in range(-58, 58):
		for z in range(-58, 58):
			if s.stream_offset(0, x + 0.5, z + 0.5) < bank:
				var ix := floori((x + 0.5 + half) / s.cell)
				var iz := floori((z + 0.5 + half) / s.cell)
				assert_true(s.is_fine(ix, iz), "cell under (%d, %d)" % [x, z])


func test_the_channel_is_wadeable_and_the_bank_dry() -> void:
	var s := _shape()
	var bank := float(s.streams[0][3])
	var wet := 0
	for x in range(-58, 58):
		for z in range(-58, 58):
			var px := x + 0.25
			var pz := z + 0.25
			if not s.stream_box_has(0, px, pz) or s.pond_at(px, pz) >= 0:
				continue
			var e := s.stream_offset(0, px, pz)
			var surface := s.stream_surface(0, px, pz)
			var ground := s.surface_height(px, pz)
			if e < -0.6:
				assert_true(ground < surface, "in the water at (%.2f, %.2f)" % [px, pz])
				wet += 1
			if e < 0.0:
				assert_true(ground >= surface - 0.45 - 0.05, "never deeper than its depth at (%.2f, %.2f)" % [px, pz])
			elif e > 0.6 and e <= bank:
				assert_true(ground >= surface - 0.02, "the bank is dry at (%.2f, %.2f)" % [px, pz])
	assert_true(wet > 40, "a real stream (%d m2)" % wet)
	var middle := s.stream_point(0, 30.0)
	assert_almost(s.surface_height(middle.x, middle.y), s.stream_surface_at(0, 30.0) - 0.45, 0.12,
			"deepest in the middle")


func test_the_channel_and_banks_are_walkable_even_at_the_bend() -> void:
	var s := _shape()
	var checked := 0
	for x in range(-116, 116):
		for z in range(-116, 116):
			var px := x * 0.5 + 0.13
			var pz := z * 0.5 + 0.07
			if not s.stream_box_has(0, px, pz) or s.stream_offset(0, px, pz) > 8.0:
				continue
			var n := s.surface_normal(px, pz)
			assert_true(n.y > 0.766, "under 40 degrees at (%.2f, %.2f) (normal y %.2f)" % [px, pz, n.y])
			checked += 1
	assert_true(checked > 1000)


func test_the_same_fields_carve_the_same_stream() -> void:
	assert_eq(_shape().faces(), _shape().faces())
	assert_eq(WaterMeshes.stream_triangles(_shape(), 0), WaterMeshes.stream_triangles(_shape(), 0))


func test_the_bend_doesnt_jump() -> void:
	var s := _shape()
	# Across the inside of the bend at (-4, -16), where along the line a point
	# is changes smoothly.
	var last := s.stream_nearest(0, -10.0, -10.0).y
	for k in range(1, 41):
		var p := Vector2(-10, -10).lerp(Vector2(2, -22), k / 40.0)
		var t := s.stream_nearest(0, p.x, p.y).y
		assert_true(absf(t - last) < 1.5, "at %s: %.2f after %.2f" % [p, t, last])
		last = t


func test_the_surface_mesh_follows_the_stream_down() -> void:
	var s := _shape()
	var tris := WaterMeshes.stream_triangles(s, 0)
	assert_true(tris.size() > 0 and tris.size() % 12 == 0, "fine triangles split in four")
	var covered := {}
	for p in tris:
		assert_almost(p.y, s.stream_surface(0, p.x, p.z), 0.00001, "at the stream's surface at %s" % p)
		assert_true(s.pond_at(p.x, p.z) < 0 or s.shore_offset(0, p.x, p.z) > 0.0, "not over the pond at %s" % p)
		covered[Vector2(p.x, p.z)] = true
	var bank := float(s.streams[0][3])
	for x in range(-58, 58):
		for z in range(-58, 58):
			if s.stream_offset(0, x, z) < -0.6 and s.pond_at(x, z) < 0 and s.stream_box_has(0, x, z):
				assert_true(covered.has(Vector2(x, z)), "wet vertex (%d, %d) under the surface" % [x, z])
	for i in range(0, tris.size(), 3):
		assert_true(Plane(tris[i], tris[i + 1], tris[i + 2]).normal.y > 0.9, "wound like the ground")
	assert_true(bank > 0.0)
	var mesh := WaterMeshes.stream_surface(s, 0)
	assert_true(mesh != null)
	var uv: PackedVector2Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
	assert_true(uv[0].y == 1.0, "flags a stream for the shader")


func test_reeds_are_seeded_and_on_the_banks() -> void:
	var s := _shape()
	var reeds := WaterMeshes.stream_reed_spots(s, 0, 4)
	assert_eq(reeds, WaterMeshes.stream_reed_spots(s, 0, 4), "same seed, same reeds")
	assert_true(reeds.size() > 0, "some")
	assert_true(reeds.size() <= roundi(s.stream_length(0) * WaterMeshes.STREAM_REEDS_PER_METER))
	for r in reeds:
		var e := s.stream_offset(0, r.x, r.z)
		assert_true(e >= -0.4 and e <= 0.5, "at the waterline (%.2f m)" % e)
		assert_almost(r.y, s.surface_height(r.x, r.z), 0.0001, "on the ground")


func test_decor_and_the_camera_keep_out_of_the_stream() -> void:
	var s := _shape()
	var scatter := DecorScatter.new()
	scatter.threshold = -1.0
	scatter.spacing = 2.0
	var trees := scatter.scatter(s, 5, 200, 0.8, 1.0)
	assert_true(trees.size() > 40)
	for t in trees:
		assert_true(s.stream_offset(0, t.x, t.z) >= 2.0 + scatter.water_margin, "a tree at %s" % t)
	var p := s.stream_point(0, 25.0)
	var surface := s.stream_surface(0, p.x, p.y)
	assert_almost(s.water_height_at(p.x, p.y), surface, 0.00001)
	assert_almost(CameraClamp.floor_on(s, 0.0, p.x, p.y, 0.3, 0.4), surface + 0.4, 0.00001,
			"the camera stays over the water")
	assert_true(is_nan(s.water_height_at(-50, 40)), "no water here")


func test_ashvale_streams_keep_clear() -> void:
	var map := GameMap.instantiate_map("ashvale")
	var s := (map.get_node("Terrain") as Terrain).shape()
	assert_true(s.streams.size() >= 2, "Ashvale has streams")
	var points: Array[Node3D] = []
	for group in GameMap.MARKER_GROUPS:
		points.append_array(map.markers(group))
	for prop: Node in map.get_node(GameMap.PROPS).get_children():
		points.append(prop as Node3D)
	for i in s.streams.size():
		var stream: Array = s.streams[i]
		var line: PackedVector2Array = stream[0]
		var bank := float(stream[3])
		var label := "stream %d from %s" % [i, line[0]]
		var reach := s.stream_reach(i)
		assert_true(float(stream[2]) <= 0.6, label + ": wadeable")
		var mouth := s.pond_at(line[line.size() - 1].x, line[line.size() - 1].y)
		assert_true(mouth >= 0, label + ": runs into a pond")
		var levels := s.stream_levels(i)
		assert_eq(levels[levels.size() - 1], s.water_surface(mouth), label + ": meets its surface")
		for k in range(1, levels.size()):
			assert_true(levels[k] <= levels[k - 1], label + ": never rises")
		# Along its line every meter: clear of markers, props, flats and the
		# other streams.
		var t := 0.0
		while t <= s.stream_length(i):
			var p := s.stream_point(i, t)
			for node in points:
				if node.has_meta("on_stream"):
					continue  # it belongs there (the head gate)
				var q := Vector2(node.position.x, node.position.z)
				var clearance := 6.0 if node.get_parent().name != GameMap.PROPS else 4.0
				if node is Palisade:
					clearance = (node as Palisade).radius + 4.0
				assert_true((p - q).length() > reach + clearance, "%s: clear of %s" % [label, node.name])
			for flat: Array in s.flats:
				var gap: float = (p - (flat[0] as Vector2)).length() - float(flat[1]) - float(flat[2])
				assert_true(gap > reach + float(stream[4]), "%s: clear of the flat at %s" % [label, flat[0]])
			for j in s.streams.size():
				if j != i:
					assert_true(s.stream_nearest(j, p.x, p.y).x > reach + s.stream_reach(j) + 10.0,
							"%s: apart from stream %d" % [label, j])
			t += 1.0
		# Walkable everywhere it shapes the ground (players and the enemies'
		# navmesh: under 40 degrees).
		var box := Rect2(line[0], Vector2.ZERO)
		for p in line:
			box = box.expand(p)
		box = box.grow(reach + 10.0)
		var x := box.position.x
		while x < box.end.x:
			var z := box.position.y
			while z < box.end.y:
				if s.stream_offset(i, x, z) < bank + float(stream[4]) + 2.0:
					var n := s.surface_normal(x, z)
					assert_true(n.y > 0.766, "%s: walkable at (%.1f, %.1f) (normal y %.2f)" % [label, x, z, n.y])
				z += 0.75
			x += 0.75
	map.free()
