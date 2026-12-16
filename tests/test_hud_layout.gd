extends TestCase
## HudLayout: the bottom bar keeps clear of the minimap (moved left, then shrunk),
## and the keybinds list sits in the lowest free gap on the left with the rows
## that fit (UI pixels).

const MARGIN := 8.0
const MINIMAP := 230.0


## The minimap's rect on a `screen` (bottom right, 18 px in, 34 px up).
func _minimap(screen: Vector2) -> Rect2:
	return Rect2(screen.x - 18.0 - MINIMAP, screen.y - 34.0 - MINIMAP, MINIMAP, MINIMAP)


## The ability bar and the Wing slots as Hud lays them out (centred on the screen).
func _bar(screen: Vector2) -> Array[Rect2]:
	var cx := screen.x * 0.5
	var top := screen.y - 96.0 - 58.0
	return [Rect2(cx - 182.0, top, 364.0, 58.0), Rect2(cx + 210.0, top, 240.0, 58.0),
			Rect2(cx - 150.0, screen.y - 86.0, 300.0, 34.0)]


func test_bar_unchanged_when_it_fits() -> void:
	var screen := Vector2(1920, 1080)
	var fit := HudLayout.fit_bar(_bar(screen), [_minimap(screen)], screen, MARGIN, 0.6)
	assert_almost(fit["offset"], 0.0)
	assert_almost(fit["scale"], 1.0)


func test_bar_moves_left_before_shrinking() -> void:
	# 1280x720 at UI scale 1.25: 1024 x 576. The Wing slots end at 512 + 450 = 962,
	# past the minimap's left edge (776): moving left 194 is enough.
	var screen := Vector2(1024, 576)
	var fit := HudLayout.fit_bar(_bar(screen), [_minimap(screen)], screen, MARGIN, 0.6)
	assert_almost(fit["scale"], 1.0)
	assert_almost(fit["offset"], 776.0 - MARGIN - 962.0)


func test_bar_shrinks_when_moving_isnt_enough() -> void:
	# 1280x720 at UI scale 1.5: 853 x 480. 632 px of bar, 597 - 8 px of room.
	var screen := Vector2(1280.0 / 1.5, 480)
	var items := _bar(screen)
	var box := _minimap(screen)
	var fit := HudLayout.fit_bar(items, [box], screen, MARGIN, 0.6)
	var scale: float = fit["scale"]
	assert_true(scale < 1.0 and scale >= 0.6, "shrunk: %s" % scale)
	for item in items:
		var rect := HudLayout.scaled(item, screen, scale)
		rect.position.x += fit["offset"]
		assert_true(rect.position.x >= MARGIN - 0.01, "inside the left edge")
		assert_true(rect.end.x <= box.position.x - MARGIN + 0.01, "clear of the minimap")
	# One step bigger wouldn't fit.
	var bounds := HudLayout.offset_bounds(items, [box], screen, MARGIN, scale + 0.02)
	assert_true(bounds.x > bounds.y)


func test_bar_ignores_boxes_on_other_rows() -> void:
	var screen := Vector2(853, 480)
	var high_box := Rect2(500, 10, 340, 100)  # the gear box, top right
	var fit := HudLayout.fit_bar([Rect2(300, 400, 400, 30)], [high_box], screen, MARGIN, 0.6)
	assert_almost(fit["offset"], 0.0)
	assert_almost(fit["scale"], 1.0)


func test_bar_at_min_scale_stays_clear_of_the_box() -> void:
	var screen := Vector2(400, 480)
	var box := Rect2(200, 300, 190, 150)
	var fit := HudLayout.fit_bar([Rect2(0, 400, 400, 40)], [box], screen, MARGIN, 0.6)
	assert_almost(fit["scale"], 0.6)
	var rect := HudLayout.scaled(Rect2(0, 400, 400, 40), screen, 0.6)
	assert_almost(rect.end.x + fit["offset"], box.position.x - MARGIN)


func test_scaled_about_bottom_centre() -> void:
	var rect := HudLayout.scaled(Rect2(100, 80, 100, 20), Vector2(200, 100), 0.5)
	assert_eq(rect, Rect2(100, 90, 50, 10))


func test_list_fits_whole_at_the_bottom() -> void:
	# 1080p: debug text at the top, party box under it, the bar to the right.
	var obstacles: Array[Rect2] = [Rect2(12, 8, 380, 104), Rect2(12, 150, 250, 96),
			Rect2(780, 926, 360, 58), Rect2(0, 1070, 1920, 10)]
	var spot := HudLayout.place_list(30.0, 18.0, 21, Vector2(12, 262), obstacles, 1080.0, 6.0)
	assert_eq(spot["count"], 21)
	assert_almost(spot["bottom"], 1064.0)


