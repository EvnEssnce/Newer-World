class_name AttackAreaVisual
extends MeshInstance3D
## The area the local player's own melee attack or ability reaches, drawn on the
## ground while it runs (client, cosmetic; Player._show; data/combat.cfg
## [attack_area], the settings panel's "Show the area your attacks hit"). It
## reads like the bosses' warning circles: an outline at the attack's reach and
## a fill growing out to it through the windup, bright while a hit window is
## open, then a quick fade.
##
## The shape is the attack's own hitbox (AttackParams): a box ahead, a circle,
## or a cone (`arc`). Attacks with nothing of the kind draw nothing: throws and
## shots, and aimed beams, which are already drawn along their line. A target
## is hit when its body touches the area, so about half a meter past the edge.
## The mesh follows the terrain under it. The shape and strengths are pure,
## unit tested (tests/test_attack_area.gd).

## Outline points of a full circle (a cone gets its share), and the longest
## stretch between two points of a box's outline (m).
const CIRCLE_POINTS := 40
const BOX_STEP := 0.6
## The fill's rings, as fractions of the way from the anchor to the edge.
const FILL_RINGS: Array[float] = [0.0, 0.5, 1.0]
## Metres it floats over the ground, and how far above the terrain the feet
## must stand for it to lie flat at their height instead (a crate, a floor).
const LIFT := 0.07
const PROP_HEIGHT := 0.35
## Frames it is drawn invisibly after joining, so its shader is compiled
## before the first swing.
const PREWARM_FRAMES := 3

var _mesh := ImmediateMesh.new()
var _prewarm := PREWARM_FRAMES


func _init() -> void:
	mesh = _mesh
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	material_override = m


## Draws `attack` (null = none) at `tick` from its start (fractional; negative
## = none) for a body drawn with its feet at `feet`, facing `yaw`. `grounded`:
## standing on something. `map` gives the ground's height (null = flat at the feet).
func update(attack: AttackParams, tick: float, feet: Vector3, yaw: float, grounded: bool,
		map: GameMap) -> void:
	var tps := float(Engine.physics_ticks_per_second)
	var look := Vector3.ZERO
	if attack != null and tick >= 0.0 and draws(attack) and PlayerSettings.current().attack_areas_or(
			bool(Tuning.get_value("combat", "attack_area", "enabled"))):
		look = strengths(attack, tick, float(Tuning.get_value("combat", "attack_area", "fade")) * tps)
	if look == Vector3.ZERO:
		visible = _prewarm > 0
		if visible:
			_prewarm -= 1
			global_position = feet
			_draw_prewarm()
		return
	visible = true
	global_position = Vector3(feet.x, 0.0, feet.z)
	_rebuild(outline(attack), look, feet, yaw, grounded, map)


## True for an attack whose hitbox has an area on the ground to show.
static func draws(attack: AttackParams) -> bool:
	return (attack.shape != AttackParams.SHAPE_NONE and attack.hitbox_range > 0.0
			and not attack.aimed_beam)


## The edge of `attack`'s hitbox seen from above, in meters from the attacker's
## center: x to their right, y straight ahead. Every point can be reached in a
## straight line from the center without leaving the area. An all-round circle
## closes on itself (first point = last); a box or cone ends back at the center.
static func outline(attack: AttackParams) -> PackedVector2Array:
	var points := PackedVector2Array()
	var reach := attack.hitbox_range
	if attack.shape == AttackParams.SHAPE_RADIAL:
		var arc := attack.hitbox_arc if attack.hitbox_arc > 0.0 else TAU
		var steps := maxi(3, ceili(CIRCLE_POINTS * arc / TAU))
		if arc < TAU:
			points.append(Vector2.ZERO)
		for i in steps + 1:
			var angle := -arc / 2.0 + arc * i / steps
			points.append(Vector2(sin(angle), cos(angle)) * reach)
		if arc < TAU:
			points.append(Vector2.ZERO)
		return points
	var half := attack.hitbox_width / 2.0
	var corners := PackedVector2Array([Vector2.ZERO, Vector2(-half, 0.0), Vector2(-half, reach),
			Vector2(half, reach), Vector2(half, 0.0), Vector2.ZERO])
	points.append(corners[0])
	for i in range(1, corners.size()):
		var steps := maxi(1, ceili(corners[i - 1].distance_to(corners[i]) / BOX_STEP))
		for s in range(1, steps + 1):
			points.append(corners[i - 1].lerp(corners[i], float(s) / steps))
	return points


