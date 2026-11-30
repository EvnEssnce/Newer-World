extends TestCase
## DecorMeshes: the procedural tree and rock models fit their colliders, face
## outward and come out the same every time; the variant choice by position.


func _vertices(mesh: ArrayMesh) -> PackedVector3Array:
	return mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]


func test_every_model_builds_the_same_twice() -> void:
	for v in DecorMeshes.TREE_VARIANTS:
		var verts := _vertices(DecorMeshes.tree(v))
		assert_true(verts.size() > 60 and verts.size() % 3 == 0, "tree %d has triangles" % v)
		assert_eq(verts, _vertices(DecorMeshes.tree(v)), "tree %d is seeded" % v)
	for v in DecorMeshes.ROCK_VARIANTS:
		var verts := _vertices(DecorMeshes.rock(v))
		assert_true(verts.size() >= 60 and verts.size() % 3 == 0, "rock %d has triangles" % v)
		assert_eq(verts, _vertices(DecorMeshes.rock(v)), "rock %d is seeded" % v)


func test_rocks_fit_the_rock_collider() -> void:
	# MapDecor's rock prism at scale 1: radius 1.0, from y -0.7 to 0.9.
	for v in DecorMeshes.ROCK_VARIANTS:
		var high := -INF
		var low := INF
		var reach := 0.0
		for p in _vertices(DecorMeshes.rock(v)):
			high = maxf(high, p.y)
			low = minf(low, p.y)
			reach = maxf(reach, Vector2(p.x, p.z).length())
		assert_almost(high, DecorMeshes.ROCK_TOP, 0.001, "rock %d top" % v)
		assert_almost(low, DecorMeshes.ROCK_BOTTOM, 0.001, "rock %d bottom" % v)
		assert_true(reach <= DecorMeshes.ROCK_RADIUS + 0.001, "rock %d reach %.2f" % [v, reach])
		assert_true(reach > 0.7, "rock %d isn't a pebble" % v)


func test_trunks_stay_inside_the_trunk_collider_near_the_ground() -> void:
	# MapDecor's trunk prism at scale 1: radius 0.35 (inner radius ~0.30), from y -0.4 up.
	for v in DecorMeshes.TREE_VARIANTS:
		var top := 0.0
		for p in _vertices(DecorMeshes.tree(v)):
			top = maxf(top, p.y)
			if p.y < 1.0:
				assert_true(Vector2(p.x, p.z).length() <= 0.33, "tree %d: nothing wide near the ground" % v)
			assert_true(p.y >= DecorMeshes.TRUNK_BOTTOM - 0.001, "tree %d: nothing below the trunk" % v)
		assert_true(top > 5.0 and top < 9.0, "tree %d is tree-sized: %.1f m" % [v, top])


func test_normals_match_the_winding() -> void:
	# Front faces wind clockwise seen from outside, so the stored normal must
	# be -(b - a) x (c - a) for every triangle.
	var meshes: Array[ArrayMesh] = [DecorMeshes.tree(0), DecorMeshes.tree(4), DecorMeshes.rock(3)]
	for mesh in meshes:
		var arrays := mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		for i in range(0, verts.size(), 3):
			var n := -(verts[i + 1] - verts[i]).cross(verts[i + 2] - verts[i]).normalized()
			assert_true(n.dot(normals[i]) > 0.999, "triangle %d" % (i / 3))
			assert_almost(normals[i].length(), 1.0)


func test_rocks_face_outward() -> void:
	# Rocks are lumpy but nearly convex: each face looks away from the middle.
	for v in DecorMeshes.ROCK_VARIANTS - 1:  # the last is a cluster of three
		var arrays := DecorMeshes.rock(v).surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var middle := Vector3.ZERO
		for p in verts:
			middle += p
		middle /= verts.size()
		var outward := 0
		for i in range(0, verts.size(), 3):
			if normals[i].dot((verts[i] + verts[i + 1] + verts[i + 2]) / 3.0 - middle) > 0.0:
				outward += 1
		assert_eq(outward, verts.size() / 3, "rock %d" % v)


func test_variants_by_position() -> void:
	var north_pines := 0
	var south_pines := 0
	var autumn := 0
	var seen := {}
	for i in 400:
		var x := -190.0 + i * 0.95
		var north := DecorMeshes.tree_variant(x, -150.0)
		var south := DecorMeshes.tree_variant(x, 150.0)
		assert_true(north >= 0 and north < DecorMeshes.TREE_VARIANTS)
		assert_eq(north, DecorMeshes.tree_variant(x, -150.0), "same place, same tree")
		if DecorMeshes.is_pine(north):
			north_pines += 1
		if DecorMeshes.is_pine(south):
			south_pines += 1
		if south == DecorMeshes.TREE_VARIANTS - 1:
			autumn += 1
		seen[north] = true
		seen[south] = true
		var rock := DecorMeshes.rock_variant(x, 20.0)
		assert_true(rock >= 0 and rock < DecorMeshes.ROCK_VARIANTS)
		seen[100 + rock] = true
	assert_true(north_pines > 300, "mostly pines in the north: %d of 400" % north_pines)
	assert_true(south_pines < 130, "mostly broadleaf in the south: %d of 400" % south_pines)
	assert_true(autumn > 10 and autumn < 80, "some autumn trees: %d" % autumn)
	assert_eq(seen.size(), DecorMeshes.TREE_VARIANTS + DecorMeshes.ROCK_VARIANTS, "every model is used")
