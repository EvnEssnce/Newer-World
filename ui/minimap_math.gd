class_name MinimapMath
extends RefCounted
## The maths behind the minimap and the full map (M), kept apart from drawing
## so it can be unit tested: world <-> map transforms, the map turning with the
## camera, icons pinned to the rim, the square the map image covers, and camp
## marks from the enemy spawn markers. Pure.
##
## World points are Vector2(x, z). Map offsets are pixels from the map's
## centre, x right and y down, so with no turn north (-Z) is up and east (+X)
## right. A turn of `yaw` (a camera yaw: Godot's rotation.y, 0 = looking north,
## positive = turned left) puts what that camera looks at straight up.


## The map offset (pixels from the map's centre) of world point `xz`, on a map
## centred on world point `centre`, turned by `yaw` (0 = north up), at `scale`
## pixels per meter.
static func to_map(xz: Vector2, centre: Vector2, yaw: float, scale: float) -> Vector2:
	return ((xz - centre) * scale).rotated(yaw)


## The world point under map offset `offset` (the inverse of to_map).
static func to_world(offset: Vector2, centre: Vector2, yaw: float, scale: float) -> Vector2:
	return offset.rotated(-yaw) / scale + centre


## to_map as a Transform2D from world (x, z) to the canvas, with the map's
## centre at canvas point `origin` (for draw_set_transform_matrix).
static func world_to_canvas(centre: Vector2, yaw: float, scale: float, origin: Vector2) -> Transform2D:
	return Transform2D(yaw, Vector2(scale, scale), 0.0, origin - (centre * scale).rotated(yaw))


## The unit direction on the map of a body facing `facing_yaw` (PlayerState.yaw:
## forward is (-sin, -cos) in x, z) on a map turned by `map_yaw`.
static func heading(facing_yaw: float, map_yaw: float) -> Vector2:
	return Vector2(-sin(facing_yaw), -cos(facing_yaw)).rotated(map_yaw)


## True if `offset` is within `radius` pixels of the centre.
static func inside(offset: Vector2, radius: float) -> bool:
	return offset.length_squared() <= radius * radius


## `offset` if it's within `radius` of the centre, else the point on that
## circle in its direction (an icon pinned to the rim).
static func clamp_to_radius(offset: Vector2, radius: float) -> Vector2:
	var length := offset.length()
	if length <= radius or length <= 0.0:
		return offset
	return offset * (radius / length)


## True if `offset` is within an axis-aligned square of half side `half`
## around the centre (the square minimap's frame).
static func inside_square(offset: Vector2, half: float) -> bool:
	return absf(offset.x) <= half and absf(offset.y) <= half


## `offset` if it's inside the square of half side `half`, else the point on
## the square's edge in its direction (an icon pinned to the square's rim).
static func clamp_to_square(offset: Vector2, half: float) -> Vector2:
	var reach := maxf(absf(offset.x), absf(offset.y))
	if reach <= half or reach <= 0.0:
		return offset
	return offset * (half / reach)


## True if a station at world point `xz` belongs on the minimap of a player at
## `here` (world x, z): within `pin_range` meters (horizontal) or the
## minimap's own `radius_m`, whichever is farther. Past the radius it is
## pinned to the rim; past both it isn't drawn at all.
static func station_on_minimap(xz: Vector2, here: Vector2, pin_range: float, radius_m: float) -> bool:
	var reach := maxf(pin_range, radius_m)
	return xz.distance_squared_to(here) <= reach * reach


## The minimap's zoom steps (meters from you to the rim, data/minimap.cfg
## [minimap] zoom_steps) as a sorted list, closest first: the positive numbers
## in `raw` (an Array), repeats dropped; `default_radius` alone if none.
static func zoom_steps(raw: Variant, default_radius: float) -> Array[float]:
	var out: Array[float] = []
	if raw is Array:
		for value: Variant in raw:
			if (value is float or value is int) and float(value) > 0.0 and not out.has(float(value)):
				out.append(float(value))
	if out.is_empty():
		out.append(default_radius)
	out.sort()
	return out


## The index in `steps` (zoom_steps) of the step nearest `radius` (the closer
## one on a tie).
static func nearest_zoom_step(radius: float, steps: Array[float]) -> int:
	var best := 0
	for i in steps.size():
		if absf(steps[i] - radius) < absf(steps[best] - radius):
			best = i
	return best


