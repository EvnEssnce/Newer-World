extends TestCase
## Class bodies (data/graphics.cfg [body_<class>_<sex>]: Astra's Fighters,
## 2026-12-20): which model a body key draws, the Y Bot as fallback, the
## shared Mixamo clips on each body, and the wings' blend shapes.


func test_body_key() -> void:
	assert_eq(AccountService.body_key("fighter", "female"), "fighter_female")
	assert_eq(AccountService.body_key("fighter", ""), "fighter_male", "made before the choice")
	assert_eq(AccountService.body_key("mage", "other"), "mage_male", "anything else: male")


func test_sections() -> void:
	assert_eq(CharacterModel.body_section(""), "", "no key: the default body")
	assert_eq(CharacterModel.body_section("mage_male"), "", "no model for the class yet")
	assert_eq(CharacterModel.body_section("fighter_female"), "body_fighter_female")


func test_a_class_without_a_body_draws_the_y_bot() -> void:
	var body := _built("mage_female")
	assert_eq(body.skeleton.get_bone_count(), 65, "the Y Bot's skeleton")
	assert_false(body.has_wings())
	body.free()


func test_fighters_keep_their_textures_and_wings() -> void:
	for key in ["fighter_male", "fighter_female"]:
		var body := _built(key)
		assert_eq(body.skeleton.get_bone_count(), 63, key + ": Astra's skeleton (with Ground)")
		assert_almost(body._model.position.y, 0.0, 0.0001, key + ": no y_offset")
		body.set_materials(StandardMaterial3D.new(), StandardMaterial3D.new())
		assert_true(body.shows_own_materials(), key + ": its own materials")
		var crest := 1 if key == "fighter_female" else 0
		assert_eq(body.own_materials().size(), 15 if crest else 17, key + ": v5.5 body, wings and optional crest")
		assert_eq(body._crest != null, crest == 1, key + ": the crest on the female only")
		assert_true(body.has_wings(), key)
		assert_eq(body._wings.size(), 1, key + ": the separate wing mesh")
		var wing: MeshInstance3D = body._wings[0]
		assert_eq(str(wing.name), "Wings")
		assert_eq(body.skeleton.get_node("Firehawk").mesh.get_blend_shape_count(), 0,
				key + ": the body has no shapes")
		assert_true((wing.get_active_material(0) as BaseMaterial3D).vertex_color_use_as_albedo,
				key + ": the wings' vertex tint on (prepare)")
		var shapes: Vector2i = body._wing_shapes[0]
		body.show_wings(1.0)
		assert_almost(wing.get_blend_shape_value(shapes.x), 1.0, 0.001, "spread")
		assert_almost(wing.get_blend_shape_value(shapes.y), 0.0, 0.001)
		body.show_wings(0.5)
		assert_almost(wing.get_blend_shape_value(shapes.y), 1.0, 0.001, "the arc peaks halfway")
		body.show_wings(0.0)
		assert_almost(wing.get_blend_shape_value(shapes.x), 0.0, 0.001, "folded")
		body.free()


## Measure the rest mesh without the removable crest. The v4.2 front locks
## rose 96 mm above the scalp. Both v4.3 models should be close to 35 mm.
func test_female_fighter_crown_stays_low_across_lod_swap() -> void:
	var body := _built("fighter_female")
	var model: MeshInstance3D = body.skeleton.get_node("Firehawk")
	var near_height := 0.0
	for distance in [0.0, 18.0]:
		body.update_lod(Vector3(0, 0, distance))
		assert_eq(body.shows_far_model(), distance > 0.0)
		var tops: Array[float] = []
		for surface in [3, 5]:  # Skin, Hair
			var vertices: PackedVector3Array = model.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
			var top := -INF
			for point in vertices:
				top = maxf(top, point.y)
			tops.append(top)
		var height := tops[1] - tops[0]
		assert_almost(height, 0.035, 0.005, "hair above scalp in metres")
		if distance == 0.0:
			near_height = height
		else:
			assert_almost(height, near_height, 0.002, "no crown jump on swap")
	body.free()


