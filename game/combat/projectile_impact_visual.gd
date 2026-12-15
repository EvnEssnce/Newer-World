class_name ProjectileImpactVisual
extends MeshInstance3D
## A projectile's impact burst (client only, cosmetic; ProjectileSystem adds
## one where the server said a projectile stopped or bounced): a white-hot
## flash and streaking sparks in the kind's impact colour (a hit, a bounce),
## or a dust puff with a few sparks (a wall or the ground). Rebuilt every frame
## as a few camera-facing triangles in one ImmediateMesh (unshaded vertex
## colours, alpha blended; sparks drawn over the dust), then frees itself. The rules
## (style, size, directions, curves) are ProjectileImpact's.

## Spark width, a fraction of the burst's size.
const SPARK_WIDTH := 0.06
## Dust blob radius at the start and the end, fractions of the size.
const DUST_START := 0.22
const DUST_END := 0.5
## Corners of a flash star / a dust blob.
const FLASH_POINTS := 8
const DUST_SIDES := 6

static var _spark_material: StandardMaterial3D
static var _dust_material: StandardMaterial3D

var _style := ProjectileImpact.NONE
var _settings: ProjectileImpact.Settings
var _color := Color.WHITE
var _dust := Color.WHITE
var _size := 1.0
var _duration := 1.0
var _sparks: Array[Vector3] = []
var _dust_dirs: Array[Vector3] = []
var _age := 0.0
## 0 for the invisible warm-up copies (prewarm_looks).
var _alpha := 1.0
var _spark_mesh := ImmediateMesh.new()
var _dust_mesh: ImmediateMesh
var _dust_instance: MeshInstance3D


## A burst of `style` at `at` for kind `p`; `velocity` = its flight when it
## stopped (sparks fly back out of it); `seed` from ProjectileImpact.seed_for.
func setup(style: String, p: ProjectileParams, at: Vector3, velocity: Vector3, seed: int,
		s: ProjectileImpact.Settings) -> void:
	_style = style
	_settings = s
	_color = p.impact_color
	_dust = s.dust_color.lerp(Color(p.color, s.dust_color.a), s.dust_tint)
	_size = ProjectileImpact.size_for(p, s) * ProjectileImpact.scale_for(style, s)
	_duration = maxf(ProjectileImpact.duration_for(style, s), 0.01)
	position = ProjectileImpact.impact_point(p, at)
	_sparks = ProjectileImpact.spark_directions(seed,
			ProjectileImpact.spark_count_for(style, s), ProjectileImpact.away_from(velocity),
			s.spark_spread)
	mesh = _spark_mesh
	material_override = _spark_mat()
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if style == ProjectileImpact.DUST:
		_dust_dirs = ProjectileImpact.dust_directions(seed, s.dust_count)
		_dust_mesh = ImmediateMesh.new()
		_dust_instance = MeshInstance3D.new()
		_dust_instance.mesh = _dust_mesh
		_dust_instance.material_override = _dust_mat()
		_dust_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_dust_instance)


func _process(delta: float) -> void:
	_age += delta
	var t := _age / _duration
	if t >= 1.0 and _alpha > 0.0:
		queue_free()
		return
	_rebuild(minf(t, 0.99))


