class_name StationVisual
extends Node3D
## Client look of a crafting station, built in code (low poly). "forge": a
## working smithy corner (StationMeshes: a stone hearth under a hood and
## chimney, bellows, an anvil on a stump, a quench trough, a tool rack) with
## glowing coals in the hearth, lit by a flickering orange light. Drawn with
## ModelTextures' material on a client with a screen (stone, metal and wood
## textures like the town's props), else a plain vertex-colour material.
## Drawing only: the station is solid through CraftingSystem's colliders
## (data/stations.cfg colliders, built on every machine).

var _embers: StandardMaterial3D
var _light: OmniLight3D
var _phase := 0.0
## The models (built once) and the plain material (no ModelTextures).
static var _forge_mesh: ArrayMesh
static var _coals_mesh: ArrayMesh
static var _plain: StandardMaterial3D


func setup(visual: String) -> void:
	_phase = randf() * TAU
	if visual != "forge":
		push_warning("StationVisual: unknown look '%s', drawing a forge" % visual)
	_build_forge()  # the only look so far


func _process(delta: float) -> void:
	if _embers == null:
		return
	_phase += delta
	# A slow breathing glow with a faster flicker on top.
	var flicker := 0.5 * sin(_phase * 1.3) + 0.3 * sin(_phase * 7.1) + 0.2 * sin(_phase * 13.7)
	_embers.emission_energy_multiplier = 2.2 + 0.6 * flicker
	_light.light_energy = 1.6 + 0.35 * flicker


func _build_forge() -> void:
	if _forge_mesh == null:
		_forge_mesh = StationMeshes.forge()
		_coals_mesh = StationMeshes.forge_coals()
	var model := MeshInstance3D.new()
	model.mesh = _forge_mesh
	model.material_override = _model_material()
	add_child(model)
	# The coals: their own vertex colours, glowing; the glow flickers (_process).
	_embers = StandardMaterial3D.new()
	_embers.vertex_color_use_as_albedo = true
	_embers.roughness = 0.9
	_embers.emission_enabled = true
	_embers.emission = Color(1.0, 0.42, 0.1)
	var coals := MeshInstance3D.new()
	coals.mesh = _coals_mesh
	coals.material_override = _embers
	coals.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(coals)
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.55, 0.25)
	_light.omni_range = 4.5
	_light.position = Vector3(StationMeshes.HEARTH_X, 1.3, 0.35)
	add_child(_light)


## ModelTextures' material on a client with a screen, else a plain vertex-colour one.
static func _model_material() -> Material:
	if ModelTextures.wanted():
		return ModelTextures.material(false)
	if _plain == null:
		_plain = StandardMaterial3D.new()
		_plain.vertex_color_use_as_albedo = true
		_plain.roughness = 1.0
	return _plain
