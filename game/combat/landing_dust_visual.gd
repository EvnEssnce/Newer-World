class_name LandingDustVisual
extends MeshInstance3D
## A leap's landing kick-up (client only, cosmetic; Player._landing_dust adds
## one where a listed leap lands): a ring of soft dust puffs blown outward
## along the ground, growing and fading, and a few pebbles thrown up that come
## down and stay put. Rebuilt every frame as camera-facing triangles in one
## ImmediateMesh (unshaded vertex colours, alpha blended, the same material
## settings as ProjectileImpactVisual's dust), then frees itself. The rules
## (when, size, directions, curves) are LandingDust's.

## Corners of a dust blob.
const PUFF_SIDES := 7
## A puff's dense core: this fraction of its radius, at this share of its
## opacity; it thins to nothing at the edge.
const CORE := 0.55
const CORE_ALPHA := 0.8

static var _material: StandardMaterial3D

var _settings: LandingDust.Settings
var _scale := 1.0
var _dust := Color.WHITE
var _puffs: Array[Vector3] = []
var _factors: Array[Vector2] = []
var _pebbles: Array[Vector3] = []
var _age := 0.0
## 0 for the invisible warm-up copy (prewarm_look).
var _alpha := 1.0
var _mesh := ImmediateMesh.new()


## A burst at `at` (the landing point on the ground) for a slam of
## `hit_radius` m; `ground` = the ground's colour there (alpha 0 = unknown);
## `seed` from LandingDust.seed_for; `ability_id` for [landing_dust] sizes.
func setup(at: Vector3, hit_radius: float, ground: Color, seed: int,
		s: LandingDust.Settings, ability_id := "") -> void:
	_settings = s
	_scale = LandingDust.scale_for(hit_radius, s, ability_id)
	_dust = LandingDust.dust_color(ground, s)
	_puffs = LandingDust.puff_directions(seed, s.puff_count)
	_factors = LandingDust.puff_factors(seed, s.puff_count, s.puff_jitter)
	_pebbles = LandingDust.pebble_directions(seed, s.pebble_count, s.pebble_angle)
	position = at + Vector3.UP * 0.05
	mesh = _mesh
	material_override = _mat()
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _process(delta: float) -> void:
	_age += delta
	var t := _age / maxf(_settings.duration, 0.01)
	if t >= 1.0 and _alpha > 0.0:
		queue_free()
		return
	_rebuild(minf(t, 0.99))


func _rebuild(t: float) -> void:
	var camera := get_viewport().get_camera_3d()
	var cam_basis := camera.global_basis if camera else Basis.IDENTITY
	var right := cam_basis.x
	var up := cam_basis.y
	var alpha := LandingDust.fade(t) * _alpha
	_mesh.clear_surfaces()
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	# Dust: soft blobs blown out along the ground, sitting on it.
	var middle := Color(_dust, _dust.a * alpha)
	var core := Color(_dust, _dust.a * alpha * CORE_ALPHA)
	var edge := Color(_dust, 0.0)
	for i in _puffs.size():
		var radius := LandingDust.puff_radius(t, _factors[i].y, _scale, _settings)
		var center := LandingDust.puff_center(_puffs[i], t, _factors[i].x, _scale, _settings) \
				+ Vector3.UP * radius * 0.6
		# A dense core out to CORE of the radius, then soft to the edge.
		for k in PUFF_SIDES:
			var a := TAU * k / PUFF_SIDES
			var b := TAU * (k + 1) / PUFF_SIDES
			var da := right * cos(a) + up * sin(a)
			var db := right * cos(b) + up * sin(b)
			_tri(center, center + da * radius * CORE, center + db * radius * CORE,
					middle, core, core)
			_tri(center + da * radius * CORE, center + da * radius, center + db * radius,
					core, edge, edge)
			_tri(center + da * radius * CORE, center + db * radius, center + db * radius * CORE,
					core, edge, core)
	# Pebbles: small tumbling chips, drawn over the dust, fading only at the end.
	var time := t * _settings.duration
	var pebble_alpha := clampf((1.0 - t) / 0.3, 0.0, 1.0) * _alpha
	var rock := Color(_settings.pebble_color, _settings.pebble_color.a * pebble_alpha)
	var size := _settings.pebble_size * _scale * 0.5
	for i in _pebbles.size():
		var at := LandingDust.pebble_offset(_pebbles[i], _settings.pebble_speed * sqrt(_scale),
				_settings.pebble_gravity, time) + Vector3.UP * size
		var spin := time * (9.0 + i) + i
		var r := (right * cos(spin) + up * sin(spin)) * size
		var u := (right * -sin(spin) + up * cos(spin)) * size
		_tri(at + r, at + u * 0.8 - r * 0.3, at - r * 0.7 - u, rock, rock, rock)
	_mesh.surface_end()


func _tri(a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color) -> void:
	for v: Array in [[a, ca], [b, cb], [c, cc]]:
		_mesh.surface_set_color(v[1])
		_mesh.surface_add_vertex(v[0])


## The same settings as ProjectileImpactVisual's dust material (one shader).
static func _mat() -> StandardMaterial3D:
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_material.vertex_color_use_as_albedo = true
		_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _material


## Client: an invisible (alpha 0) burst that never ends, for ProjectileSystem's
## warm-up to draw for a few frames at load, so the first landing doesn't
## compile its shader mid-fight.
static func prewarm_look() -> Node3D:
	var look := LandingDustVisual.new()
	look.setup(Vector3.ZERO, 2.5, Color(0, 0, 0, 0), 1, LandingDust.tuned())
	look._alpha = 0.0
	return look
