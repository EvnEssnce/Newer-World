extends TestCase

const Pose = preload("res://assets/characters/ranger_v19/ranger_pose.gd")


func test_release_uses_simulation_ticks() -> void:
	assert_true(Pose.action_time(5, 6, 24, true) > 0.462, "light cast summons before launch")
	for launch in [6, 11, 35]:
		for cast in [false, true]:
			var split := 0.54 if cast else 0.252
			assert_almost(Pose.action_time(launch, launch, 60, cast), split, 0.00001)
			assert_true(Pose.action_time(launch - 0.1, launch, 60, cast) < split)
			assert_almost(Pose.action_time(60, launch, 60, cast), 1.0, 0.00001)


func test_fitted_assets_swaps_and_release() -> void:
	var shot := AttackParams.new()
	shot.projectile = "arrow"
	shot.projectile_tick = 20
	shot.windup_ticks = 20
	shot.active_ticks = 2
	shot.recovery_ticks = 38
	for key in ["ranger_female", "ranger_male"]:
		var body := CharacterModel.new()
		body.body = key
		body._ready()
		body.set_materials(StandardMaterial3D.new(), StandardMaterial3D.new())
		assert_true(body.has_wings() and body.shows_own_materials())
		var pose: Pose = body.ranger_pose
		var rig := body.skeleton
		assert_eq(rig.get_bone_name(14), &"mixamorig_LeftArm")
		assert_eq(rig.get_bone_name(37), &"mixamorig_RightArm")
		var pick := PlayerAnimation.new()
		for family in 3:
			for item in Pose.ITEMS[family]:
				pose.equipped = [item]
				for tick in [0, 18, 20, 32, 44, 59]:
					pose.prepare(Pose.TYPES[family], shot, tick)
					body.show_pick(pick, 0.0)
					assert_true(pose.slots[item].visible, item)
					for other in pose.slots:
						if other != item:
							assert_false(pose.slots[other].visible)
					if family == 2:
						assert_true(pose.slots[item].skin != null)
						if tick in [18, 20]:
							assert_eq(pose.plume.visible, tick == 18)
					elif tick in [18, 20]:
						assert_eq(pose.slots[item].get_node("Shaft").visible, tick == 18)
					for bone in [14, 15, 16, 37, 38, 39]:
						assert_true(rig.get_bone_global_pose(bone).is_finite())
		pick.clip = PlayerAnimation.RUN
		pose.prepare("longbow", shot, 17.0)
		body.show_pick(pick, 0.0)
		assert_true(pose.carried_item.transform.is_finite())
		assert_true(rig.get_bone_pose(1).is_equal_approx(pose.saved[1]), "stride keeps the animated hips")
		pick.clip = PlayerAnimation.BLOCK
		pose.prepare("crossbow", null, -1.0)
		body.show_pick(pick, 0.0)
		assert_true(pose.carried_item.visible and pose.saved.is_empty())
		pick.gathering = true
		body.show_pick(pick, 0.0)
		for item in pose.slots:
			assert_false(pose.slots[item].visible)
		body.free()


func test_firebolt_flight_uses_feather() -> void:
	var params := ProjectileParams.new()
	params.id = "firebolt"
	params.glow = 0.0  # No viewport in this orientation test.
	params.length = 0.53
	var visual := ProjectileVisual.new()
	visual.setup(params)
	visual.show_at(Vector3.ZERO, Vector3.RIGHT)
	assert_true(visual._body.mesh.get_surface_count() > 0)
	assert_almost((visual.basis * visual._body.basis.z).dot(Vector3.RIGHT), 1.0, 0.001)
	visual.free()


func test_roll_keeps_each_weapon_and_eases_out_over_roll_blend() -> void:
	for key in ["ranger_male", "ranger_female"]:
		var body := CharacterModel.new()
		body.body = key
		body._ready()
		var pose: Pose = body.ranger_pose
		var pick := PlayerAnimation.new()
		var timing := PlayerAnimation.tuned()
		for family in 3:
			pose.prepare(Pose.TYPES[family], null, -1.0)
			pick.clip = PlayerAnimation.IDLE
			body.show_pick(pick, 0.0)
			var item: Node3D = pose.slots[Pose.ITEMS[family][0]]
			var hand := 16 if family == 0 else 39
			var rig := body.skeleton
			var grip := rig.get_bone_global_pose(hand).affine_inverse() * item.transform
			pick.clip = PlayerAnimation.ROLL
			body.show_pick(pick, 0.0)
			assert_true(item.visible)
			assert_eq(pose.weights, Vector2.ZERO)
			if family < 2:
				assert_true(item.transform.is_equal_approx(rig.get_bone_global_pose(hand) * grip))
			pose.restore()
			pick.clip = PlayerAnimation.IDLE
			pose.apply_pose(pick, timing, true, 0.0, 0.05, 0.2)
			assert_true(pose.weights.x > 0.0 and pose.weights.x < 0.5)
			pose.restore()
			pose.apply_pose(pick, timing, true, 0.0, 0.05, 0.08)
			assert_eq(pose.weights, Vector2(0.5, 0.5))
			pose.restore()
			pose.apply_pose(pick, timing, true, 0.0, 0.11, 0.08)
			assert_eq(pose.weights, Vector2.ONE)
			for clip in [PlayerAnimation.RUN, PlayerAnimation.BLOCK, PlayerAnimation.STAGGER]:
				pose.restore()
				pick.clip = clip
				pose.apply_pose(pick, timing, true, 0.0, 0.05, 0.1)
				assert_eq(pose.weights.y, 0.5)
				assert_eq(pose.weights.x, 1.0 if clip == PlayerAnimation.RUN else 0.5)
				assert_false(rig.get_bone_pose(1).is_equal_approx(pose.saved[1]))
				pose.restore()
				pick.clip = PlayerAnimation.IDLE
				pose.apply_pose(pick, timing, true, 0.0, 0.1, 0.1)
		body.free()


func test_ranger_skin_map_budget() -> void:
	for sex in ["Male", "Female"]:
		for channel in ["Normal", "ORM"]:
			var texture: Texture2D = load(Pose.ROOT + sex + "/Maps/Complexion" + channel + ".png")
			assert_true(texture.get_width() <= 2048 and texture.get_height() <= 2048)
