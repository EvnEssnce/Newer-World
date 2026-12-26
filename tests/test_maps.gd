extends TestCase
## Maps (game/maps/): the terrain's heights and surface (TerrainShape), the
## scattered decor (DecorScatter), spawn points, gates, and every map's markers.

const MAPS: Array[String] = ["test_map", "ashvale"]


func _shape() -> TerrainShape:
	var s := TerrainShape.new()
	s.size = 120.0
	s.cell = 4.0
	s.noise_seed = 3
	s.noise_amplitude = 4.0
	s.edge_start = 45.0
	s.edge_height = 20.0
	s.hills.append([Vector2(-20, 20), 15.0, 6.0])
	s.flats.append([Vector2(10, -10), 8.0, 6.0, NAN, "stone"])
	s.flats.append([Vector2(-30, -30), 6.0, 6.0, 3.0, "dirt"])
	s.roads.append([PackedVector2Array([Vector2(-50, 0), Vector2(50, 0)]), 4.0])
	s.build()
	return s


func test_vertex_heights_are_whole_quanta() -> void:
	var s := _shape()
	for iz in range(0, s.cells() + 1, 7):
		for ix in range(0, s.cells() + 1, 5):
			var h := s.vertex_height(ix, iz)
			assert_eq(h, TerrainShape.quantize(h))


func test_the_surface_passes_through_every_vertex_and_is_linear_between() -> void:
	var s := _shape()
	for p: Vector2i in [Vector2i(3, 4), Vector2i(10, 12), Vector2i(29, 1)]:
		var xz := s.vertex_xz(p.x, p.y)
		assert_almost(s.surface_height(xz.x, xz.y), s.vertex_height(p.x, p.y))
		# Halfway along the cell's diagonal: the average of its two ends.
		var mid := xz + Vector2(s.cell, s.cell) / 2.0
		assert_almost(s.surface_height(mid.x, mid.y),
				(s.vertex_height(p.x, p.y) + s.vertex_height(p.x + 1, p.y + 1)) / 2.0)


func test_faces_cover_the_grid_facing_up() -> void:
	var s := _shape()
	var faces := s.faces()
	assert_eq(faces.size(), s.cells() * s.cells() * 6)
	for i in range(0, faces.size(), 3 * 97):
		assert_true(Plane(faces[i], faces[i + 1], faces[i + 2]).normal.y > 0.0, "triangle %d faces up" % (i / 3))


func test_flats_are_level() -> void:
	var s := _shape()
	var level := s.flat_height(0)
	for offset: Vector2 in [Vector2.ZERO, Vector2(5, 0), Vector2(-3, 4), Vector2(0, -5.5)]:
		var p := Vector2(10, -10) + offset
		assert_eq(s.surface_height(p.x, p.y), level, "flat at %s" % p)
	assert_eq(s.flat_height(1), 3.0, "a fixed height")
	assert_eq(s.surface_height(-30, -30), 3.0)


func test_an_earlier_flat_wins_an_overlap() -> void:
	var s := TerrainShape.new()
	s.size = 80.0
	s.flats.append([Vector2(0, 0), 10.0, 4.0, 2.0, "stone"])
	s.flats.append([Vector2(8, 0), 10.0, 4.0, 5.0, "grass"])
	s.build()
	assert_eq(s.surface_height(4, 0), 2.0)
	assert_eq(s.flat_at(4, 0), 0)
	assert_eq(s.surface_height(16, 0), 5.0)


func test_edge_mountains_rise() -> void:
	var s := _shape()
	assert_true(s.surface_height(58, 30) > s.surface_height(30, 30) + 8.0)


func test_edge_height_range_reads_the_outer_rows() -> void:
	var s := _shape()
	var edge := s.edge_height_range()
	var n := s.cells()
	for i in n + 1:
		for h: float in [s.vertex_height(i, 0), s.vertex_height(0, i), s.vertex_height(i, n), s.vertex_height(n, i)]:
			assert_true(h >= edge.x and h <= edge.y)
	assert_true(edge.y > s.surface_height(0, 0) + 8.0, "the mountains are in it")


