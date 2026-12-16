extends TestCase
## NavHeight: the walkable area's surface straight above or below a point.


func _square(y0: float, y1: float) -> Array:
	# A 2 x 2 m quad from (0, 0) to (2, 2), sloping from y0 at x = 0 to y1 at x = 2.
	var vertices := PackedVector3Array([Vector3(0, y0, 0), Vector3(2, y1, 0),
			Vector3(2, y1, 2), Vector3(0, y0, 2)])
	var polygons: Array[PackedInt32Array] = [PackedInt32Array([0, 1, 2, 3])]
	return [vertices, polygons]


func test_height_inside_a_sloped_polygon_is_interpolated() -> void:
	var s := _square(0.0, 2.0)
	assert_almost(NavHeight.height_at(s[0], s[1], 1.0, 1.5, 0.0, 5.0), 1.0, 0.0001)
	assert_almost(NavHeight.height_at(s[0], s[1], 0.5, 0.2, 3.0, 5.0), 0.5, 0.0001)


func test_points_on_edges_and_corners_count() -> void:
	var s := _square(1.0, 1.0)
	assert_almost(NavHeight.height_at(s[0], s[1], 0.0, 0.0, 1.0, 5.0), 1.0, 0.0001)
	assert_almost(NavHeight.height_at(s[0], s[1], 2.0, 1.0, 1.0, 5.0), 1.0, 0.0001)
	# The fan's inner diagonal.
	assert_almost(NavHeight.height_at(s[0], s[1], 1.0, 1.0, 1.0, 5.0), 1.0, 0.0001)


func test_outside_or_too_far_vertically_is_nan() -> void:
	var s := _square(0.0, 0.0)
	assert_true(is_nan(NavHeight.height_at(s[0], s[1], 2.5, 1.0, 0.0, 5.0)))
	assert_true(is_nan(NavHeight.height_at(s[0], s[1], 1.0, -0.1, 0.0, 5.0)))
	assert_true(is_nan(NavHeight.height_at(s[0], s[1], 1.0, 1.0, 6.0, 5.0)))


func test_the_surface_nearest_the_point_wins() -> void:
	# Ground at y 0 and a crate top at y 2 over the same spot.
	var vertices := PackedVector3Array([Vector3(0, 0, 0), Vector3(4, 0, 0), Vector3(0, 0, 4),
			Vector3(0, 2, 0), Vector3(4, 2, 0), Vector3(0, 2, 4)])
	var polygons: Array[PackedInt32Array] = [PackedInt32Array([0, 1, 2]), PackedInt32Array([3, 4, 5])]
	assert_almost(NavHeight.height_at(vertices, polygons, 1.0, 1.0, 0.3, 5.0), 0.0, 0.0001)
	assert_almost(NavHeight.height_at(vertices, polygons, 1.0, 1.0, 1.8, 5.0), 2.0, 0.0001)


func test_a_vertical_triangle_has_no_height() -> void:
	assert_true(is_nan(NavHeight.triangle_height(Vector3(0, 0, 0), Vector3(1, 0, 0),
			Vector3(1, 1, 0), 0.5, 0.0)))
	assert_almost(NavHeight.triangle_height(Vector3(0, 1, 0), Vector3(1, 1, 0),
			Vector3(0, 1, 1), 0.2, 0.2), 1.0, 0.0001)