## The distance model swaps in past lod_distance + hysteresis and back inside
## lod_distance - hysteresis, keeping the body's materials and wing pose.
func test_lod_swaps_with_hysteresis() -> void:
	for key in ["fighter_female", "ranger_male", "ranger_female"]:
		_check_lod(key)


func _check_lod(key: String) -> void:
	var body := _built(key)
	body.set_materials(StandardMaterial3D.new(), StandardMaterial3D.new())
	assert_true(body.has_lod())
	var names: Array[String] = []
	for part: Array in body._lod_parts:
		names.append(str(part[0].name))
	names.sort()
	assert_eq(names, ["Firehawk", "Wings"] as Array[String], "body and wings swap together")
	var mesh: MeshInstance3D = body.skeleton.get_node("Firehawk")
	var wings: MeshInstance3D = body._wings[0]
	var near: Mesh = mesh.mesh
	var near_wings: Mesh = wings.mesh
	var tinted := body.own_materials()[0]
	body.show_wings(0.5)
	body.update_lod(Vector3(0, 0, 16.0))  # inside the band: stays near
	assert_false(body.shows_far_model())
	body.update_lod(Vector3(0, 0, 17.0))
	assert_true(body.shows_far_model())
	assert_true(mesh.mesh != near, "the LOD1 mesh")
	assert_true(mesh.mesh.get_faces().size() < near.get_faces().size(), "fewer triangles")
	assert_true(mesh.get_surface_override_material(0) == tinted, "this body's materials kept")
	assert_true(wings.mesh != near_wings, "the LOD1 wings")
	assert_true((wings.mesh.surface_get_material(0) as BaseMaterial3D).vertex_color_use_as_albedo,
			"the far wings prepared too")
	assert_almost(wings.get_blend_shape_value(body._wing_shapes[0].y), 1.0, 0.001, "spread kept")
	body.update_lod(Vector3(0, 0, 14.0))  # inside the band: stays far
	assert_true(body.shows_far_model())
	body.update_lod(Vector3(0, 0, 13.0))
	assert_false(body.shows_far_model())
	assert_true(mesh.mesh == near)
	assert_true(wings.mesh == near_wings)
	body.free()


## Astra's pose helper: on a grounded clip no foot point ends below the floor
## (it was up to 9 cm below on walk, run and the light attack), and restore
## puts the clip's own pose back.
func test_pose_helper_keeps_feet_on_the_floor() -> void:
	for key in ["fighter_male", "fighter_female"]:
		var body := CharacterModel.new()
		body.body = key
		# In the tree: the clips pose the skeleton only there.
		(Engine.get_main_loop() as SceneTree).root.add_child(body)
		assert_true(body._pose_fix != null, key)
		var fix: RefCounted = body._pose_fix
		var lowest := INF
		var before := INF
		var restored := true
		var foot := body.skeleton.find_bone("mixamorig_LeftFoot")
		for clip in [PlayerAnimation.WALK, PlayerAnimation.RUN, PlayerAnimation.LIGHT]:
			body._player.play(clip)
			var length := body._player.current_animation_length
			for k in 61:
				fix.restore()
				body._player.seek(length * k / 60.0, true)
				before = minf(before, minf(fix.lowest(0).y, fix.lowest(1).y))
				var pose := body.skeleton.get_bone_pose(foot)
				fix.finish(0.0, true, 0.0)
				lowest = minf(lowest, minf(fix.lowest(0).y, fix.lowest(1).y))
				fix.restore()
				restored = restored and body.skeleton.get_bone_pose(foot).is_equal_approx(pose)
		assert_true(before < -0.03, key + ": the clips alone sink the talons (%.3f)" % before)
		assert_true(lowest > -0.002, key + ": lowest foot point %.4f m" % lowest)
		assert_true(restored, key + ": restore gives the clip's pose back")
		body.get_parent().remove_child(body)
		body.free()


