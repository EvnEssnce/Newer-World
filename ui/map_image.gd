class_name MapImage
extends Node
## The picture under the minimap and the full map (client only): the map seen
## straight down through an orthographic camera, rendered once a few frames
## after the map loads, then kept as a plain texture (the render viewport is
## freed). Whatever the map scene draws is in it: terrain and roads, trees,
## rocks, the town's houses and palisade, props (and anything later maps add)
## with no per-map work. Everything else in the World (players, enemies, gather
## node and station looks, drops) is hidden for the one frame it's taken: the
## maps draw those as icons.
##
## The camera has its own Environment (no fog, flat sky light) so the picture
## isn't hazed by the map's distance fog. On a headless client there's nothing
## to render: `texture` stays null and the maps draw icons on a plain ground.

signal ready_to_draw

## Frames to wait after the map loads before rendering (its _ready builds
## terrain, decor and props; their shaders compile on this render).
const WAIT_FRAMES := 2
## Meters above the highest point the camera sits.
const CAMERA_CLEARANCE := 50.0
## The picture's light: a flat sky light on top of the map's own sun, a little
## darker and less saturated than the game's view so icons stand out on it.
const AMBIENT := Color(0.72, 0.74, 0.78)
const AMBIENT_ENERGY := 0.35
const EXPOSURE := 0.72
const SATURATION := 0.8

## The world (x, z) square the texture covers (MinimapMath.image_square).
var square := Rect2(-30, -30, 60, 60)
## The picture, or null (headless, or not rendered yet).
var texture: Texture2D

var _map: Node3D
## Nodes hidden for the render frame, shown again after it.
var _hidden: Array[Node3D] = []
## Map geometry drawn only near the camera (decor cells, visibility_range_end),
## and that distance: set to 0 (always drawn) for the picture, put back after.
var _ranged := {}
var _pixels := 1024
var _margin := 4.0
var _viewport: SubViewport
var _frames := -1


## Starts the picture of `map` (World/Map).
func setup(map: Node3D) -> void:
	_map = map
	_pixels = int(Tuning.get_value("minimap", "image", "size"))
	_margin = float(Tuning.get_value("minimap", "image", "margin"))
	var bounds := map_bounds(map)
	square = MinimapMath.image_square(Rect2(bounds.position.x, bounds.position.z,
			bounds.size.x, bounds.size.z), _margin)
	if DisplayServer.get_name() == "headless":
		return
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(_pixels, _pixels)
	_viewport.transparent_bg = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_viewport.msaa_3d = Viewport.MSAA_4X
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = square.size.y
	camera.near = 1.0
	var top := bounds.end.y + CAMERA_CLEARANCE
	camera.far = top - bounds.position.y + CAMERA_CLEARANCE
	camera.position = Vector3(square.get_center().x, top, square.get_center().y)
	camera.rotation = Vector3(-PI / 2.0, 0.0, 0.0)  # straight down, north (-Z) at the top
	camera.cull_mask &= ~MapGrass.RENDER_LAYER  # grass near the game camera stays out
	var environment := Environment.new()
	environment.background_mode = Environment.BG_CLEAR_COLOR
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = AMBIENT
	environment.ambient_light_energy = AMBIENT_ENERGY
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_exposure = EXPOSURE
	environment.adjustment_enabled = true
	environment.adjustment_saturation = SATURATION
	camera.environment = environment
	_viewport.add_child(camera)
	add_child(_viewport)
	_frames = WAIT_FRAMES


func _process(_delta: float) -> void:
	if _frames < 0:
		return
	_frames -= 1
	if _frames == 0:
		_hide_others()
		RegionMoodDriver.suspend(_map, true)  # the sun as without region moods
		_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	elif _frames < 0:
		for node in _hidden:
			if is_instance_valid(node):
				node.visible = true
		_hidden.clear()
		for node: GeometryInstance3D in _ranged:
			if is_instance_valid(node):
				node.visibility_range_end = _ranged[node]
		_ranged.clear()
		RegionMoodDriver.suspend(_map, false)
		_finish()


## Draws the map's far decor too (`_ranged`), and hides what the map's
## parent (World) holds besides the map: its 3D children
## and the 3D children of its systems (World/Gathering's node looks, ...).
func _hide_others() -> void:
	var stack: Array[Node] = [_map]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		stack.append_array(node.get_children())
		if node is GeometryInstance3D and (node as GeometryInstance3D).visibility_range_end > 0.0:
			_ranged[node] = (node as GeometryInstance3D).visibility_range_end
			(node as GeometryInstance3D).visibility_range_end = 0.0
	var world := _map.get_parent()
	if world == null:
		return
	for child in world.get_children():
		if child == _map:
			continue
		var nodes: Array[Node] = [child]
		if not child is Node3D:
			nodes = child.get_children()
		for node in nodes:
			if node is Node3D and (node as Node3D).visible:
				(node as Node3D).visible = false
				_hidden.append(node)


## After the render: copies the picture into a texture, clears its outer
## pixels (so drawing past the map's edge shows nothing, not a smeared edge)
## and frees the viewport.
func _finish() -> void:
	var image := _viewport.get_texture().get_image()
	_viewport.queue_free()
	_viewport = null
	if image == null or image.is_empty():
		return
	image.convert(Image.FORMAT_RGBA8)
	var clear := Color(0, 0, 0, 0)
	var last := image.get_width() - 1
	for i in image.get_width():
		image.set_pixel(i, 0, clear)
		image.set_pixel(i, last, clear)
		image.set_pixel(0, i, clear)
		image.set_pixel(last, i, clear)
	image.generate_mipmaps()
	texture = ImageTexture.create_from_image(image)
	ready_to_draw.emit()


## The box (world) around everything `map` draws (its GeometryInstance3D
## descendants); a 60 m square at the origin if it draws nothing.
static func map_bounds(map: Node3D) -> AABB:
	var out := AABB()
	var first := true
	var stack: Array[Node] = [map]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		stack.append_array(node.get_children())
		if node is GeometryInstance3D and (node as GeometryInstance3D).visible \
				and (node as GeometryInstance3D).layers != MapGrass.RENDER_LAYER:
			var instance := node as GeometryInstance3D
			var box := instance.global_transform * instance.get_aabb()
			if box.size == Vector3.ZERO:
				continue
			out = box if first else out.merge(box)
			first = false
	if first:
		return AABB(Vector3(-30, -1, -30), Vector3(60, 2, 60))
	return out
