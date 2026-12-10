extends TestCase
## BuildingMeshes: wall layouts (door, windows, braces) and the house model's
## size against its collider box.

const W := BuildingMeshes.Bay.WINDOW
const D := BuildingMeshes.Bay.DOOR
const P := BuildingMeshes.Bay.PLAIN


func _vertices(mesh: ArrayMesh) -> PackedVector3Array:
	return mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]


func test_door_walls_have_the_door_in_the_middle() -> void:
	assert_eq(BuildingMeshes.wall_layout(6.0, true), [W, D, W] as Array[int])
	assert_eq(BuildingMeshes.wall_layout(7.0, true), [P, W, D, W, P] as Array[int], "4 bays become 5")
	assert_eq(BuildingMeshes.wall_layout(9.0, true), [P, W, D, W, P] as Array[int])
	assert_eq(BuildingMeshes.wall_layout(2.0, true), [D] as Array[int])
	for length: float in [3.0, 5.0, 6.5, 8.0, 12.0]:
		var layout := BuildingMeshes.wall_layout(length, true)
		assert_eq(layout.count(D), 1, "one door at %.1f m" % length)
		assert_eq(layout[layout.size() / 2], D)
		var mirrored := layout.duplicate()
		mirrored.reverse()
		assert_eq(layout, mirrored, "symmetric at %.1f m" % length)


func test_other_walls() -> void:
	assert_eq(BuildingMeshes.wall_layout(5.0, false), [W, P, W] as Array[int])
	assert_eq(BuildingMeshes.wall_layout(8.0, false), [P, W, W, P] as Array[int])
	assert_eq(BuildingMeshes.wall_layout(4.0, false), [W, W] as Array[int])
	assert_eq(BuildingMeshes.wall_layout(1.5, false), [W] as Array[int], "a lone bay gets a window")
	assert_eq(BuildingMeshes.wall_layout(1.0, false), [P] as Array[int], "too narrow for one")
	assert_false(BuildingMeshes.wall_layout(10.0, false).has(D))


func test_house_fits_its_box() -> void:
	var size := Vector3(7.0, 3.5, 5.5)
	var rise := 2.0
	var verts := _vertices(BuildingMeshes.house(size, rise, true, Color(0.6, 0.5, 0.4), Color(0.4, 0.2, 0.2), 3))
	var low := Vector3.INF
	var high := -Vector3.INF
	for p in verts:
		low = low.min(p)
		high = high.max(p)
	assert_almost(low.y, -BuildingMeshes.PLINTH_BURY, 0.001, "buried plinth")
	assert_true(high.y > size.y + rise and high.y < size.y + rise + 0.9, "ridge or chimney top %.2f" % high.y)
	assert_almost(high.x, size.x / 2.0 + BuildingMeshes.GABLE + 0.05, 0.001, "gable overhang + the ridge cap's end")
	assert_true(high.z > size.z / 2.0 + BuildingMeshes.EAVE - 0.01 and high.z < size.z / 2.0 + 0.8, "eave %.2f" % high.z)
	assert_true(low.z < -size.z / 2.0 - 0.6, "the step out front")


