extends TestCase
## G1e: the texture slot each face of the code-built models carries
## (MeshBuilder's UV.x, ModelTextures.Slot), ModelTextures.resolve (config to
## shader values, built by hand) and the trees' sway weight, and the graphics
## presets' model_textures / tree_sway switches.

const S := ModelTextures.Slot


## Slot -> how many triangles have it.
func _slot_counts(mesh: ArrayMesh) -> Dictionary:
	var arrays := mesh.surface_get_arrays(0)
	var uvs: Variant = arrays[Mesh.ARRAY_TEX_UV]
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var out := {}
	for i in range(0, verts.size(), 3):
		var slot := 0 if uvs == null else int((uvs as PackedVector2Array)[i].x)
		out[slot] = int(out.get(slot, 0)) + 1
	return out


## Slot of every triangle, with its centre's height.
func _slot_heights(mesh: ArrayMesh) -> Array:
	var arrays := mesh.surface_get_arrays(0)
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var out := []
	for i in range(0, verts.size(), 3):
		out.append([int(uvs[i].x), (verts[i].y + verts[i + 1].y + verts[i + 2].y) / 3.0])
	return out


func test_mesh_builder_writes_slots_per_face() -> void:
	var b := MeshBuilder.new(1)
	b.slot = S.WOOD
	b.palette_slots = {Color(0.5, 0.5, 0.5): S.STONE}
	b.block(Vector3.ZERO, Vector3.ONE, Color(0.2, 0.1, 0.1))
	b.block(Vector3(2, 0, 0), Vector3.ONE, Color(0.5, 0.5, 0.5))
	var counts := _slot_counts(b.to_mesh())
	assert_eq(counts.get(S.WOOD, 0), 12, "the default slot")
	assert_eq(counts.get(S.STONE, 0), 12, "a palette colour's slot (matched before the jitter)")
	# Every vertex of a triangle carries the same slot.
	var uvs: PackedVector2Array = b.to_mesh().surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
	for i in range(0, uvs.size(), 3):
		assert_true(uvs[i] == uvs[i + 1] and uvs[i] == uvs[i + 2], "one slot per face")


func test_unslotted_meshes_have_no_uvs() -> void:
	var b := MeshBuilder.new(1)
	b.block(Vector3.ZERO, Vector3.ONE, Color.WHITE)
	assert_eq(b.to_mesh().surface_get_arrays(0)[Mesh.ARRAY_TEX_UV], null,
			"a mesh with no slots is as before G1e")


func test_trees_are_bark_below_and_leaves_above() -> void:
	for v in DecorMeshes.TREE_VARIANTS:
		var counts := _slot_counts(DecorMeshes.tree(v))
		assert_eq(counts.keys().size(), 2, "tree %d: bark and leaves only" % v)
		assert_true(counts.get(S.BARK, 0) > 0 and counts.get(S.LEAVES, 0) > counts.get(S.BARK, 0),
				"tree %d: mostly foliage" % v)
		for face: Array in _slot_heights(DecorMeshes.tree(v)):
			if face[1] < 1.0:
				assert_eq(face[0], S.BARK, "tree %d: only trunk near the ground" % v)


func test_rocks_are_stone() -> void:
	for v in DecorMeshes.ROCK_VARIANTS:
		assert_eq(_slot_counts(DecorMeshes.rock(v)).keys(), [S.STONE], "rock %d" % v)


func test_house_parts_get_their_slots() -> void:
	var wall := Color(0.8, 0.75, 0.6)
	var roof := Color(0.4, 0.2, 0.15)
	var mesh := BuildingMeshes.house(Vector3(8, 4, 6), 2.5, true, wall, roof, 3)
	var counts := _slot_counts(mesh)
	for slot: int in [S.PLASTER, S.WOOD, S.SHINGLES, S.STONE, S.NONE]:
		assert_true(counts.get(slot, 0) > 0, "a house has %s faces" % ModelTextures.NAMES[slot])
	assert_false(counts.has(S.BARK) or counts.has(S.LEAVES) or counts.has(S.METAL))
	# The roof's shingles are above the walls' top.
	for face: Array in _slot_heights(mesh):
		if face[0] == S.SHINGLES:
			assert_true(face[1] > 3.5, "shingles only on the roof")


func test_props_by_kind() -> void:
	var size := Vector3(1.2, 1.2, 1.2)
	assert_eq(_slot_counts(PropMeshes.build("crate", size, 5)).keys(), [S.WOOD], "a crate is wood")
	assert_eq(_slot_counts(PropMeshes.build("standing_stone", Vector3(1, 3, 1), 5)).keys(), [S.STONE])
	var barrel := _slot_counts(PropMeshes.build("barrel", size, 5))
	assert_true(barrel.has(S.WOOD) and barrel.has(S.METAL), "staves and iron hoops")
	var brazier := _slot_counts(PropMeshes.build("brazier", Vector3(1, 1.2, 1), 5))
	assert_true(brazier.has(S.STONE) and brazier.has(S.METAL), "a stone pedestal and an iron bowl")
	var stall := _slot_counts(PropMeshes.build("stall", Vector3(3, 2.4, 2), 5))
	assert_true(stall.has(S.WOOD) and stall.has(S.NONE), "wood, and plain cloth and goods")
	# The fire stays plain (its own unshaded material).
	assert_eq(_slot_counts(PropMeshes.brazier_fire(Vector3(1, 1.2, 1), 5)).keys(), [S.NONE])