## Astra's Wing FX: its shader on the Wings surface at a tier, kept across the
## far-model swap (distant mode there), faded, tinted and flashed with the body,
## a worn Wing Enhancement picks its tier, 0 gives the feathers' own back.
func test_wing_effect_tiers() -> void:
	var body := _built("fighter_male")
	body.set_materials(StandardMaterial3D.new(), StandardMaterial3D.new())
	var wings: MeshInstance3D = body._wings[0]
	var own := wings.get_surface_override_material(0)
	assert_true(own is BaseMaterial3D, "the wings' own copy")
	assert_true(body.set_wing_tier(3))
	var fx := wings.get_surface_override_material(0) as ShaderMaterial
	assert_true(fx != null, "the effect's shader on the wings")
	assert_eq(fx.get_shader_parameter("tier"), 3)
	body.show_wings(1.0)
	assert_almost(float(fx.get_shader_parameter("extension")), 1.0, 0.001, "follows the spread")
	body.update_lod(Vector3(0, 0, 30.0))
	assert_true(wings.get_surface_override_material(0) == fx, "kept on the far wings")
	assert_true(fx.get_shader_parameter("distant"), "distant mode: no pulse")
	body.update_lod(Vector3.ZERO)
	assert_false(fx.get_shader_parameter("distant"))
	assert_true(body.set_wing_tier(5))
	assert_eq(fx.get_shader_parameter("tier"), 5)
	body.show_look(Color(1, 0.2, 0.2, 0.5), CharacterModel.NO_SHEEN, 1.0)
	assert_true(wings.get_surface_override_material(0) == fx, "a fade keeps the effect")
	assert_almost(float(fx.get_shader_parameter("body_alpha")), 0.5, 0.001, "faded with the body")
	assert_almost(float(fx.get_shader_parameter("hit_flash")), 1.0, 0.001, "the hit flash")
	assert_true((fx.get_shader_parameter("body_tint") as Color).is_equal_approx(Color(1, 0.2, 0.2)), "tinted")
	body.show_look(Color.WHITE)
	assert_almost(float(fx.get_shader_parameter("body_alpha")), 1.0, 0.001)
	assert_almost(float(fx.get_shader_parameter("hit_flash")), 0.0, 0.001)
	assert_true(body.show_wing_enhancement("gloaming_plumes"))
	assert_eq((wings.get_surface_override_material(0) as ShaderMaterial).get_shader_parameter("tier"), 2)
	assert_false(body.show_wing_enhancement(""))
	assert_true(wings.get_surface_override_material(0) == own, "nothing worn: its own")
	body.free()


## v4's heavy wind-up turns the sword hand only inside attack_heavy's window.
func test_heavy_windup_window() -> void:
	var body := _built("fighter_male")
	var fix: RefCounted = body._pose_fix
	assert_almost(fix.heavy_weight(0.2), 0.0, 0.001, "before the wind-up")
	assert_almost(fix.heavy_weight(1.0), 1.0, 0.001, "at the top")
	assert_almost(fix.heavy_weight(1.8), 0.0, 0.001, "after the swing")
	body.free()


func test_contact_clips() -> void:
	for clip in [PlayerAnimation.IDLE, PlayerAnimation.WALK, PlayerAnimation.RUN,
			PlayerAnimation.LIGHT, PlayerAnimation.BLOCK, PlayerAnimation.GATHER_MINE]:
		assert_true(CharacterModel.contact_clip(clip), clip)
	for clip in [PlayerAnimation.ROLL, PlayerAnimation.JUMP, PlayerAnimation.DEATH,
			PlayerAnimation.RECALL_LOOP, PlayerAnimation.DIVE_STRIKE]:
		assert_false(CharacterModel.contact_clip(clip), clip)


## Every clip's tracks find a bone on both Fighters, and every bone stays
## finite at 11 points through every clip.
func test_every_clip_plays_on_both_fighters() -> void:
	var library := CharacterModel.library()
	for key in ["fighter_male", "fighter_female"]:
		var body := _built(key)
		var bad := 0
		for clip in library.get_animation_list():
			var anim := library.get_animation(clip)
			for track in anim.get_track_count():
				var path := anim.track_get_path(track)
				if str(path.get_concatenated_names()) != "Skeleton3D" \
						or body.skeleton.find_bone(path.get_subname(0)) < 0:
					bad += 1
			body._player.play(clip)
			for k in 11:
				body._player.seek(anim.length * k / 10.0, true)
				for bone in body.skeleton.get_bone_count():
					if not body.skeleton.get_bone_global_pose(bone).is_finite():
						bad += 1
		assert_eq(library.get_animation_list().size(), 38)
		assert_eq(bad, 0, key + ": unresolved tracks or broken poses")
		body.free()


