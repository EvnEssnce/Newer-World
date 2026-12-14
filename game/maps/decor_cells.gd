class_name DecorCells
## Splits decor instances (Vector4: x, ground y, z, scale) into square cells
## on the XZ plane so each cell can be culled by distance (MapDecor; the
## sizes are data/graphics.cfg [decor]). Pure, unit tested
## (tests/test_decor_cells.gd): every instance lands in exactly one cell.


## The cell a point at (x, z) is in, for cells `size` m wide (edges at whole
## multiples of `size`: a point on an edge belongs to the cell above it).
static func cell_of(x: float, z: float, size: float) -> Vector2i:
	return Vector2i(floori(x / size), floori(z / size))


## The centre of cell `cell` (y 0).
static func center(cell: Vector2i, size: float) -> Vector3:
	return Vector3((cell.x + 0.5) * size, 0.0, (cell.y + 0.5) * size)


## `points` grouped by cell: cell → Array of the points in it, in their
## order. `size` <= 0: one group, all of them, under Vector2i.ZERO.
static func group(points: Array, size: float) -> Dictionary:
	var out := {}
	for p: Vector4 in points:
		var cell := Vector2i.ZERO if size <= 0.0 else cell_of(p.x, p.z, size)
		if not out.has(cell):
			out[cell] = []
		(out[cell] as Array).append(p)
	return out