func test_the_grid_can_be_centred_anywhere() -> void:
	var s := TerrainShape.new()
	s.size = 80.0
	s.center = Vector2(100, -40)
	s.edge_start = 30.0
	s.edge_height = 20.0
	s.build()
	assert_eq(s.origin(), Vector2(60, -80))
	assert_eq(s.bounds(), Rect2(60, -80, 80, 80))
	assert_eq(s.vertex_xz(0, 0), Vector2(60, -80))
	assert_eq(s.vertex_xz(s.cells(), s.cells()), Vector2(140, 0))
	assert_true(s.has_point(140, 0) and not s.has_point(59, -40))
	assert_eq(s.surface_height(64, -76), s.vertex_height(1, 1), "a vertex's own height")
	# The edge mountains are measured from the centre.
	assert_true(s.surface_height(138, -40) > s.surface_height(100, -40) + 8.0)
	assert_true(s.surface_height(100, -2) > s.surface_height(100, -40) + 8.0)
	var faces := s.faces()
	assert_eq(faces.size(), s.cells() * s.cells() * 6)
	for i in range(0, faces.size(), 3 * 13):
		assert_true(s.has_point(faces[i].x, faces[i].z))
	var scatter := DecorScatter.new()
	scatter.threshold = -1.0
	var rocks := scatter.scatter(s, 4, 40, 1.0, 1.0, false)
	assert_true(rocks.size() > 10)
	for r in rocks:
		assert_true(s.bounds().grow(-scatter.edge_margin).has_point(Vector2(r.x, r.z)), "on this map's ground")


func _ridged() -> TerrainShape:
	var s := TerrainShape.new()
	s.size = 160.0
	s.noise_amplitude = 0.0
	s.edge_start = 200.0  # no edge mountains
	s.ridges.append([PackedVector2Array([Vector2(-100, 0), Vector2(100, 0)]), 30.0, 20.0])
	s.passes.append([Vector2(40, 0), 10.0, 20.0])
	s.build()
	return s


func test_a_ridge_rises_to_its_crest_and_a_pass_cuts_it() -> void:
	var s := _ridged()
	assert_true(s.surface_height(-40, 0) >= 30.0 * 0.7 - 0.02, "the crest (variation 0.7 to 1.3)")
	assert_true(s.surface_height(-40, 10) < s.surface_height(-40, 0), "lower down its side")
	assert_eq(s.surface_height(-40, 24), 0.0, "past its width: no ridge")
	assert_eq(s.surface_height(40, 0), 0.0, "in the pass: no ridge at all")
	assert_eq(s.ridge_height(44, 4), 0.0)
	assert_true(s.ridge_height(40 + 25, 0) > 0.0, "it comes back over the blend")
	assert_almost(s.ridge_height(-40, 0), 30.0, 0.0001, "untouched far from the pass")
	assert_eq(s.pass_factor(40, 0), 0.0)
	assert_eq(s.pass_factor(80, 0), 1.0)


func test_ridges_overlapping_take_the_higher() -> void:
	var s := _ridged()
	s.ridges.append([PackedVector2Array([Vector2(-60, -60), Vector2(-60, 60)]), 10.0, 20.0])
	s.build()
	assert_almost(s.ridge_height(-60, 0), 30.0, 0.0001)
	assert_almost(s.ridge_height(-60, 40), 10.0, 0.0001)


## The world's ground (F6, longer since Drowsmere): x -400..400, z -1000..200 (other regions are laid
## out against these bounds), Ashvale the south.
func test_the_world_spans_the_decided_bounds() -> void:
	var map := GameMap.instantiate_map("ashvale")
	var shape := (map.get_node("Terrain") as Terrain).shape()
	assert_eq(shape.bounds(), Rect2(-400, -1000, 800, 1200))
	map.free()


