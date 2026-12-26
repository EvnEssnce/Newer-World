extends TestCase
## The ground drawn in cells (GroundCells): the same triangles, each once.


func _grid(cells: int, step: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for z in range(-cells, cells):
		for x in range(-cells, cells):
			var a := Vector3(x * step, x + z, z * step)
			var b := a + Vector3(step, 1, 0)
			var c := a + Vector3(0, 1, step)
			var d := a + Vector3(step, 2, step)
			out.append_array(PackedVector3Array([a, b, c, b, d, c]))
	return out


func test_every_triangle_is_in_exactly_one_cell() -> void:
	var faces := _grid(8, 4.0)
	var cells := GroundCells.split(faces, 16.0)
	assert_eq(cells.size(), 16, "64 m of ground in 16 m cells")
	var seen := {}
	for cell: Vector2i in cells:
		var part: PackedVector3Array = cells[cell]
		assert_eq(part.size() % 3, 0)
		for i in range(0, part.size(), 3):
			var key := [part[i], part[i + 1], part[i + 2]]
			assert_false(seen.has(key), "drawn once")
			seen[key] = true
			var middle := (part[i] + part[i + 1] + part[i + 2]) / 3.0
			assert_eq(DecorCells.cell_of(middle.x, middle.z, 16.0), cell)
	assert_eq(seen.size(), faces.size() / 3)
	for i in range(0, faces.size(), 3):
		assert_true(seen.has([faces[i], faces[i + 1], faces[i + 2]]), "none lost, corners in order")


func test_no_cells_keeps_the_ground_whole() -> void:
	var faces := _grid(2, 4.0)
	var cells := GroundCells.split(faces, 0.0)
	assert_eq(cells.size(), 1)
	assert_eq(cells[Vector2i.ZERO], faces)