func test_palisade_palette() -> void:
	var slots := Palisade.palette_slots()
	assert_eq(slots[Palisade.IRON], S.METAL)
	assert_eq(slots[Palisade.PLANK.darkened(0.3)], S.WOOD, "the shades the gate uses match exactly")
	assert_false(slots.has(Palisade.LOG), "logs fall to the default (bark)")


func test_sway_weight() -> void:
	assert_almost(ModelTextures.sway_weight(0.5, false, 1.0, 8.0, 1.3), 0.0, 0.0001, "the trunk's foot is still")
	assert_almost(ModelTextures.sway_weight(1.0, false, 1.0, 8.0, 1.3), 0.0, 0.0001)
	assert_almost(ModelTextures.sway_weight(4.5, false, 1.0, 8.0, 1.3), 0.25, 0.0001, "squared: half way = a quarter")
	assert_almost(ModelTextures.sway_weight(8.0, false, 1.0, 8.0, 1.3), 1.0, 0.0001)
	assert_almost(ModelTextures.sway_weight(12.0, false, 1.0, 8.0, 1.3), 1.0, 0.0001, "capped above full")
	assert_almost(ModelTextures.sway_weight(8.0, true, 1.0, 8.0, 1.3), 1.3, 0.0001, "leaves move more")
	var last := -1.0
	for h in 20:
		var w := ModelTextures.sway_weight(h * 0.5, false, 1.0, 8.0, 1.0)
		assert_true(w >= last, "grows with height")
		last = w
	assert_almost(ModelTextures.sway_weight(3.0, false, 2.0, 2.0, 1.0), 1.0, 0.0001, "full = start: no division by 0")


func test_resolve_fills_clamps_and_reads_the_grass_wind() -> void:
	var v := ModelTextures.resolve({"bark": "res://a.jpg", "bark_scale": 2.5, "stone_scale": -1.0,
			"tint": 3.0}, {"strength": -0.2, "start_height": 2.0, "full_height": 1.0, "leaf_factor": 1.5},
			{"wind_speed": 2.0, "wind_scale": 0.3})
	assert_eq(v["paths"]["bark"], "res://a.jpg")
	assert_eq(v["paths"]["leaves"], "", "a missing path: no texture")
	assert_almost(v["scales"]["bark"], 2.5, 0.0001)
	assert_almost(v["scales"]["stone"], 0.05, 0.0001, "scales at least 0.05 m")
	assert_almost(v["scales"]["metal"], ModelTextures.DEFAULT_SCALE, 0.0001)
	assert_almost(v["tint_strength"], 1.0, 0.0001, "tint clamped to 0..1")
	assert_almost(v["sway_strength"], 0.0, 0.0001, "no negative sway")
	assert_true(v["sway_full"] > v["sway_start"], "full above start")
	assert_almost(v["leaf_factor"], 1.5, 0.0001)
	assert_almost(v["wind_speed"], 2.0, 0.0001, "the grass's wind")
	assert_almost(v["wind_scale"], 0.3, 0.0001)
	var empty := ModelTextures.resolve({}, {}, {})
	assert_almost(empty["sway_strength"], 0.0, 0.0001, "nothing set: still trees")
	assert_almost(empty["tint_strength"], ModelTextures.DEFAULT_TINT, 0.0001)
	for slot_name: String in ModelTextures.NAMES.slice(1):
		assert_eq(empty["paths"][slot_name], "")
	assert_eq(ModelTextures.resolve({"bark": 5}, {}, {})["paths"]["bark"], "", "a non-string path is ignored")
	assert_almost(empty["stalk_height_scale"], 4.5, 0.0001, "stalks' default stretch")
	assert_almost(ModelTextures.resolve({}, {"stalk_height_scale": 0.2}, {})["stalk_height_scale"], 1.0, 0.0001,
			"a stalk never sways less than its own height")


func test_presets_switch_textures_and_sway() -> void:
	var fwd := GraphicsQuality.RENDERER_FORWARD
	var none := GraphicsQuality.resolve({}, {}, fwd)
	assert_false(none["model_textures"], "missing: off")
	assert_false(none["tree_sway"], "missing: off")
	var low := GraphicsQuality.resolve({}, {"model_textures": false, "tree_sway": false}, fwd)
	assert_false(low["model_textures"])
	assert_false(low["tree_sway"])
	var high := GraphicsQuality.resolve({}, {"model_textures": true, "tree_sway": true},
			GraphicsQuality.RENDERER_COMPATIBILITY)
	assert_true(high["model_textures"], "the Compatibility renderer draws them too")
	assert_true(high["tree_sway"])
