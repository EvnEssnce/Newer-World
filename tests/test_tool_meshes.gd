extends TestCase
## ToolMeshes: the gathering tools' models (grip at the origin, along -Z, the
## head's working side along +Y) and which gathering clip holds which.


func _vertices(mesh: ArrayMesh) -> PackedVector3Array:
	return mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]


func _bounds(verts: PackedVector3Array) -> AABB:
	var box := AABB(verts[0], Vector3.ZERO)
	for p in verts:
		box = box.expand(p)
	return box


func test_each_gathering_clip_holds_its_tool() -> void:
	assert_eq(ToolMeshes.kind_for_gather_anim(PlayerState.gather_anim_index("chop")), "axe")
	assert_eq(ToolMeshes.kind_for_gather_anim(PlayerState.gather_anim_index("mine")), "pickaxe")
	assert_eq(ToolMeshes.kind_for_gather_anim(PlayerState.gather_anim_index("pick")), "sickle")
	assert_eq(ToolMeshes.kind_for_gather_anim(0), "", "crafting, gear: none")
	assert_eq(ToolMeshes.kind_for_gather_anim(99), "")
	assert_eq(ToolMeshes.kind_for_gather_anim(PlayerState.gather_anim_index("recall")), "",
			"the recall kneel holds no tool")
	for anim in range(1, PlayerState.GATHER_ANIMS.size()):
		if PlayerState.GATHER_ANIMS[anim] in ["recall", "kneel"]:  # empty hands
			continue
		assert_true(ToolMeshes.kind_for_gather_anim(anim) in ToolMeshes.KINDS,
				PlayerState.GATHER_ANIMS[anim])


func test_every_tool_is_held_at_its_grip_and_points_along_minus_z() -> void:
	for kind in ToolMeshes.KINDS:
		var verts := _vertices(ToolMeshes.build(kind))
		assert_true(verts.size() >= 36 and verts.size() % 3 == 0, "%s: whole triangles" % kind)
		var box := _bounds(verts)
		var label := "%s: %s" % [kind, box]
		assert_true(box.has_point(Vector3.ZERO), label + " the grip is in the handle")
		assert_almost(box.end.z, ToolMeshes.BUTT + 0.015, 0.002, label + " the butt just behind the fist")
		assert_true(box.position.z < -0.3, label + " reaches out along -Z")
		if kind == "rod":
			assert_almost(box.position.z, ToolMeshes.ROD_TIP.z, 0.02, label + " reaches to where the line ties on")
			assert_almost(box.end.y, ToolMeshes.ROD_TIP.y, 0.03, label + " curves up to it")
		else:
			assert_true(box.position.z > -0.85, label + " a hand tool, not a polearm")
		assert_true(box.end.y > 0.15, label + " its head works on the +Y side")
		assert_true(absf(box.position.x) < 0.04 and box.end.x < 0.04, label + " thin across X")


func test_the_heads_sit_at_the_far_end() -> void:
	for kind in ToolMeshes.KINDS:
		var far_y := Vector3.ZERO
		for p in _vertices(ToolMeshes.build(kind)):
			if p.y > far_y.y:
				far_y = p
		assert_true(far_y.z < -0.25, "%s: the working end is out past the fist (%s)" % [kind, far_y])


func test_the_pickaxe_has_two_points_and_the_axe_one_bit() -> void:
	var pick := _bounds(_vertices(ToolMeshes.build("pickaxe")))
	assert_true(pick.position.y < -0.2, "a back point too")
	var axe := _bounds(_vertices(ToolMeshes.build("axe")))
	assert_true(axe.position.y > -0.08, "only a small poll behind the bit")


func test_normals_are_unit_length_and_builds_repeat() -> void:
	for kind in ToolMeshes.KINDS:
		var mesh := ToolMeshes.build(kind)
		for n: Vector3 in mesh.surface_get_arrays(0)[Mesh.ARRAY_NORMAL]:
			assert_almost(n.length(), 1.0, 0.001, kind)
		assert_eq(_vertices(ToolMeshes.build(kind)), _vertices(mesh), kind + ": the same every time")
		var colors: PackedColorArray = mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
		assert_eq(colors.size(), _vertices(mesh).size(), kind + ": a colour per vertex")
	assert_true(ToolMeshes.mesh("axe") == ToolMeshes.mesh("axe"), "one shared mesh per kind")
