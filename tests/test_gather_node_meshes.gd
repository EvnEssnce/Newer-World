extends TestCase
## GatherNodeMeshes: the ore and wood nodes' MeshBuilder models carry the
## texture slots of the decor around them (G1e), stay near their colliders
## (data/gathering.cfg: wood 0.35 m radius, ore 0.85 m radius, 1.2 m high;
## numbers written here, not read), and the tier palettes (tier 2: blue, not
## winter white).

const S := ModelTextures.Slot
## The colliders' numbers (gathering.cfg), and the biggest tier's scale.
const WOOD_COLLIDER_RADIUS := 0.35
const ORE_COLLIDER_RADIUS := 0.85
const ORE_COLLIDER_HEIGHT := 1.2
const MAX_SCALE := 1.2


## [slot, triangle's three vertices] for every triangle.
func _faces(mesh: ArrayMesh) -> Array:
	var arrays := mesh.surface_get_arrays(0)
	var uvs: Variant = arrays[Mesh.ARRAY_TEX_UV]
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var out := []
	for i in range(0, verts.size(), 3):
		var slot := 0 if uvs == null else int((uvs as PackedVector2Array)[i].x)
		out.append([slot, verts[i], verts[i + 1], verts[i + 2]])
	return out


func _slots(mesh: ArrayMesh) -> Dictionary:
	var out := {}
	for f: Array in _faces(mesh):
		out[f[0]] = int(out.get(f[0], 0)) + 1
	return out


func test_the_pine_is_bark_and_leaves_like_the_forest() -> void:
	for tier: int in GatherNodeVisual.TIER_PALETTES:
		var counts := _slots(GatherNodeMeshes.pine(GatherNodeVisual.palette_for(tier)))
		assert_eq(counts.keys().size(), 2, "tier %d: bark and leaves only" % tier)
		assert_true(counts.get(S.BARK, 0) > 0 and counts.get(S.LEAVES, 0) > counts.get(S.BARK, 0),
				"tier %d: mostly needles" % tier)


func test_the_trunk_stays_inside_its_collider() -> void:
	for f: Array in _faces(GatherNodeMeshes.pine(GatherNodeVisual.palette_for(1))):
		if f[0] != S.BARK:
			continue
		for i in range(1, 4):
			var p: Vector3 = f[i]
			assert_true(Vector2(p.x, p.z).length() * MAX_SCALE <= WOOD_COLLIDER_RADIUS + 0.001,
					"the trunk at %s is inside the 0.35 m prism at tier 3's scale" % p)
	# The leaves start above head height and stay a pine's width.
	for f: Array in _faces(GatherNodeMeshes.pine(GatherNodeVisual.palette_for(1))):
		if f[0] != S.LEAVES:
			continue
		for i in range(1, 4):
			var p: Vector3 = f[i]
			assert_true(p.y > 0.9, "no needles near the ground (you walk up to the trunk)")
			assert_true(Vector2(p.x, p.z).length() < 1.5 and p.y < 4.5, "a node-sized pine")


func test_the_resin_lies_on_the_trunk() -> void:
	var verts: PackedVector3Array = GatherNodeMeshes.resin().surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	assert_eq(verts.size(), GatherNodeMeshes.RESIN.size() * 36, "one box per streak")
	for p in verts:
		var r := Vector2(p.x, p.z).length()
		var face := GatherNodeMeshes.trunk_face_radius(p.y)
		assert_true(r > face - 0.06 and r < face + 0.1, "a streak at %s touches the trunk (face at %.2f)" % [p, face])


func test_the_stump_and_rubble_carry_slots() -> void:
	var stump := _slots(GatherNodeMeshes.stump(GatherNodeVisual.palette_for(1)))
	assert_true(stump.get(S.BARK, 0) > 0 and stump.get(S.WOOD, 0) > 0, "bark sides, a wooden cut")
	assert_eq(_slots(GatherNodeMeshes.rubble(GatherNodeVisual.palette_for(1))).keys(), [S.STONE])


func test_the_ore_rock_is_stone_near_its_collider() -> void:
	for tier: int in GatherNodeVisual.TIER_PALETTES:
		var mesh := GatherNodeMeshes.ore(GatherNodeVisual.palette_for(tier))
		assert_eq(_slots(mesh).keys(), [S.STONE], "tier %d: stone only" % tier)
	var top := -INF
	for f: Array in _faces(GatherNodeMeshes.ore(GatherNodeVisual.palette_for(1))):
		for i in range(1, 4):
			var p: Vector3 = f[i]
			top = maxf(top, p.y)
			assert_true(Vector2(p.x, p.z).length() <= GatherNodeMeshes.ORE_RADIUS + 0.001)
	assert_true(top * MAX_SCALE <= ORE_COLLIDER_HEIGHT, "the rock's top is under the prism's (%.2f)" % top)
	assert_true(GatherNodeMeshes.ORE_RADIUS <= ORE_COLLIDER_RADIUS + 0.4,
			"at most a little past the prism (the leaning stone)")


func test_the_veins_lie_on_the_rock() -> void:
	var verts: PackedVector3Array = GatherNodeMeshes.veins().surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	assert_eq(verts.size(), GatherNodeMeshes.VEINS * 36, "one slab per vein")
	for v in GatherNodeMeshes.VEINS:
		var centre := Vector3.ZERO
		for i in 36:
			centre += verts[v * 36 + i]
		centre /= 36.0
		var r := Vector2(centre.x, centre.z).length()
		assert_true(r > 0.4 and r < GatherNodeMeshes.ORE_RADIUS, "vein %d on the rock's side (%.2f m out)" % [v, r])
		assert_true(centre.y > 0.0 and centre.y < GatherNodeMeshes.ORE_TOP, "vein %d above the ground" % v)


func test_vertex_colours_are_the_palette_made_linear() -> void:
	var palette := GatherNodeVisual.palette_for(1)
	var arrays := GatherNodeMeshes.pine(palette).surface_get_arrays(0)
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var bark := (palette["bark"] as Color).srgb_to_linear()
	# The trunk comes first; MeshBuilder's jitter is ±5% (the mesh stores
	# colours at lower precision): near the linear value, far below the sRGB one.
	assert_almost(colors[0].r / bark.r, 1.0, 0.12)
	assert_true(colors[0].r < (palette["bark"] as Color).r * 0.6, "not the sRGB number")


func test_tier_2_is_a_blue_tint_not_winter() -> void:
	var tier_2 := GatherNodeVisual.palette_for(2)
	for key: String in ["needles", "crown"]:
		var c: Color = tier_2[key]
		assert_true(c.b > c.r and c.b >= c.g, "%s leans blue" % key)
		assert_true(maxf(c.r, maxf(c.g, c.b)) < 0.85 and c.r < 0.5, "%s isn't snow white" % key)
	var bloom: Color = tier_2["bloom"]
	assert_true(bloom.r < 0.7, "no white blooms either")
	var resin: Color = tier_2["resin"]
	assert_true(resin.b > resin.r + 0.3, "the blue resin glint still marks tier 2")
