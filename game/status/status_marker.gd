class_name StatusMarker
extends MeshInstance3D
## Client look of a mark status (a status with marker_color: Sapped): a ring of
## glowing segments turning around the owner's body while it carries the
## status, and a quick outward pop when it ends early (used up by the
## applier's hit, or cleansed) rather than running out. Cosmetic only; the
## owner (Player / Enemy) calls show_for with its drawn statuses.

const SEGMENTS := 6
## Fraction of each segment's arc that is drawn (the rest is the gap).
const ARC_FILL := 0.6
## Height of the band (m).
const BAND_HEIGHT := 0.3
## Turning speed (radians/s) and the brightness pulse (cycles/s).
const TURN_SPEED := 1.8
const PULSE_SPEED := 1.6
## Seconds the pop takes, and how much wider the ring gets in it.
const POP_TIME := 0.35
const POP_SCALE := 2.0
## A mark gone with more than this many seconds left ended early (a pop);
## less is just the time running out (snapshots come a few ticks apart).
const EARLY_END := 0.25

var _mesh := ImmediateMesh.new()
var _material: StandardMaterial3D
## The status shown (index into StatusDefs), or -1.
var _index := -1
var _color := Color.WHITE
## Ticks the shown status had left when last seen.
var _last_ticks_left := 0
## Seconds left of a pop, 0 = none.
var _pop_left := 0.0
var _age := 0.0


## at_height: the ring's height over the owner's feet (m); radius: its size (m).
func setup(at_height: float, radius: float) -> void:
	position = Vector3(0.0, at_height, 0.0)
	mesh = _mesh
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_build(radius)
	visible = false


## Shows the first status in `statuses` that has a marker (or pops / hides it
## when it's gone). Call whenever the drawn statuses change (every frame is fine).
func show_for(statuses: StatusEffects, defs: StatusDefs) -> void:
	var index := marked_index(statuses, defs)
	if index >= 0:
		if index != _index:
			_color = defs.get_def(index).marker_color
			_material = ShockRingVisual._material(_color)
			material_override = _material
		_index = index
		_last_ticks_left = statuses.ticks_left(index)
		_pop_left = 0.0
		scale = Vector3.ONE
		visible = true
	elif _index >= 0:
		_index = -1
		if ended_early(_last_ticks_left, Engine.physics_ticks_per_second):
			_pop_left = POP_TIME
		else:
			visible = false


func _process(delta: float) -> void:
	if not visible or _material == null:
		return
	_age += delta
	rotation.y = _age * TURN_SPEED
	if _pop_left > 0.0:
		_pop_left -= delta
		var t := 1.0 - maxf(0.0, _pop_left) / POP_TIME
		scale = Vector3(lerpf(1.0, POP_SCALE, t), lerpf(1.0, 0.4, t), lerpf(1.0, POP_SCALE, t))
		_material.albedo_color = Color(_color.lightened(0.4), 1.0 - t)
		_material.emission_energy_multiplier = 2.0
		if _pop_left <= 0.0:
			visible = false
			scale = Vector3.ONE
		return
	var pulse := 0.5 + 0.5 * sin(_age * TAU * PULSE_SPEED)
	_material.albedo_color = Color(_color, lerpf(0.65, 1.0, pulse))
	_material.emission_energy_multiplier = lerpf(0.5, 1.4, pulse)


## The index of the first status in `statuses` with a marker, or -1.
static func marked_index(statuses: StatusEffects, defs: StatusDefs) -> int:
	for e in statuses.entries:
		var def := defs.get_def(e.status)
		if def and def.marker_color.a > 0.0:
			return e.status
	return -1


## True when a status last seen with ticks_left left went before running out.
static func ended_early(ticks_left: int, ticks_per_second: int) -> bool:
	return ticks_left > EARLY_END * ticks_per_second


## Segments of a vertical band around the body, bright in the middle of the
## band and fading to its top and bottom edges.
func _build(radius: float) -> void:
	_mesh.clear_surfaces()
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := 6
	var half := BAND_HEIGHT / 2.0
	for s in SEGMENTS:
		var start := TAU * s / SEGMENTS
		var arc := TAU / SEGMENTS * ARC_FILL
		for i in steps:
			var a := start + arc * i / steps
			var b := start + arc * (i + 1) / steps
			var pa := Vector3(sin(a), 0.0, cos(a)) * radius
			var pb := Vector3(sin(b), 0.0, cos(b)) * radius
			for side: float in [1.0, -1.0]:
				var edge := Vector3(0.0, half * side, 0.0)
				_triangle(pa, pb, pb + edge, Color.WHITE, Color.WHITE, Color(1, 1, 1, 0))
				_triangle(pa, pb + edge, pa + edge, Color.WHITE, Color(1, 1, 1, 0), Color(1, 1, 1, 0))
	_mesh.surface_end()


func _triangle(a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color) -> void:
	for v: Array in [[a, ca], [b, cb], [c, cc]]:
		_mesh.surface_set_color(v[1])
		_mesh.surface_set_normal(Vector3(v[0].x, 0.0, v[0].z).normalized())
		_mesh.surface_add_vertex(v[0])
