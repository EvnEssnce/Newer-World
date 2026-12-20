class_name DecorLod
extends Node
## Near and far models for decor drawn as MultiMeshes (Astra's trees and
## rocks, MapDecor): every instance is in its cell's far MultiMesh; the ones
## within the near distance of the camera are hidden there (scaled to nothing)
## and drawn by one near MultiMesh per model with the full model instead.
## Checked every `interval` s on the camera's x/z; a model goes near inside
## `near` m and back to far past `near + margin` (`is_near`, pure, unit
## tested). Drawing only, client only.

## One model's instances.
class Group:
	var near_node: MultiMeshInstance3D
	var near_distance := 45.0
	## Per instance: [Transform3D in map space, Color, Color custom or null].
	var items: Array = []
	## Per instance: [far MultiMesh, index in it, its cell node's position].
	var far_slots: Array = []
	var near := PackedByteArray()

var groups: Array[Group] = []
var margin := 3.0
var interval := 0.2
var _wait := 0.0


## True if an instance at `distance` m from the camera is drawn near, given
## whether it was (`was_near`): in inside `near`, out past `near + margin`. Pure.
static func is_near(was_near: bool, distance: float, near: float, margin_m: float) -> bool:
	if was_near:
		return distance <= near + margin_m
	return distance < near


func add_group(group: Group) -> void:
	group.near.resize(group.items.size())
	group.near.fill(0)
	groups.append(group)


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = interval
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera == null:
		return
	update(camera.global_position)


## Moves every instance between its far and near MultiMesh for a camera at `at`.
func update(at: Vector3) -> void:
	var eye := Vector2(at.x, at.z)
	for g in groups:
		var changed := false
		for i in g.items.size():
			var origin: Vector3 = (g.items[i][0] as Transform3D).origin
			var was := g.near[i] == 1
			var now := is_near(was, eye.distance_to(Vector2(origin.x, origin.z)), g.near_distance, margin)
			if now == was:
				continue
			changed = true
			g.near[i] = 1 if now else 0
			var slot: Array = g.far_slots[i]
			var xform: Transform3D = g.items[i][0]
			xform.origin -= slot[2]
			if now:
				xform.basis = Basis.from_scale(Vector3.ZERO)
			(slot[0] as MultiMesh).set_instance_transform(slot[1], xform)
		if changed:
			_fill_near(g)


func _fill_near(g: Group) -> void:
	var mm := g.near_node.multimesh
	var count := 0
	for flag in g.near:
		count += flag
	mm.instance_count = count
	var k := 0
	for i in g.items.size():
		if g.near[i] == 0:
			continue
		var item: Array = g.items[i]
		mm.set_instance_transform(k, item[0])
		mm.set_instance_color(k, item[1])
		if mm.use_custom_data:
			mm.set_instance_custom_data(k, item[2] if item.size() > 2 and item[2] != null else Color.WHITE)
		k += 1
