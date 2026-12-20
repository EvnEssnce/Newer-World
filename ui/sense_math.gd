class_name SenseMath
extends RefCounted
## The quest sense arc (data/quests.cfg objectives with "sense", data/
## minimap.cfg [sense]): how warm a sense point feels from where you stand and
## where the camera looks, and the arc's look at that warmth. Warmth runs from
## 0 (cold: facing away, far off) to 1 (warm: facing it, close):
## facing_share x facing + (1 - facing_share) x nearness, each part linear and
## clamped (facing: 1 looking straight at it, 0 at cold_angle or more off;
## nearness: 1 within near_distance, 0 at max_distance or farther). Pure apart
## from draw_arc (client drawing: the minimap's rim, the full map round your
## arrow). Nothing is sent: the client reads its own quest copy
## (QuestRules.sense_points).


## The [sense] tuning (drawing only).
class Style:
	extends RefCounted
	var cold_color := Color(0.35, 0.6, 1.0)
	## The colour halfway (warmth 0.5), so the blend doesn't pass through grey.
	var mid_color := Color(0.92, 0.9, 0.82)
	var warm_color := Color(1.0, 0.55, 0.15)
	## Degrees off the camera's look at which facing counts nothing.
	var cold_angle := 150.0
	## Meters: nearness is whole within this, nothing from max_distance.
	var near_distance := 25.0
	var max_distance := 450.0
	## 0..1: facing's part of the warmth.
	var facing_share := 0.6
	## Degrees of rim covered, cold and warm.
	var arc_cold := 26.0
	var arc_warm := 48.0
	## Pixels: line width, cold and warm.
	var width_cold := 3.0
	var width_warm := 6.0
	var alpha_cold := 0.55
	var alpha_warm := 1.0
	## Pixels wider, and the opacity factor, of the glow under the arc.
	var glow_width := 7.0
	var glow_alpha := 0.3
	## Pulses per second at full warmth (a quarter of it cold), and how far
	## the pulse dims (0..1).
	var pulse_rate := 1.2
	var pulse_depth := 0.3
	## Pixels from your arrow to the full map's arc (times its icon scale).
	var full_map_radius := 26.0


static var _current: Style
static var _current_version := -1


## The game's [sense] tuning, loaded again when Tuning.version moves.
static func current() -> Style:
	if _current == null or _current_version != Tuning.version:
		_current_version = Tuning.version
		_current = from_tuning()
	return _current


static func from_tuning() -> Style:
	var style := Style.new()
	var read := func(key: String, fallback: Variant) -> Variant:
		return Tuning.get_optional("minimap", "sense", key, fallback)
	style.cold_color = read.call("cold_color", style.cold_color)
	style.mid_color = read.call("mid_color", style.mid_color)
	style.warm_color = read.call("warm_color", style.warm_color)
	for key: String in ["cold_angle", "near_distance", "max_distance", "facing_share", "arc_cold",
			"arc_warm", "width_cold", "width_warm", "alpha_cold", "alpha_warm", "glow_width",
			"glow_alpha", "pulse_rate", "pulse_depth", "full_map_radius"]:
		style.set(key, float(read.call(key, style.get(key))))
	return style


## The unit (x, z) direction a camera of yaw `yaw` looks along (Godot's
## rotation.y: 0 = north, -Z; positive = turned left).
static func look_direction(yaw: float) -> Vector2:
	return Vector2(-sin(yaw), -cos(yaw))


## 1 looking straight at `point` from `me` with camera yaw `yaw`, falling
## linearly to 0 at `cold_angle` degrees off (or more). Standing on the point:
## 1 (every way is toward it).
static func facing(me: Vector2, yaw: float, point: Vector2, cold_angle: float) -> float:
	var to_point := point - me
	if to_point.length_squared() < 0.0001:
		return 1.0
	var off := absf(look_direction(yaw).angle_to(to_point))
	if cold_angle <= 0.0:
		return 1.0 if off <= 0.0001 else 0.0
	return clampf(1.0 - rad_to_deg(off) / cold_angle, 0.0, 1.0)


## 1 within `near` meters of the point (horizontal), 0 at `far` or farther,
## linear between.
static func nearness(distance: float, near: float, far: float) -> float:
	if distance <= near:
		return 1.0
	if far <= near:
		return 0.0
	return clampf(1.0 - (distance - near) / (far - near), 0.0, 1.0)


## How warm sense point `point` feels (0..1) from `me` with camera yaw `yaw`.
static func warmth(me: Vector2, yaw: float, point: Vector2, style: Style) -> float:
	var share := clampf(style.facing_share, 0.0, 1.0)
	var near := nearness(me.distance_to(point), style.near_distance, style.max_distance)
	return clampf(share * facing(me, yaw, point, style.cold_angle) + (1.0 - share) * near, 0.0, 1.0)


## The arc's colour at `warmth` (cold to mid at 0.5 to warm, opacity
## alpha_cold to alpha_warm), before the pulse.
static func color(warmth: float, style: Style) -> Color:
	var w := clampf(warmth, 0.0, 1.0)
	var c := style.cold_color.lerp(style.mid_color, w * 2.0) if w < 0.5 \
			else style.mid_color.lerp(style.warm_color, w * 2.0 - 1.0)
	c.a = lerpf(style.alpha_cold, style.alpha_warm, w)
	return c


## The brightness factor (1 - pulse_depth .. 1) at `time` s for `warmth`:
## warm arcs pulse at pulse_rate, cold ones at a quarter of it.
static func pulse(time: float, warmth: float, style: Style) -> float:
	var rate := style.pulse_rate * lerpf(0.25, 1.0, clampf(warmth, 0.0, 1.0))
	if rate <= 0.0 or style.pulse_depth <= 0.0:
		return 1.0
	var wave := 0.5 + 0.5 * sin(time * TAU * rate)
	return 1.0 - clampf(style.pulse_depth, 0.0, 1.0) * wave


## Degrees of rim the arc covers at `warmth`.
static func arc_degrees(warmth: float, style: Style) -> float:
	return lerpf(style.arc_cold, style.arc_warm, clampf(warmth, 0.0, 1.0))


## Draws one sense arc on `canvas`: centred on map direction `direction`
## (pixels, any length; the map's own turn already applied) along the frame
## of half-size `half` round `centre` (a circle, or the square's edge), at
## `warmth`, pulsing with `time` s. `scale` multiplies its widths.
static func draw_arc(canvas: CanvasItem, centre: Vector2, half: float, direction: Vector2, warmth: float,
		style: Style, square: bool, time: float, scale: float = 1.0) -> void:
	if direction.length_squared() < 0.0001:
		direction = Vector2(0, -1)
	var w := clampf(warmth, 0.0, 1.0)
	var span := deg_to_rad(arc_degrees(w, style))
	var points := PackedVector2Array()
	var steps := 16
	for i in steps + 1:
		var turn := -span / 2.0 + span * i / steps
		points.append(centre + MinimapMath.frame_edge(direction.normalized().rotated(turn), half, square))
	var c := color(w, style)
	c.a *= pulse(time, w, style)
	var width := lerpf(style.width_cold, style.width_warm, w) * scale
	if style.glow_width > 0.0 and style.glow_alpha > 0.0:
		canvas.draw_polyline(points, Color(c, c.a * style.glow_alpha), width + style.glow_width * scale, true)
	canvas.draw_polyline(points, c, width, true)