## Growing the world kept Ashvale as it was: inside its old edge mountains
## the ground is the old 400 x 400 m map's to the 1/64 m (its old edge is a
## ridge of the same shape now, with passes cut where roads cross).
func test_ashvale_keeps_its_ground() -> void:
	var map := GameMap.instantiate_map("ashvale")
	var terrain := map.get_node("Terrain") as Terrain
	var now := terrain.shape()
	var old := terrain.make_shape()
	old.size = 400.0
	old.size_z = 0.0
	old.center = Vector2.ZERO
	old.edge_start = 165.0
	old.ridges.clear()
	old.passes.clear()
	old.build()
	for x in range(-196, 197, 7):
		for z in range(-196, 197, 7):
			if absf(x) > 160.0 or absf(z) > 160.0:
				continue
			assert_eq(now.surface_height(x + 0.5, z + 0.5), old.surface_height(x + 0.5, z + 0.5), "(%d, %d)" % [x, z])
	# Along the old edge (no pass near): the same mountains.
	for p: Vector2 in [Vector2(-60, -190), Vector2(190, -100), Vector2(-185, 120), Vector2(150, -198)]:
		assert_eq(now.surface_height(p.x, p.y), old.surface_height(p.x, p.y), str(p))
	map.free()


## Ashvale's old edge reads as a wall between places: too steep to walk up
## (over 45 degrees somewhere on the way over) except through its passes,
## whose roads are walkable all the way.
func test_the_old_edge_is_a_ridge_with_walkable_passes() -> void:
	var map := GameMap.instantiate_map("ashvale")
	var terrain := map.get_node("Terrain") as Terrain
	var shape := terrain.shape()
	var steep := cos(deg_to_rad(45.0))
	# Straight over the north ridge, away from the passes.
	for x in [-300, -200, -160, -60, 60, 150, 230, 355]:
		var lowest := 1.0
		for z in range(-235, -164):
			lowest = minf(lowest, shape.surface_normal(x, z).y)
		assert_true(lowest < steep, "x %d: the ridge is a wall (normal y %.2f)" % [x, lowest])
	# Every pass is a walkable way over (some straight line through it), and a
	# road through one is walkable all the way. The north roads cross the old
	# edge at two passes, the west and east roads at one each, and the
	# Sunfall road (from the east road) at one (F9).
	var walkable := cos(deg_to_rad(40.0))
	var with_roads := 0
	for gap: Array in shape.passes:
		var centre: Vector2 = gap[0]
		var reach := float(gap[1]) + float(gap[2]) + 10.0
		var crossed := false
		for dir: Vector2 in [Vector2(1, 0), Vector2(0, 1), Vector2(0.7071, 0.7071), Vector2(0.7071, -0.7071)]:
			var flat_all_the_way := true
			for k in range(-ceili(reach), ceili(reach) + 1):
				var p := centre + dir * k
				flat_all_the_way = flat_all_the_way and shape.surface_normal(p.x, p.y).y > walkable
			crossed = crossed or flat_all_the_way
		assert_true(crossed, "a walkable way through the pass at %s" % centre)
		if shape.road_distance(centre.x, centre.y) < 0.0:
			with_roads += 1
	assert_true(with_roads >= 5, "%d passes with roads" % with_roads)
	for gap: Array in shape.passes:
		var centre: Vector2 = gap[0]
		for road: Array in shape.roads:
			var points: PackedVector2Array = road[0]
			for i in points.size() - 1:
				var a := points[i]
				var b := points[i + 1]
				var steps := ceili((b - a).length())
				for k in steps + 1:
					var p := a.lerp(b, float(k) / steps)
					if (p - centre).length() > float(gap[1]) + float(gap[2]) + 20.0:
						continue
					assert_true(shape.surface_normal(p.x, p.y).y > walkable,
							"walkable road at %s through the pass at %s" % [p, centre])
	map.free()