func test_step_ramp_climbs_over_the_drawn_step() -> void:
	for size: Vector3 in [Vector3(7.0, 3.5, 5.5), Vector3(6.0, 3.2, 5.0), Vector3(9.0, 4.0, 6.0)]:
		var ramp := BuildingMeshes.step_ramp(size)
		assert_eq(ramp.size(), 8)
		var low := Vector3.INF
		var high := -Vector3.INF
		for p in ramp:
			low = low.min(p)
			high = high.max(p)
			for v: float in [p.x, p.y, p.z]:
				assert_eq(v * 64.0, roundf(v * 64.0), "1/64 m steps, the same everywhere")
		var tag := str(size)
		assert_almost(high.z, -size.z / 2.0, 0.01, "against the front wall " + tag)
		assert_almost(high.y, BuildingMeshes.FLOOR, 0.01, "up to the floor " + tag)
		assert_almost(low.y, -BuildingMeshes.PLINTH_BURY, 0.01, "buried " + tag)
		assert_almost(high.x, -low.x, 0.0001, "centred on the door " + tag)
		var step_half := (BuildingMeshes.front_door_width(size) + BuildingMeshes.STEP_EXTRA_WIDTH) / 2.0
		assert_almost(high.x, step_half, 0.01, "as wide as the step " + tag)
		var step_front := -size.z / 2.0 - BuildingMeshes.STEP_DEPTH
		assert_true(low.z < step_front, "starts in front of the step " + tag)
		# The top face: ground level at the foot, the floor at the wall, walkable.
		var run := -size.z / 2.0 - low.z
		var slope := rad_to_deg(atan2(BuildingMeshes.FLOOR, run))
		assert_true(slope < 30.0, "%.1f° is walkable (floor_max_angle 45°) %s" % [slope, tag])
		for p in ramp:
			if is_equal_approx(p.z, low.z):
				assert_true(p.y <= 0.0, "the foot meets the ground " + tag)
	# The drawn step sits under the ramp: its vertices out front reach the step's front.
	var size := Vector3(7.0, 3.5, 5.5)
	var verts := _vertices(BuildingMeshes.house(size, 2.0, true, Color(0.6, 0.5, 0.4), Color(0.4, 0.2, 0.2), 3))
	var front := 0.0
	for p in verts:
		if p.y < BuildingMeshes.FLOOR + 0.01:
			front = minf(front, p.z)
	assert_almost(front, -size.z / 2.0 - BuildingMeshes.STEP_DEPTH, 0.001, "the step is STEP_DEPTH deep")


func test_house_walls_cover_the_collider() -> void:
	# Something is drawn on each side of the box at mid height (no invisible walls).
	var size := Vector3(6.0, 3.2, 5.0)
	var verts := _vertices(BuildingMeshes.house(size, 2.0, true, Color(0.6, 0.5, 0.4), Color(0.4, 0.2, 0.2), 1))
	var found := {}
	for p in verts:
		if absf(p.y - 1.0) > 0.6:
			continue
		if absf(absf(p.x) - size.x / 2.0) < 0.001:
			found["x%d" % signf(p.x)] = true
		if absf(absf(p.z) - size.z / 2.0) < 0.001:
			found["z%d" % signf(p.z)] = true
	assert_eq(found.size(), 4, str(found.keys()))


func test_seeded() -> void:
	var size := Vector3(6.0, 3.2, 5.0)
	var a := _vertices(BuildingMeshes.house(size, 2.0, true, Color.WHITE, Color.WHITE, 5))
	assert_eq(a, _vertices(BuildingMeshes.house(size, 2.0, true, Color.WHITE, Color.WHITE, 5)), "same seed, same house")
	var colors_a: PackedColorArray = BuildingMeshes.house(size, 2.0, true, Color.WHITE, Color.WHITE, 5).surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	var colors_b: PackedColorArray = BuildingMeshes.house(size, 2.0, true, Color.WHITE, Color.WHITE, 6).surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	assert_true(colors_a != colors_b, "another seed, other shading")
	assert_true(BuildingMeshes.has_chimney(Vector3(9, 4, 6), 0), "big houses always have one")
	assert_false(BuildingMeshes.has_chimney(Vector3(6, 3, 5), 3))
	assert_true(BuildingMeshes.has_chimney(Vector3(6, 3, 5), 4))


func test_normals_match_the_winding() -> void:
	var arrays := BuildingMeshes.house(Vector3(8, 3.8, 6), 2.0, true, Color.WHITE, Color.WHITE, 2).surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	for i in range(0, verts.size(), 3):
		var n := -(verts[i + 1] - verts[i]).cross(verts[i + 2] - verts[i]).normalized()
		assert_true(n.dot(normals[i]) > 0.999, "triangle %d" % (i / 3))
