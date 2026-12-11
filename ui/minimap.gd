class_name Minimap
extends Control
## The round minimap in the bottom-right corner (client only, built in code):
## the map's picture (MapImage) around you, turning with the camera (data/
## minimap.cfg [minimap] rotate, unless this machine's settings say otherwise:
## PlayerSettings, the O panel; an N on the rim shows north), with your arrow
## in the middle, other players and enemies this client has (MapSource), gather
## nodes by kind (dimmed while depleted), stations, spawn shrines and camp
## marks. Party members and stations past the rim are pinned to it, so they
## can always be found. Hidden while the full map (M) is open. Redrawn every
## frame; nothing is sent.

const RIM := Color(0.62, 0.5, 0.32)
const RIM_DARK := Color(0.1, 0.09, 0.08, 0.92)
## Under the picture (and instead of it on a headless client).
const GROUND := Color(0.13, 0.14, 0.15, 0.92)
const NAME_COLOR := Color(0.95, 0.88, 0.7)
const NORTH_COLOR := Color(1.0, 0.92, 0.7)
const SIDES := 72
## Icon sizes (pixels).
const YOU_SIZE := 15.0
const PLAYER_SIZE := 7.0
const ENEMY_SIZE := 7.0
const NODE_SIZE := 13.0
const STATION_SIZE := 11.0
const SHRINE_SIZE := 10.0
const CAMP_SIZE := 13.0
## Pixels inside the rim that pinned icons sit at.
const PIN_INSET := 7.0

var _source: MapSource
var _image: MapImage
var _diameter := 230.0
var _radius_m := 70.0
var _rotate := true


func setup(source: MapSource, image: MapImage) -> void:
	_source = source
	_image = image


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_diameter = float(Tuning.get_value("minimap", "minimap", "size"))
	_radius_m = float(Tuning.get_value("minimap", "minimap", "radius"))
	_rotate = bool(Tuning.get_value("minimap", "minimap", "rotate"))
	var right := float(Tuning.get_value("minimap", "minimap", "margin_right"))
	var bottom := float(Tuning.get_value("minimap", "minimap", "margin_bottom"))
	set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	offset_right = -right
	offset_left = -right - _diameter
	offset_bottom = -bottom
	offset_top = -bottom - _diameter


func _process(_delta: float) -> void:
	if visible:
		queue_redraw()


func _draw() -> void:
	var centre := Vector2(_diameter, _diameter) / 2.0
	var radius := _diameter / 2.0 - 3.0
	var scale := radius / _radius_m
	var local := _source.local_player() if _source else null
	var here := MapSource.xz(local.global_position) if local else Vector2.ZERO
	var rotate := PlayerSettings.current().minimap_rotate_or(_rotate)
	var yaw := local.get_camera_yaw() if local and rotate else 0.0
	draw_circle(centre, radius + 4.0, RIM_DARK)
	var disc := MinimapMath.circle_points(centre, radius, SIDES)
	draw_colored_polygon(disc, GROUND)
	if _image and _image.texture:
		var uvs := PackedVector2Array()
		for point in disc:
			uvs.append(MinimapMath.uv(MinimapMath.to_world(point - centre, here, yaw, scale), _image.square))
		draw_colored_polygon(disc, Color.WHITE, uvs, _image.texture)
	if _source == null or local == null:
		_draw_rim(centre, radius, yaw)
		return
	var inner := radius - 2.0
	var at := func(xz: Vector2) -> Vector2:
		return centre + MinimapMath.to_map(xz, here, yaw, scale)
	for camp in _source.camps:
		var p: Vector2 = at.call(camp["pos"])
		if MinimapMath.inside(p - centre, inner - CAMP_SIZE / 2.0):
			MapIcons.draw_camp(self, p, CAMP_SIZE, 0.75)
	for shrine in _source.shrines:
		var p: Vector2 = at.call(shrine)
		if MinimapMath.inside(p - centre, inner - SHRINE_SIZE / 2.0):
			MapIcons.draw_shrine(self, p, SHRINE_SIZE)
	for i in _source.nodes.size():
		var node := _source.nodes[i]
		var p: Vector2 = at.call(MapSource.xz(node.position))
		if MinimapMath.inside(p - centre, inner - NODE_SIZE / 2.0):
			MapIcons.draw_node(self, p, NODE_SIZE, _source.node_visuals[i], node.is_available())
	for enemy in _source.enemies():
		if enemy.dead:
			continue
		var p: Vector2 = at.call(MapSource.xz(enemy.global_position))
		if MinimapMath.inside(p - centre, inner - ENEMY_SIZE / 2.0):
			MapIcons.draw_enemy(self, p, ENEMY_SIZE, enemy.params.stationary)
	for station: Array in _source.stations:
		var p: Vector2 = at.call(station[0])
		MapIcons.draw_station(self, centre + MinimapMath.clamp_to_radius(p - centre, inner - PIN_INSET),
				STATION_SIZE)
	for player in _source.other_players():
		var party := _source.in_party(local.peer_id, player.peer_id)
		var p: Vector2 = at.call(MapSource.xz(player.global_position))
		if party:
			p = centre + MinimapMath.clamp_to_radius(p - centre, inner - PIN_INSET)
		elif not MinimapMath.inside(p - centre, inner - PLAYER_SIZE / 2.0):
			continue
		MapIcons.draw_player(self, p, PLAYER_SIZE, party, player.state.dead)
	MapIcons.draw_you(self, centre, MinimapMath.heading(local.state.yaw, yaw), YOU_SIZE)
	_draw_rim(centre, radius, yaw)


## The rim, its north marker and the map's name under it.
func _draw_rim(centre: Vector2, radius: float, yaw: float) -> void:
	draw_arc(centre, radius + 1.0, 0.0, TAU, SIDES, RIM, 3.0, true)
	draw_arc(centre, radius + 3.5, 0.0, TAU, SIDES, Color(0, 0, 0, 0.6), 1.5, true)
	var font := ThemeDB.fallback_font
	# Small ticks at the four points of the compass; north gets the letter.
	for i in 4:
		var direction := Vector2(0, -1).rotated(yaw + i * PI / 2.0)
		draw_line(centre + direction * (radius - 5.0), centre + direction * (radius + 1.0),
				Color(RIM.lightened(0.3), 0.9), 2.0, true)
	var north := centre + Vector2(0, -1).rotated(yaw) * (radius + 1.0)
	draw_circle(north, 9.0, RIM_DARK)
	draw_arc(north, 9.0, 0.0, TAU, 20, RIM, 1.5, true)
	draw_string(font, north + Vector2(-5.5, 5.0), "N", HORIZONTAL_ALIGNMENT_CENTER, 11.0, 13,
			NORTH_COLOR)
	if _source:
		var name_at := centre + Vector2(-_diameter / 2.0, radius + 21.0)
		draw_string_outline(font, name_at, _source.map_name, HORIZONTAL_ALIGNMENT_CENTER, _diameter,
				13, 4, Color(0, 0, 0, 0.9))
		draw_string(font, name_at, _source.map_name, HORIZONTAL_ALIGNMENT_CENTER, _diameter, 13,
				NAME_COLOR)