## How it looks at `tick` of `attack`: x = how far the fill has grown (0..1), y
## = how live it is (0 = winding up, 1 = a hit window is open), z = the whole
## thing's strength (it fades over `fade_ticks` after the last window). Zero =
## nothing to draw. Between two windows it is only as bright as in the windup.
static func strengths(attack: AttackParams, tick: float, fade_ticks: float) -> Vector3:
	if tick < attack.windup_ticks:
		return Vector3(clampf(tick / attack.windup_ticks, 0.0, 1.0), 0.0, 1.0)
	var past := tick - attack.recovery_start_tick()
	if past < 0.0:
		return Vector3(1.0, 1.0 if attack.window_at(floori(tick)) >= 0 else 0.0, 1.0)
	if past >= fade_ticks:
		return Vector3.ZERO
	return Vector3(1.0, 1.0 - past / fade_ticks, 1.0 - past / fade_ticks)


func _rebuild(edge: PackedVector2Array, look: Vector3, feet: Vector3, yaw: float, grounded: bool,
		map: GameMap) -> void:
	var tint: Color = Tuning.get_value("combat", "attack_area", "color")
	var edge_alpha := look.z * lerpf(_strength("edge"), _strength("edge_active"), look.y)
	var fill_alpha := look.z * lerpf(_strength("fill"), _strength("fill_active"), look.y)
	var width := _strength("edge_width")
	var flat := map == null or (grounded and feet.y - map.ground_height(feet.x, feet.z) > PROP_HEIGHT)
	# Wading, it lies on the water instead of the bed.
	var level := feet.y if flat else -INF
	if not flat and map.terrain:
		var water := WaterLevel.surface_on(map.terrain.shape(), map.terrain.global_position.y,
				feet.x, feet.z)
		level = water if not is_nan(water) else -INF
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	var ahead := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var place := func(p: Vector2) -> Vector3:
		var at := right * p.x + ahead * p.y
		at.y = level if flat else maxf(level, map.ground_height(feet.x + at.x, feet.z + at.z))
		at.y += LIFT
		return at

	_mesh.clear_surfaces()
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	# The fill: rings from the center out, stronger toward the edge.
	var inner := PackedVector3Array()
	for ring in FILL_RINGS.size():
		var outer := PackedVector3Array()
		if FILL_RINGS[ring] == 0.0:  # one point: look its ground up once
			outer.resize(edge.size())
			outer.fill(place.call(Vector2.ZERO))
		else:
			for p in edge:
				outer.append(place.call(p * FILL_RINGS[ring] * look.x))
		if ring > 0:
			_strip(inner, outer, Color(tint, fill_alpha * FILL_RINGS[ring - 1]),
					Color(tint, fill_alpha * FILL_RINGS[ring]))
		inner = outer
	# The outline, always at the full reach, `width` wide inward.
	var line := PackedVector3Array()
	var inside := PackedVector3Array()
	for i in edge.size():
		line.append(place.call(edge[i]))
		var in_by := _inward(edge, i) * width
		inside.append(line[i] + right * in_by.x + ahead * in_by.y)
	_strip(inside, line, Color(tint, edge_alpha), Color(tint, edge_alpha))
	_mesh.surface_end()


## The unit direction into the area at point i of `edge` (which runs clockwise
## seen from above, y ahead). Zero at a repeated point.
static func _inward(edge: PackedVector2Array, i: int) -> Vector2:
	var before := edge[i - 1] if i > 0 else edge[edge.size() - 2]
	var after := edge[i + 1] if i < edge.size() - 1 else edge[1]
	var along := (after - before).normalized()
	return Vector2(along.y, -along.x)


func _strip(a: PackedVector3Array, b: PackedVector3Array, ca: Color, cb: Color) -> void:
	for i in range(1, a.size()):
		for corner: Array in [[a[i - 1], ca], [b[i - 1], cb], [b[i], cb],
				[a[i - 1], ca], [b[i], cb], [a[i], ca]]:
			_mesh.surface_set_color(corner[1])
			_mesh.surface_add_vertex(corner[0])


func _draw_prewarm() -> void:
	_mesh.clear_surfaces()
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for corner: Vector3 in [Vector3.ZERO, Vector3(0.1, 0.0, 0.0), Vector3(0.0, 1.0, 0.0)]:
		_mesh.surface_set_color(Color(1.0, 1.0, 1.0, 0.0))
		_mesh.surface_add_vertex(corner)
	_mesh.surface_end()


static func _strength(key: String) -> float:
	return float(Tuning.get_value("combat", "attack_area", key))
