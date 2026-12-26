extends Node
## Measures how fast the world map draws, without a server or a login: loads
## the map the way a client does (terrain, decor, props, water, grass, gather
## nodes, townspeople), stands the camera at a few fixed spots in Ashvale and
## Coldmarch and prints the average frame, the graphics card's and the
## renderer's time, and what was drawn, for each. Run it with
## tools/fps_tour.ps1. Same spots every time, so two runs compare.
## Flags after "--": --preset=low|medium|high (default: this machine's choice),
## --seconds=S per spot (default 2), --spots=a,b (default all), --detail (each
## spot again with one part of the world hidden at a time: what it costs),
## --shots=DIR (one picture per spot), --size=1920x1080 (the picture's size,
## default the window's: drawn off screen, so the window can stay small and
## out of the way), --tune=... as everywhere.

## Name, camera (x, z), heading (degrees: 0 = north, 90 = west), region.
const SPOTS := [
	["town_plaza", Vector2(0.0, 122.0), 0.0, "Ashvale"],
	["town_gate_west", Vector2(-22.0, 105.0), 90.0, "Ashvale"],
	["town_north_road", Vector2(10.0, 62.0), 0.0, "Ashvale"],
	["west_forest", Vector2(-300.0, -70.0), 60.0, "Ashvale"],
	["thicket", Vector2(-323.0, -88.0), 200.0, "Ashvale"],
	["mirror_lake", Vector2(-32.0, 14.0), 0.0, "Ashvale"],
	["coldmarch_watch", Vector2(-45.0, -272.0), 0.0, "Coldmarch"],
	["coldmarch_mid", Vector2(-100.0, -430.0), 0.0, "Coldmarch"],
]
## Meters the camera is over the ground, and how far it looks down (degrees):
## about the game's own camera.
const CAMERA_HEIGHT := 3.0
const CAMERA_PITCH := -10.0
## Frames given to a new spot before measuring, at least (the grass and the
## near and far models settle), and seconds.
const SETTLE_FRAMES := 8
const SETTLE_SECONDS := 1.0

var _map: GameMap
var _view := SubViewport.new()
var _camera := Camera3D.new()
var _nodes: Array[GatherNodeVisual] = []
var _seconds := 2.0


func _ready() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	_seconds = float(LaunchArgs.get_value("seconds", "2"))
	CharacterModel.preload_assets()
	_map = GameMap.instantiate_map(GameMap.current_id())
	var size := LaunchArgs.get_value("size").split("x", false)
	_view.size = Vector2i(int(size[0]), int(size[1])) if size.size() == 2 else get_window().size
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_view)
	_view.add_child(_map)
	_add_gather_nodes()
	_add_npcs()
	_camera.fov = float(Tuning.get_optional("camera", "camera", "fov", 75.0))
	_view.add_child(_camera)
	_camera.make_current()
	if not LaunchArgs.get_value("preset").is_empty():
		PlayerSettings.current().graphics_preset = LaunchArgs.get_value("preset")
	GraphicsQuality.apply(_map, _view)
	RegionMoodDriver.attach(_map, GraphicsQuality.current_values())
	RenderingServer.viewport_set_measure_render_time(_view.get_viewport_rid(), true)
	print("TOUR %s, %s, preset %s, %dx%d" % [RenderingServer.get_video_adapter_name(),
			GraphicsQuality.renderer(), GraphicsQuality.current_preset(),
			_view.size.x, _view.size.y])
	_run()


func _add_gather_nodes() -> void:
	var group := Node3D.new()
	group.name = "TourGatherNodes"
	_map.add_child(group)
	for marker in _map.markers("GatherNodes"):
		var params := GatherNodeParams.get_kind(String(marker.get_meta("kind", "")))
		if params == null:
			continue
		var visual := GatherNodeVisual.new()
		group.add_child(visual)
		visual.position = marker.position
		visual.setup(params.visual, params.tier)
		_nodes.append(visual)


func _add_npcs() -> void:
	var group := Node3D.new()
	group.name = "TourNpcs"
	_map.add_child(group)
	var defs := NpcDefs.current()
	for marker in _map.markers("Npcs"):
		var def := defs.get_npc(String(marker.get_meta("npc", "")))
		if def == null:
			continue
		var visual := NpcVisual.new()
		group.add_child(visual)
		visual.transform = marker.transform
		visual.setup(def, defs.view_distance)


