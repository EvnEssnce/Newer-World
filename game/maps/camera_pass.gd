class_name CameraPass
extends RefCounted
## What the third-person camera passes instead of stopping at: tree trunks
## (MapDecor's and the wood nodes'). A thin trunk sliding between the camera
## and the player made the camera jump to the shoulder and back (Evan's
## 2026-12-21 playtest). Their colliders sit in bodies of their own, in GROUP,
## still on layer 1: players, enemies, projectiles and the navmesh treat them
## as before; only the camera's casts leave them out (Player), and the trees'
## shaders draw them see-through there (see_through.gdshaderinc).

const GROUP := &"camera_passes"


## A new layer-1 body for colliders the camera passes.
static func body(node_name: String) -> StaticBody3D:
	var out := StaticBody3D.new()
	out.name = node_name
	out.add_to_group(GROUP)
	return out


## The bodies of `tree` the camera passes.
static func rids(tree: SceneTree) -> Array[RID]:
	var out: Array[RID] = []
	for node in tree.get_nodes_in_group(GROUP):
		if node is CollisionObject3D and not node.is_queued_for_deletion():
			out.append((node as CollisionObject3D).get_rid())
	return out
