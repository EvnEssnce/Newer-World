class_name WingGround
extends RefCounted
## Keeps a winged body's folded wings out of the ground (drawing only). In a
## low pose (the Recall kneel, a roll's last half) Astra's folded wings hang
## below the knees, and their tips went up to 0.4 m into the floor. After the
## final pose of each frame, a side whose lowest feather sits under the floor
## (+ margin) has its wing root (WingLeft/WingRight) swung up about the root,
## just enough to clear it, so the wings fold up the back instead.
##
## The wing mesh is skinned to four bones (WingLeft, PrimariesLeft, WingRight,
## PrimariesRight); the feathers' extreme points in each bone's own space are
## taken once from the mesh (its folded rest shape) and followed through the
## pose, so no vertex is skinned on the CPU per frame. Restore before the next
## frame's animation (CharacterModel.show_pick).

## Directions whose farthest feather point is kept per bone (each axis and the
## cube's diagonals: 14 points).
const DIRECTIONS: Array[Vector3] = [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN,
		Vector3.FORWARD, Vector3.BACK, Vector3(1, 1, 1), Vector3(1, 1, -1), Vector3(1, -1, 1),
		Vector3(1, -1, -1), Vector3(-1, 1, 1), Vector3(-1, 1, -1), Vector3(-1, -1, 1),
		Vector3(-1, -1, -1)]
## Most it swings a wing up (radians).
const MAX_TURN := 2.4
## Bisection steps for the swing (2.4 rad / 2^8: about 0.5 degrees).
const STEPS := 8

var _rig: Skeleton3D
var _margin := 0.04
## Per side: [root bone, [[bone, PackedVector3Array local points], ...]].
var _sides: Array = []
var _before := {}
## The hips bone and its pose position before lift_body moved it (-1: none).
var _hips := -1
var _hips_before := Vector3.ZERO
## Bones whose origins lift_body keeps above the floor (the body's, not the
## wings', hair's or the Ground bone).
var _body_bones := PackedInt32Array()
## Extreme points per wing mesh (by its resource path): plain arrays, no
## resources held, so nothing is left alive at exit.
static var _cache := {}


## A driver for `wings` (the skinned wing mesh under `rig`), or null when the
## body has no wing bones. `margin`: metres kept above the floor.
static func create(rig: Skeleton3D, wings: MeshInstance3D, margin: float) -> WingGround:
	if rig == null or wings == null or wings.mesh == null or wings.skin == null:
		return null
	var g := WingGround.new()
	g._rig = rig
	g._margin = margin
	var key := wings.mesh.resource_path
	var points: Dictionary = _cache[key] if key != "" and _cache.has(key) else g._extremes(wings)
	if key != "":
		_cache[key] = points
	for side in ["Left", "Right"]:
		var root := rig.find_bone("Wing" + side)
		var tip := rig.find_bone("Primaries" + side)
		if root < 0:
			continue
		var parts: Array = []
		for bone in [root, tip]:
			if bone >= 0 and points.has(bone):
				parts.append([bone, points[bone]])
		if not parts.is_empty():
			g._sides.append([root, parts])
	g._hips = rig.find_bone("mixamorig_Hips")
	for bone in rig.get_bone_count():
		var bone_name := rig.get_bone_name(bone)
		if bone_name.begins_with("mixamorig") and not bone_name.contains("Hand") \
				or bone_name.ends_with("Hand"):
			g._body_bones.append(bone)
	return g if not g._sides.is_empty() else null


