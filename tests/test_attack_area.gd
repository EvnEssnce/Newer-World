extends TestCase
## The ground area drawn under the local player's own attacks
## (AttackAreaVisual): its shape is the hitbox MeleeHitbox tests, and when it
## fills, lights up and fades. Hand-built attacks.


func _box() -> AttackParams:
	var a := AttackParams.new()
	a.windup_ticks = 10
	a.active_ticks = 6
	a.recovery_ticks = 20
	a.hitbox_range = 2.0
	a.hitbox_width = 1.4
	a.hitbox_height = 2.0
	return a


func _radial(arc: float) -> AttackParams:
	var a := _box()
	a.shape = AttackParams.SHAPE_RADIAL
	a.hitbox_range = 3.0
	a.hitbox_arc = arc
	return a


## Every outline point, just inside and just outside, against the real hit test.
func _assert_matches_hitbox(a: AttackParams, what: String) -> void:
	var edge := AttackAreaVisual.outline(a)
	for i in edge.size():
		var p := edge[i]
		if p.length() < 0.8:
			continue
		for yaw: float in [0.0, 1.1]:
			var ahead := Vector3(-sin(yaw), 0.0, -cos(yaw))
			var right := Vector3(cos(yaw), 0.0, -sin(yaw))
			var inside := p * 0.98
			var at := right * inside.x + ahead * inside.y
			assert_true(MeleeHitbox.touches(Vector3.ZERO, yaw, a, PackedVector3Array(), at, 0.05, 1.8),
					"%s: inside point %d is hit" % [what, i])
	var past := Vector3(0.0, 0.0, -(a.hitbox_range + 0.2))
	assert_false(MeleeHitbox.touches(Vector3.ZERO, 0.0, a, PackedVector3Array(), past, 0.05, 1.8),
			what + ": past the edge isn't")


func test_the_shape_is_the_hitbox() -> void:
	_assert_matches_hitbox(_box(), "box")
	_assert_matches_hitbox(_radial(0.0), "circle")
	_assert_matches_hitbox(_radial(deg_to_rad(110.0)), "cone")


func test_box_reaches_ahead_and_to_both_sides() -> void:
	var edge := AttackAreaVisual.outline(_box())
	assert_true(edge.has(Vector2(-0.7, 2.0)) and edge.has(Vector2(0.7, 2.0)), "far corners")
	for p in edge:
		assert_true(p.y >= 0.0, "nothing behind")


func test_only_attacks_with_an_area_draw() -> void:
	assert_true(AttackAreaVisual.draws(_box()))
	var shot := _box()
	shot.shape = AttackParams.SHAPE_NONE
	assert_false(AttackAreaVisual.draws(shot), "a throw has none")
	var beam := _box()
	beam.aimed_beam = true
	assert_false(AttackAreaVisual.draws(beam), "a beam is drawn along its line")


func test_fills_lights_up_and_fades() -> void:
	var a := _box()
	assert_eq(AttackAreaVisual.strengths(a, 5.0, 10.0), Vector3(0.5, 0.0, 1.0), "half wound up")
	assert_eq(AttackAreaVisual.strengths(a, 10.0, 10.0), Vector3(1.0, 1.0, 1.0), "live")
	assert_eq(AttackAreaVisual.strengths(a, 21.0, 10.0), Vector3(1.0, 0.5, 0.5), "fading")
	assert_eq(AttackAreaVisual.strengths(a, 26.0, 10.0), Vector3.ZERO, "gone")
	a.windows = 3
	a.window_interval_ticks = 12
	assert_almost(AttackAreaVisual.strengths(a, 18.0, 10.0).y, 0.0, 0.001, "dim between two hits")
	assert_almost(AttackAreaVisual.strengths(a, 23.0, 10.0).y, 1.0, 0.001, "live again")