func test_list_goes_above_the_bar_with_fewer_rows() -> void:
	# The bar reaches into the list's column at the bottom: the gap above it.
	var obstacles: Array[Rect2] = [Rect2(12, 8, 380, 104), Rect2(200, 330, 400, 140)]
	var spot := HudLayout.place_list(30.0, 18.0, 21, Vector2(12, 262), obstacles, 480.0, 6.0)
	# Gap 118..324 = 206 px: (206 - 30) / 18 = 9 rows.
	assert_eq(spot["count"], 9)
	assert_almost(spot["bottom"], 324.0)


func test_list_ties_go_to_the_lower_gap() -> void:
	var obstacles: Array[Rect2] = [Rect2(0, 200, 100, 10)]
	var spot := HudLayout.place_list(0.0, 10.0, 50, Vector2(0, 50), obstacles, 400.0, 0.0)
	assert_eq(spot["count"], 20)  # 0..200 holds 20, 210..400 19: the most rows wins
	assert_almost(spot["bottom"], 200.0)
	spot = HudLayout.place_list(0.0, 10.0, 5, Vector2(0, 50), obstacles, 400.0, 0.0)
	assert_eq(spot["count"], 5)
	assert_almost(spot["bottom"], 400.0)


func test_list_ignores_boxes_outside_its_column() -> void:
	var obstacles: Array[Rect2] = [Rect2(300, 0, 200, 400)]
	var spot := HudLayout.place_list(10.0, 10.0, 5, Vector2(12, 262), obstacles, 400.0, 6.0)
	assert_eq(spot["count"], 5)


func test_list_with_no_room_shows_nothing() -> void:
	var obstacles: Array[Rect2] = [Rect2(0, 0, 300, 380)]
	var spot := HudLayout.place_list(30.0, 18.0, 21, Vector2(12, 262), obstacles, 400.0, 6.0)
	assert_eq(spot["count"], 0)


func test_shown_rows_keep_the_last() -> void:
	assert_eq(HudLayout.shown_rows(5, 5), PackedInt32Array([0, 1, 2, 3, 4]))
	assert_eq(HudLayout.shown_rows(5, 9), PackedInt32Array([0, 1, 2, 3, 4]))
	assert_eq(HudLayout.shown_rows(5, 3), PackedInt32Array([0, 1, 4]))
	assert_eq(HudLayout.shown_rows(5, 1), PackedInt32Array([4]))
	assert_eq(HudLayout.shown_rows(5, 0), PackedInt32Array())


func test_content_rect_by_alignment() -> void:
	var rect := Rect2(0, 0, 100, 20)
	assert_eq(HudLayout.content_rect(rect, Vector2(40, 10), 0, 0), Rect2(0, 0, 40, 10))
	assert_eq(HudLayout.content_rect(rect, Vector2(40, 10), 1, 1), Rect2(30, 5, 40, 10))
	assert_eq(HudLayout.content_rect(rect, Vector2(40, 10), 2, 2), Rect2(60, 10, 40, 10))
	# Wider than its rect, right aligned: it overflows to the left.
	assert_eq(HudLayout.content_rect(rect, Vector2(140, 20), 2, 0), Rect2(-40, 0, 140, 20))


# --- The middle stack (LootHud's prompt and busy bar) ---

## The prompt (y = middle + 90) and the busy bar over it (middle + 40), as LootHud
## lays them out on a `screen`.
func _stack(screen: Vector2) -> Array[Rect2]:
	var mid := screen * 0.5
	return [Rect2(mid.x - 110.0, mid.y + 40.0, 220.0, 36.0),
			Rect2(mid.x - 90.0, mid.y + 90.0, 180.0, 41.0)]


## The bottom bar's parts as shown at `scale` (offset 0): status chips, weapon
## line, ability slots, the bars.
func _bar_parts(screen: Vector2, scale: float) -> Array[Rect2]:
	var cx := screen.x * 0.5
	var parts: Array[Rect2] = [Rect2(cx - 60.0, screen.y - 212.0, 120.0, 26.0),
			Rect2(cx - 120.0, screen.y - 182.0, 240.0, 24.0),
			Rect2(cx - 182.0, screen.y - 154.0, 364.0, 58.0),
			Rect2(cx - 150.0, screen.y - 86.0, 300.0, 34.0)]
	var shown: Array[Rect2] = []
	for part in parts:
		shown.append(HudLayout.scaled(part, screen, scale))
	return shown


func _pivot(screen: Vector2) -> Vector2:
	return Vector2(screen.x * 0.5, screen.y * 0.5 + 20.0)


