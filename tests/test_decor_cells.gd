extends TestCase


func test_cells_follow_whole_multiples_of_the_size() -> void:
	assert_eq(DecorCells.cell_of(0.0, 0.0, 64.0), Vector2i(0, 0))
	assert_eq(DecorCells.cell_of(63.9, 10.0, 64.0), Vector2i(0, 0))
	assert_eq(DecorCells.cell_of(64.0, 10.0, 64.0), Vector2i(1, 0))
	assert_eq(DecorCells.cell_of(-0.1, -64.0, 64.0), Vector2i(-1, -1))
	assert_eq(DecorCells.cell_of(-0.1, -64.1, 64.0), Vector2i(-1, -2))


func test_a_cell_centre_is_inside_its_cell() -> void:
	for cell: Vector2i in [Vector2i(0, 0), Vector2i(-3, 5), Vector2i(7, -9)]:
		var c := DecorCells.center(cell, 64.0)
		assert_eq(DecorCells.cell_of(c.x, c.z, 64.0), cell)


func test_every_instance_lands_in_exactly_one_cell() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var points: Array = []
	for i in 500:
		points.append(Vector4(rng.randf_range(-400, 400), rng.randf_range(0, 40),
				rng.randf_range(-600, 200), rng.randf_range(0.5, 1.5)))
	points.append(Vector4(64.0, 1.0, -128.0, 1.0))  # on an edge
	var groups := DecorCells.group(points, 64.0)
	var count := 0
	var seen := {}
	for cell: Vector2i in groups:
		for p: Vector4 in groups[cell]:
			count += 1
			assert_eq(DecorCells.cell_of(p.x, p.z, 64.0), cell)
			seen[p] = true
	assert_eq(count, points.size())
	assert_eq(seen.size(), points.size())


func test_no_size_is_one_group() -> void:
	var points: Array = [Vector4(1, 0, 2, 1), Vector4(300, 0, -500, 1)]
	var groups := DecorCells.group(points, 0.0)
	assert_eq(groups.size(), 1)
	assert_eq((groups[Vector2i.ZERO] as Array).size(), 2)
