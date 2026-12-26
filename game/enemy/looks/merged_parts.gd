extends RefCounted
## Draws one of Astra's creatures as a single mesh instead of a mesh per body
## part (client only, drawing only; data/graphics.cfg [astra_art] enemy_merge).
##
## Her models are 6 to 17 separate parts (chest, wings, arms, hooves...) that
## her scripts turn each frame. Every part is a draw call per material, once for
## the view and again for each shadow cascade: about 80 for one Husk. Here the
## parts' meshes are joined once per model (shared by every enemy of the kind),
## each part's vertices tied to a bone of their own, so a creature is one draw
## call per material and pass. The parts stay where they are, hidden, and are
## posed exactly as before (attacks, deaths, SideFall, limp limbs); sync()
## copies where each one is to its bone. Same triangles, same materials (the
## tint, the hit flash and the view fade reach them unchanged).
##
## Parts that don't cast a shadow or are hidden when this is made (the Seer's
## orb) are left alone. merge() is pure and unit tested (tests/test_merged_parts.gd).

## A coarser version of the joined mesh is kept only if it has at most this
## share of the triangles of the one before it.
const LOD_STEP := 0.9
## Vertices are tied to their one bone with four equal weights, so the arrays
## can be filled at once instead of vertex by vertex.
const WEIGHT := 0.25

## "<model>/<near or far>" -> [the joined ArrayMesh, its surfaces' material names].
static var _joined := {}

var _visual: Node3D
## Astra's far-mesh controller (enemy_lod.gd), or null.
var _lod: RefCounted
var _parts: Array[MeshInstance3D] = []
## Every node from the model down to the parts, parents first, and for each its
## parent's place in the list (-1 = the model itself).
var _nodes: Array[Node3D] = []
var _parents: PackedInt32Array = []
## Each part's place in _nodes (its bone is its place in _parts).
var _part_nodes: PackedInt32Array = []
var _placed: Array[Transform3D] = []
## Material name -> this creature's own copy of it.
var _materials := {}
var _instance: MeshInstance3D
var _skeleton := RID()
var _is_far := false


## Joins the parts of `visual` (its "Asset") and hides them. False, and nothing
## changed, if they can't be joined. Call once it is in the tree and its far
## meshes are bound (`lod`).
func bind(visual: Node3D, lod: RefCounted) -> bool:
	var asset := visual.get_node_or_null("Asset") as Node3D
	if asset == null or visual.scene_file_path.is_empty():
		return false
	var left_out: Array[Node] = []
	for part: MeshInstance3D in asset.find_children("*", "MeshInstance3D", true, false):
		if part.mesh == null or not part.visible or part.get_blend_shape_count() > 0 \
				or part.skin != null \
				or part.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_ON:
			left_out.append(part)
		else:
			_parts.append(part)
	if _parts.size() < 2:
		return false
	for part in _parts:
		for other in left_out:
			if part.is_ancestor_of(other):  # hiding the part would hide it too
				return false
		for i in part.mesh.get_surface_count():
			_materials[part.mesh.surface_get_material(i).resource_name] = part.get_active_material(i)
	_visual = visual
	_lod = lod
	if _mesh().is_empty() or (_lod != null and _joined[visual.scene_file_path + "/far"].is_empty()):
		return false
	for part in _parts:
		_part_nodes.append(_add_node(part))
	_placed.resize(_nodes.size())
	_skeleton = RenderingServer.skeleton_create()
	RenderingServer.skeleton_allocate_data(_skeleton, _parts.size())
	_instance = MeshInstance3D.new()
	_instance.name = "Merged"
	# Entering the tree (also when a view fade moves the enemy) drops the skeleton.
	_instance.tree_entered.connect(_attach)
	_show_mesh()
	# Beside the model, not in it: SideFall and the limp limbs go through the
	# model's meshes and must not take this for one more part.
	visual.get_parent().add_child(_instance)
	for part in _parts:
		if not _parts.has(part.get_parent() as MeshInstance3D):
			part.visible = false  # and every part under it
	sync()
	return true


## Copies where every part is now to its bone, and follows the near/far swap.
## Call after posing.
func sync() -> void:
	if _lod != null and bool(_lod.get("is_far")) != _is_far:
		_is_far = not _is_far
		_show_mesh()
	_instance.transform = _visual.transform
	for i in _nodes.size():
		var parent := _parents[i]
		_placed[i] = _nodes[i].transform if parent < 0 else _placed[parent] * _nodes[i].transform
	for bone in _part_nodes.size():
		RenderingServer.skeleton_bone_set_transform(_skeleton, bone, _placed[_part_nodes[bone]])


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _skeleton.is_valid():
		RenderingServer.free_rid(_skeleton)


func _attach() -> void:
	RenderingServer.instance_attach_skeleton(_instance.get_instance(), _skeleton)


## Adds `node` and everything between it and the model to _nodes, parents first.
func _add_node(node: Node3D) -> int:
	var at := _nodes.find(node)
	if at >= 0:
		return at
	var parent := node.get_parent() as Node3D
	var above := -1 if parent == _visual else _add_node(parent)
	_nodes.append(node)
	_parents.append(above)
	return _nodes.size() - 1


