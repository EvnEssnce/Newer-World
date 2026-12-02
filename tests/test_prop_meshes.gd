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
