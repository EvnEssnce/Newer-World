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
