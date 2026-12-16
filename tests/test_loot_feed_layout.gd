extends TestCase
## LootFeedLayout: the loot feed fits beside the minimap, the gear box and the
## pinned recipes box (UI pixels), showing the newest lines that fit.

const SEP := 4.0
const MARGIN := 8.0
const MINIMAP_SIZE := 230.0
const MINIMAP_BOTTOM_MARGIN := 34.0


func _lines(count: int, height: float = 22.0) -> PackedFloat32Array:
	var heights := PackedFloat32Array()
	for i in count:
		heights.append(height)
	return heights


## The minimap's span on a screen `height` UI pixels tall (bottom right).
func _minimap(height: float) -> Vector2:
	return Vector2(height - MINIMAP_BOTTOM_MARGIN - MINIMAP_SIZE, height - MINIMAP_BOTTOM_MARGIN)


func test_all_lines_fit() -> void:
	assert_eq(LootFeedLayout.fitting_lines(_lines(3), SEP, 100.0, 6), 3)


func test_exact_fit_counts() -> void:
	# 3 × 22 + 2 × 4 = 74
	assert_eq(LootFeedLayout.fitting_lines(_lines(3), SEP, 74.0, 6), 3)
	assert_eq(LootFeedLayout.fitting_lines(_lines(3), SEP, 73.0, 6), 2)


func test_newest_lines_win() -> void:
	# Oldest first: a tall old line, then two short new ones. 50 px holds the two new ones.
	var heights := PackedFloat32Array([40.0, 20.0, 20.0])
	assert_eq(LootFeedLayout.fitting_lines(heights, SEP, 50.0, 6), 2)
	assert_almost(LootFeedLayout.lines_height(heights, SEP, 2), 44.0)


func test_max_lines_caps() -> void:
	assert_eq(LootFeedLayout.fitting_lines(_lines(9), SEP, 1000.0, 6), 6)


func test_nothing_fits_in_no_room() -> void:
	assert_eq(LootFeedLayout.fitting_lines(_lines(2), SEP, 10.0, 6), 0)
	assert_eq(LootFeedLayout.fitting_lines(_lines(2), SEP, -5.0, 6), 0)
	assert_almost(LootFeedLayout.lines_height(_lines(2), SEP, 0), 0.0)


func test_gaps_between_boxes_keep_the_margin() -> void:
	var boxes: Array[Vector2] = [Vector2(500, 700), Vector2(12, 180)]
	var gaps := LootFeedLayout.free_gaps(boxes, 0.0, 1080.0, MARGIN)
	assert_eq(gaps.size(), 3)
	assert_eq(gaps[0], Vector2(0, 4))
	assert_eq(gaps[1], Vector2(188, 492))
	assert_eq(gaps[2], Vector2(708, 1072))


func test_overlapping_boxes_merge() -> void:
	var boxes: Array[Vector2] = [Vector2(100, 300), Vector2(200, 250), Vector2(305, 400)]
	var gaps := LootFeedLayout.free_gaps(boxes, 0.0, 600.0, MARGIN)
	assert_eq(gaps.size(), 2)
	assert_eq(gaps[0], Vector2(0, 92))
	assert_eq(gaps[1], Vector2(408, 592))


func test_centred_when_there_is_room() -> void:
	var boxes: Array[Vector2] = [_minimap(1080.0)]
	var spot := LootFeedLayout.place(_lines(6), SEP, 6, boxes, 1080.0, MARGIN, 540.0)
	assert_eq(spot["count"], 6)
	# 6 × 22 + 5 × 4 = 152, centred on 540
	assert_almost(spot["top"], 464.0)


func test_720p_stays_above_the_minimap() -> void:
	var minimap := _minimap(720.0)  # 456..686
	var gear := Vector2(12, 180)
	# Six rows with item icons (30 px): 200 px tall, centred on 360 it would reach 460.
	var heights := _lines(6, 30.0)
	var boxes: Array[Vector2] = [gear, minimap]
	var spot := LootFeedLayout.place(heights, SEP, 6, boxes, 720.0, MARGIN, 360.0)
	var count: int = spot["count"]
	var bottom: float = spot["top"] + LootFeedLayout.lines_height(heights, SEP, count)
	assert_eq(count, 6)
	assert_true(bottom <= minimap.x - MARGIN + 0.001, "bottom %s over the minimap" % bottom)
	assert_true(spot["top"] >= gear.y + MARGIN, "top %s under the gear box" % spot["top"])


