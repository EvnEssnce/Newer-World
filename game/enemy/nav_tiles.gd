class_name NavTiles
extends RefCounted
## The grid of square tiles the enemies' navigation mesh is baked in
## (EnemyNavigation): one mesh per tile, so a wall going up or down rebakes
## only the tiles it touches. Pure: plain XZ rectangles (Rect2: x = world X,
## y = world Z), no scene, unit tested in tests/test_nav_tiles.gd.
##
## The grid covers `bounds` (the map's geometry), starts on a whole cell of the
## navigation map and every tile is a whole number of cells, so neighbouring
## tiles' edges meet exactly and Godot joins them.

## The grid's corner (min X, min Z), on a whole cell.
var origin := Vector2.ZERO
## A tile's side (meters), a whole number of cells.
var tile_size := 1.0
## Tiles along X and along Z (at least 1 each).
var columns := 1
var rows := 1


## A grid over `bounds` with tiles of `size` m rounded to whole `cell`s (at
## least one cell); `size` <= 0 = one tile over everything.
static func make(bounds: Rect2, size: float, cell: float) -> NavTiles:
	var tiles := NavTiles.new()
	cell = maxf(cell, 0.001)
	tiles.origin = Vector2(floorf(bounds.position.x / cell) * cell,
			floorf(bounds.position.y / cell) * cell)
	var far := bounds.end
	var span := far - tiles.origin
	if size <= 0.0:
		size = maxf(span.x, span.y)
	tiles.tile_size = maxf(1.0, ceilf(size / cell - 0.001)) * cell
	tiles.columns = maxi(1, ceili(span.x / tiles.tile_size - 0.0001))
	tiles.rows = maxi(1, ceili(span.y / tiles.tile_size - 0.0001))
	return tiles


func count() -> int:
	return columns * rows


## Tile `tile` (column, row) as an XZ rectangle.
func rect(tile: Vector2i) -> Rect2:
	return Rect2(origin + Vector2(tile) * tile_size, Vector2(tile_size, tile_size))


## The area a tile is baked from: its rectangle grown by `border` on every side
## (Recast's border: the tile's mesh then reaches its edges, not agent_radius short).
func baking_rect(tile: Vector2i, border: float) -> Rect2:
	return rect(tile).grow(border)


## Every tile whose rectangle overlaps `area` grown by `margin` (touching edges
## count), row by row. None when it's off the grid.
func touching(area: Rect2, margin := 0.0) -> Array[Vector2i]:
	var grown := area.grow(margin)
	var first := ((grown.position - origin) / tile_size).floor()
	var last := ((grown.end - origin) / tile_size).floor()
	var result: Array[Vector2i] = []
	for row in range(maxi(0, int(first.y)), mini(rows - 1, int(last.y)) + 1):
		for column in range(maxi(0, int(first.x)), mini(columns - 1, int(last.x)) + 1):
			result.append(Vector2i(column, row))
	return result


## A tile's index in a flat array (row by row).
func index_of(tile: Vector2i) -> int:
	return tile.y * columns + tile.x


## The tile at flat index `index` (index_of's inverse).
func tile_of(index: int) -> Vector2i:
	return Vector2i(index % columns, floori(float(index) / columns))


## The XZ rectangle around a set of points (a wall's outline).
static func outline_rect(points: PackedVector3Array) -> Rect2:
	if points.is_empty():
		return Rect2()
	var area := Rect2(Vector2(points[0].x, points[0].z), Vector2.ZERO)
	for point in points:
		area = area.expand(Vector2(point.x, point.z))
	return area
