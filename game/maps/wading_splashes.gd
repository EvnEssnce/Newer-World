class_name WadingSplashes
extends Node3D
## Client, drawing only: ripple rings on the water around the legs of every
## player and enemy wading through a pond or stream (deeper than [wading]
## min_depth), more often the faster it moves and now and then while it stands,
## and a light spray of droplets on a run or a roll. Every machine draws its
## own from the drawn positions (players' drawn_position, enemies' interpolated
## node positions) and the speed between two frames; nothing is sent, nothing
## touches PlayerState, collision or the server. No sound, no slowdown, no
## swimming (design calls still open). Two MultiMeshes (rings, droplets) from
## fixed pools, unshaded, on MapGrass.RENDER_LAYER (the minimap's picture
## leaves them out). Tuning: data/graphics.cfg [wading]. The rules (who wades,
## how often, a ring's size and fade) are WaterLevel's.

const NODE_NAME := "Wading"
## Bodies moving faster than this between two frames teleported (a respawn,
## Blink, Recall): no rings for that frame.
const TELEPORT_SPEED := 40.0
## Droplets fall at this (m/s^2) and vanish at the water.
const DROP_GRAVITY := 9.0
## Frames an invisible ring and droplet are drawn in front of the camera at
## start, so their shader compiles while the world loads, not at the first splash.
const PREWARM_FRAMES := 3

var _world: Node
var _shape: TerrainShape
var _offset := 0.0
var _tuning_version := -1
var _rng := RandomNumberGenerator.new()

# Tuning ([wading]).
var _min_depth := 0.15
var _max_above := 0.25
var _min_speed := 0.8
var _interval := 0.35
var _reference_speed := 6.0
var _idle_interval := 1.6
var _size_start := 0.35
var _size_end := 1.4
var _lifetime := 1.1
var _ring_alpha := 0.55
var _thickness := 0.16
var _lift := 0.06
var _spray_speed := 4.5
var _spray_interval := 0.12
var _spray_drops := 4
var _spray_up := 2.2
var _spray_out := 1.2
var _spray_lifetime := 0.5
var _drop_size := 0.05
var _drop_alpha := 0.7
var _max_distance := 60.0

var _rings: MultiMesh
var _drops: MultiMesh
var _ring_material: StandardMaterial3D
var _drop_material: StandardMaterial3D
# Live rings: [position, age]; droplets: [position, velocity, age, water y].
var _live_rings: Array = []
var _live_drops: Array = []
# Per body (instance id): [last drawn position, ring timer, spray timer].
var _bodies := {}
var _prewarm_left := PREWARM_FRAMES
## Counters for --verbose checks: rings and droplets started.
var rings_started := 0
var drops_started := 0


## True on a machine that draws splashes: a client with a screen, outside the
## editor, with [wading] enabled.
static func wanted() -> bool:
	if Engine.is_editor_hint() or DisplayServer.get_name() == "headless":
		return false
	return bool(Tuning.get_optional("graphics", "wading", "enabled", false))


## Client: adds the splashes under `world` when the map has terrain with
## water and this machine draws them; else nothing. Returns it or null.
static func attach(world: Node) -> WadingSplashes:
	if not wanted():
		return null
	var terrain: Array = WaterLevel.terrain_of(world)
	var shape: TerrainShape = terrain[0]
	if shape == null or (shape.waters.is_empty() and shape.streams.is_empty()):
		return null
	var splashes := WadingSplashes.new()
	splashes.name = NODE_NAME
	splashes._world = world
	splashes._shape = shape
	splashes._offset = terrain[1]
	world.add_child(splashes)
	if LaunchArgs.has_flag("verbose"):
		print("[client] wading ripples on (%d waters, %d streams)" % [shape.waters.size(),
				shape.streams.size()])
	return splashes


func _ready() -> void:
	top_level = true
	_rng.randomize()
	_read_tuning()
	_ring_material = _material()
	_ring_material.render_priority = 1  # after the water's own transparent surface
	_drop_material = _material()
	_rings = _multimesh(_annulus(_thickness), 48)
	var drop_mesh := SphereMesh.new()
	drop_mesh.radius = 0.5
	drop_mesh.height = 1.0
	drop_mesh.radial_segments = 6
	drop_mesh.rings = 3
	_drops = _multimesh(drop_mesh, 96)
	_add_instance(_rings, _ring_material)
	_add_instance(_drops, _drop_material)


