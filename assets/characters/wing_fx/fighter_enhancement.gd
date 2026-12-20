extends RefCounted
## One helper per Fighter. Call attach after V4 wing setup, detach before reuse.
const EFFECT = preload("fighter_wings.gdshader")
const ITEM_TIERS = { "cinder_plumes": 1, "gloaming_plumes": 2, "kindled_plumes": 3, "sunforged_plumes": 4, "ascendant_plumes": 5 }
var _wing: MeshInstance3D
var _fx: ShaderMaterial
var _previous: Material
var _source: Mesh

func attach(wing: MeshInstance3D, rank: int = 1, far: bool = false) -> bool:
    if !is_instance_valid(wing) or wing.name != &"Wings" or wing.material_override != null:
        return false
    if rank < 1 or rank > 5 or _wing != null or !_valid(wing.mesh):
        return false
    _wing = wing
    _fx = ShaderMaterial.new()
    _fx.shader = EFFECT
    _previous = wing.get_surface_override_material(0)
    _fx.set_shader_parameter("tier", rank)
    return refresh(far)

func _valid(mesh: Mesh) -> bool:
    if mesh == null or mesh.get_surface_count() != 1:
        return false
    var src := mesh.surface_get_material(0) as StandardMaterial3D
    if src == null or src.albedo_texture == null or src.normal_texture == null:
        return false
    if !(mesh is ArrayMesh):
        return false
    var fmt: int = (mesh as ArrayMesh).surface_get_format(0)
    return (fmt & Mesh.ARRAY_FORMAT_COLOR) != 0 and (fmt & Mesh.ARRAY_FORMAT_TEX_UV) != 0

## Call immediately after swapping Wings.mesh, including a swap back to near.
func refresh(far: bool) -> bool:
    if !is_instance_valid(_wing) or _wing.material_override != null or !_valid(_wing.mesh):
        return false
    var live := _wing.get_surface_override_material(0)
    if live != null and live != _previous and live != _fx:
        return false
    _source = _wing.mesh
    var src := _source.surface_get_material(0) as StandardMaterial3D
    _fx.set_shader_parameter("plume",src.albedo_texture)
    _fx.set_shader_parameter("plume_normal",src.normal_texture)
    _fx.set_shader_parameter("distant",far)
    _wing.set_surface_override_material(0,_fx)
    return true

func equip(item_id: String) -> bool:
    if !ITEM_TIERS.has(item_id):
        return false
    return set_tier(int(ITEM_TIERS[item_id]))

func set_tier(rank: int) -> bool:
    if rank < 1 or rank > 5 or _fx == null:
        return false
    _fx.set_shader_parameter("tier", rank)
    return true

## Pass the same linear 0..1 deployment progress as fighter_wings.gd.
func set_progress(progress: float) -> void:
    if _fx != null:
        _fx.set_shader_parameter("extension",clampf(progress,0.0,1.0))

func tune(strength: float, motion: bool) -> void:
    if _fx != null:
        _fx.set_shader_parameter("intensity",clampf(strength,0.0,2.0))
        _fx.set_shader_parameter("animate",motion)

func detach() -> void:
    if is_instance_valid(_wing) and _wing.mesh != null and _wing.mesh.get_surface_count()==1:
        if _wing.get_surface_override_material(0) == _fx:
            _wing.set_surface_override_material(0,_previous)
    _wing = null
    _previous = null
    _source = null
    _fx = null


## Feed the final combined view/veil opacity once. Tint is sRGB. White is neutral.
func set_visuals(alpha: float, tint: Color = Color.WHITE, flash: float = 0.0) -> void:
    if _fx == null:
        return
    _fx.set_shader_parameter("body_alpha",clampf(alpha,0.0,1.0))
    _fx.set_shader_parameter("body_tint",Color(tint,1.0))
    _fx.set_shader_parameter("hit_flash",clampf(flash,0.0,1.0))
