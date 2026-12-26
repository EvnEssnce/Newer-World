class_name WingLightVisual
extends Node3D
## One wing light as a client draws it (placeholder, built in code): a stone
## brazier or a tilted mirror on a post, cold until lit, then burning with a
## warm light. Its name shows close by, with a hint while it's out. Drawing
## only: no collider.

const HINT := "Use a Wing ability here"
const BRAZIER_SIZE := Vector3(1.1, 1.5, 1.1)
const COLD := Color(0.35, 0.42, 0.5)
const WARM := Color(1.0, 0.62, 0.22)

var _name := ""
var _label_distance := 16.0
## A brazier's fire, or a mirror's glass.
var _fire: MeshInstance3D
var _light: OmniLight3D
var _label: Label3D
var _glass: StandardMaterial3D
var _lit := false


func setup(shown: String, look: String, label_distance: float) -> void:
	_name = shown
	_label_distance = label_distance
	var stand := MeshInstance3D.new()
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.roughness = 0.9
	stand.material_override = paint
	add_child(stand)
	if look == "mirror":
		stand.mesh = _mirror_stand()
		_glass = StandardMaterial3D.new()
		_glass.metallic = 0.8
		_glass.roughness = 0.15
		_glass.emission_enabled = true
		var disc := MeshInstance3D.new()
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.6
		mesh.bottom_radius = 0.6
		mesh.height = 0.08
		mesh.radial_segments = 8
		mesh.material = _glass
		disc.mesh = mesh
		disc.position = Vector3(0.0, 1.8, 0.0)
		disc.rotation.x = deg_to_rad(-55.0)
		add_child(disc)
	else:
		stand.mesh = PropMeshes.build("brazier", BRAZIER_SIZE, 7)
		var flame := StandardMaterial3D.new()
		flame.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		flame.vertex_color_use_as_albedo = true
		_fire = MeshInstance3D.new()
		_fire.material_override = flame
		_fire.mesh = PropMeshes.brazier_fire(BRAZIER_SIZE, 7)
		_fire.position.y = BRAZIER_SIZE.y
		add_child(_fire)
	_light = OmniLight3D.new()
	_light.light_color = WARM
	_light.omni_range = 9.0
	_light.position.y = 2.0
	add_child(_light)
	_label = Label3D.new()
	_label.font_size = 24
	_label.outline_size = 8
	_label.modulate = Color(1.0, 0.86, 0.55)
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.position.y = 2.8
	add_child(_label)
	_lit = true
	set_lit(false)


func _mirror_stand() -> ArrayMesh:
	var b := MeshBuilder.new()
	b.cone(Vector3.ZERO, Vector3.UP * 0.35, 0.6, 8, PropMeshes.STONE)
	b.cone(Vector3.ZERO, Vector3.UP * 1.9, 0.2, 6, PropMeshes.IRON)
	return b.to_mesh()


func set_lit(on: bool) -> void:
	if on == _lit:
		return
	_lit = on
	if _fire:
		_fire.visible = on
	_light.visible = on
	_label.text = _name if on else "%s\n%s" % [_name, HINT]
	if _glass:
		_glass.albedo_color = WARM if on else COLD
		_glass.emission = WARM if on else COLD
		_glass.emission_energy_multiplier = 0.7 if on else 0.1


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	_label.visible = camera != null and camera.global_position.distance_to(global_position) <= _label_distance
	if _lit:
		_light.light_energy = 2.0 + 0.3 * sin(Time.get_ticks_msec() / 90.0)
