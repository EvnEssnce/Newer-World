extends TestCase
## The Juggernaut's two-handed holds: when the left hand takes the handle
## (PlayerAnimation.holds_with_both_hands), which carry pose the right hand
## takes (two_hand_carry), and where on the handle the left fist goes
## (CharacterModel.handle_point, fist_facing). Client drawing only.


func _anim(clip: String, seek := false, swing := false) -> PlayerAnimation:
	var a := PlayerAnimation.new()
	a.clip = clip
	a.seek = seek
	a.swing = swing
	return a


func test_the_left_hand_lets_go_where_it_needs_to_be_free() -> void:
	assert_true(_anim(PlayerAnimation.IDLE).holds_with_both_hands())
	assert_true(_anim(PlayerAnimation.HEAVY, true, true).holds_with_both_hands(), "swings")
	assert_true(_anim(PlayerAnimation.JUMP, true).holds_with_both_hands(), "jumps")
	for clip in [PlayerAnimation.ROLL, PlayerAnimation.STAGGER, PlayerAnimation.DEATH]:
		assert_false(_anim(clip, true).holds_with_both_hands(), clip)
	var gather := _anim(PlayerAnimation.GATHER_MINE, true)
	gather.gathering = true
	assert_false(gather.holds_with_both_hands(), "gathering: the tool's hands")
	var kneel := _anim(PlayerAnimation.IDLE, true)
	kneel.gathering = true
	kneel.standing_up = true
	assert_false(kneel.holds_with_both_hands(), "standing up from the recall kneel")


func test_the_carry_pose_only_where_no_swing_moves_the_arms() -> void:
	assert_eq(_anim(PlayerAnimation.IDLE).two_hand_carry(), "ready")
	assert_eq(_anim(PlayerAnimation.WALK).two_hand_carry(), "ready")
	assert_eq(_anim(PlayerAnimation.JUMP, true).two_hand_carry(), "ready", "a jump isn't a swing")
	assert_eq(_anim(PlayerAnimation.BLOCK, true).two_hand_carry(), "guard")
	var walking_guard := _anim(PlayerAnimation.WALK)
	walking_guard.upper = PlayerAnimation.BLOCK
	assert_eq(walking_guard.two_hand_carry(), "guard", "the guard over walking legs")
	assert_eq(_anim(PlayerAnimation.HEAVY, true, true).two_hand_carry(), "", "the clip swings")
	var on_the_move := _anim(PlayerAnimation.WALK)
	on_the_move.upper = PlayerAnimation.LIGHT
	on_the_move.upper_seek = true
	assert_eq(on_the_move.two_hand_carry(), "", "a swing on the upper body")


func test_the_left_fist_goes_down_the_handle_from_the_right() -> void:
	# A right hand at (1, 2, 3), turned a quarter about Y; the grip a little
	# off its origin, the weapon's head out of the thumb side (-Z of the grip
	# turned by a quarter about Y = the hand's +X).
	var hand := Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(1, 2, 3))
	var grip := Transform3D(Basis(Vector3.UP, -PI / 2.0), Vector3(0, 0.1, 0))
	var held := CharacterModel.handle_point(hand, grip, 0.4)
	var head: Vector3 = held[1]
	assert_almost(head.length(), 1.0, 0.0001, "a unit direction")
	assert_almost(head.distance_to(hand.basis * Vector3.RIGHT), 0.0, 0.0001,
			"along the weapon, toward its head")
	var grip_at := hand * grip.origin
	assert_almost((held[0] as Vector3).distance_to(grip_at - head * 0.4), 0.0, 0.0001,
			"0.4 m nearer the butt than the right fist")


func test_the_blade_faces_the_edge_wanted() -> void:
	var head := Vector3(0.0, 1.0, 0.0)
	var fist := CharacterModel.fist_facing(head, Vector3(0.3, 0.5, 1.0), Basis())
	assert_almost(fist.x.distance_to(head), 0.0, 0.0001, "the thumb along the handle")
	assert_almost(fist.y.distance_to(Vector3(0.3, 0.0, 1.0).normalized()), 0.0, 0.0001,
			"the fingers (the weapon's top) toward the edge, square to the handle")
	assert_almost(fist.determinant(), 1.0, 0.0001, "a rotation")
	var fallback := Basis(Vector3.UP, 0.3)
	assert_eq(CharacterModel.fist_facing(head, Vector3(0.0, 2.0, 0.0), fallback), fallback,
			"an edge along the handle keeps the fist as it was")