func _process(delta: float) -> void:
	if _tuning_version != Tuning.version:
		_read_tuning()
		_rings.mesh = _annulus(_thickness)
	if delta <= 0.0:
		return
	var camera := get_viewport().get_camera_3d()
	if _prewarm_left > 0 and camera:
		_prewarm_left -= 1
	_watch_bodies(delta, camera)
	_age(delta)
	_draw_pool(camera)


func _read_tuning() -> void:
	_tuning_version = Tuning.version
	_min_depth = Tuning.get_value("graphics", "wading", "min_depth")
	_max_above = Tuning.get_value("graphics", "wading", "max_above")
	_min_speed = Tuning.get_value("graphics", "wading", "min_speed")
	_interval = Tuning.get_value("graphics", "wading", "ring_interval")
	_reference_speed = Tuning.get_value("graphics", "wading", "reference_speed")
	_idle_interval = Tuning.get_value("graphics", "wading", "idle_interval")
	_size_start = Tuning.get_value("graphics", "wading", "ring_size_start")
	_size_end = Tuning.get_value("graphics", "wading", "ring_size_end")
	_lifetime = Tuning.get_value("graphics", "wading", "ring_lifetime")
	_ring_alpha = Tuning.get_value("graphics", "wading", "ring_alpha")
	_thickness = Tuning.get_value("graphics", "wading", "ring_thickness")
	_lift = Tuning.get_value("graphics", "wading", "lift")
	_spray_speed = Tuning.get_value("graphics", "wading", "spray_speed")
	_spray_interval = Tuning.get_value("graphics", "wading", "spray_interval")
	_spray_drops = Tuning.get_value("graphics", "wading", "spray_drops")
	_spray_up = Tuning.get_value("graphics", "wading", "spray_up_speed")
	_spray_out = Tuning.get_value("graphics", "wading", "spray_out_speed")
	_spray_lifetime = Tuning.get_value("graphics", "wading", "spray_lifetime")
	_drop_size = Tuning.get_value("graphics", "wading", "drop_size")
	_drop_alpha = Tuning.get_value("graphics", "wading", "drop_alpha")
	_max_distance = Tuning.get_value("graphics", "wading", "max_distance")
	var color: Color = Tuning.get_value("graphics", "wading", "color")
	if _ring_material:
		_ring_material.albedo_color = color
		_drop_material.albedo_color = color
	else:
		set_meta("color", color)


## Every drawn player and enemy near the camera: rings (and spray) while it wades.
func _watch_bodies(delta: float, camera: Camera3D) -> void:
	var seen := {}
	for body in drawn_bodies():
		var id: int = body[0]
		seen[id] = true
		_watch(id, body[1], delta, camera)
	for id in _bodies.keys():
		if not seen.has(id):
			_bodies.erase(id)


## [instance id, drawn feet position] of every living player and enemy this
## client draws (World/Players, World/Enemies).
func drawn_bodies() -> Array:
	var out: Array = []
	for group in ["Players", "Enemies"]:
		var parent := _world.get_node_or_null(group)
		if parent == null:
			continue
		for body in parent.get_children():
			if body is Player and not (body as Player).state.dead:
				out.append([body.get_instance_id(), (body as Player).drawn_position()])
			elif body is Enemy and not (body as Enemy).dead:
				out.append([body.get_instance_id(), (body as Node3D).global_position])
	return out


func _watch(id: int, at: Vector3, delta: float, camera: Camera3D) -> void:
	var entry: Array = _bodies.get(id, [at, 0.0, 0.0])
	var moved: Vector3 = at - (entry[0] as Vector3)
	entry[0] = at
	_bodies[id] = entry
	if camera and camera.global_position.distance_to(at) > _max_distance:
		entry[1] = 0.0
		entry[2] = 0.0
		return
	var speed := Vector2(moved.x, moved.z).length() / delta
	if speed > TELEPORT_SPEED:
		speed = 0.0
	var water := WaterLevel.surface_on(_shape, _offset, at.x, at.z)
	var ground := _shape.surface_height(at.x, at.z) + _offset
	var wading := WaterLevel.is_wading(at.y, ground, water, _min_depth, _max_above)
	var interval := WaterLevel.ring_interval(speed, _min_speed, _interval, _reference_speed,
			_idle_interval) if wading else 0.0
	var rings := WaterLevel.step_timer(entry[1], delta, interval)
	entry[1] = rings[0]
	for _n in int(rings[1]):
		_add_ring(Vector3(at.x, water + _lift, at.z))
	var spray_interval := _spray_interval if wading and speed >= _spray_speed else 0.0
	var spray := WaterLevel.step_timer(entry[2], delta, spray_interval)
	entry[2] = spray[0]
	if int(spray[1]) > 0:
		var heading := Vector2(moved.x, moved.z).normalized()
		for _n in _spray_drops * int(spray[1]):
			_add_drop(at, water, heading)


