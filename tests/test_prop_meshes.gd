extends TestCase
## PropMeshes: every prop kind's model against its collider box, seeding, and
## the brazier's fire.

const SIZES := {
	"brazier": Vector3(1.2, 1.0, 1.2),
	"standing_stone": Vector3(0.9, 3.2, 0.9),
	"ruin_wall": Vector3(6.0, 2.4, 0.8),
	"ruin_pillar": Vector3(1.0, 3.4, 1.0),
	"crate": Vector3(0.9, 0.8, 0.9),
	"barrel": Vector3(0.7, 1.0, 0.7),
	"fence": Vector3(5.0, 1.1, 0.16),
	"stall": Vector3(3.0, 2.6, 1.6),
}


func _vertices(mesh: ArrayMesh) -> PackedVector3Array:
	return mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]


func _bounds(verts: PackedVector3Array) -> AABB:
	var box := AABB(verts[0], Vector3.ZERO)
	for p in verts:
		box = box.expand(p)
	return box


func test_every_kind_has_a_size_here() -> void:
	for kind in PropMeshes.KINDS:
		assert_true(SIZES.has(kind), kind)


func test_every_kind_stands_in_its_box() -> void:
	for kind: String in SIZES:
		var size: Vector3 = SIZES[kind]
		for seed_value in [1, 2, 77]:
			var mesh := PropMeshes.build(kind, size, seed_value)
			var verts := _vertices(mesh)
			assert_true(verts.size() >= 36 and verts.size() % 3 == 0, "%s: whole triangles" % kind)
			var box := _bounds(verts)
			var label := "%s (seed %d): %s" % [kind, seed_value, box]
			assert_true(box.position.y >= -PropMeshes.BURY - 0.001, label + " not deeper than BURY")
			assert_true(box.end.y <= size.y + 0.06, label + " not above the box")
			assert_true(box.end.y >= size.y - 0.45, label + " reaches near the top")
			for axis in [0, 2]:
				assert_true(box.position[axis] >= -size[axis] / 2.0 - PropMeshes.OUTSIDE, label + " inside OUTSIDE")
				assert_true(box.end[axis] <= size[axis] / 2.0 + PropMeshes.OUTSIDE, label + " inside OUTSIDE")


func test_stone_and_posts_reach_below_the_ground() -> void:
	for kind in ["brazier", "standing_stone", "ruin_wall", "ruin_pillar", "fence", "stall"]:
		var box := _bounds(_vertices(PropMeshes.build(kind, SIZES[kind], 3)))
		assert_almost(box.position.y, -PropMeshes.BURY, 0.06, kind)


func test_crates_and_barrels_sit_on_the_ground() -> void:
	for kind in ["crate", "barrel"]:
		var box := _bounds(_vertices(PropMeshes.build(kind, SIZES[kind], 3)))
		assert_almost(box.position.y, 0.0, 0.001, kind)
		assert_almost(box.end.y, SIZES[kind].y, 0.001, kind)


func test_normals_are_unit_length() -> void:
	for kind: String in SIZES:
		var normals: PackedVector3Array = PropMeshes.build(kind, SIZES[kind], 5).surface_get_arrays(0)[Mesh.ARRAY_NORMAL]
		for i in range(0, normals.size(), 7):
			assert_almost(normals[i].length(), 1.0, 0.001, kind)


func test_seeds_vary_the_model_and_repeat_it() -> void:
	for kind in ["standing_stone", "ruin_wall", "ruin_pillar"]:
		var a := _vertices(PropMeshes.build(kind, SIZES[kind], 10))
		assert_eq(a, _vertices(PropMeshes.build(kind, SIZES[kind], 10)), kind + " same seed")
		assert_true(a != _vertices(PropMeshes.build(kind, SIZES[kind], 11)), kind + " another seed")


func test_fences_have_a_post_about_every_two_metres() -> void:
	# Each post's pointed top is the highest point around it: count the tips.
	for length: float in [2.0, 5.0, 9.0]:
		var verts := _vertices(PropMeshes.build("fence", Vector3(length, 1.1, 0.16), 4))
		var tips := {}
		for p in verts:
			if p.y > 1.1 - 0.12 - 0.08 + 0.1:
				tips[snappedf(p.x, 0.01)] = true
		assert_eq(tips.size(), maxi(2, int(ceil(length / 1.8)) + 1), "%.0f m" % length)


func test_the_brazier_fire_rises_from_the_bowl() -> void:
	var box := _bounds(_vertices(PropMeshes.brazier_fire(SIZES["brazier"], 2)))
	assert_true(box.position.y >= -0.15 and box.position.y < 0.0, "coals sit in the bowl: %s" % box)
	assert_true(box.end.y > 0.5 and box.end.y < 1.0, "flames above it: %s" % box)
	assert_true(box.size.x <= SIZES["brazier"].x, "inside the rim")


# --- Ruin wall colliders -------------------------------------------------------

const RUIN_SIZES: Array[Vector3] = [Vector3(6.0, 2.4, 0.8), Vector3(5.0, 1.6, 0.8),
	Vector3(3.3, 0.4, 0.7), Vector3(9.1, 3.1, 1.0)]
