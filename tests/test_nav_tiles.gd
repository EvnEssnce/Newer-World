extends TestCase
## NavTiles: the enemies' navmesh tile grid (which tiles a wall touches).

const CELL := 0.25


func test_grid_starts_on_a_cell_and_covers_the_bounds() -> void:
	var tiles := NavTiles.make(Rect2(-10.1, -5.3, 50.2, 20.0), 16.0, CELL)
	assert_true(tiles.origin.is_equal_approx(Vector2(-10.25, -5.5)), "origin %s" % tiles.origin)
	assert_almost(tiles.tile_size, 16.0)
	assert_eq(tiles.columns, 4, "50.25 m wide in 16 m tiles")
	assert_eq(tiles.rows, 2, "20.2 m deep")
	assert_eq(tiles.count(), 8)


func test_tile_size_is_whole_cells() -> void:
	var tiles := NavTiles.make(Rect2(0, 0, 100, 100), 10.1, CELL)
	assert_almost(tiles.tile_size, 10.25)
	assert_eq(tiles.columns, 10)


func test_zero_size_is_one_tile() -> void:
	var tiles := NavTiles.make(Rect2(-200, -210, 400, 420), 0.0, CELL)
	assert_eq(tiles.count(), 1)
	assert_true(tiles.rect(Vector2i.ZERO).encloses(Rect2(-200, -210, 400, 420)),
			"%s" % tiles.rect(Vector2i.ZERO))


func test_exact_fit_adds_no_extra_row() -> void:
	var tiles := NavTiles.make(Rect2(0, 0, 64, 32), 32.0, CELL)
	assert_eq(tiles.columns, 2)
	assert_eq(tiles.rows, 1)


func test_rects_meet_edge_to_edge() -> void:
	var tiles := NavTiles.make(Rect2(-8, -8, 64, 64), 16.0, CELL)
	var a := tiles.rect(Vector2i(1, 2))
	var b := tiles.rect(Vector2i(2, 2))
	assert_true(a.position.is_equal_approx(Vector2(8, 24)), "%s" % a)
	assert_almost(a.end.x, b.position.x)
	var baked := tiles.baking_rect(Vector2i(1, 2), 1.0)
	assert_true(baked.is_equal_approx(Rect2(7, 23, 18, 18)), "%s" % baked)


func test_a_wall_inside_one_tile_touches_only_it() -> void:
	var tiles := NavTiles.make(Rect2(0, 0, 64, 64), 16.0, CELL)
	var touched := tiles.touching(Rect2(20, 20, 4, 1), 1.0)
	assert_eq(touched, [Vector2i(1, 1)] as Array[Vector2i])


func test_a_wall_near_a_seam_touches_both_sides() -> void:
	var tiles := NavTiles.make(Rect2(0, 0, 64, 64), 16.0, CELL)
	# 0.5 m short of the x = 32 seam, but the margin reaches over it.
	var touched := tiles.touching(Rect2(28, 20, 3.5, 1), 1.0)
	assert_eq(touched, [Vector2i(1, 1), Vector2i(2, 1)] as Array[Vector2i])
	# Without the margin it stays in its own tile.
	assert_eq(tiles.touching(Rect2(28, 20, 3.5, 1)).size(), 1)


func test_a_wall_on_a_corner_touches_four_tiles() -> void:
	var tiles := NavTiles.make(Rect2(0, 0, 64, 64), 16.0, CELL)
	var touched := tiles.touching(Rect2(15, 15, 2, 2))
	assert_eq(touched, [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)] as Array[Vector2i])


func test_off_the_grid_is_clamped_or_empty() -> void:
	var tiles := NavTiles.make(Rect2(0, 0, 64, 64), 16.0, CELL)
	assert_eq(tiles.touching(Rect2(-5, -5, 6, 6)), [Vector2i(0, 0)] as Array[Vector2i])
	assert_eq(tiles.touching(Rect2(100, 100, 4, 4)).size(), 0)
	assert_eq(tiles.touching(Rect2(-50, 10, 4, 4)).size(), 0)


func test_index_is_row_by_row() -> void:
	var tiles := NavTiles.make(Rect2(0, 0, 64, 32), 16.0, CELL)
	assert_eq(tiles.index_of(Vector2i(0, 0)), 0)
	assert_eq(tiles.index_of(Vector2i(3, 0)), 3)
	assert_eq(tiles.index_of(Vector2i(1, 1)), 5)
	assert_eq(tiles.tile_of(5), Vector2i(1, 1))
	assert_eq(tiles.tile_of(3), Vector2i(3, 0))


func test_outline_rect_spans_a_turned_wall() -> void:
	var outline := PackedVector3Array([Vector3(1, 0, 0), Vector3(0, 0, 1),
			Vector3(-1, 0, 0), Vector3(0, 0, -1)])
	assert_true(NavTiles.outline_rect(outline).is_equal_approx(Rect2(-1, -1, 2, 2)))
	assert_eq(NavTiles.outline_rect(PackedVector3Array()), Rect2())