## The minimap's radius (meters) for a saved choice `setting` (meters, or null
## = never chosen): null keeps `default_radius` (data/minimap.cfg radius) as
## it is; a choice snaps to the nearest of `steps`, so a hand-edited file or
## changed steps never leave the minimap between them.
static func minimap_radius(setting: Variant, default_radius: float, steps: Array[float]) -> float:
	if not (setting is float or setting is int) or steps.is_empty():
		return default_radius
	return steps[nearest_zoom_step(float(setting), steps)]


## The radius one zoom step from `radius`: `zoom_in` = the next smaller step
## (closer), else the next larger one; the closest / farthest step stays.
## A radius between steps (a data default that isn't one) goes to the next
## step that way.
static func step_minimap_radius(radius: float, steps: Array[float], zoom_in: bool) -> float:
	if steps.is_empty():
		return radius
	if zoom_in:
		for i in range(steps.size() - 1, -1, -1):
			if steps[i] < radius - 0.001:
				return steps[i]
		return steps[0]
	for step in steps:
		if step > radius + 0.001:
			return step
	return steps[steps.size() - 1]


## Whether the minimap draws a ring at the view radius (players and enemies
## past it aren't known): only when the minimap reaches past it and its
## radius is at least `ring_from` meters (data/minimap.cfg view_ring_from; 0
## or less = never).
static func show_view_ring(radius_m: float, view_radius: float, ring_from: float) -> bool:
	return ring_from > 0.0 and radius_m >= ring_from and view_radius < radius_m


## inside / inside_square by the minimap's shape (`square`).
static func inside_frame(offset: Vector2, half: float, square: bool) -> bool:
	return inside_square(offset, half) if square else inside(offset, half)


## clamp_to_radius / clamp_to_square by the minimap's shape (`square`).
static func clamp_to_frame(offset: Vector2, half: float, square: bool) -> Vector2:
	return clamp_to_square(offset, half) if square else clamp_to_radius(offset, half)


## Where the frame's edge is in `direction` (a unit vector) from the centre:
## on the circle of `half`, or on the square of half side `half` (a compass
## mark on the rim).
static func frame_edge(direction: Vector2, half: float, square: bool) -> Vector2:
	var reach := maxf(absf(direction.x), absf(direction.y)) if square else direction.length()
	return direction * (half / reach) if reach > 0.0 else Vector2.ZERO


## The square frame's corners (clockwise from the top left) around `centre`.
static func square_points(centre: Vector2, half: float) -> PackedVector2Array:
	return PackedVector2Array([centre + Vector2(-half, -half), centre + Vector2(half, -half),
			centre + Vector2(half, half), centre + Vector2(-half, half)])


## Like clamp_to_radius for a rectangle `rect` (the full map's area).
static func clamp_to_rect(point: Vector2, rect: Rect2) -> Vector2:
	return point.clamp(rect.position, rect.end)


## The square of world (x, z) a map image covers: `bounds` made square around
## its centre (its longer side) and grown by `margin` meters on every side.
static func image_square(bounds: Rect2, margin: float) -> Rect2:
	var side := maxf(bounds.size.x, bounds.size.y) + margin * 2.0
	var centre := bounds.get_center()
	return Rect2(centre - Vector2(side, side) / 2.0, Vector2(side, side))


## World point `xz` as a texture coordinate (0..1 across `square`).
static func uv(xz: Vector2, square: Rect2) -> Vector2:
	return (xz - square.position) / square.size


## Pixels per meter that fit `square` (world) into a box of `box` pixels.
static func fit_scale(square: Rect2, box: Vector2) -> float:
	return minf(box.x / square.size.x, box.y / square.size.y)


## The full map's zoom after `steps` steps (wheel notches or key presses;
## negative = out) of `step` (a factor per step), kept within 1 (the whole map)
## and `zoom_max`. Values within 1% of 1 snap to 1.
static func step_zoom(zoom: float, steps: float, step: float, zoom_max: float) -> float:
	var out := clampf(zoom * pow(step, steps), 1.0, maxf(zoom_max, 1.0))
	return 1.0 if out < 1.01 else out


