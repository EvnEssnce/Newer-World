class_name LootFeedLayout
extends RefCounted
## Where the loot feed (LootHud, right side) goes and how many of its lines show,
## so it never covers the minimap, the gear box or the pinned recipes box. Pure
## (pixels in the UI's own coordinates, so any window size and UI scale), unit
## tested (tests/test_loot_feed_layout.gd).
##
## The boxes on the right are vertical spans (top, bottom); the free gaps between
## them (and the screen's top and bottom), each `margin` clear of them, are where
## the feed may sit. It takes the gap that shows the most of its oldest lines
## (ties: the one nearest `center`, the feed's usual middle), centred on `center`
## as far as that gap allows. The feed never leaves the right side: lines that
## don't fit wait hidden under the shown ones, in order, and show as the older
## ones fade (Evan, 2026-12-16; session 101's top-centre fallback is gone).


## How many of the oldest lines (the start of `heights`) fit in `available`
## pixels with `separation` between lines; at most `max_lines`. The rest wait.
static func fitting_lines(heights: PackedFloat32Array, separation: float, available: float,
		max_lines: int) -> int:
	var used := 0.0
	var count := 0
	for i in heights.size():
		if count >= max_lines:
			break
		var need := heights[i] + (separation if count > 0 else 0.0)
		if used + need > available + 0.001:
			break
		used += need
		count += 1
	return count


## The height of the oldest `count` lines.
static func lines_height(heights: PackedFloat32Array, separation: float, count: int) -> float:
	var total := 0.0
	for i in mini(count, heights.size()):
		total += heights[i]
	return total + separation * maxf(count - 1, 0)


## The free vertical spans (Vector2(top, bottom)) between `screen_top` and
## `screen_bottom` once every obstacle span (Vector2(top, bottom)) is cut out,
## `margin` clear of the obstacles and the screen's edges. Top to bottom.
static func free_gaps(obstacles: Array[Vector2], screen_top: float, screen_bottom: float,
		margin: float) -> Array[Vector2]:
	var spans := obstacles.duplicate()
	spans.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	var gaps: Array[Vector2] = []
	var cursor := screen_top
	for span: Vector2 in spans:
		if span.x - margin > cursor:
			gaps.append(Vector2(cursor, span.x - margin))
		cursor = maxf(cursor, span.y + margin)
	if screen_bottom - margin > cursor:
		gaps.append(Vector2(cursor, screen_bottom - margin))
	return gaps


## Where the feed goes: {"top": its top edge, "count": how many of the oldest
## lines show (the rest wait)}. `center` is where its middle would like to be.
## With no room beside the boxes, count is 0: everything waits.
static func place(heights: PackedFloat32Array, separation: float, max_lines: int,
		obstacles: Array[Vector2], screen_height: float, margin: float,
		center: float) -> Dictionary:
	var best_gap := Vector2(center, center)
	var best_count := -1
	var best_distance := INF
	for gap in free_gaps(obstacles, 0.0, screen_height, margin):
		var count := fitting_lines(heights, separation, gap.y - gap.x, max_lines)
		var distance := 0.0
		if center < gap.x:
			distance = gap.x - center
		elif center > gap.y:
			distance = center - gap.y
		if count > best_count or (count == best_count and distance < best_distance):
			best_gap = gap
			best_count = count
			best_distance = distance
	var count := maxi(best_count, 0)
	var height := lines_height(heights, separation, count)
	var top := clampf(center - height * 0.5, best_gap.x, maxf(best_gap.x, best_gap.y - height))
	return {"top": top, "count": count}

