class_name HudLayout
extends RefCounted
## Where the HUD's bottom bar (bars, ability and Wing slots, their lines), the
## keybinds list (KeybindsPanel) and the middle stack (LootHud's "[F] ..." prompt
## and busy bar) go, so none covers the minimap, the debug text, the party box or
## the bottom bar at a small window or a large UI scale. Pure apart from
## `shown_rect` (pixels in the UI's own coordinates, so any window size and UI
## scale), unit tested (tests/test_hud_layout.gd). data/hud.cfg holds the margins.


## The bottom bar's place: {"offset": pixels it moves right (negative = left),
## "scale": its size factor, about the screen's bottom centre}. `items` are its
## parts' rects as laid out (centred, unscaled); `keep_clear` the boxes they must
## stay `margin` clear of where they share rows (the minimap); also `margin`
## inside the screen's sides. The largest scale (1 down to `min_scale` in
## `scale_step`s) that fits, moved as little as it can from the centre; at 1080p
## that is scale 1, offset 0 (as laid out). Nothing fits: `min_scale`, clear of
## the boxes first.
static func fit_bar(items: Array[Rect2], keep_clear: Array[Rect2], screen: Vector2,
		margin: float, min_scale: float, scale_step: float = 0.02) -> Dictionary:
	if items.is_empty():
		return {"offset": 0.0, "scale": 1.0}
	var scale := 1.0
	var bounds := Vector2.ZERO
	while true:
		bounds = offset_bounds(items, keep_clear, screen, margin, scale)
		if bounds.x <= bounds.y + 0.001 or scale <= min_scale + 0.0001:
			break
		scale = maxf(scale - scale_step, min_scale)
	var offset := clampf(0.0, bounds.x, bounds.y) if bounds.x <= bounds.y else bounds.y
	return {"offset": offset, "scale": scale}


## Vector2(lowest, highest) offset that keeps `items` (scaled by `scale` about the
## screen's bottom centre) inside the screen and clear of `keep_clear`; x > y
## when none does.
static func offset_bounds(items: Array[Rect2], keep_clear: Array[Rect2], screen: Vector2,
		margin: float, scale: float) -> Vector2:
	var low := -INF
	var high := INF
	for item in items:
		var rect := scaled(item, screen, scale)
		low = maxf(low, margin - rect.position.x)
		high = minf(high, screen.x - margin - rect.end.x)
		for box in keep_clear:
			if rect.position.y >= box.end.y + margin or rect.end.y <= box.position.y - margin:
				continue  # not on the same rows
			if rect.get_center().x <= box.get_center().x:
				high = minf(high, box.position.x - margin - rect.end.x)
			else:
				low = maxf(low, box.end.x + margin - rect.position.x)
	return Vector2(low, high)


## `rect` scaled by `scale` about the screen's bottom centre.
static func scaled(rect: Rect2, screen: Vector2, scale: float) -> Rect2:
	var pivot := Vector2(screen.x * 0.5, screen.y)
	return Rect2(pivot + (rect.position - pivot) * scale, rect.size * scale)


## The middle stack's place (the interaction prompt "[F] ..." and the busy bar
## over it: gathering, crafting, gear, Recall): {"tops": each box's top edge,
## same order as `boxes`, "scale": their size factor}. `boxes` are their rects
## as laid out (centred under the crosshair, unscaled); `obstacles` the rects
## they keep `margin` clear of where they share columns (the bottom bar's
## parts); boxes keep `gap` clear of each other. From the lowest box up, each
## rises only as far as it must. A box scaled by `scale` keeps its centre's x
## and its top moves to pivot.y + (top - pivot.y) × scale (pivot = the screen's
## middle x, the highest a top may go, below the crosshair). The largest scale
## (1 down to `min_scale` in `scale_step`s) whose boxes all stay at or under
## pivot.y; none: `min_scale`, clear of the obstacles (even over pivot.y). With
## room (1080p): scale 1 and the tops as laid out.
static func fit_stack(boxes: Array[Rect2], obstacles: Array[Rect2], pivot: Vector2,
		margin: float, gap: float, min_scale: float, scale_step: float = 0.02) -> Dictionary:
	var scale := 1.0
	var tops := PackedFloat32Array()
	while true:
		tops = stack_tops(boxes, obstacles, pivot, margin, gap, scale)
		var fits := true
		for top in tops:
			if top < pivot.y - 0.001:
				fits = false
		if fits or scale <= min_scale + 0.0001:
			break
		scale = maxf(scale - scale_step, min_scale)
	return {"tops": tops, "scale": scale}