## The world (x, z) square the full map shows at `zoom` (1 = all of `square`):
## `square` shrunk by the zoom, centred on `focus` (you) but slid back inside
## `square` near its edges.
static func zoomed_square(square: Rect2, zoom: float, focus: Vector2) -> Rect2:
	var side := square.size / maxf(zoom, 1.0)
	var half := side / 2.0
	var low := square.position + half
	var high := square.end - half
	var centre := Vector2(clampf(focus.x, low.x, high.x), clampf(focus.y, low.y, high.y))
	return Rect2(centre - half, side)


## The focus (world x, z) the full map is really centred on at `zoom`: `focus`
## slid back so the shown square stays inside `square` (zoomed_square's centre).
static func clamp_focus(square: Rect2, zoom: float, focus: Vector2) -> Vector2:
	return zoomed_square(square, zoom, focus).get_center()


## The full map's focus after dragging it by `drag` panel pixels (the ground
## follows the cursor) in a panel box of `box` pixels, kept inside `square`.
static func pan_focus(square: Rect2, zoom: float, focus: Vector2, drag: Vector2, box: Vector2) -> Vector2:
	var view := zoomed_square(square, zoom, focus)
	return clamp_focus(square, zoom, view.get_center() - drag / fit_scale(view, box))


## The minimap's centre (world x, z) after dragging it by `drag` screen pixels
## (the ground follows the cursor), on a minimap centred on `focus`, turned by
## `yaw` (the screen drag is turned back into the world), at `scale` pixels
## per meter, `radius_m` meters from the centre to the rim. Kept inside
## `square` (the map picture's) like the full map (zoomed_square: the square
## of side 2 x radius_m around the centre stays inside it), except that an axis
## already past that limit (you stood near the map's edge when the drag began)
## isn't pulled in, only kept from going farther out: no jump on the first pixel.
static func pan_minimap(square: Rect2, radius_m: float, focus: Vector2, drag: Vector2, yaw: float,
		scale: float) -> Vector2:
	var moved := focus - drag.rotated(-yaw) / maxf(scale, 0.0001)
	var half := Vector2(radius_m, radius_m)
	var low := square.position + half
	var high := square.end - half
	var centre := square.get_center()
	if low.x > high.x:
		low.x = centre.x
		high.x = centre.x
	if low.y > high.y:
		low.y = centre.y
		high.y = centre.y
	return Vector2(clampf(moved.x, minf(low.x, focus.x), maxf(high.x, focus.x)),
			clampf(moved.y, minf(low.y, focus.y), maxf(high.y, focus.y)))


## Where the minimap's re-centre mark sits (canvas pixels): on the rim (the
## circle or the square of half side `half` around `centre`), bottom left.
static func recentre_mark(centre: Vector2, half: float, square: bool) -> Vector2:
	return centre + frame_edge(Vector2(-1.0, 1.0).normalized(), half, square)


## The full map's focus after zooming from `zoom` to `new_zoom` about panel
## point `point` (pixels from the box's top left, a box of `box` pixels): the
## world point under it stays under it, unless that would show past `square`
## (then slid back inside).
static func zoom_focus(square: Rect2, zoom: float, new_zoom: float, focus: Vector2, point: Vector2,
		box: Vector2) -> Vector2:
	var view := zoomed_square(square, zoom, focus)
	var fraction := Vector2(point.x / maxf(box.x, 1.0), point.y / maxf(box.y, 1.0))
	var world := view.position + fraction * view.size
	var side := square.size / maxf(new_zoom, 1.0)
	return clamp_focus(square, new_zoom, world - fraction * side + side / 2.0)


