extends TestCase
## DropSpot: candidate points around a body and choosing the first free one.


func test_first_ring_then_half_ring() -> void:
	var points := DropSpot.candidates(Vector3(10, 2, -4), 0.0, 1.0, 4)
	assert_eq(points.size(), 8)
	assert_true(points[0].is_equal_approx(Vector3(11, 2, -4)), "first at the start angle")
	assert_true(points[1].is_equal_approx(Vector3(10, 2, -3)), "a quarter turn on")
	for i in 4:
		assert_almost(Vector2(points[i].x - 10, points[i].z + 4).length(), 1.0)
		assert_almost(Vector2(points[i + 4].x - 10, points[i + 4].z + 4).length(), 0.5)
		assert_almost(points[i].y, 2.0)


func test_at_least_one_direction() -> void:
	assert_eq(DropSpot.candidates(Vector3.ZERO, 1.0, 1.0, 0).size(), 2)


func test_first_free_wins() -> void:
	var points := DropSpot.candidates(Vector3.ZERO, 0.0, 1.0, 4)
	# A crate on +X: the first point is inside it.
	var crate := func(p: Vector3) -> bool: return p.x > 0.4
	assert_eq(DropSpot.choose(points, crate), 1)
	assert_eq(DropSpot.choose(points, func(_p: Vector3) -> bool: return false), 0)


func test_all_blocked_falls_back() -> void:
	var points := DropSpot.candidates(Vector3.ZERO, 0.0, 1.0, 4)
	assert_eq(DropSpot.choose(points, func(_p: Vector3) -> bool: return true), -1)


func test_half_ring_when_the_outer_ring_is_blocked() -> void:
	var points := DropSpot.candidates(Vector3.ZERO, 0.3, 1.0, 6)
	var walls := func(p: Vector3) -> bool: return Vector2(p.x, p.z).length() > 0.75
	var index := DropSpot.choose(points, walls)
	assert_eq(index, 6, "first point of the inner ring")