## Each box's top at `scale` (see fit_stack), lifted from the lowest up.
static func stack_tops(boxes: Array[Rect2], obstacles: Array[Rect2], pivot: Vector2,
		margin: float, gap: float, scale: float) -> PackedFloat32Array:
	var order := range(boxes.size())
	order.sort_custom(func(a: int, b: int) -> bool: return boxes[a].end.y > boxes[b].end.y)
	var tops := PackedFloat32Array()
	tops.resize(boxes.size())
	var placed: Array[Rect2] = []
	for i: int in order:
		var rect := stack_rect(boxes[i], pivot, scale, NAN)
		var moved := true
		while moved:  # rising past one thing may meet another above it
			moved = false
			for list: Array in [[obstacles, margin], [placed, gap]]:
				var space: float = list[1]
				for other: Rect2 in list[0]:
					if rect.position.x >= other.end.x + space or rect.end.x <= other.position.x - space:
						continue  # not in the same columns
					if rect.end.y <= other.position.y - space + 0.001 \
							or rect.position.y >= other.end.y + space - 0.001:
						continue  # clear above or below
					rect.position.y = other.position.y - space - rect.size.y
					moved = true
		tops[i] = rect.position.y
		placed.append(rect)
	return tops


## `rect` scaled by `scale` about `pivot` (see fit_stack) and its top at `top`
## (NAN: where scaling puts it).
static func stack_rect(rect: Rect2, pivot: Vector2, scale: float, top: float) -> Rect2:
	var size := rect.size * scale
	var x := pivot.x + (rect.get_center().x - pivot.x) * scale - size.x * 0.5
	var y := pivot.y + (rect.position.y - pivot.y) * scale if is_nan(top) else top
	return Rect2(Vector2(x, y), size)


## The keybinds list's place: {"bottom": its bottom edge, "count": how many rows
## fit}. It is a column (`column`: Vector2(left, right)) of `fixed` pixels (title,
## padding) plus `row_height` per row; obstacles that share its column cut it
## into gaps (`margin` clear of them and the screen's edges, LootFeedLayout.free_gaps).
## It takes the gap with the most rows (ties: the lowest), at that gap's bottom.
## 0 rows: nothing fits.
static func place_list(fixed: float, row_height: float, rows: int, column: Vector2,
		obstacles: Array[Rect2], screen_height: float, margin: float) -> Dictionary:
	var spans: Array[Vector2] = []
	for box in obstacles:
		if box.position.x < column.y and box.end.x > column.x and box.size.y > 0.0:
			spans.append(Vector2(box.position.y, box.end.y))
	var best := {"bottom": screen_height - margin, "count": 0}
	for gap in LootFeedLayout.free_gaps(spans, 0.0, screen_height, margin):
		var count := clampi(floori((gap.y - gap.x - fixed + 0.001) / maxf(row_height, 1.0)), 0, rows)
		if count > 0 and count >= best["count"]:  # gaps come top to bottom: ties go lower
			best = {"bottom": gap.y, "count": count}
	return best


## Which of `rows` entries show when `count` fit: all, or the first `count` - 1
## and the last (the list's "hide" line, which then says how many are left out).
static func shown_rows(rows: int, count: int) -> PackedInt32Array:
	var shown := PackedInt32Array()
	if count >= rows:
		for i in rows:
			shown.append(i)
		return shown
	if count <= 0:
		return shown
	for i in count - 1:
		shown.append(i)
	shown.append(rows - 1)
	return shown


## Where `content` (its text's size) sits in `rect` by alignment (it may overflow it) (0 left/top,
## 1 centre, 2 right/bottom, as HorizontalAlignment / VerticalAlignment).
static func content_rect(rect: Rect2, content: Vector2, h_align: int, v_align: int) -> Rect2:
	var size := content  # text wider than its rect still shows (centred or right: both sides)
	var spare := rect.size - size
	var x := rect.position.x + (spare.x * 0.5 if h_align == 1 else (spare.x if h_align == 2 else 0.0))
	var y := rect.position.y + (spare.y * 0.5 if v_align == 1 else (spare.y if v_align == 2 else 0.0))
	return Rect2(Vector2(x, y), size)


## What a Control shows, on screen (UI pixels): a Label's text only, else its rect.
## Not pure (reads the node).
static func shown_rect(control: Control) -> Rect2:
	var local := Rect2(Vector2.ZERO, control.size)
	var label := control as Label
	if label and label.autowrap_mode == TextServer.AUTOWRAP_OFF:
		local = content_rect(local, label.get_minimum_size(), label.horizontal_alignment,
				label.vertical_alignment)
		if label.text.is_empty():
			local.size = Vector2.ZERO
	return control.get_global_transform() * local