## Where the full map (M) goes on a screen (canvas) of `screen` pixels: the
## map square, framed by `padding` with a title row of `title_height` over
## it, and its legend, a panel of `legend` pixels (its content's size) `gap`
## pixels to the right of the frame. The two together are centred and take at
## most `fraction` of the screen's height and width; when they don't fit, the
## map square shrinks (never below `min_side`), the legend keeps its size.
## The legend's top is the frame's top and it is at most as tall as the frame.
## Returns {"map": Rect2 (the square), "frame": Rect2 (the map's window:
## square + padding + title), "legend": Rect2}.
static func full_map_layout(screen: Vector2, fraction: float, title_height: float, padding: float,
		gap: float, legend: Vector2, min_side := 100.0) -> Dictionary:
	var by_height := screen.y * fraction - title_height - padding * 2.0
	var by_width := screen.x * fraction - padding * 2.0 - gap - legend.x
	var side := maxf(floorf(minf(by_height, by_width)), min_side)
	var frame_size := Vector2(side + padding * 2.0, side + padding * 2.0 + title_height)
	var total_width := frame_size.x + gap + legend.x
	var top_left := (Vector2((screen.x - total_width) / 2.0, (screen.y - frame_size.y) / 2.0)).round()
	var frame := Rect2(top_left, frame_size)
	var map := Rect2(top_left + Vector2(padding, padding + title_height), Vector2(side, side))
	var legend_rect := Rect2(Vector2(frame.end.x + gap, frame.position.y),
			Vector2(legend.x, minf(legend.y, frame_size.y)))
	return {"map": map, "frame": frame, "legend": legend_rect}


## World point `xz` in a panel box of `box` pixels showing world square `view`
## (pixels from the box's top left, north up).
static func to_panel(xz: Vector2, view: Rect2, box: Vector2) -> Vector2:
	return (xz - view.position) * fit_scale(view, box)


## How much bigger the full map's icons draw at `zoom`: zoom ^ `growth`, at
## most `max_scale` (and never below 1).
static func icon_scale(zoom: float, growth: float, max_scale: float) -> float:
	return clampf(pow(maxf(zoom, 1.0), growth), 1.0, maxf(max_scale, 1.0))


## Points around a circle of `radius` at `centre` (a polygon of `sides` sides,
## first point straight up).
static func circle_points(centre: Vector2, radius: float, sides: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in sides:
		out.append(centre + Vector2(0.0, -radius).rotated(TAU * i / sides))
	return out


## Groups enemy spawns into the spots they stand at. `spawns`: Dictionaries
## {pos (Vector2 x, z), kind, camp (String, "" = none)}. Spawns with the same
## camp are one group; ones without a camp join the first group of their kind
## (and no camp) whose first spawn is within `merge` meters, else start one.
## Returns, in order of each group's first spawn: {pos (the spawns' average),
## kind, count, reach (meters from pos to its farthest spawn)}.
static func group_spawns(spawns: Array, merge: float) -> Array[Dictionary]:
	var groups: Array[Dictionary] = []
	var members: Array[PackedVector2Array] = []
	var camps := PackedStringArray()
	for spawn: Dictionary in spawns:
		var pos: Vector2 = spawn["pos"]
		var kind := String(spawn["kind"])
		var camp := String(spawn.get("camp", ""))
		var found := -1
		for i in groups.size():
			if camps[i] != camp:
				continue
			if not camp.is_empty() or (groups[i]["kind"] == kind and members[i][0].distance_to(pos) <= merge):
				found = i
				break
		if found < 0:
			found = groups.size()
			groups.append({"kind": kind})
			members.append(PackedVector2Array())
			camps.append(camp)
		members[found].append(pos)
	for i in groups.size():
		var sum := Vector2.ZERO
		for pos in members[i]:
			sum += pos
		var middle := sum / float(members[i].size())
		var reach := 0.0
		for pos in members[i]:
			reach = maxf(reach, middle.distance_to(pos))
		groups[i]["pos"] = middle
		groups[i]["count"] = members[i].size()
		groups[i]["reach"] = reach
	return groups


## Where a name of `text` size goes for a mark at `mark` reaching `reach` px:
## centred under it, else over it, else row by row further down, whichever is
## first clear of the rects `taken` (under it if six rows are all taken).
static func free_label(mark: Vector2, reach: float, text: Vector2, taken: Array[Rect2]) -> Rect2:
	var under := Rect2(mark + Vector2(-text.x * 0.5, reach), text)
	var spots: Array[Rect2] = [under, Rect2(mark - Vector2(text.x * 0.5, reach + text.y), text)]
	for row in range(1, 6):
		spots.append(Rect2(under.position + Vector2(0.0, text.y * row), text))
	for spot in spots:
		if not taken.any(func(other: Rect2) -> bool: return other.intersects(spot)):
			return spot
	return under