func _rebuild(t: float) -> void:
	var camera := get_viewport().get_camera_3d()
	var to_camera := (camera.global_position - global_position).normalized() if camera \
			else Vector3.BACK
	var cam_basis := camera.global_basis if camera else Basis.IDENTITY
	var right := cam_basis.x
	var up := cam_basis.y
	var alpha := ProjectileImpact.fade(t) * _alpha
	_spark_mesh.clear_surfaces()
	# The flash: a star facing the camera, white in the middle (not for dust).
	var flash := ProjectileImpact.flash_size(t) * _size * _settings.flash_scale * 0.5
	var has_flash := _style != ProjectileImpact.DUST and flash > 0.0
	if has_flash or not _sparks.is_empty():
		_spark_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		_draw_sparks(t, flash if has_flash else 0.0, right, up, to_camera, alpha)
		_spark_mesh.surface_end()
	if _dust_mesh == null:
		return
	_dust_mesh.clear_surfaces()
	if _dust_dirs.is_empty():
		return
	# Dust: soft blobs drifting out and up, growing as they fade.
	_dust_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var travel := ProjectileImpact.dust_travel(t) * _duration
	var radius := _size * lerpf(DUST_START, DUST_END, t)
	var middle := Color(_dust, _dust.a * alpha)
	var edge := Color(_dust, 0.0)
	for dir in _dust_dirs:
		var center := (dir * _settings.dust_speed + Vector3.UP * _settings.dust_rise) * _size * travel \
				+ Vector3.UP * radius * 0.5
		for i in DUST_SIDES:
			var a := TAU * i / DUST_SIDES
			var b := TAU * (i + 1) / DUST_SIDES
			_tri(_dust_mesh, center, center + (right * cos(a) + up * sin(a)) * radius,
					center + (right * cos(b) + up * sin(b)) * radius, middle, edge, edge)
	_dust_mesh.surface_end()


func _draw_sparks(t: float, flash: float, right: Vector3, up: Vector3, to_camera: Vector3,
		alpha: float) -> void:
	if flash > 0.0:
		var core := Color(1.0, 1.0, 1.0, alpha)
		var rim := Color(_color, alpha * 0.5)
		for i in FLASH_POINTS:
			var a := TAU * i / FLASH_POINTS
			var b := TAU * (i + 1) / FLASH_POINTS
			var ra := flash * (1.0 if i % 2 == 0 else 0.55)
			var rb := flash * (1.0 if (i + 1) % 2 == 0 else 0.55)
			_tri(_spark_mesh, Vector3.ZERO, (right * cos(a) + up * sin(a)) * ra,
					(right * cos(b) + up * sin(b)) * rb, core, rim, rim)
	# Sparks: thin streaks along their flight, bright at the head.
	var time := t * _duration
	var speed := _settings.spark_speed * _size
	var width := _size * SPARK_WIDTH
	var head_color := Color(_color.lightened(0.25), alpha)
	var tail_color := Color(_color, 0.0)
	for dir in _sparks:
		var head := ProjectileImpact.spark_offset(dir, speed, _settings.spark_gravity, time)
		var tail := ProjectileImpact.spark_offset(dir, speed, _settings.spark_gravity,
				maxf(0.0, time - _settings.spark_streak))
		var along := head - tail
		var side := along.cross(to_camera)
		side = side.normalized() * width if not side.is_zero_approx() else right * width
		_tri(_spark_mesh, head + side, head - side, tail, head_color, head_color, tail_color)


static func _tri(m: ImmediateMesh, a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color,
		cc: Color) -> void:
	for v: Array in [[a, ca], [b, cb], [c, cc]]:
		m.surface_set_color(v[1])
		m.surface_add_vertex(v[0])


static func _spark_mat() -> StandardMaterial3D:
	if _spark_material == null:
		_spark_material = StandardMaterial3D.new()
		_spark_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_spark_material.vertex_color_use_as_albedo = true
		_spark_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_spark_material.render_priority = 1
		_spark_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _spark_material


static func _dust_mat() -> StandardMaterial3D:
	if _dust_material == null:
		_dust_material = StandardMaterial3D.new()
		_dust_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_dust_material.vertex_color_use_as_albedo = true
		_dust_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_dust_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _dust_material


## Client: an invisible (alpha 0) spark burst and dust puff that never end, for
## ProjectileSystem's warm-up to draw for a few frames at load, so the first
## impact doesn't compile their shaders mid-fight.
static func prewarm_looks() -> Node3D:
	var root := Node3D.new()
	var p := ProjectileParams.new()
	for style in [ProjectileImpact.SPARK, ProjectileImpact.DUST]:
		var look := ProjectileImpactVisual.new()
		look.setup(style, p, Vector3.ZERO, Vector3.FORWARD, 1, ProjectileImpact.tuned())
		look._alpha = 0.0
		root.add_child(look)
	return root