## Every marker and prop is on the map's ground, well inside its edge, and
## on ground a player can stand on (under 40 degrees).
func test_every_marker_is_inside_the_map_and_off_steep_ground() -> void:
	for id in MAPS:
		var map := GameMap.instantiate_map(id)
		var terrain := map.get_node_or_null("Terrain") as Terrain
		if terrain == null:
			map.free()
			continue
		var shape := terrain.shape()
		var inner := shape.bounds().grow(-(shape.size / 2.0 - terrain.edge_start))
		var nodes: Array[Node3D] = []
		for group_name in GameMap.MARKER_GROUPS:
			nodes.append_array(map.markers(group_name))
		for prop: Node in map.get_node(GameMap.PROPS).get_children():
			if prop is Node3D:
				nodes.append(prop)
		assert_true(nodes.size() > 50, "%s: markers found" % id)
		var flattest := cos(deg_to_rad(40.0))
		for node in nodes:
			var p := node.position
			assert_true(inner.has_point(Vector2(p.x, p.z)), "%s %s inside the map, off the edge mountains" % [id, node.name])
			assert_true(shape.ridge_height(p.x, p.z) == 0.0, "%s %s off the ridges" % [id, node.name])
			assert_true(shape.surface_normal(p.x, p.z).y > flattest,
					"%s %s on walkable ground (normal y %.2f)" % [id, node.name, shape.surface_normal(p.x, p.z).y])
		map.free()


func test_ashvale_edge_walls_stand_well_over_the_edge_ground() -> void:
	var map := GameMap.instantiate_map("ashvale")
	var terrain := map.get_node("Terrain") as Terrain
	var edge := terrain.shape().edge_height_range()
	var span := terrain.edge_wall_span()
	assert_true(span.y >= edge.y + Terrain.EDGE_WALL_ABOVE, "top %.1f over the highest edge ground %.1f" % [span.y, edge.y])
	assert_true(span.x < edge.x, "no gap under the walls")
	# A taller boundary_wall_height still wins.
	terrain.boundary_wall_height = edge.y + 50.0
	assert_eq(terrain.edge_wall_span().y, edge.y + 50.0)
	map.free()


func test_the_same_fields_build_the_same_ground() -> void:
	assert_eq(_shape().faces(), _shape().faces())


func test_road_distance() -> void:
	var s := _shape()
	assert_almost(s.road_distance(0, 0), -2.0)
	assert_almost(s.road_distance(0, 7), 5.0)
	assert_eq(TerrainShape.new().road_distance(0, 0), INF)
	# The quick path (`within`) is exact under it and never under it otherwise.
	s.roads.append([PackedVector2Array([Vector2(-40, -50), Vector2(-10, -20), Vector2(30, -45)]), 3.0])
	s.build()
	for x in range(-60, 61, 3):
		for z in range(-60, 61, 3):
			var exact := s.road_distance(x, z)
			for within: float in [0.0, 2.0, 8.0]:
				var quick := s.road_distance(x, z, within)
				if exact < within:
					assert_eq(quick, exact, "(%d, %d)" % [x, z])
				else:
					assert_true(quick >= within, "(%d, %d)" % [x, z])


func test_decor_is_seeded_and_keeps_clear() -> void:
	var s := _shape()
	var scatter := DecorScatter.new()
	scatter.threshold = -1.0  # everywhere is forest
	scatter.keep_out.append(Vector3(20, 20, 6))
	var trees := scatter.scatter(s, 5, 60, 0.8, 1.2)
	assert_eq(trees, scatter.scatter(s, 5, 60, 0.8, 1.2), "same seed, same trees")
	assert_true(trees.size() > 20, "most fit")
	for t in trees:
		var p := Vector2(t.x, t.z)
		assert_true((p - Vector2(20, 20)).length() >= 6.0, "keep-out circle")
		assert_true((p - Vector2(10, -10)).length() >= 8.0 + 3.0, "off the flat and half its blend")
		assert_true(s.road_distance(t.x, t.z) >= scatter.road_margin, "off the road")
		assert_eq(t.y, s.surface_height(t.x, t.z), "on the ground")
		for other in trees:
			if other != t:
				assert_true((p - Vector2(other.x, other.z)).length() >= scatter.spacing * minf(t.w, other.w))