func _assert_clear(rects: Array[Rect2], obstacles: Array[Rect2], space: float, what: String) -> void:
	for rect in rects:
		for other in obstacles:
			assert_false(rect.grow(space - 0.01).intersects(other), "%s: %s vs %s" % [what, rect, other])


func _placed(boxes: Array[Rect2], fit: Dictionary, pivot: Vector2) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for i in boxes.size():
		out.append(HudLayout.stack_rect(boxes[i], pivot, fit["scale"], fit["tops"][i]))
	return out


func test_stack_unchanged_at_1080p() -> void:
	var screen := Vector2(1920, 1080)
	var boxes := _stack(screen)
	var fit := HudLayout.fit_stack(boxes, _bar_parts(screen, 1.0), _pivot(screen), MARGIN, 6.0, 0.7)
	assert_almost(fit["scale"], 1.0)
	assert_almost(fit["tops"][0], boxes[0].position.y)
	assert_almost(fit["tops"][1], boxes[1].position.y)


func test_stack_rises_clear_of_the_bar() -> void:
	# 1280x720 at UI scale 1.5 (853 x 480), the bar shrunk to 0.7, no status chips:
	# the weapon line's top is 480 - 182 × 0.7 = 352.6; the prompt (330-371) rises
	# to end 8 px above it, and the busy bar over it rises to stay 6 px above that.
	var screen := Vector2(853, 480)
	var boxes := _stack(screen)
	var bar := _bar_parts(screen, 0.7)
	bar.remove_at(0)
	var fit := HudLayout.fit_stack(boxes, bar, _pivot(screen), MARGIN, 6.0, 0.7)
	assert_almost(fit["scale"], 1.0)
	assert_almost(fit["tops"][1], 480.0 - 182.0 * 0.7 - MARGIN - 41.0)
	assert_almost(fit["tops"][0], fit["tops"][1] - 6.0 - 36.0)
	var placed := _placed(boxes, fit, _pivot(screen))
	_assert_clear(placed, bar, MARGIN, "bar")
	_assert_clear([placed[0]], [placed[1]], 6.0, "each other")


func test_stack_pushes_the_busy_bar_up_and_shrinks_when_needed() -> void:
	# Same with status chips (top 331.6): both can't fit between the crosshair
	# (260) and the chips at full size, so they shrink, clear of both.
	var screen := Vector2(853, 480)
	var boxes := _stack(screen)
	var bar := _bar_parts(screen, 0.7)
	var pivot := _pivot(screen)
	var fit := HudLayout.fit_stack(boxes, bar, pivot, MARGIN, 6.0, 0.6)
	var scale: float = fit["scale"]
	assert_true(scale < 1.0 and scale >= 0.6, "shrunk: %s" % scale)
	var placed := _placed(boxes, fit, pivot)
	_assert_clear(placed, bar, MARGIN, "bar")
	_assert_clear([placed[0]], [placed[1]], 6.0, "each other")
	for rect in placed:
		assert_true(rect.position.y >= pivot.y - 0.01, "below the crosshair")
		assert_almost(rect.get_center().x, screen.x * 0.5, 0.01, "still centred")
	# One step bigger would reach the crosshair.
	var tops := HudLayout.stack_tops(boxes, bar, pivot, MARGIN, 6.0, scale + 0.02)
	assert_true(minf(tops[0], tops[1]) < pivot.y)


func test_stack_at_min_scale_stays_clear_of_the_bar() -> void:
	var screen := Vector2(640, 300)
	var boxes := _stack(screen)
	var bar := _bar_parts(screen, 0.7)
	var fit := HudLayout.fit_stack(boxes, bar, _pivot(screen), MARGIN, 6.0, 0.7)
	assert_almost(fit["scale"], 0.7)
	_assert_clear(_placed(boxes, fit, _pivot(screen)), bar, MARGIN, "bar")


func test_stack_ignores_parts_in_other_columns() -> void:
	# The Wing slots far to the right don't lift a prompt in the middle.
	var screen := Vector2(853, 480)
	var prompt: Array[Rect2] = [Rect2(340, 330, 170, 41)]
	var wings: Array[Rect2] = [Rect2(600, 300, 200, 60)]
	var fit := HudLayout.fit_stack(prompt, wings, _pivot(screen), MARGIN, 6.0, 0.7)
	assert_almost(fit["tops"][0], 330.0)
	assert_almost(fit["scale"], 1.0)


func test_stack_busy_bar_alone_keeps_its_place() -> void:
	var screen := Vector2(853, 480)
	var busy: Array[Rect2] = [_stack(screen)[0]]
	var fit := HudLayout.fit_stack(busy, _bar_parts(screen, 0.7), _pivot(screen), MARGIN, 6.0, 0.7)
	assert_almost(fit["tops"][0], busy[0].position.y)
	assert_almost(fit["scale"], 1.0)