func _built(key: String) -> CharacterModel:
	var body := CharacterModel.new()
	body.body = key
	body._ready()  # builds the model without a scene tree
	return body


func test_full_size_roll_and_recovery() -> void:
	for key in ["fighter_male", "fighter_female", "ranger_male"]:
		var body := CharacterModel.new()
		body.body = key
		(Engine.get_main_loop() as SceneTree).root.add_child(body)
		var wing := body._wings[0]
		var pick := PlayerAnimation.new()
		pick.seek = true
		pick.clip = PlayerAnimation.ROLL
		pick.time = 1.2
		if body.ranger_pose:
			body.ranger_pose.prepare("longbow", null, -1.0)
		body.show_pick(pick, 0.0, -1.0, "sword_shield")
		assert_eq(wing.find_blend_shape_by_name("Tuck6"), 7, key)
		assert_almost(wing.get_blend_shape_value(7), 1.0, 0.001, key)
		body.update_lod(Vector3(30, 0, 0))
		assert_true(body.shows_far_model(), key)
		assert_almost(wing.get_blend_shape_value(7), 1.0, 0.001, key)
		for bone in body._pose_fix.roots:
			assert_almost(body.skeleton.get_bone_global_pose(bone).basis.determinant(), 1.0, 0.001, key)
		pick.clip = PlayerAnimation.IDLE
		pick.time = 0.0
		body._last_usec = Time.get_ticks_usec() - 50000
		body.show_pick(pick, 0.25)
		assert_true(body._motion.tuck > 0.0 and body._motion.tuck < 6.0, key)
		for frame in 3:
			body._last_usec = Time.get_ticks_usec() - 100000
			body.show_pick(pick, 0.25)
		for shape in range(2, 8):
			assert_almost(wing.get_blend_shape_value(shape), 0.0, 0.001, key)
		body.free()


func test_ranger_stride_keeps_the_bow_in_hand() -> void:
	# AnimationPlayer advances the stride only inside the scene tree.
	var body := CharacterModel.new()
	body.body = "ranger_male"
	(Engine.get_main_loop() as SceneTree).root.add_child(body)
	var pick := PlayerAnimation.new()
	pick.seek = true
	body.ranger_pose.prepare("longbow", null, -1.0)
	var rig := body.skeleton
	for clip in ["run", "run_back", "run_strafe_left", "run_strafe_right", "strafe_left", "strafe_right"]:
		pick.clip = clip
		pick.time = 0.05
		body.show_pick(pick, 0.0)
		var chest := rig.get_bone_global_pose(12).basis
		var root := rig.find_bone("WingLeft")
		var wing := rig.get_bone_global_pose(root).basis
		var grip: Transform3D = rig.get_bone_global_pose(16).affine_inverse() * body.ranger_pose.carried_item.transform
		pick.time = 0.32
		body.show_pick(pick, 0.0)
		assert_false(chest.is_equal_approx(rig.get_bone_global_pose(12).basis), clip)
		assert_false(wing.is_equal_approx(rig.get_bone_global_pose(root).basis), clip)
		var expected := rig.get_bone_global_pose(16) * grip
		assert_almost(expected.origin.distance_to(body.ranger_pose.carried_item.position), 0.0, 0.001, clip)
	body.free()


func test_male_fighter_near_triangle_budget() -> void:
	var body := _built("fighter_male")
	var triangles := 0
	for part in body._surfaces:
		var mesh := part.mesh as ArrayMesh
		for surface in mesh.get_surface_count():
			triangles += int(mesh.surface_get_array_index_len(surface) / 3.0)
	assert_true(triangles > 0 and triangles <= 150000, "male Fighter near mesh %d" % triangles)
	body.free()
