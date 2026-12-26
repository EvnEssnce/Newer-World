class_name GroundCells
## Splits the ground's triangles into square cells on the XZ plane, each
## drawn as a mesh of its own (Terrain; the size is data/graphics.cfg
## [ground] cell_size). Pure, unit tested (tests/test_ground_cells.gd).


## `faces` (a triangle list: three points each) by cell: cell → its
## triangles, unchanged and in their order. A triangle belongs to the one cell
## its middle is in. `size` <= 0: all of them under Vector2i.ZERO.
static func split(faces: PackedVector3Array, size: float) -> Dictionary:
	if size <= 0.0:
		return {Vector2i.ZERO: faces}
	# The triangles' first points per cell, then each cell's own list (packed
	# arrays are copied when they change inside a Dictionary).
	var firsts := {}
	for i in range(0, faces.size(), 3):
		var middle := (faces[i] + faces[i + 1] + faces[i + 2]) / 3.0
		var cell := DecorCells.cell_of(middle.x, middle.z, size)
		var list: Variant = firsts.get(cell)
		if list == null:
			list = []
			firsts[cell] = list
		(list as Array).append(i)
	var out := {}
	for cell: Vector2i in firsts:
		var starts: Array = firsts[cell]
		var part := PackedVector3Array()
		part.resize(starts.size() * 3)
		for k in starts.size():
			var from: int = starts[k]
			for j in 3:
				part[k * 3 + j] = faces[from + j]
		out[cell] = part
	return out
