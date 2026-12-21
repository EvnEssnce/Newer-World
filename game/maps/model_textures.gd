class_name ModelTextures
extends RefCounted
## The code-built models' material on a client (G1e): model.gdshader with the
## tiling textures data/graphics.cfg [model_textures] names (one per Slot:
## bark, leaves, stone, wood, plaster, shingles, metal; each face picks its
## slot through MeshBuilder), and the trees' wind sway ([tree_sway], G1
## "Trees don't sway"). Two shared ShaderMaterials: `material(true)` for the
## trees (sways), `material(false)` for rocks, houses, props and the palisade.
## Drawing only: the server, a headless client and the editor keep their
## plain vertex-colour StandardMaterial3D (`wanted()` false) and never load any
## of it. A texture file that isn't there (none ship yet: SOURCES.md in
## assets/textures/models/ says what to fetch) leaves its slot on the vertex
## colours, logged once per path; with none at all and the sway off the models
## look exactly as with the plain material. Built once; its uniforms are set
## again when the tuning changes (Tuning.version), on the same two materials,
## so models already built follow.

const SHADER := preload("res://game/maps/model.gdshader")
## The same with the wind sway (the trees' while [tree_sway] is on).
const SWAY_SHADER := preload("res://game/maps/model_sway.gdshader")

## The trees' while they stand still (see-through before the camera, as the
## swaying one).
const TREE_SHADER := preload("res://game/maps/model_tree.gdshader")

## A face's texture slot (MeshBuilder writes it in UV.x).
enum Slot { NONE, BARK, LEAVES, STONE, WOOD, PLASTER, SHINGLES, METAL }
## Slot -> its name in [model_textures] (and the shader's uniforms).
const NAMES: Array[String] = ["", "bark", "leaves", "stone", "wood", "plaster", "shingles", "metal"]

## Fallbacks for a key the config leaves out (structural: off or neutral).
const DEFAULT_SCALE := 1.5
const DEFAULT_TINT := 0.8

static var _static_material: ShaderMaterial
static var _tree_material: ShaderMaterial
static var _version := -1
static var _loaded := 0
## Every uniform's value (both materials get them all).
static var _params := {}


## True if this machine draws the models with the shader: a client with a
## screen, outside the editor, with [model_textures] or [tree_sway] enabled.
static func wanted() -> bool:
	if Engine.is_editor_hint() or DisplayServer.get_name() == "headless":
		return false
	return bool(_value("model_textures", "enabled", false)) or bool(_value("tree_sway", "enabled", false))


## The shared material: the trees' (`sways`) or everything else's.
static func material(sways: bool) -> ShaderMaterial:
	if _static_material == null:
		_static_material = ShaderMaterial.new()
		_static_material.shader = SHADER
		_tree_material = ShaderMaterial.new()
		_tree_material.shader = TREE_SHADER
	if _version != Tuning.version:
		_version = Tuning.version
		_configure()
		var values := GraphicsQuality.current_values()
		set_quality(values.get("model_textures", true), values.get("tree_sway", true))
	return _tree_material if sways else _static_material


## The graphics preset's switches: textures on (when any file loaded and
## [model_textures] enabled) and the trees' sway on ([tree_sway] enabled:
## their material gets the sway shader, else the still one).
static func set_quality(textures: bool, sway: bool) -> void:
	WildsMeshes.set_sway(sway and bool(_value("tree_sway", "enabled", false)))
	if _static_material == null:
		return
	_params["textures_on"] = textures and _loaded > 0 and bool(_value("model_textures", "enabled", false))
	var tree_shader := SWAY_SHADER if sway and bool(_value("tree_sway", "enabled", false)) else TREE_SHADER
	if _tree_material.shader != tree_shader:
		_tree_material.shader = tree_shader
	for m: ShaderMaterial in [_static_material, _tree_material]:
		for key: String in _params:
			m.set_shader_parameter(key, _params[key])


## How far up the tree a vertex sways (0..1, then the leaves' share): the
## shader's weight. `height` in model meters; 0 below `start`, 1 at `full`,
## squared between; leaves x `leaf_factor`. A stalk's faces (MeshBuilder.stalk)
## pass their height times `stalk_height_scale` (the shader does the same).
static func sway_weight(height: float, leaves: bool, start: float, full: float, leaf_factor: float) -> float:
	var w := clampf((height - start) / maxf(full - start, 0.001), 0.0, 1.0)
	w *= w
	return w * leaf_factor if leaves else w


## [model_textures] and [tree_sway] as the shader's uniform values (pure:
## `textures` = slot name -> its section values; unit tested): each slot's
## path and scale (at least 0.05 m), the tint (0..1), the sway's numbers
## (strength >= 0, full > start, leaf factor >= 0, flutter >= 0, stalk
## height scale >= 1) and the
## grass's wind (`grass`: [grass] wind_speed, wind_scale).
static func resolve(textures: Dictionary, sway: Dictionary, grass: Dictionary) -> Dictionary:
	var out := {}
	var paths := {}
	var scales := {}
	for i in range(1, NAMES.size()):
		var slot_name := NAMES[i]
		var path: Variant = textures.get(slot_name, "")
		paths[slot_name] = path if path is String else ""
		scales[slot_name] = maxf(_num(textures.get(slot_name + "_scale"), DEFAULT_SCALE), 0.05)
	out["paths"] = paths
	out["scales"] = scales
	out["tint_strength"] = clampf(_num(textures.get("tint"), DEFAULT_TINT), 0.0, 1.0)
	var start := _num(sway.get("start_height"), 1.0)
	out["sway_strength"] = maxf(_num(sway.get("strength"), 0.0), 0.0)
	out["sway_start"] = start
	out["sway_full"] = maxf(_num(sway.get("full_height"), 8.0), start + 0.1)
	out["leaf_factor"] = maxf(_num(sway.get("leaf_factor"), 1.0), 0.0)
	out["flutter"] = maxf(_num(sway.get("flutter"), 0.0), 0.0)
	out["stalk_height_scale"] = maxf(_num(sway.get("stalk_height_scale"), 4.5), 1.0)
	out["wind_speed"] = _num(grass.get("wind_speed"), 1.6)
	out["wind_scale"] = _num(grass.get("wind_scale"), 0.18)
	return out


static func _num(value: Variant, fallback: float) -> float:
	return float(value) if (value is float or value is int) else fallback


static func _configure() -> void:
	var v := resolve(GraphicsQuality.section("model_textures"), GraphicsQuality.section("tree_sway"),
			GraphicsQuality.section("grass"))
	_loaded = 0
	_params = {"textures_on": false}
	var textured := bool(_value("model_textures", "enabled", false))
	for key: String in ["tint_strength", "sway_strength", "sway_start", "sway_full", "leaf_factor",
			"flutter", "stalk_height_scale", "wind_speed", "wind_scale"]:
		_params[key] = v[key]
	for i in range(1, NAMES.size()):
		var slot_name := NAMES[i]
		var texture: Texture2D = null
		if textured:
			texture = TerrainTextures.load_texture(String(v["paths"][slot_name]), "model textures",
					"that slot keeps the plain model colours")
		if texture:
			_loaded += 1
		_params["scale_" + slot_name] = v["scales"][slot_name]
		_params["use_" + slot_name] = texture != null
		_params["tex_" + slot_name] = texture
		_params["avg_" + slot_name] = TerrainTextures.average_color(texture.get_image()) if texture else Vector3.ONE


static func _value(section: String, key: String, default: Variant) -> Variant:
	return Tuning.get_optional("graphics", section, key, default)