## Each wing bone's extreme feather points, in that bone's space: {bone: points}.
func _extremes(wings: MeshInstance3D) -> Dictionary:
	var skin := wings.skin
	var bind_bone := {}
	var bind_pose := {}
	for i in skin.get_bind_count():
		var bone := skin.get_bind_bone(i)
		var name := skin.get_bind_name(i)
		if name != &"":
			bone = _rig.find_bone(name)
		bind_bone[i] = bone
		bind_pose[i] = skin.get_bind_pose(i)
	var best := {}  # bone -> [score per direction], [point per direction]
	for surface in wings.mesh.get_surface_count():
		var arrays := wings.mesh.surface_get_arrays(surface)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones = arrays[Mesh.ARRAY_BONES]
		var weights = arrays[Mesh.ARRAY_WEIGHTS]
		if bones == null or weights == null or verts.is_empty():
			continue
		var per: int = bones.size() / verts.size()
		for v in verts.size():
			var top: int = 0
			for k in per:
				if weights[v * per + k] > weights[v * per + top]:
					top = k
			var bind: int = bones[v * per + top]
			if not bind_bone.has(bind):
				continue
			var bone: int = bind_bone[bind]
			var local: Vector3 = bind_pose[bind] * verts[v]
			if not best.has(bone):
				var scores := PackedFloat32Array()
				scores.resize(DIRECTIONS.size())
				scores.fill(-INF)
				var at := PackedVector3Array()
				at.resize(DIRECTIONS.size())
				best[bone] = [scores, at]
			var entry: Array = best[bone]
			for d in DIRECTIONS.size():
				var score := local.dot(DIRECTIONS[d])
				if score > entry[0][d]:
					entry[0][d] = score
					entry[1][d] = local
	var out := {}
	for bone in best:
		out[bone] = best[bone][1]
	return out


## Puts back the wing roots this driver moved (before the next frame's pose).
func restore() -> void:
	for bone in _before:
		_rig.set_bone_pose_rotation(bone, _before[bone])
	_before.clear()
	if _hips_before != Vector3.INF and _hips >= 0 and _lifted:
		_rig.set_bone_pose_position(_hips, _hips_before)
	_lifted = false


var _lifted := false


## Raises the whole body (its hips) so no joint of the body comes within
## `flesh` metres of `floor_y` (skeleton space): a roll's tuck put the knees
## and shins under the ground. Call before apply (the wings then follow).
func lift_body(floor_y: float, flesh: float) -> void:
	if _hips < 0:
		return
	var low := INF
	for bone in _body_bones:
		low = minf(low, _rig.get_bone_global_pose(bone).origin.y)
	var deficit := floor_y + flesh - low
	if deficit <= 0.0:
		return
	_hips_before = _rig.get_bone_pose_position(_hips)
	_lifted = true
	# The hips' parent space is the skeleton's (scaled by the model): up there.
	var parent := _rig.get_bone_parent(_hips)
	var up := Vector3.UP * deficit
	if parent >= 0:
		up = _rig.get_bone_global_pose(parent).basis.inverse() * up
	_rig.set_bone_pose_position(_hips, _hips_before + up)


## After the final pose: lifts each side whose lowest feather is under
## `floor_y` + margin (skeleton space), swinging it about its root in the
## plane of that feather and the vertical.
func apply(floor_y: float) -> void:
	var goal := floor_y + _margin
	for side: Array in _sides:
		var root: int = side[0]
		var low := _lowest(side[1])
		if low.y >= goal:
			continue
		var pivot := _rig.get_bone_global_pose(root).origin
		var axis := (low - pivot).cross(Vector3.UP)
		if axis.length_squared() < 0.0001:
			continue
		axis = axis.normalized()
		var start := _rig.get_bone_pose_rotation(root)
		_before[root] = start
		var parent := _rig.get_bone_global_pose(_rig.get_bone_parent(root)).basis
		var base := _rig.get_bone_global_pose(root).basis
		# The least swing that clears the floor (bisected; the lowest
		# feather can change as the wing turns).
		var lo := 0.0
		var hi := MAX_TURN
		for step in STEPS:
			var mid := (lo + hi) * 0.5
			_turn(root, parent, base, axis, mid)
			if _lowest(side[1]).y >= goal:
				hi = mid
			else:
				lo = mid
		_turn(root, parent, base, axis, hi)


func _turn(root: int, parent: Basis, base: Basis, axis: Vector3, angle: float) -> void:
	_rig.set_bone_pose_rotation(root,
			(parent.inverse() * Basis(axis, angle) * base).orthonormalized().get_rotation_quaternion())


## The lowest of the side's feather points in the current pose (skeleton space).
func _lowest(parts: Array) -> Vector3:
	var low := Vector3(0.0, INF, 0.0)
	for part: Array in parts:
		var pose := _rig.get_bone_global_pose(part[0])
		for p: Vector3 in part[1]:
			var at := pose * p
			if at.y < low.y:
				low = at
	return low


## The lowest feather point of either side (skeleton space; tests and probes).
func lowest_point() -> Vector3:
	var low := Vector3(0.0, INF, 0.0)
	for side: Array in _sides:
		var at := _lowest(side[1])
		if at.y < low.y:
			low = at
	return low
