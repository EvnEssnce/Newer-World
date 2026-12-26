@tool
class_name MapWater
extends Node3D
## A map's ponds, lakes and streams (the Terrain's Waters and Streams
## markers carve their beds): each one's surface (WaterMeshes, the rippling
## flat-shaded water shader) and its reeds and lily pads. Visual only: no collider, so players and
## enemies wade through (the beds are at most `depth` m deep and walkable;
## the enemies' navmesh follows the ground). Built on every machine when the
## map loads, and in the editor (Rebuild after moving a Waters marker and
## rebuilding the Terrain). On a client, a tiny invisible triangle in front
## of the camera for a few frames compiles the shader before a pond comes
## into view.

const SHADER := preload("res://game/maps/water.gdshader")
const PREWARM_FRAMES := 3

@export var terrain_path := NodePath("../Terrain")
@export var seed_value := 5
@export_tool_button("Rebuild") var _rebuild_button := rebuild

static var _surface_material: ShaderMaterial
static var _version := -1
static var _plant_material: StandardMaterial3D

var _built: Array[Node] = []
var _prewarm: Node3D
var _prewarm_frames := -1


func _ready() -> void:
	rebuild()


func rebuild() -> void:
	for node in _built:
		if is_instance_valid(node):
			node.queue_free()
	_built.clear()
	var terrain := get_node_or_null(terrain_path) as Terrain
	if terrain == null:
		set_process(false)
		return
	var shape := terrain.shape()
	for i in shape.waters.size():
		var surface := WaterMeshes.surface(shape, i)
		if surface != null:
			var water := MeshInstance3D.new()
			water.name = "Water%d" % i
			water.mesh = surface
			surface.surface_set_material(0, surface_material())
			water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			water.position = terrain.position
			_add(water)
		var plants := WaterMeshes.plants(shape, i, seed_value * 1000 + i)
		if plants != null:
			var node := MeshInstance3D.new()
			node.name = "Plants%d" % i
			node.mesh = plants
			plants.surface_set_material(0, _plant())
			node.position = terrain.position
			_add(node)
	for i in shape.streams.size():
		var surface := WaterMeshes.stream_surface(shape, i)
		if surface != null:
			var water := MeshInstance3D.new()
			water.name = "Stream%d" % i
			water.mesh = surface
			surface.surface_set_material(0, surface_material())
			water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			water.position = terrain.position
			_add(water)
		var reeds := WaterMeshes.stream_plants(shape, i, seed_value * 1000 + 500 + i)
		if reeds != null:
			var node := MeshInstance3D.new()
			node.name = "StreamPlants%d" % i
			node.mesh = reeds
			reeds.surface_set_material(0, _plant())
			node.position = terrain.position
			_add(node)
	set_process(not _built.is_empty() and not Engine.is_editor_hint()
			and DisplayServer.get_name() != "headless")


## Client: how far stream `i` has come up its bed (StoryWorld): 1 = running, 0 =
## dry, between = a surface up to `depth` m lower.
func set_stream_flow(i: int, flow: float, depth: float) -> void:
	var surface := get_node_or_null("Stream%d" % i) as MeshInstance3D
	if surface == null:
		return
	surface.visible = flow > 0.0
	surface.position.y = (get_node(terrain_path) as Node3D).position.y - (1.0 - flow) * depth


## The water shader's material (shared by every pond), its uniforms set from
## data/graphics.cfg [water] again whenever the tuning moves (Tuning.version;
## not in the editor: the shader's defaults there).
static func surface_material() -> ShaderMaterial:
	if _surface_material == null:
		_surface_material = ShaderMaterial.new()
		_surface_material.shader = SHADER
	if not Engine.is_editor_hint() and _version != Tuning.version:
		_version = Tuning.version
		var params := shader_params(GraphicsQuality.section("water"))
		for key: String in params:
			_surface_material.set_shader_parameter(key, params[key])
	return _surface_material


## [water] as the shader's uniforms (pure, unit tested): `enabled` (per-pixel
## depth on), foam/full depth (full > foam > 0), the edge fade and foam line
## (>= 0, strength 0..1), and WaterMeshes' depth colours as Vector4s (the
## vertex colours' curve, so both ways look alike). Missing or wrong-typed keys take
## the defaults.
static func shader_params(section: Dictionary) -> Dictionary:
	var foam := maxf(_num(section.get("foam_depth"), WaterMeshes.FOAM_DEPTH), 0.01)
	return {
		"use_depth": section.get("enabled", true) if section.get("enabled", true) is bool else true,
		"foam_depth": foam,
		"full_depth": maxf(_num(section.get("full_depth"), WaterMeshes.FULL_DEPTH), foam + 0.01),
		"edge_fade": maxf(_num(section.get("edge_fade"), 0.06), 0.0),
		"foam_line_width": maxf(_num(section.get("foam_line_width"), 0.3), 0.0),
		"foam_line_strength": clampf(_num(section.get("foam_line_strength"), 0.55), 0.0, 1.0),
		"foam_color": _vec4(WaterMeshes.FOAM),
		"shallow_color": _vec4(WaterMeshes.SHALLOW),
		"deep_color": _vec4(WaterMeshes.DEEP),
	}


## A colour as a plain Vector4: Forward+ treats a Color uniform as sRGB and
## converts it, a Vector4 reaches the shader as the vertex colours do.
static func _vec4(c: Color) -> Vector4:
	return Vector4(c.r, c.g, c.b, c.a)


static func _num(value: Variant, default: float) -> float:
	return float(value) if value is float or value is int else default


func _process(_delta: float) -> void:
	if _prewarm_frames > 0:
		_prewarm_frames -= 1
		if _prewarm_frames == 0:
			if is_instance_valid(_prewarm):
				_prewarm.queue_free()
			set_process(false)
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var warm := MeshInstance3D.new()
	warm.mesh = WaterMeshes.prewarm_mesh()
	warm.mesh.surface_set_material(0, surface_material())
	warm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	warm.position = Vector3(0.0, 0.0, -4.0)
	camera.add_child(warm)
	_prewarm = warm
	_prewarm_frames = PREWARM_FRAMES


static func _plant() -> StandardMaterial3D:
	if _plant_material == null:
		_plant_material = StandardMaterial3D.new()
		_plant_material.vertex_color_use_as_albedo = true
		_plant_material.roughness = 1.0
	return _plant_material


func _add(node: Node) -> void:
	add_child(node)
	_built.append(node)