func _show_mesh() -> void:
	var joined := _mesh()
	_instance.mesh = joined[0]
	for i in (joined[1] as PackedStringArray).size():
		_instance.set_surface_override_material(i, _materials[joined[1][i]])


## The joined mesh of the near or far parts: [mesh, material names], or [] if
## they can't be joined. Both are made with the kind's first creature (as the
## world loads, FadePrewarm), so the first swap to the far one costs nothing.
func _mesh() -> Array:
	var model := _visual.scene_file_path
	if not _joined.has(model + "/near"):
		_joined[model + "/near"] = merge(_meshes())
		if _lod != null:
			var was_far := bool(_lod.get("is_far"))
			_lod.call("set_far", true)
			_joined[model + "/far"] = merge(_meshes())
			_lod.call("set_far", was_far)
	return _joined[model + ("/far" if _is_far else "/near")]


func _meshes() -> Array[Mesh]:
	var out: Array[Mesh] = []
	for part in _parts:
		out.append(part.mesh)
	return out


## Joins `meshes` into one: every vertex of meshes[i] on bone i, one surface per
## material name, with the coarser versions (LODs) of the parts joined too.
## [ArrayMesh, material names], or [] if their vertex data differ. Pure.
static func merge(meshes: Array[Mesh]) -> Array:
	var names := PackedStringArray()
	var groups := {}  # material name -> [[bone, mesh, surface], ...]
	for bone in meshes.size():
		for i in meshes[bone].get_surface_count():
			var material := meshes[bone].surface_get_material(i)
			var name := material.resource_name if material else ""
			if not groups.has(name):
				groups[name] = []
				names.append(name)
			groups[name].append([bone, meshes[bone], i])
	var out := ArrayMesh.new()
	for name in names:
		if not _join_surfaces(out, groups[name]):
			return []
	return [out, names]


static func _join_surfaces(out: ArrayMesh, pieces: Array) -> bool:
	var joined: Array = []
	var bones := PackedInt32Array()
	var starts := PackedInt32Array()
	var details: Array = []  # per piece: [[edge length, indices], ...], finest first
	var lengths := PackedFloat32Array()
	for piece: Array in pieces:
		var mesh: ArrayMesh = piece[1]
		var arrays := mesh.surface_get_arrays(piece[2])
		if mesh.surface_get_primitive_type(piece[2]) != Mesh.PRIMITIVE_TRIANGLES \
				or arrays[Mesh.ARRAY_INDEX] == null:
			return false
		var count: int = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		starts.append(bones.size() / 4)
		var tied := PackedInt32Array()
		tied.resize(count * 4)
		tied.fill(piece[0])
		bones.append_array(tied)
		var levels: Array = [[0.0, arrays[Mesh.ARRAY_INDEX]]]
		levels.append_array(_lods(mesh, piece[2], count))
		for level: Array in levels:
			if level[0] > 0.0 and not lengths.has(level[0]):
				lengths.append(level[0])
		details.append(levels)
		arrays[Mesh.ARRAY_INDEX] = null
		if joined.is_empty():
			joined = arrays
			continue
		for slot in Mesh.ARRAY_MAX:
			if (joined[slot] == null) != (arrays[slot] == null):
				return false  # one has, say, vertex colours and the other doesn't
			if arrays[slot] != null:
				var all = joined[slot]
				all.append_array(arrays[slot])
				joined[slot] = all
	var weights := PackedFloat32Array()
	weights.resize(bones.size())
	weights.fill(WEIGHT)
	joined[Mesh.ARRAY_BONES] = bones
	joined[Mesh.ARRAY_WEIGHTS] = weights
	joined[Mesh.ARRAY_INDEX] = _indices(details, starts, 0.0)
	var lods := {}
	var last: int = joined[Mesh.ARRAY_INDEX].size()
	lengths.sort()
	for length in lengths:
		var indices := _indices(details, starts, length)
		if indices.size() <= last * LOD_STEP:
			lods[length] = indices
			last = indices.size()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, joined, [], lods)
	return true


## Every piece's triangles at the coarsest version whose error is within `length`.
static func _indices(details: Array, starts: PackedInt32Array, length: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	for i in details.size():
		var pick: PackedInt32Array = details[i][0][1]
		for level: Array in details[i]:
			if level[0] <= length:
				pick = level[1]
		var at := out.size()
		out.append_array(pick)
		var start := starts[i]
		if start > 0:
			for j in range(at, out.size()):
				out[j] += start
	return out


## A surface's coarser versions: [[edge length, indices], ...], finest first.
static func _lods(mesh: ArrayMesh, surface: int, vertex_count: int) -> Array:
	var out: Array = []
	var data := RenderingServer.mesh_get_surface(mesh.get_rid(), surface)
	for lod: Dictionary in data.get("lods", []):
		var bytes: PackedByteArray = lod["index_data"]
		var indices := PackedInt32Array()
		if vertex_count > 65536:
			indices = bytes.to_int32_array()
		else:
			indices.resize(bytes.size() / 2)
			for i in indices.size():
				indices[i] = bytes.decode_u16(i * 2)
		out.append([float(lod["edge_length"]), indices])
	return out