func test_decor_forests_follow_the_noise() -> void:
	var scatter := DecorScatter.new()
	scatter.threshold = 2.0  # nowhere is forest...
	assert_eq(scatter.scatter(_shape(), 5, 40, 1.0, 1.0).size(), 0)
	assert_true(scatter.scatter(_shape(), 5, 40, 1.0, 1.0, false).size() > 0, "...unless density is even")


func test_nearest_spawn_point() -> void:
	var points := PackedVector3Array([Vector3(0, 2, 100), Vector3(-100, 0, 0), Vector3(30, 1, -80)])
	assert_eq(GameMap.nearest_point(points, Vector3(-60, 0, 10)), Vector3(-100, 0, 0))
	assert_eq(GameMap.nearest_point(points, Vector3(20, 50, -40)), Vector3(30, 1, -80), "horizontal distance")
	assert_eq(GameMap.nearest_point(PackedVector3Array(), Vector3(1, 2, 3)), Vector3(1, 2, 3))


func test_palisade_gates() -> void:
	var palisade := Palisade.new()
	palisade.radius = 30.0
	palisade.gate_width = 8.0
	palisade.gates = PackedFloat32Array([0.0, 270.0])
	assert_true(palisade.in_gate(5.0))
	assert_true(palisade.in_gate(355.0), "wraps around")
	assert_true(palisade.in_gate(268.0))
	assert_false(palisade.in_gate(90.0))
	assert_false(palisade.in_gate(20.0))
	palisade.free()


func test_palisade_openings_match_the_left_out_segments() -> void:
	var palisade := Palisade.new()  # Ashvale's: r 36, gates east, west, north, 8 m
	var ring := palisade.corners()
	var count := palisade.segment_count()
	assert_eq(ring.size(), count + 1)
	assert_eq(ring[count], ring[0], "closed")
	var openings := palisade.openings()
	assert_eq(openings.size(), 3)
	var gaps := {}
	for gate in openings:
		assert_eq(gate.x, gate.y, "one segment per gate")
		gaps[gate.x] = true
	for i in count:
		var mid := (ring[i] + ring[i + 1]) / 2.0
		var degrees := fposmod(rad_to_deg(atan2(mid.z, mid.x)), 360.0)
		assert_eq(palisade.in_gate(degrees), gaps.has(i), "segment %d: a gap exactly where a gate is" % i)
	palisade.free()


## Every gate the same: posts `gate_width` apart, centred on its direction,
## on Ashvale's palisade as the scene sets it (and with odd settings).
func test_palisade_gates_are_all_gate_width_and_centred() -> void:
	var scene: Node = (load("res://game/maps/ashvale.tscn") as PackedScene).instantiate()
	var ashvale := scene.get_node("Props/Palisade") as Palisade
	var odd := Palisade.new()
	odd.radius = 27.5
	odd.segment = 2.3
	odd.gate_width = 6.5
	odd.gates = PackedFloat32Array([350.0, 95.0, 181.0, 268.5])
	for palisade: Palisade in [ashvale, odd]:
		var ring := palisade.corners()
		var openings := palisade.openings()
		assert_eq(openings.size(), palisade.gates.size(), "every gate built")
		var directions := Array(palisade.gates).map(func(g: float) -> float: return fposmod(g, 360.0))
		directions.sort()
		for k in openings.size():
			var left := ring[openings[k].x]
			var right := ring[openings[k].y + 1]
			assert_almost((right - left).length(), palisade.gate_width, 0.01, "posts gate_width apart")
			var mid := (left + right) / 2.0
			var degrees := fposmod(rad_to_deg(atan2(mid.z, mid.x)), 360.0)
			assert_almost(degrees, directions[k], 0.05, "centred on its direction")
		for i in palisade.segment_count():
			var length := (ring[i + 1] - ring[i]).length()
			if openings.any(func(g: Vector2i) -> bool: return g.x == i):
				continue
			assert_true(absf(length - palisade.segment) < palisade.segment * 0.25,
					"wall segment %d %.2f m, about `segment`" % [i, length])
		for c in ring:
			for v: float in [c.x / palisade.radius, c.z / palisade.radius]:
				assert_eq(v * 4096.0, roundf(v * 4096.0), "cos/sin rounded to 1/4096")
	odd.free()
	scene.free()