func test_ui_scale_drops_the_oldest_lines() -> void:
	# 720p at UI scale 1.5: the UI is 480 px tall, the minimap 216..446.
	var minimap := _minimap(480.0)
	var gear := Vector2(12, 95)
	var boxes: Array[Vector2] = [gear, minimap]
	var spot := LootFeedLayout.place(_lines(6), SEP, 6, boxes, 480.0, MARGIN, 240.0)
	# Room 103..208 = 105 px: 4 lines (100 px).
	assert_eq(spot["count"], 4)
	var bottom: float = spot["top"] + LootFeedLayout.lines_height(_lines(6), SEP, 4)
	assert_true(bottom <= minimap.x - MARGIN + 0.001)
	assert_true(spot["top"] >= gear.y + MARGIN)


func test_takes_the_gap_showing_more_lines() -> void:
	# A tall pinned recipes box over the middle: 188..292 holds 4 lines, 708..802 holds 3.
	var obstacles: Array[Vector2] = [Vector2(12, 180), Vector2(300, 700), Vector2(810, 1046)]
	var spot := LootFeedLayout.place(_lines(6), SEP, 6, obstacles, 1080.0, MARGIN, 540.0)
	assert_eq(spot["count"], 4)
	assert_almost(spot["top"], 192.0)  # 100 px held at the gap's bottom (292)


func test_ties_go_to_the_gap_nearest_the_middle() -> void:
	# Both gaps hold all 2 lines; the lower one is nearer 540.
	var obstacles: Array[Vector2] = [Vector2(12, 180), Vector2(300, 700), Vector2(816, 1046)]
	var spot := LootFeedLayout.place(_lines(2), SEP, 6, obstacles, 1080.0, MARGIN, 540.0)
	assert_eq(spot["count"], 2)
	assert_almost(spot["top"], 708.0)


func test_no_room_shows_nothing() -> void:
	var obstacles: Array[Vector2] = [Vector2(0, 300)]
	var spot := LootFeedLayout.place(_lines(3), SEP, 6, obstacles, 310.0, MARGIN, 150.0)
	assert_eq(spot["count"], 0)


func test_fallback_off_without_lines_to_show() -> void:
	var obstacles: Array[Vector2] = [Vector2(0, 300)]
	var spot := LootFeedLayout.place_with_fallback(PackedFloat32Array(), SEP, 6, obstacles,
			310.0, MARGIN, 150.0, 1, 8.0)
	assert_eq(spot["count"], 0)
	assert_false(spot["fallback"])


func test_no_room_falls_back_to_the_top_centre() -> void:
	# The right side is all boxes: the newest line shows at the fallback spot.
	var obstacles: Array[Vector2] = [Vector2(0, 300)]
	var spot := LootFeedLayout.place_with_fallback(_lines(3), SEP, 6, obstacles, 310.0,
			MARGIN, 150.0, 1, 8.0)
	assert_true(spot["fallback"])
	assert_eq(spot["count"], 1)
	assert_almost(spot["top"], 8.0)


func test_fallback_shows_up_to_its_lines() -> void:
	var obstacles: Array[Vector2] = [Vector2(0, 300)]
	var spot := LootFeedLayout.place_with_fallback(_lines(3), SEP, 6, obstacles, 310.0,
			MARGIN, 150.0, 2, 8.0)
	assert_eq(spot["count"], 2)
	# Never more than there are, nor than max_lines.
	spot = LootFeedLayout.place_with_fallback(_lines(1), SEP, 6, obstacles, 310.0,
			MARGIN, 150.0, 3, 8.0)
	assert_eq(spot["count"], 1)


func test_fallback_always_shows_one_line() -> void:
	# A screen too short for even one line still shows the newest one.
	var obstacles: Array[Vector2] = [Vector2(0, 30)]
	var spot := LootFeedLayout.place_with_fallback(_lines(2), SEP, 6, obstacles, 30.0,
			MARGIN, 15.0, 1, 8.0)
	assert_true(spot["fallback"])
	assert_eq(spot["count"], 1)


func test_fallback_off_is_the_plain_layout() -> void:
	var obstacles: Array[Vector2] = [Vector2(0, 300)]
	var spot := LootFeedLayout.place_with_fallback(_lines(3), SEP, 6, obstacles, 310.0,
			MARGIN, 150.0, 0, 8.0)
	assert_eq(spot["count"], 0)
	assert_false(spot["fallback"])


func test_room_on_the_right_never_falls_back() -> void:
	# 1080p: same spot as place().
	var boxes: Array[Vector2] = [Vector2(12, 180), _minimap(1080.0)]
	var plain := LootFeedLayout.place(_lines(6), SEP, 6, boxes, 1080.0, MARGIN, 540.0)
	var spot := LootFeedLayout.place_with_fallback(_lines(6), SEP, 6, boxes, 1080.0, MARGIN,
			540.0, 1, 8.0)
	assert_false(spot["fallback"])
	assert_eq(spot["count"], plain["count"])
	assert_almost(spot["top"], plain["top"])
