extends TestCase
## StationMeshes: the Forge's MeshBuilder model carries stone, metal and wood
## texture slots (G1e), stays inside its bounds (about the old forge's
## footprint, clear of the props at the three Forges), and its coals lie in
## the hearth's pit.

const S := ModelTextures.Slot


func _slot_counts(mesh: ArrayMesh) -> Dictionary:
	var arrays := mesh.surface_get_arrays(0)
	var uvs: Variant = arrays[Mesh.ARRAY_TEX_UV]
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var out := {}
	for i in range(0, verts.size(), 3):
		var slot := 0 if uvs == null else int((uvs as PackedVector2Array)[i].x)
		out[slot] = int(out.get(slot, 0)) + 1
	return out


func _bounds(mesh: ArrayMesh) -> AABB:
	var verts: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var box := AABB(verts[0], Vector3.ZERO)
	for p in verts:
		box = box.expand(p)
	return box


func test_the_forge_is_stone_metal_and_wood() -> void:
	var counts := _slot_counts(StationMeshes.forge())
	for slot: int in [S.STONE, S.METAL, S.WOOD]:
		assert_true(counts.get(slot, 0) > 0, "slot %s used" % ModelTextures.NAMES[slot])
	# Only leather and water are plain, a little of it.
	assert_true(counts.get(S.NONE, 0) < counts.get(S.WOOD, 0), "few untextured faces")


func test_the_forge_stays_in_its_footprint() -> void:
	var box := _bounds(StationMeshes.forge())
	var allowed := StationMeshes.FORGE_BOUNDS.grow(0.001)
	assert_true(allowed.encloses(box), "model %s inside %s" % [box, allowed])
	# About where the old primitive forge stood (x -1.3..1.4, z -0.55..0.55,
	# 3.8 m tall): no more than half a metre past it, so it clears the barrel
	# and crates ~4.5 m from each Forge.
	assert_true(box.position.x > -1.8 and box.end.x < 1.9 and box.position.z > -1.05 and box.end.z < 1.05)
	assert_true(box.end.y < 4.1 and box.end.y > 3.5, "a chimney you see from the plaza")
	assert_almost(box.position.y, -StationMeshes.BURY, 0.001, "stone goes into the ground for slopes")


func test_the_coals_glow_in_the_pit() -> void:
	var coals := StationMeshes.forge_coals()
	assert_eq(_slot_counts(coals).keys(), [S.NONE], "no texture on the glowing coals")
	var box := _bounds(coals)
	var pit := StationMeshes.PIT
	assert_true(box.position.x >= StationMeshes.HEARTH_X - pit.x - 0.001
			and box.end.x <= StationMeshes.HEARTH_X + pit.x + 0.001, "inside the rim along x")
	assert_true(box.position.z >= -pit.y - 0.001 and box.end.z <= pit.y + 0.001, "inside the rim along z")
	assert_true(box.position.y > StationMeshes.HEARTH_TOP - 0.2 and box.end.y < StationMeshes.HEARTH_TOP + 0.4,
			"on the hearth, low flames")


func test_the_same_model_on_every_machine() -> void:
	var a: PackedVector3Array = StationMeshes.forge().surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var b: PackedVector3Array = StationMeshes.forge().surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	assert_eq(a, b, "seeded")