## Ashvale's roads leave the town through its gates: where a road crosses the
## ring it's between the posts with its whole width clear of them.
func test_ashvale_roads_pass_through_the_palisade_gates() -> void:
	var scene: Node = (load("res://game/maps/ashvale.tscn") as PackedScene).instantiate()
	var palisade := scene.get_node("Props/Palisade") as Palisade
	var centre := palisade.position * Vector3(1, 0, 1)
	var ring := palisade.corners()
	var crossings := 0
	for road: Node in scene.get_node("Terrain/Roads").get_children():
		var width: float = road.get_meta("width", 4.0)
		var points: Array[Vector3] = []
		for marker: Node in road.get_children():
			points.append((marker as Node3D).position * Vector3(1, 0, 1) - centre)
		for i in points.size() - 1:
			# Sample the road; where it crosses the ring it must be in a gate,
			# its whole width clear of that gate's posts.
			var steps := ceili(points[i].distance_to(points[i + 1]) / 0.25)
			for s in steps:
				var p := points[i].lerp(points[i + 1], float(s) / steps)
				var q := points[i].lerp(points[i + 1], float(s + 1) / steps)
				if (p.length() < palisade.radius) == (q.length() < palisade.radius):
					continue
				crossings += 1
				var degrees := fposmod(rad_to_deg(atan2(p.z, p.x)), 360.0)
				assert_true(palisade.in_gate(degrees), "%s crosses the ring at %.1f°" % [road.name, degrees])
				for gate in palisade.openings():
					for post: Vector3 in [ring[gate.x], ring[gate.y + 1]]:
						if post.distance_to(p) > 10.0:
							continue
						var clear := Geometry3D.get_closest_point_to_segment(post, points[i], points[i + 1]).distance_to(post)
						assert_true(clear >= width / 2.0 + Palisade.GATE_POST_RADIUS,
								"%s clear of a post (%.2f m)" % [road.name, clear])
	assert_eq(crossings, 3, "the east, west and north roads")
	scene.free()


func test_palisade_gates_leave_a_clear_way_through() -> void:
	var palisade := Palisade.new()
	var ring := palisade.corners()
	for gate in palisade.openings():
		var left := ring[gate.x]
		var right := ring[gate.y + 1]
		var frame := Palisade.gate_frame(left, right)
		assert_almost(frame.x.dot(frame.z), 0.0, 0.000001, "across square to inward (colliders need it)")
		assert_true(frame.z.dot(-(left + right)) > 0.0, "inward points to the town")
		var parts := Palisade.gate_colliders(left, right)
		assert_eq(parts.size(), 4, "two posts, two leaves")
		# Along the line through the gate's middle, nothing within 2 m either side.
		var centre := (left + right) / 2.0
		for part: Array in parts:
			var at: Transform3D = part[1]
			var size: Vector3 = part[0]
			var across_offset := absf((at.origin - centre).dot(frame.x))
			assert_true(across_offset - size.x / 2.0 > 2.0, "clear %.2f m from the middle" % (across_offset - size.x / 2.0))
		# Leaves lie inside the town, not across the opening.
		for k in [2, 3]:
			var leaf: Transform3D = parts[k][1]
			assert_true((leaf.origin - centre).dot(frame.z) > 1.0, "leaf swung inward")
	palisade.free()


