class_name WildsMeshes
## Astra's Ashvale wilderness kit (assets/environment/wilds): tree and rock
## models, each with a near (full) and far (few triangles) form, all drawn
## with one shared material (wilds.gdshader: vertex colours, cutout leaf
## sprays from two masks, procedural bark and stone). MapDecor maps its
## code-built model variants onto these (`tree_key`, `rock_key`). Drawing only.

const DIR := "res://assets/environment/wilds/"
const SHADER := preload("res://game/maps/wilds.gdshader")
const SHADOW_SHADER := preload("res://game/maps/wilds_shadow.gdshader")
## Kits per code-built variant (DecorMeshes: 0-2 pines, 3-4 broadleaf, 5 autumn).
const TREE_KEYS: Array[String] = ["pine_a", "pine_b", "pine_a", "broadleaf", "broadleaf", "autumn"]
## A quarter turn more for a variant that reuses another's model, so the two differ.
const TREE_TURNS: Array[float] = [0.0, 0.0, PI / 2.0, 0.0, PI / 2.0, 0.0]
const ROCK_KEYS: Array[String] = ["granite_a", "granite_b", "granite_c", "granite_b"]
const ROCK_TURNS: Array[float] = [0.0, 0.0, 0.0, PI / 2.0]
## The breeze's strength when the trees sway (wilds.gdshader `breeze`).
const BREEZE := 0.72

static var _cache := {}
static var _material: ShaderMaterial
static var _shadow_material: ShaderMaterial
static var _breeze := BREEZE


## The kit's model `key` (near, or `far`), with the shared material; null if
## it can't be loaded (logged).
static func mesh(key: String, far := false) -> ArrayMesh:
	var id := key + ("_far" if far else "")
	if _cache.has(id):
		return _cache[id]
	var source := AstraArt.mesh(DIR + "Models/" + id + ".glb")
	var out: ArrayMesh = null
	if source is ArrayMesh:
		out = (source as ArrayMesh).duplicate() as ArrayMesh
		out.surface_set_material(0, material())
		out.set_meta("astra", true)
	_cache[id] = out
	return out


## The shared material (its breeze follows the graphics preset's tree sway).
static func material() -> ShaderMaterial:
	if _material == null:
		_material = _made(SHADER)
	return _material


## The material of a tree's shadow (a mesh drawn into the shadows only).
static func shadow_material() -> ShaderMaterial:
	if _shadow_material == null:
		_shadow_material = _made(SHADOW_SHADER)
	return _shadow_material


static func _made(shader: Shader) -> ShaderMaterial:
	var out := ShaderMaterial.new()
	out.shader = shader
	out.set_shader_parameter("spruce_map", load(DIR + "spruce.res"))
	out.set_shader_parameter("leaf_map", load(DIR + "leaf.res"))
	out.set_shader_parameter("breeze", _breeze)
	return out


## The graphics preset's tree sway: the leaves and branches move in the breeze or stand still.
static func set_sway(on: bool) -> void:
	_breeze = BREEZE if on else 0.0
	for made: ShaderMaterial in [_material, _shadow_material]:
		if made:
			made.set_shader_parameter("breeze", _breeze)