func _run() -> void:
	var only := LaunchArgs.get_value("spots").split(",", false)
	for spot: Array in SPOTS:
		if not only.is_empty() and not only.has(spot[0]):
			continue
		var at: Vector2 = spot[1]
		_camera.position = Vector3(at.x, _map.ground_height(at.x, at.y) + CAMERA_HEIGHT, at.y)
		_camera.rotation = Vector3(deg_to_rad(CAMERA_PITCH), deg_to_rad(spot[2]), 0.0)
		for visual in _nodes:
			visual.update_distance(_camera.position)
		await _frames(SETTLE_FRAMES, SETTLE_SECONDS)
		await _measure("%s (%s)" % [spot[0], spot[3]], _seconds)
		var shots := LaunchArgs.get_value("shots")
		if not shots.is_empty():
			_view.get_texture().get_image().save_png(shots.path_join(spot[0] + ".png"))
		if LaunchArgs.has_flag("detail"):
			await _detail()
	print("TOUR done")
	get_tree().quit()


## At least `count` frames and `seconds` s.
func _frames(count: int, seconds: float) -> void:
	var start := Time.get_ticks_msec()
	var n := 0
	while n < count or Time.get_ticks_msec() - start < seconds * 1000.0:
		await RenderingServer.frame_post_draw
		n += 1


func _measure(label: String, seconds: float) -> void:
	var viewport := _view
	var rid := viewport.get_viewport_rid()
	var gpu := 0.0
	var cpu := 0.0
	var n := 0
	var start := Time.get_ticks_usec()
	while n < 3 or Time.get_ticks_usec() - start < seconds * 1000000.0:
		await RenderingServer.frame_post_draw
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(rid)
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(rid) + RenderingServer.get_frame_setup_time_cpu()
		n += 1
	var frame := (Time.get_ticks_usec() - start) / 1000.0 / n
	var seen := Viewport.RENDER_INFO_TYPE_VISIBLE
	var shadow := Viewport.RENDER_INFO_TYPE_SHADOW
	var draws := Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME
	var tris := Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME
	print("TOUR %-32s %7.1f fps  frame %7.2f ms  gpu %7.2f  render cpu %5.2f | draws %4d + shadows %4d | triangles %5dk + shadows %5dk"
			% [label, 1000.0 / maxf(frame, 0.001), frame, gpu / n, cpu / n,
			viewport.get_render_info(seen, draws), viewport.get_render_info(shadow, draws),
			viewport.get_render_info(seen, tris) / 1000, viewport.get_render_info(shadow, tris) / 1000])


## The same spot with one part of the world hidden at a time, then without
## the sun's shadows: the time saved is what that part costs.
func _detail() -> void:
	var groups := _groups()
	for label: String in groups:
		var hidden: Array = (groups[label] as Array).filter(func(node: Node3D) -> bool: return node.visible)
		if hidden.is_empty():
			continue
		for node: Node3D in hidden:
			node.visible = false
		await _frames(3, 0.1)
		await _measure("  without %s" % label, _seconds / 2.0)
		for node: Node3D in hidden:
			node.visible = true
	for child in _map.get_children():
		var sun := child as DirectionalLight3D
		if sun and sun.shadow_enabled:
			sun.shadow_enabled = false
			await _frames(3, 0.1)
			await _measure("  without shadows", _seconds / 2.0)
			sun.shadow_enabled = true


func _groups() -> Dictionary:
	var groups := {"trees": [], "rocks": [], "plants": [], "grass": [], "water": [],
			"ground": [_map.terrain], "gather nodes": [_map.get_node("TourGatherNodes")],
			"props": [_map.get_node(GameMap.PROPS)], "npcs": [_map.get_node("TourNpcs")]}
	for child in _map.get_children():
		if child is MapDecor:
			for part in child.get_children():
				for label: String in ["trees", "rocks", "plants"]:
					if part is Node3D and String(part.name).to_lower().begins_with(label):
						(groups[label] as Array).append(part)
		elif child is MapGrass:
			(groups["grass"] as Array).append(child)
		elif child is MapWater:
			(groups["water"] as Array).append(child)
	return groups
