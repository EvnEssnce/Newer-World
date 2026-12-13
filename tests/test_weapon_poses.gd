extends TestCase
## The code corrections over the clips' weapon poses (2026-12-13, drawing
## only): a held weapon pointed along a direction (the Riposte stab's blade,
## Javelin Cast's point; CharacterModel.point_toward), the spear's shaft slid
## through the hands (slide_along), and the spear guard's upright chest
## (upright_turn) and arms reaching for a level shaft (two_bone_elbow).
## Pure, fixed values.


func test_point_toward_points_the_weapon_along_the_direction() -> void:
	var held := CharacterModel.grip(CharacterModel.Grip.HILT, true)
	var ahead := Vector3(0.3, -0.2, 0.9).normalized()
	var pointed := CharacterModel.point_toward(held, ahead, 1.0)
	assert_true((-pointed.basis.z).is_equal_approx(ahead), "the point leads along it")
	assert_true(pointed.origin.is_equal_approx(held.origin), "still held where it was")
	assert_almost(pointed.basis.determinant(), 1.0, 0.0001, "a plain rotation")
	assert_true(pointed.basis.y.dot(held.basis.y) > 0.5, "its top kept near the grip's")


func test_point_toward_blends_by_weight() -> void:
	var held := CharacterModel.grip(CharacterModel.Grip.HILT, true)
	var ahead := Vector3.UP
	assert_true(CharacterModel.point_toward(held, ahead, 0.0).is_equal_approx(held), "weight 0")
	var half := CharacterModel.point_toward(held, ahead, 0.5)
	var angle_from := (-held.basis.z).angle_to(-half.basis.z)
	var angle_to := (-half.basis.z).angle_to(ahead)
	assert_almost(angle_from, angle_to, 0.01, "halfway there")
	assert_true(CharacterModel.point_toward(held, Vector3.ZERO, 1.0).is_equal_approx(held),
			"no direction: unchanged")


func test_slide_along_moves_the_weapon_toward_its_butt() -> void:
	var held := Transform3D(Basis(Vector3.UP, 0.7), Vector3(0.1, 0.2, 0.3))
	var slid := CharacterModel.slide_along(held, 0.35)
	assert_true(slid.basis.is_equal_approx(held.basis), "same direction")
	assert_true((slid.origin - held.origin).is_equal_approx(held.basis.z * 0.35),
			"0.35 m along +Z, the way the butt points")


func test_upright_turn_stands_a_leaning_chest_up_and_faces_it_ahead() -> void:
	# A chest leaning back 30 degrees and turned 40 degrees side-on.
	var leaning := Basis(Vector3.UP, deg_to_rad(40.0)) * Basis(Vector3.RIGHT, deg_to_rad(-30.0))
	var turn := CharacterModel.upright_turn(leaning, Vector3.UP, Vector3.BACK, Vector3.UP,
			Vector3.BACK)
	var fixed := turn * leaning
	assert_true((fixed * Vector3.UP).is_equal_approx(Vector3.UP), "upright")
	assert_true((fixed * Vector3.BACK).is_equal_approx(Vector3.BACK), "square to the facing")
	assert_almost(turn.determinant(), 1.0, 0.0001, "a plain rotation")


func test_upright_turn_keeps_a_lean_asked_for() -> void:
	var lean := deg_to_rad(4.0)
	var up := Vector3(0.0, cos(lean), sin(lean))
	var forward := Vector3(0.0, -sin(lean), cos(lean))
	var turn := CharacterModel.upright_turn(Basis.IDENTITY, Vector3.UP, Vector3.BACK, up, forward)
	assert_true((turn * Vector3.UP).is_equal_approx(up), "leans 4 degrees forward")


func test_upright_turn_reads_the_bones_own_axes() -> void:
	# A bone whose "up" is its local +Z and "forward" its local -Y.
	var current := Basis(Vector3.RIGHT, deg_to_rad(20.0))
	var turn := CharacterModel.upright_turn(current, Vector3.BACK, Vector3.DOWN, Vector3.UP,
			Vector3.BACK)
	var fixed := turn * current
	assert_true((fixed * Vector3.BACK).is_equal_approx(Vector3.UP))
	assert_true((fixed * Vector3.DOWN).is_equal_approx(Vector3.BACK))


func test_two_bone_elbow_reaches_the_target() -> void:
	var shoulder := Vector3(0.2, 1.4, 0.0)
	var target := Vector3(0.3, 1.2, -0.35)
	var elbow := CharacterModel.two_bone_elbow(shoulder, target, 0.28, 0.27, Vector3(1, -1, 0.5))
	assert_almost(elbow.distance_to(shoulder), 0.28, 0.0001, "the upper arm keeps its length")
	assert_almost(elbow.distance_to(target), 0.27, 0.0001, "the forearm reaches the target")
	var mid := (shoulder + target) * 0.5
	assert_true((elbow - mid).dot(Vector3(1, -1, 0.5)) > 0.0, "bent toward the pole")


func test_two_bone_elbow_reaches_straight_for_a_target_too_far() -> void:
	var shoulder := Vector3.ZERO
	var target := Vector3(0.0, 0.0, -2.0)
	var elbow := CharacterModel.two_bone_elbow(shoulder, target, 0.3, 0.3, Vector3.DOWN)
	assert_true(elbow.is_equal_approx(Vector3(0.0, 0.0, -0.3)) or
			elbow.distance_to(Vector3(0.0, 0.0, -0.3)) < 0.01, "a straight arm toward it")


func test_the_spear_guard_and_throw_are_tuned() -> void:
	var t := PlayerAnimation.tuned()
	assert_true(t.spear_guard_hands.x > 0.3, "the hands apart on the shaft")
	assert_true(t.spear_guard_hands.y > 0.9 and t.spear_guard_hands.y < 1.6,
			"the shaft across the chest")
	assert_true(t.spear_guard_hands.z > 0.0, "held out ahead of the body")
	assert_true(absf(t.spear_guard_lean) < 20.0, "upright")
	assert_true(t.throw_spear_pitch >= 0.0 and t.throw_spear_pitch < 45.0,
			"the javelin points ahead, a little up")
	assert_true(PlayerAnimation.BLOCK_SPEAR in PlayerAnimation.TWO_HANDED,
			"the spear points from the right hand through the left in the guard")
