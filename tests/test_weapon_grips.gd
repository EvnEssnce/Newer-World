extends TestCase
## CharacterModel.grip: how each kind of carried weapon sits in a hand. Hand
## frame: +Y along the fingers, +Z out of the palm, +X toward the right hand's
## thumb (the left hand's little finger). A weapon points along its -Z with its
## top along +Y.

const KINDS := [CharacterModel.Grip.HILT, CharacterModel.Grip.FIST, CharacterModel.Grip.BOW,
		CharacterModel.Grip.SHIELD]


func test_every_grip_is_a_plain_rotation() -> void:
	for kind in KINDS:
		for right in [true, false]:
			var b := CharacterModel.grip(kind, right).basis
			assert_almost(b.determinant(), 1.0, 0.0001, "no mirroring: %s %s" % [kind, right])
			assert_true(b.is_equal_approx(b.orthonormalized()), "no scale or skew")


func test_a_hilt_points_out_of_the_thumb_side() -> void:
	var right := CharacterModel.grip(CharacterModel.Grip.HILT, true).basis
	assert_true((-right.z).is_equal_approx(Vector3.RIGHT), "right thumb is +X")
	assert_true(right.y.is_equal_approx(Vector3.UP), "top toward the knuckles")
	var left := CharacterModel.grip(CharacterModel.Grip.HILT, false).basis
	assert_true((-left.z).is_equal_approx(Vector3.LEFT), "left thumb is -X")


func test_fist_weapons_point_past_the_knuckles() -> void:
	for right in [true, false]:
		var b := CharacterModel.grip(CharacterModel.Grip.FIST, right).basis
		assert_true((-b.z).is_equal_approx(Vector3.UP))
		assert_true(b.y.is_equal_approx(Vector3.FORWARD), "top on the back of the hand")


func test_a_bow_stands_through_the_fist() -> void:
	var b := CharacterModel.grip(CharacterModel.Grip.BOW, false).basis
	assert_true(b.y.is_equal_approx(Vector3.LEFT), "upper limb toward the left thumb")
	assert_true((-b.z).is_equal_approx(Vector3.UP), "facing the knuckles' way")


func test_a_two_handed_weapon_points_at_the_left_hand() -> void:
	var grip := CharacterModel.grip(CharacterModel.Grip.HILT, true)
	var left := grip.origin + Vector3(0.1, 0.4, 0.2)
	var aimed := CharacterModel.two_hand_aim(grip, left)
	assert_true((-aimed.basis.z).is_equal_approx((left - grip.origin).normalized()))
	assert_true(aimed.origin.is_equal_approx(grip.origin), "still held at the grip")
	assert_almost(aimed.basis.determinant(), 1.0, 0.0001)
	assert_true(aimed.basis.y.dot(grip.basis.y) > 0.0, "its top stays on the same side")
	assert_true(CharacterModel.two_hand_aim(grip, grip.origin).is_equal_approx(grip),
			"hands together: the grip as is")


func test_a_shield_faces_out_from_the_back_of_the_hand() -> void:
	var t := CharacterModel.grip(CharacterModel.Grip.SHIELD, false)
	assert_true(t.basis.z.is_equal_approx(Vector3.FORWARD), "face away from the palm")
	assert_true(t.basis.y.is_equal_approx(Vector3.LEFT), "top toward the left thumb")
	assert_true(t.origin.z < 0.0, "out from the back of the hand")