const RUIN_SEEDS := [1, 2, 77, -1293, 1599, 3, 40000]


func _whole_q(value: float) -> bool:
	return is_equal_approx(value * PropMeshes.Q, round(value * PropMeshes.Q))


## The model's highest point over x (blocks and moss; the ground footing
## and fallen blocks lie lower), sampled just inside [x0, x1].
func _drawn_top(verts: PackedVector3Array, x0: float, x1: float) -> float:
	var top := 0.0
	for i in range(0, verts.size(), 3):
		var lo := minf(verts[i].x, minf(verts[i + 1].x, verts[i + 2].x))
		var hi := maxf(verts[i].x, maxf(verts[i + 1].x, verts[i + 2].x))
		if hi > x0 + 0.02 and lo < x1 - 0.02:
			top = maxf(top, maxf(verts[i].y, maxf(verts[i + 1].y, verts[i + 2].y)))
	return top


func test_ruin_wall_colliders_stay_in_the_footprint_on_whole_steps() -> void:
	for size in RUIN_SIZES:
		for seed_value in RUIN_SEEDS:
			var label := "%s seed %d" % [size, seed_value]
			var boxes := PropMeshes.ruin_wall_blocks(size, seed_value)
			assert_true(boxes.size() >= 1, label)
			for box in boxes:
				assert_true(box.position.x >= -size.x / 2.0 and box.end.x <= size.x / 2.0, label + " x")
				assert_true(box.position.z >= -size.z / 2.0 and box.end.z <= size.z / 2.0, label + " z")
				assert_eq(box.position.y, 0.0, label + " from the ground")
				assert_true(box.size.x > 0.0 and box.size.y > 0.0 and box.size.z > 0.0, label + " not empty")
				assert_true(box.end.y <= size.y, label + " not above the box")
				for value in [box.position.x, box.position.z, box.size.x, box.size.y, box.size.z]:
					assert_true(_whole_q(value), "%s: %f in whole 1/Q m" % [label, value])


func test_ruin_wall_colliders_cover_the_whole_length_at_the_base() -> void:
	for size in RUIN_SIZES:
		for seed_value in RUIN_SEEDS:
			var boxes := PropMeshes.ruin_wall_blocks(size, seed_value)
			var x := boxes[0].position.x
			assert_true(x <= -size.x / 2.0 + 1.0 / PropMeshes.Q, "starts at the left end")
			for box in boxes:
				assert_eq(box.position.x, x, "%s seed %d: no gap at %f" % [size, seed_value, x])
				x = box.end.x
			assert_true(x >= size.x / 2.0 - 1.0 / PropMeshes.Q, "reaches the right end")


func test_ruin_wall_colliders_never_rise_above_the_drawn_top() -> void:
	for size in RUIN_SIZES:
		for seed_value in RUIN_SEEDS:
			var verts := _vertices(PropMeshes.build("ruin_wall", size, seed_value))
			for box in PropMeshes.ruin_wall_blocks(size, seed_value):
				var drawn := _drawn_top(verts, box.position.x, box.end.x)
				var label := "%s seed %d at %.2f..%.2f" % [size, seed_value, box.position.x, box.end.x]
				assert_true(box.end.y <= drawn + 0.001, label + ": %.3f over %.3f" % [box.end.y, drawn])
				# And no lower than the stone everywhere under it (a course less a joint).
				assert_true(box.end.y >= drawn - 0.08, label + ": %.3f well under %.3f" % [box.end.y, drawn])


func test_ruin_wall_colliders_step_down_at_the_break() -> void:
	# The bite takes the top courses somewhere: some piece is lower than the wall.
	var stepped := 0
	for seed_value in RUIN_SEEDS:
		var lowest := 99.0
		for box in PropMeshes.ruin_wall_blocks(Vector3(6.0, 2.4, 0.8), seed_value):
			lowest = minf(lowest, box.end.y)
		if lowest < 2.4 - 0.4:
			stepped += 1
	assert_eq(stepped, RUIN_SEEDS.size())


func test_ruin_wall_colliders_repeat_for_a_seed() -> void:
	var size := Vector3(6.0, 2.4, 0.8)
	assert_eq(PropMeshes.ruin_wall_blocks(size, 9), PropMeshes.ruin_wall_blocks(size, 9))
	assert_true(PropMeshes.ruin_wall_blocks(size, 9) != PropMeshes.ruin_wall_blocks(size, 10), "seeds differ")


func test_other_props_collide_as_their_whole_box() -> void:
	var boxes := MapProp.colliders("crate", Vector3(0.9, 0.8, 0.7), 4)
	assert_eq(boxes.size(), 1)
	assert_eq(boxes[0], AABB(Vector3(-0.45, 0.0, -0.35), Vector3(0.9, 0.8, 0.7)))
	assert_eq(MapProp.colliders("ruin_wall", Vector3(6, 2.4, 0.8), 4), PropMeshes.ruin_wall_blocks(Vector3(6, 2.4, 0.8), 4))
