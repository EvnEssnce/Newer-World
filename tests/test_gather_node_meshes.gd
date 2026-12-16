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


func test_the_seams_follow_the_rock_s_surface() -> void:
	var inside := GatherNodeMeshes.ore_centre()
	var verts: PackedVector3Array = GatherNodeMeshes.veins(GatherNodeVisual.palette_for(1)) \
			.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	assert_true(verts.size() > 300, "seams and lumps, not a few slabs (%d vertices)" % verts.size())
	for p in verts:
		var hit: Array = GatherNodeMeshes.ore_surface((p - inside).normalized())
		var out := (p - inside).length() - ((hit[0] as Vector3) - inside).length()
		# A ridge stands at most a few cm proud; a lump is half buried.
		assert_true(out < 0.08 and out > -0.12, "a seam vertex %s is %.3f m off the rock's surface" % [p, out])
		assert_true(p.y > -0.05, "no seam under the ground (%s)" % p)
		assert_true(Vector2(p.x, p.z).length() < GatherNodeMeshes.ORE_RADIUS, "on the rock")


func test_the_seams_branch_vary_in_width_and_break() -> void:
	var seams := GatherNodeMeshes.seam_layout()
	assert_true(seams.size() > GatherNodeMeshes.SEAMS, "main seams and branches (%d)" % seams.size())
	var widest := 0.0
	var narrowest := INF
	var sunk := 0
	var raised := 0
	for seam: Array in seams:
		assert_true(seam.size() >= 2, "every seam runs a few steps")
		for i in range(1, seam.size() - 1):
			var section: Dictionary = seam[i]
			widest = maxf(widest, section.width)
			narrowest = minf(narrowest, section.width)
			if section.raise < 0.0:
				sunk += 1
			else:
				raised += 1
			# The edges dig into the stone, either side of the centre.
			var left: Vector3 = section.left
			var right: Vector3 = section.right
			assert_true(left.distance_to(right) > 0.0 and left.distance_to(right) < 0.3, "a seam's width")
		# The ends taper into the stone.
		assert_almost(seam[0].width, 0.0, 0.001)
	assert_true(widest > narrowest * 3.0, "several widths (%.3f..%.3f m)" % [narrowest, widest])
	assert_true(sunk > 2 and raised > sunk, "broken here and there (%d sunk of %d)" % [sunk, sunk + raised])


func test_the_seams_are_tinted_stone_and_only_flecks_glint() -> void:
	for tier: int in GatherNodeVisual.TIER_PALETTES:
		var palette := GatherNodeVisual.palette_for(tier)
		var mesh := GatherNodeMeshes.veins(palette)
		assert_eq(_slots(mesh).keys(), [S.STONE], "tier %d: the rock's own stone texture" % tier)
		var colors: PackedColorArray = mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
		var vein := (palette["vein"] as Color).srgb_to_linear()
		var stone := (palette["stone"] as Color).srgb_to_linear()
		var sum := Color(0, 0, 0)
		for c in colors:
			sum += c
		var mean := sum / colors.size()
		assert_true(absf(mean.r - vein.r) < absf(mean.r - stone.r) + 0.02 or tier == 2,
				"tier %d: the seams take the vein colour" % tier)
	var flecks: PackedVector3Array = GatherNodeMeshes.flecks().surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	assert_true(flecks.size() >= 3 * 15, "a scatter of flecks (%d)" % (flecks.size() / 3))
	var inside := GatherNodeMeshes.ore_centre()
	for i in range(0, flecks.size(), 3):
		var a := flecks[i]
		assert_true(a.distance_to(flecks[i + 1]) < 0.06, "a fleck is a small chip")
		var hit: Array = GatherNodeMeshes.ore_surface((a - inside).normalized())
		var out := (a - inside).length() - ((hit[0] as Vector3) - inside).length()
		assert_true(out > -0.01 and out < 0.06, "a fleck sits on a seam's ridge (%.3f m)" % out)


func test_the_ore_models_are_the_same_every_call() -> void:
	var palette := GatherNodeVisual.palette_for(1)
	assert_eq(GatherNodeMeshes.veins(palette).surface_get_arrays(0)[Mesh.ARRAY_VERTEX],
			GatherNodeMeshes.veins(palette).surface_get_arrays(0)[Mesh.ARRAY_VERTEX])
	assert_eq(GatherNodeMeshes.flecks().surface_get_arrays(0)[Mesh.ARRAY_VERTEX],
			GatherNodeMeshes.flecks().surface_get_arrays(0)[Mesh.ARRAY_VERTEX])


func test_the_fiber_is_a_clump_of_stalks() -> void:
	for tier: int in GatherNodeVisual.TIER_PALETTES:
		for variant in GatherNodeMeshes.FIBER_VARIANTS:
			var mesh := GatherNodeMeshes.fiber(GatherNodeVisual.palette_for(tier), variant)
			var arrays := mesh.surface_get_arrays(0)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
			var tris := verts.size() / 3
			assert_true(tris > 400 and tris < 2500, "a few hundred to a couple of thousand triangles (%d)" % tris)
			var top := -INF
			for i in verts.size():
				var p := verts[i]
				top = maxf(top, p.y)
				assert_true(Vector2(p.x, p.z).length() < 0.85, "a node-sized clump (%s)" % p)
				assert_true(p.y > GatherNodeMeshes.FIBER_FOOT - 0.01, "nothing deep in the ground")
				assert_eq(uvs[i].y, 1.0, "every face sways as a stalk")
			assert_true(top > 1.0 and top < 1.75, "tall stalks with heads (top %.2f m)" % top)


func test_the_fiber_is_seeded() -> void:
	var palette := GatherNodeVisual.palette_for(1)
	var a: PackedVector3Array = GatherNodeMeshes.fiber(palette, 1).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	assert_eq(a, GatherNodeMeshes.fiber(palette, 1).surface_get_arrays(0)[Mesh.ARRAY_VERTEX], "the same every call")
	assert_true(a != GatherNodeMeshes.fiber(palette, 2).surface_get_arrays(0)[Mesh.ARRAY_VERTEX], "variants differ")


func test_the_cut_fiber_is_low_stubble() -> void:
	var verts: PackedVector3Array = GatherNodeMeshes.stubble(GatherNodeVisual.palette_for(1)) \
			.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	assert_true(verts.size() > 0)
	for p in verts:
		assert_true(p.y < 0.3, "stubble stays low (%s)" % p)


func test_tier_1_fiber_is_straw_and_gold() -> void:
	var palette := GatherNodeVisual.palette_for(1)
	for key: String in ["stem", "bloom"]:
		var c: Color = palette[key]
		assert_true(c.r > c.g and c.g > c.b and c.r > 0.7, "%s is straw or gold" % key)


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