## A ring on the water at `at` (its surface) and `drops` droplets thrown up
## (FishingLines: a float landing or pulled under).
func splash(at: Vector3, drops: int) -> void:
	_add_ring(at + Vector3.UP * _lift)
	for _n in drops:
		_add_drop(at, at.y, Vector2.ZERO)


func _add_ring(at: Vector3) -> void:
	if _live_rings.size() >= _rings.instance_count:
		_live_rings.pop_front()
	_live_rings.append([at, 0.0])
	rings_started += 1


## A droplet thrown up from the water round the legs, ahead and to the sides
## of the way the body moves.
func _add_drop(at: Vector3, water: float, heading: Vector2) -> void:
	if _live_drops.size() >= _drops.instance_count:
		_live_drops.pop_front()
	var angle := _rng.randf() * TAU
	var side := Vector2(cos(angle), sin(angle))
	var out := (side * 0.6 + heading * 0.8).normalized() * _spray_out * _rng.randf_range(0.5, 1.0)
	var start := Vector3(at.x + side.x * 0.25, water + 0.05, at.z + side.y * 0.25)
	var velocity := Vector3(out.x, _spray_up * _rng.randf_range(0.6, 1.0), out.y)
	_live_drops.append([start, velocity, 0.0, water])
	drops_started += 1


func _age(delta: float) -> void:
	var rings: Array = []
	for ring in _live_rings:
		ring[1] += delta
		if ring[1] < _lifetime:
			rings.append(ring)
	_live_rings = rings
	var drops: Array = []
	for drop in _live_drops:
		drop[2] += delta
		var velocity: Vector3 = drop[1]
		velocity.y -= DROP_GRAVITY * delta
		drop[1] = velocity
		drop[0] = (drop[0] as Vector3) + velocity * delta
		if drop[2] < _spray_lifetime and (drop[0] as Vector3).y >= float(drop[3]):
			drops.append(drop)
	_live_drops = drops


func _draw_pool(camera: Camera3D) -> void:
	var shown := 0
	for ring in _live_rings:
		var look := WaterLevel.ring_at(ring[1], _lifetime, _size_start, _size_end, _ring_alpha)
		_rings.set_instance_transform(shown, Transform3D(Basis().scaled(
				Vector3(look.x, 1.0, look.x)), ring[0]))
		_rings.set_instance_color(shown, Color(1, 1, 1, look.y))
		shown += 1
	var drops := 0
	for drop in _live_drops:
		var fade := 1.0 - float(drop[2]) / maxf(_spray_lifetime, 0.001)
		_drops.set_instance_transform(drops, Transform3D(Basis().scaled(
				Vector3.ONE * _drop_size), drop[0]))
		_drops.set_instance_color(drops, Color(1, 1, 1, _drop_alpha * fade))
		drops += 1
	if _prewarm_left > 0 and camera and shown == 0 and drops == 0:
		var ahead := camera.global_position - camera.global_basis.z * 4.0
		_rings.set_instance_transform(0, Transform3D(Basis(), ahead))
		_rings.set_instance_color(0, Color(1, 1, 1, 0))
		_drops.set_instance_transform(0, Transform3D(Basis().scaled(Vector3.ONE * 0.1), ahead))
		_drops.set_instance_color(0, Color(1, 1, 1, 0))
		shown = 1
		drops = 1
	_rings.visible_instance_count = shown
	_drops.visible_instance_count = drops


func _material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = get_meta("color", Color(0.85, 0.93, 0.97))
	return m


func _multimesh(mesh: Mesh, count: int) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = count
	mm.visible_instance_count = 0
	return mm


func _add_instance(mm: MultiMesh, material: StandardMaterial3D) -> void:
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = mm
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.layers = MapGrass.RENDER_LAYER
	add_child(instance)


## A flat ring 1 m across on the ground plane, `thickness` of its radius wide
## (the outer edge at 1, the inner at 1 - thickness), facing up.
static func _annulus(thickness: float) -> ArrayMesh:
	var inner := clampf(1.0 - thickness, 0.0, 0.99)
	var segments := 32
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	for i in segments:
		var a0 := TAU * i / segments
		var a1 := TAU * (i + 1) / segments
		var o0 := Vector3(cos(a0), 0.0, sin(a0))
		var o1 := Vector3(cos(a1), 0.0, sin(a1))
		for v in [o0, o1, o1 * inner, o0, o1 * inner, o0 * inner]:
			vertices.append(v)
			normals.append(Vector3.UP)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