func test_palisade_walls_collide_6_m_up_whatever_is_drawn() -> void:
	var palisade := Palisade.new()
	var ring := palisade.corners()
	var wall := Palisade.wall_collider(ring[0], ring[1])
	var size: Vector3 = wall[0]
	var at: Transform3D = wall[1]
	assert_almost(at.origin.y - size.y / 2.0, 0.0, 0.0001, "from the ground")
	assert_true(at.origin.y + size.y / 2.0 >= 6.0, "6 m up (a Vault peaks ~3.6 m)")
	assert_true(Palisade.WALL_COLLIDER_HEIGHT > palisade.height + 2.0, "invisible above the stakes")
	assert_almost(size.x, (ring[1] - ring[0]).length(), 0.0001, "corner to corner")
	assert_almost(((ring[0] + ring[1]) / 2.0 - at.origin * Vector3(1, 0, 1)).length(), 0.0, 0.0001)
	assert_almost(at.basis.x.dot(Vector3.UP), 0.0, 0.0001, "upright")
	palisade.free()


func test_hex_prisms_are_the_same_everywhere() -> void:
	var shape := MapDecor.hex_prism(0.5, 2.0)
	assert_eq(shape.points.size(), 12)
	assert_almost(shape.points[0].x, 0.5)
	assert_almost(shape.points[11].y, 1.0)


func test_the_configured_map_exists() -> void:
	assert_true(ResourceLoader.exists(GameMap.path_for(GameMap.current_id())), GameMap.current_id())


func test_every_map_has_valid_markers() -> void:
	for id in MAPS:
		var map := GameMap.instantiate_map(id)
		assert_true(map != null, id)
		if map == null:
			continue
		for marker in map.markers("EnemySpawns"):
			assert_true(Tuning.has_file("enemy_" + String(marker.get_meta("kind", "husk"))), "%s %s" % [id, marker.name])
		assert_true(map.markers("GatherNodes").size() > 0, id)
		for marker in map.markers("GatherNodes"):
			assert_true("node_" + String(marker.get_meta("kind", "")) in Tuning.get_sections("gathering"),
					"%s %s" % [id, marker.name])
		assert_true(map.markers("Stations").size() > 0, id)
		for marker in map.markers("Stations"):
			assert_true("station_" + String(marker.get_meta("kind", "")) in Tuning.get_sections("stations"),
					"%s %s" % [id, marker.name])
		assert_true(map.markers("PlayerSpawns").size() > 0, id)
		# Recall (RecallSystem) needs a town, and says its name.
		assert_true(map.markers("Towns").size() > 0, "%s has a town" % id)
		for marker in map.markers("Towns"):
			assert_false(String(marker.get_meta("name", "")).is_empty(), "%s %s has a name" % [id, marker.name])
		map.free()


func test_the_zone_has_every_camp_kind_and_level_spawn_points() -> void:
	var map := GameMap.instantiate_map("ashvale")
	var kinds := {}
	for marker in map.markers("EnemySpawns"):
		kinds[String(marker.get_meta("kind", "husk"))] = true
		if marker.has_meta("gear_score"):
			assert_true(int(marker.get_meta("gear_score")) >= 100, marker.name)
	for kind in ["husk", "dummy", "thorn", "seer", "crag", "warden"]:
		assert_true(kinds.has(kind), "a %s is placed" % kind)
	var terrain := map.get_node("Terrain") as Terrain
	assert_eq(terrain.size, 800.0)
	# Players appear in a ring around spawn points and towns (Recall).
	for marker in map.markers("PlayerSpawns") + map.markers("Towns"):
		var p := marker.position
		var h := terrain.surface_height(p.x, p.z)
		for offset: Vector2 in [Vector2(1, 0), Vector2(0, 1), Vector2(-0.7, -0.7), Vector2(0.7, -0.7)]:
			var q := Vector2(p.x, p.z) + offset * GameMap.SPAWN_CLEARANCE
			assert_eq(terrain.surface_height(q.x, q.y), h, "%s: level ground around it" % marker.name)
	map.free()
