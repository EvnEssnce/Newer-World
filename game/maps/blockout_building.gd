@tool
class_name BlockoutBuilding
extends StaticBody3D
## A building: a box that collides (layer 1, `size`; a house with a door also
## an invisible ramp over its front step, BuildingMeshes.step_ramp), drawn as a house by
## BuildingMeshes (timber frame, windows, door, gabled roof, chimney; `door`
## false leaves the door out); with no roof, a plain box. Its origin is the
## middle of its base; the front (door) faces -Z. Put it under the map's Props
## node to have it set on the ground when the map loads (GameMap). Smaller
## props (braziers, stones, ruins, crates...) are MapProp.

@export var size := Vector3(6.0, 3.5, 5.0):
	set(value):
		size = value
		_queue_rebuild()
## Meters of roof above the walls (0 = no roof: a plain box).
@export var roof_height := 2.0:
	set(value):
		roof_height = value
		_queue_rebuild()
@export var door := true:
	set(value):
		door = value
		_queue_rebuild()
@export var wall_color := Color(0.62, 0.55, 0.45):
	set(value):
		wall_color = value
		_queue_rebuild()
@export var roof_color := Color(0.45, 0.25, 0.2):
	set(value):
		roof_color = value
		_queue_rebuild()

var _built: Array[Node] = []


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
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	collision.shape = box
	collision.position = Vector3.UP * size.y / 2.0
	_add(collision)
	if roof_height > 0.0:
		if door:
			# An invisible ramp over the front step: walk up onto it, not through it.
			var ramp := CollisionShape3D.new()
			ramp.name = "StepRamp"
			var wedge := ConvexPolygonShape3D.new()
			wedge.points = BuildingMeshes.step_ramp(size)
			ramp.shape = wedge
			_add(ramp)
		# A house: the procedural model (BuildingMeshes), visual only.
		var house := BuildingMeshes.house(size, roof_height, door, wall_color, roof_color, style_seed())
		house.surface_set_material(0, model_material())
		var node := MeshInstance3D.new()
		node.mesh = house
		_add(node)
		return
	_box(size, Vector3.UP * size.y / 2.0, wall_color)


## The house's material: the shared textured one on a client (ModelTextures,
## G1e), else plain vertex colours (the server, the editor).
static func model_material() -> Material:
	if not Engine.is_editor_hint() and ModelTextures.wanted():
		return ModelTextures.material(false)
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 1.0
	return material


## Picks a house's shutter colour and chimney: from where it stands, so two
## houses of one size still differ.
func style_seed() -> int:
	return int(round(position.x * 7.0 + position.z * 13.0))


func _box(box_size: Vector3, at: Vector3, color: Color) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = box_size
	return _mesh(mesh, at, color)


func _mesh(mesh: PrimitiveMesh, at: Vector3, color: Color) -> MeshInstance3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 1.0
	mesh.material = material
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = at
	_add(node)
	return node


func _add(node: Node) -> void:
	add_child(node)
	_built.append(node)
