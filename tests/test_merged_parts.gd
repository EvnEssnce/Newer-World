extends TestCase
## Joining a creature's parts into one mesh (MergedParts.merge): nothing lost,
## every part on its own bone, the coarser versions joined too.

const MergedParts := preload("res://game/enemy/looks/merged_parts.gd")
const MODELS: Array[String] = ["husk/Husk", "cinder_seer/Seer", "thornling/Thornling",
		"emberhart/Emberhart", "cragmaw/Cragmaw", "gloamwarden/Warden",
		"lod/HuskFar", "lod/SeerFar", "lod/ThornlingFar", "lod/EmberhartFar", "lod/CragmawFar"]


## A mesh of one triangle per entry of `materials`, each its own surface, at x.
func _mesh(materials: Array[String], x: float, lod := false, colored := false) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for name in materials:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(x, 0, 0), Vector3(x, 1, 0),
				Vector3(x, 0, 1), Vector3(x, 1, 1)])
		arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 1, 3, 2])
		if colored:
			arrays[Mesh.ARRAY_COLOR] = PackedColorArray([Color.RED, Color.RED, Color.RED, Color.RED])
		var lods := {0.1: PackedInt32Array([0, 1, 3])} if lod else {}
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], lods)
		var material := StandardMaterial3D.new()
		material.resource_name = name
		mesh.surface_set_material(mesh.get_surface_count() - 1, material)
	return mesh


func test_one_surface_per_material_and_a_bone_per_part() -> void:
	var joined := MergedParts.merge([_mesh(["Hide"], 0.0), _mesh(["Hide", "Eyes"], 5.0)] as Array[Mesh])
	var mesh: ArrayMesh = joined[0]
	assert_eq(joined[1], PackedStringArray(["Hide", "Eyes"]))
	assert_eq(mesh.get_surface_count(), 2)
	var hide := mesh.surface_get_arrays(0)
	assert_eq((hide[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(), 8)
	assert_eq(Array(hide[Mesh.ARRAY_INDEX]), [0, 1, 2, 1, 3, 2, 4, 5, 6, 5, 7, 6])
	for vertex in 8:
		var part := 0 if vertex < 4 else 1
		assert_eq(hide[Mesh.ARRAY_BONES][vertex * 4], part)
		assert_almost(hide[Mesh.ARRAY_VERTEX][vertex].x, 5.0 * part, 0.001)
	assert_eq(mesh.surface_get_arrays(1)[Mesh.ARRAY_BONES][0], 1, "the eyes are on the second part")


func test_coarser_versions_are_joined() -> void:
	var joined := MergedParts.merge([_mesh(["Hide"], 0.0, true), _mesh(["Hide"], 5.0, true)] as Array[Mesh])
	var lods := MergedParts._lods(joined[0], 0, 8)
	assert_eq(lods.size(), 1)
	assert_almost(lods[0][0], 0.1, 0.0001)
	assert_eq(Array(lods[0][1]), [0, 1, 3, 4, 5, 7])


func test_parts_that_differ_are_left_apart() -> void:
	assert_eq(MergedParts.merge([_mesh(["Hide"], 0.0), _mesh(["Hide"], 0.0, false, true)] as Array[Mesh]), [])


func test_every_creature_joins_with_nothing_lost() -> void:
	for model in MODELS:
		var scene := (load("res://assets/enemies/%s.glb" % model) as PackedScene).instantiate()
		var meshes: Array[Mesh] = []
		var materials := {}
		var triangles := 0
		for part: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
			meshes.append(part.mesh)
			for i in part.mesh.get_surface_count():
				materials[part.mesh.surface_get_material(i).resource_name] = true
				triangles += (part.mesh as ArrayMesh).surface_get_array_index_len(i)
		if scene is MeshInstance3D:
			meshes.append((scene as MeshInstance3D).mesh)
		var joined := MergedParts.merge(meshes)
		assert_eq(joined.size(), 2, model + " joins")
		var mesh: ArrayMesh = joined[0]
		var after := 0
		for i in mesh.get_surface_count():
			after += mesh.surface_get_array_index_len(i)
		if not scene is MeshInstance3D:
			assert_eq(mesh.get_surface_count(), materials.size(), model)
			assert_eq(after, triangles, model)
		scene.free()
