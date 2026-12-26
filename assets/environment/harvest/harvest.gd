extends MeshInstance3D
## Reuse one mesh per species and detail level. Load on the main thread.
const SURFACE = preload("harvest.gdshader")
static var _cache := {}
static var _surface: ShaderMaterial
static var _tree_surface: ShaderMaterial

static func geometry(key: String, far := false) -> ArrayMesh:
    var id := key+("_far" if far else "")
    if _cache.has(id):
        return _cache[id]
    var path := SURFACE.resource_path.get_base_dir().path_join("Models/"+id+".glb")
    var scene := load(path) as PackedScene
    if scene == null:
        return null
    var instance := scene.instantiate()
    var mi := instance as MeshInstance3D
    if mi == null:
        mi = instance.find_children("*","MeshInstance3D",true,false)[0] as MeshInstance3D
    var result := mi.mesh.duplicate() as ArrayMesh
    instance.free()
    if _surface == null:
        _surface = ShaderMaterial.new()
        _surface.shader = SURFACE
        _surface.set_shader_parameter("spruce_map",preload("res://assets/environment/wilds/spruce.res"))
        _surface.set_shader_parameter("leaf_map",preload("res://assets/environment/wilds/leaf.res"))
        # Ours: the trees' own copy, without the glowing resin.
        _tree_surface = _surface.duplicate()
        _tree_surface.set_shader_parameter("glint",0.0)
    result.surface_set_material(0,_tree_surface if key.begins_with("wood") else _surface)
    _cache[id] = result
    return result


var _key:String
var _available:=true
var _far:=false

func setup(visual:String,tier:=1):
    if visual not in ["wood","ore","fiber"]:visual="fiber"
    if tier<1 or tier>3:tier=1
    _key=visual+str(tier)
    scale=Vector3.ONE*(1.+.1*(tier-1))
    extra_cull_margin=.21
    set_available(true)

func set_available(value:bool):
    _available=value
    mesh=geometry(_key,_far) if value else geometry(_key+"_cut")

func update_distance(m:float):
    var threshold:=15. if _key.begins_with("fiber") else 26.
    var wanted:=m>threshold-3. if _far else m>=threshold
    if wanted!=_far:
        _far=wanted
        if _available:set_available(true)
