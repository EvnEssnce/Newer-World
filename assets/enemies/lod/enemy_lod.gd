extends RefCounted
## One controller per ready visual. Mesh changes only. Keep existing pose and FX code.
const _FILES = {
 "Cragmaw": preload("CragmawFar.glb"),
 "Emberhart": preload("EmberhartFar.glb"),
 "Thornling": preload("ThornlingFar.glb"),
 "Husk": preload("HuskFar.glb"),
 "Seer": preload("SeerFar.glb")
}
static var _cache: Dictionary = {}
var _nodes: Array[MeshInstance3D] = []
var _close: Array[Mesh] = []
var _far: Array[Mesh] = []
var is_far := false
var switch_out := 22.0
var switch_in := 18.0

func bind(visual: Node3D, species: String) -> bool:
 if not _nodes.is_empty() or not _FILES.has(species) or not visual.is_node_ready():
  return false
 var asset := visual.get_node_or_null("Asset")
 if asset == null:
  return false
 if not _cache.has(species):
  var source: Node = _FILES[species].instantiate()
  var geometries := {}
  for part: MeshInstance3D in source.find_children("*","MeshInstance3D",true,false):
   geometries[source.get_path_to(part)] = part.mesh
  source.free()
  _cache[species] = geometries
 var items := asset.find_children("*","MeshInstance3D",true,false)
 var meshes: Dictionary = _cache[species]
 if meshes.is_empty() or items.size()!=meshes.size():
  return false
 for part: MeshInstance3D in items:
  var other: Mesh = meshes.get(asset.get_path_to(part))
  if other==null or part.mesh.get_surface_count()!=other.get_surface_count():
   return false
  for j in other.get_surface_count():
   if other.surface_get_material(j).resource_name!=part.mesh.surface_get_material(j).resource_name:
    return false
 for part: MeshInstance3D in items:
  _nodes.append(part)
  _close.append(part.mesh)
  _far.append(meshes[asset.get_path_to(part)])
 switch_out = {"Cragmaw":26.0,"Emberhart":22.0,"Thornling":16.0,"Husk":18.0,"Seer":22.0}[species]
 switch_in = switch_out-3.0
 return true

func update_distance(distance_m: float) -> void:
 if distance_m>=switch_out:
  set_far(true)
 elif distance_m<=switch_in:
  set_far(false)

func set_far(enabled: bool) -> void:
 if is_far==enabled or _nodes.is_empty():
  return
 for i in _nodes.size():
  var part := _nodes[i]
  if not is_instance_valid(part):
   continue
  var overrides: Array[Material] = []
  for j in part.mesh.get_surface_count():
   overrides.append(part.get_surface_override_material(j))
  part.mesh = _far[i] if enabled else _close[i]
  for j in overrides.size():
   part.set_surface_override_material(j,overrides[j])
 is_far = enabled
