extends RefCounted
## Cache the wing mesh once per character.
static func collect(skeleton: Skeleton3D) -> Array[MeshInstance3D]:
 var wings: Array[MeshInstance3D] = []
 for key in ["Wings"]:
  var wing := skeleton.get_node(key) as MeshInstance3D
  prepare(wing.mesh)
  wing.extra_cull_margin = 2.5
  wings.append(wing)
 return wings

## Input is linear progress over 0.68 seconds. Reverse for refolding.
static func pose(wings: Array[MeshInstance3D], progress: float) -> void:
 var t := smoothstep(0.0, 1.0, progress)
 for wing in wings:
  wing.set_blend_shape_value(wing.find_blend_shape_by_name("Flight"), t)
  wing.set_blend_shape_value(wing.find_blend_shape_by_name("Arc"), 4.0*t*(1.0-t))



## Godot can leave vertex tint disabled for the first material of a mesh.
## Call once on the far Wings mesh as well, before caching it.
static func prepare(mesh: Mesh) -> void:
 var mat := mesh.surface_get_material(0) as StandardMaterial3D
 if mat:
  mat.vertex_color_use_as_albedo = true
