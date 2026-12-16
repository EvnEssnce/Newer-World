extends TestCase
## LootFeedLayout: the loot feed fits beside the minimap, the gear box and the
## pinned recipes box (UI pixels), showing the oldest lines that fit; the newer
## ones wait, in order, and the feed never leaves the right side.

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


func test_oldest_lines_show_first() -> void:
	# Oldest first: two short old lines, then a tall new one. 50 px holds the two old ones;
	# the new one waits even though it alone would fit.
	var heights := PackedFloat32Array([20.0, 20.0, 40.0])
	assert_eq(LootFeedLayout.fitting_lines(heights, SEP, 50.0, 6), 2)
	assert_almost(LootFeedLayout.lines_height(heights, SEP, 2), 44.0)
	# A tall old line that doesn't fit holds back the short new ones (order kept).
	heights = PackedFloat32Array([40.0, 20.0, 20.0])
	assert_eq(LootFeedLayout.fitting_lines(heights, SEP, 30.0, 6), 0)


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


func test_ui_scale_keeps_the_newest_lines_waiting() -> void:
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



func test_waiting_lines_show_in_order_as_older_ones_fade() -> void:
	# 720p at UI scale 1.5 again: room for 4 lines beside the boxes, 6 picked up at once.
	var boxes: Array[Vector2] = [Vector2(12, 95), _minimap(480.0)]
	var waiting := _lines(6)
	var spot := LootFeedLayout.place(waiting, SEP, 6, boxes, 480.0, MARGIN, 240.0)
	assert_eq(spot["count"], 4, "lines 1-4 show, 5-6 wait")
	# Lines 1 and 2 fade: 3-6 are the oldest left, and all of them fit.
	waiting = waiting.slice(2)
	spot = LootFeedLayout.place(waiting, SEP, 6, boxes, 480.0, MARGIN, 240.0)
	assert_eq(spot["count"], 4, "lines 3-6 show")


func test_past_max_lines_the_newest_wait() -> void:
	var boxes: Array[Vector2] = [_minimap(1080.0)]
	var spot := LootFeedLayout.place(_lines(9), SEP, 6, boxes, 1080.0, MARGIN, 540.0)
	assert_eq(spot["count"], 6, "the oldest 6 show, 3 wait")
	assert_almost(spot["top"], 464.0)  # the same spot as 6 lines alone


func test_the_feed_stays_on_the_right_with_no_room() -> void:
	# The right side is all boxes: nothing shows (no fallback elsewhere), it all waits.
	var obstacles: Array[Vector2] = [Vector2(0, 300)]
	var spot := LootFeedLayout.place(_lines(3), SEP, 6, obstacles, 310.0, MARGIN, 150.0)
	assert_eq(spot["count"], 0)
	assert_false(spot.has("fallback"))
	spot = LootFeedLayout.place(PackedFloat32Array(), SEP, 6, obstacles, 310.0, MARGIN, 150.0)
	assert_eq(spot["count"], 0)
