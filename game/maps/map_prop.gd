@tool
class_name MapProp
extends StaticBody3D
## A prop under a map's Props node: a box that collides (layer 1, `size`,
## origin at the middle of its base, front toward −Z), drawn as PropMeshes'
## model of `kind` (visual only), seeded by where it stands so two of a kind
## differ. A brazier also gets its fire (coals and flames, unshaded, a little
## flicker) and a warm light. GameMap sets it on the ground when the map loads.

@export_enum("brazier", "standing_stone", "ruin_wall", "ruin_pillar", "crate", "barrel", "fence",
		"stall") var kind := "crate":
	set(value):
		kind = value
		_queue_rebuild()
@export var size := Vector3(0.9, 0.9, 0.9):
	set(value):
		size = value
		_queue_rebuild()

static var _material: StandardMaterial3D
static var _fire_material: StandardMaterial3D

var _built: Array[Node] = []
var _fire: Node3D
var _light: OmniLight3D
var _time := 0.0


func _ready() -> void:
	rebuild()


func _queue_rebuild() -> void:
	if is_inside_tree():
		rebuild()


func rebuild() -> void:
	for node in _built:
		if is_instance_valid(node):
			node.queue_free()
	_built.clear()
	_fire = null
	_light = null
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	collision.shape = box
	collision.position = Vector3.UP * size.y / 2.0
	_add(collision)
	var model := MeshInstance3D.new()
	model.mesh = PropMeshes.build(kind, size, style_seed())
	model.mesh.surface_set_material(0, _lit())
	_add(model)
	set_process(kind == "brazier")
	if kind == "brazier":
		_fire = MeshInstance3D.new()
		(_fire as MeshInstance3D).mesh = PropMeshes.brazier_fire(size, style_seed())
		(_fire as MeshInstance3D).mesh.surface_set_material(0, _glowing())
		(_fire as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_fire.position = Vector3.UP * size.y
		_add(_fire)
		_light = OmniLight3D.new()
		_light.light_color = Color(1.0, 0.6, 0.3)
		_light.omni_range = 7.0
		_light.position = Vector3.UP * (size.y + 0.8)
		_add(_light)


## Varies the model: from where it stands.
func style_seed() -> int:
	return int(round(position.x * 7.0 + position.z * 13.0))


func _process(delta: float) -> void:
	if _fire == null:
		return
	_time += delta
	var phase := float(style_seed())
	var flicker := 0.06 * sin(_time * 9.0 + phase) + 0.04 * sin(_time * 14.3 + phase * 0.7)
	_fire.scale = Vector3(1.0 - flicker * 0.5, 1.0 + flicker, 1.0 - flicker * 0.5)
	_light.light_energy = 1.0 + flicker * 2.0


static func _lit() -> StandardMaterial3D:
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.vertex_color_use_as_albedo = true
		_material.roughness = 1.0
	return _material


static func _glowing() -> StandardMaterial3D:
	if _fire_material == null:
		_fire_material = StandardMaterial3D.new()
		_fire_material.vertex_color_use_as_albedo = true
		_fire_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return _fire_material


func _add(node: Node) -> void:
	add_child(node)
	_built.append(node)
