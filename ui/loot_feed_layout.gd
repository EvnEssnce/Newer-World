class_name LootFeedLayout
extends RefCounted
## Where the loot feed (LootHud, right side) goes and how many of its lines show,
## so it never covers the minimap, the gear box or the pinned recipes box. Pure
## (pixels in the UI's own coordinates, so any window size and UI scale), unit
## tested (tests/test_loot_feed_layout.gd).
##
## The boxes on the right are vertical spans (top, bottom); the free gaps between
## them (and the screen's top and bottom), each `margin` clear of them, are where
## the feed may sit. It takes the gap that shows the most of its newest lines
## (ties: the one nearest `center`, the feed's usual middle), centred on `center`
## as far as that gap allows. Lines that don't fit wait hidden, oldest first.


## How many of the newest lines (the end of `heights`) fit in `available`
## pixels with `separation` between lines; at most `max_lines`.
static func fitting_lines(heights: PackedFloat32Array, separation: float, available: float,
		max_lines: int) -> int:
	var used := 0.0
	var count := 0
	for i in range(heights.size() - 1, -1, -1):
		if count >= max_lines:
			break
		var need := heights[i] + (separation if count > 0 else 0.0)
		if used + need > available + 0.001:
			break
		used += need
		count += 1
	return count


## The height of the newest `count` lines.
static func lines_height(heights: PackedFloat32Array, separation: float, count: int) -> float:
	var total := 0.0
	for i in range(heights.size() - count, heights.size()):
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


## Where the feed goes: {"top": its top edge, "count": how many of the newest
## lines show}. `center` is where its middle would like to be.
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


## `place`, with a fallback so a notice never goes unseen: when no gap beside the
## boxes fits even one line, the newest `fallback_lines` that fit (at least one)
## show at `fallback_top` (the top centre of the screen: the caller centres it
## horizontally). {"top", "count", "fallback": true when it is there}.
static func place_with_fallback(heights: PackedFloat32Array, separation: float, max_lines: int,
		obstacles: Array[Vector2], screen_height: float, margin: float, center: float,
		fallback_lines: int, fallback_top: float) -> Dictionary:
	var spot := place(heights, separation, max_lines, obstacles, screen_height, margin, center)
	spot["fallback"] = false
	if spot["count"] > 0 or heights.is_empty() or fallback_lines <= 0:
		return spot
	var room := screen_height - fallback_top - margin
	var count := maxi(fitting_lines(heights, separation, room, mini(fallback_lines, max_lines)), 1)
	return {"top": fallback_top, "count": count, "fallback": true}
