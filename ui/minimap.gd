class_name Minimap
extends Control
## The minimap in the bottom-right corner (client only, built in code), round
## or square (data/minimap.cfg [minimap] square, unless this machine's settings
## say otherwise: PlayerSettings, the O panel):
## the map's picture (MapImage) around you, turning with the camera (data/
## minimap.cfg [minimap] rotate, unless this machine's settings say otherwise:
## PlayerSettings, the O panel; an N on the rim shows north), with your arrow
## in the middle, gather nodes by kind (dimmed while depleted), stations, where
## your tracked quests send you (MapSource.quest_targets) and party members;
## with [minimap] show_nearby also the enemies and other players this client
## has. Party members, stations and each quest's nearest target past the rim
## (the circle or the square's edge, MinimapMath.clamp_to_frame) are pinned to
## it (stations only within [minimap] station_pin_range,
## MinimapMath.station_on_minimap), so they can always be found. Hidden while the full map (M) is open. Redrawn every
## frame; nothing is sent.
## Zoom: the radius (meters from you to the rim) is data/minimap.cfg [minimap]
## radius until the player picks one of zoom_steps (PlayerSettings
## minimap_radius: the O panel's "Minimap zoom", or the Minimap zoom in / out
## keys, unbound by default); icons keep their pixel size, positions and pins
## follow the radius. At a radius of at least view_ring_from a faint ring
## shows the view radius (nothing past it is known).
## Dragging: with the mouse free (Esc), a left-drag on the minimap pans it at
## its zoom, kept inside the map (MinimapPan, MinimapMath.pan_minimap; your
## arrow is pinned to the rim once off it, the turn with the camera is kept);
## a re-centre mark shows on the rim (bottom left) while panned. It centres on
## you again when the mouse is captured, on a click on that mark, or after
## [minimap] pan_return s without a drag. While the mouse is free the minimap
## takes every mouse button press on it (the circle or square, `_has_point`),
## so a click there never reaches the game (Player would recapture the mouse);
## while captured it takes none.

const RIM := Color(0.62, 0.5, 0.32)
const RIM_DARK := Color(0.1, 0.09, 0.08, 0.92)
## Under the picture (and instead of it on a headless client).
const GROUND := Color(0.13, 0.14, 0.15, 0.92)
const NAME_COLOR := Color(0.95, 0.88, 0.7)
const NORTH_COLOR := Color(1.0, 0.92, 0.7)
## The view-radius ring (as the full map's, a little fainter).
const VIEW_RING := Color(1.0, 0.86, 0.35, 0.3)
const SIDES := 72
## Icon sizes (pixels).
const YOU_SIZE := 15.0
const PLAYER_SIZE := 7.0
const ENEMY_SIZE := 7.0
const NODE_SIZE := 13.0
const STATION_SIZE := 11.0
const QUEST_SIZE := 15.0
## Pixels inside the rim that pinned icons sit at.
const PIN_INSET := 7.0
## The re-centre mark's radius and the click's reach round it (pixels).
const MARK_RADIUS := 10.0
const MARK_REACH := 13.0

var _source: MapSource
var _image: MapImage
var _diameter := 230.0
## data/minimap.cfg radius (until the player picks a zoom step) and steps.
var _radius_m := 70.0
var _zoom_steps: Array[float] = [70.0]
var _view_ring_from := 0.0
var _station_pin_range := 150.0
var _rotate := true
var _square := false
var _show_nearby := true
var _enemy_style := MapIcons.EnemyStyle.new()
## The drag off you (MinimapPan), its data/minimap.cfg time-out (s) and the
## cursor's last spot during a drag (local pixels).
var _pan := MinimapPan.new()
var _pan_return := 5.0
var _drag_from := Vector2.ZERO


func setup(source: MapSource, image: MapImage) -> void:
	_source = source
	_image = image


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_to_group(LootHud.KEEP_CLEAR_GROUP)  # the loot feed stays clear of it
	_diameter = float(Tuning.get_value("minimap", "minimap", "size"))
	_radius_m = float(Tuning.get_value("minimap", "minimap", "radius"))
	_zoom_steps = PlayerSettings.tuned_zoom_steps()
	_view_ring_from = float(Tuning.get_value("minimap", "minimap", "view_ring_from"))
	_station_pin_range = float(Tuning.get_value("minimap", "minimap", "station_pin_range"))
	_rotate = bool(Tuning.get_value("minimap", "minimap", "rotate"))
	_square = bool(Tuning.get_value("minimap", "minimap", "square"))
	_show_nearby = bool(Tuning.get_value("minimap", "minimap", "show_nearby"))
	_enemy_style = MapIcons.enemy_style_from_tuning()
	_pan_return = float(Tuning.get_value("minimap", "minimap", "pan_return"))
	var right := float(Tuning.get_value("minimap", "minimap", "margin_right"))
	var bottom := float(Tuning.get_value("minimap", "minimap", "margin_bottom"))
	set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	offset_right = -right
	offset_left = -right - _diameter
	offset_bottom = -bottom
	offset_top = -bottom - _diameter


func _process(delta: float) -> void:
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	_pan.step(delta, captured, _pan_return)
	# Clicks on it only while the mouse is free (never steal a captured click).
	mouse_filter = Control.MOUSE_FILTER_STOP if visible and not captured else Control.MOUSE_FILTER_IGNORE
	if visible:
		queue_redraw()


## True while the minimap is dragged off you.
func is_panned() -> bool:
	return _pan.panned


## The picture's centre and radius in this control's pixels, and its shape.
func _centre() -> Vector2:
	return Vector2(_diameter, _diameter) / 2.0


func _radius() -> float:
	return _diameter / 2.0 - 3.0


func _is_square() -> bool:
	return PlayerSettings.current().minimap_square_or(_square)


## Only the minimap's own shape (and the re-centre mark) takes clicks, not the
## corners of its box.
func _has_point(point: Vector2) -> bool:
	var square := _is_square()
	if MinimapMath.inside_frame(point - _centre(), _radius() + 4.0, square):
		return true
	return _pan.panned and _on_mark(point)


func _on_mark(point: Vector2) -> bool:
	return point.distance_to(MinimapMath.recentre_mark(_centre(), _radius() + 1.0, _is_square())) <= MARK_REACH


## A left press starts a drag (or, on the re-centre mark, centres on you);
## every mouse button press is taken (accept_event) so none reaches Player.
func _gui_input(event: InputEvent) -> void:
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		return
	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index == MOUSE_BUTTON_LEFT:
			if button.pressed and _pan.panned and _on_mark(button.position):
				_pan.reset()
			elif button.pressed:
				_pan.press()
				_drag_from = button.position
			else:
				_pan.release()
		accept_event()
	elif event is InputEventMouseMotion and _pan.dragging:
		var at := (event as InputEventMouseMotion).position
		var local := _source.local_player() if _source else null
		if local and _image:
			var yaw := local.get_camera_yaw() if PlayerSettings.current().minimap_rotate_or(_rotate) else 0.0
			var reach_m := radius_m()
			_pan.drag_by(at - _drag_from, MapSource.xz(local.global_position), _image.square, reach_m, yaw,
					_radius() / reach_m)
		_drag_from = at
		accept_event()


## The radius in use (meters from you to the rim): the player's zoom step, else
## the data's.
func radius_m() -> float:
	return PlayerSettings.current().minimap_radius_or(_radius_m, _zoom_steps)


## The Minimap zoom in / out keys (no default key: InputActions): one step,
## saved on this machine.
func _unhandled_input(event: InputEvent) -> void:
	if not visible or event.is_echo():
		return
	var zoom_in := event.is_action_pressed(&"minimap_zoom_in", false, true)
	if not zoom_in and not event.is_action_pressed(&"minimap_zoom_out", false, true):
		return
	var settings := PlayerSettings.current()
	if settings.step_minimap_zoom(zoom_in, _radius_m, _zoom_steps):
		settings.save()
	get_viewport().set_input_as_handled()


func _draw() -> void:
	var centre := _centre()
	var radius := _radius()
	var reach_m := radius_m()
	var scale := radius / reach_m
	var local := _source.local_player() if _source else null
	# `me`: where you are; `here`: the minimap's centre (you, unless dragged off).
	var me := MapSource.xz(local.global_position) if local else Vector2.ZERO
	var here := _pan.centre(me)
	var panned := _pan.panned
	var settings := PlayerSettings.current()
	var rotate := settings.minimap_rotate_or(_rotate)
	var square := settings.minimap_square_or(_square)
	var yaw := local.get_camera_yaw() if local and rotate else 0.0
	# The picture's outline: a circle, or a square that stays square to the
	# screen while the map turns inside it (four corners are enough: the
	# world-to-picture mapping is affine).
	var disc := MinimapMath.square_points(centre, radius) if square \
			else MinimapMath.circle_points(centre, radius, SIDES)
	if square:
		draw_colored_polygon(MinimapMath.square_points(centre, radius + 4.0), RIM_DARK)
	else:
		draw_circle(centre, radius + 4.0, RIM_DARK)
	draw_colored_polygon(disc, GROUND)
	if _image and _image.texture:
		var uvs := PackedVector2Array()
		for point in disc:
			uvs.append(MinimapMath.uv(MinimapMath.to_world(point - centre, here, yaw, scale), _image.square))
		draw_colored_polygon(disc, Color.WHITE, uvs, _image.texture)
	if _source == null or local == null:
		_draw_rim(centre, radius, yaw, square)
		return
	var inner := radius - 2.0
	var at := func(xz: Vector2) -> Vector2:
		return centre + MinimapMath.to_map(xz, here, yaw, scale)
	if _show_nearby and not panned \
			and MinimapMath.show_view_ring(reach_m, _source.view_radius, _view_ring_from):
		draw_arc(centre, _source.view_radius * scale, 0.0, TAU, SIDES, VIEW_RING, 1.5, true)
	var targets := _source.quest_targets()
	for target in targets:
		var p: Vector2 = at.call(target.pos)
		if MinimapMath.inside_frame(p - centre, inner - target.radius * scale, square):
			MapIcons.draw_quest_area(self, p, target.radius * scale)
	for icon in _source.node_icons:
		var i := icon.ids[0]
		if not _source.node_shown(i):
			continue
		var p: Vector2 = at.call(icon.pos)
		if MinimapMath.inside_frame(p - centre, inner - NODE_SIZE / 2.0, square):
			MapIcons.draw_node(self, p, NODE_SIZE, _source.node_visuals[i], _source.icon_available(icon),
					_source.node_tiers[i])
	# Idle enemies first, so fighting ones are drawn on top of them.
	for fighting_pass: bool in ([false, true] if _show_nearby else []):
		for enemy in _source.enemies():
			var fighting := MapIcons.enemy_fighting(enemy.drawn_mode) and not enemy.params.stationary
			if enemy.dead or fighting != fighting_pass:
				continue
			var p: Vector2 = at.call(MapSource.xz(enemy.global_position))
			var half := MapIcons.enemy_size(ENEMY_SIZE, fighting, _enemy_style) / 2.0
			if MinimapMath.inside_frame(p - centre, inner - half, square):
				MapIcons.draw_enemy(self, p, ENEMY_SIZE, enemy.params.stationary, fighting, _enemy_style)
	for station: Array in _source.stations:
		if not MinimapMath.station_on_minimap(station[0], here, _station_pin_range, reach_m):
			continue
		var p: Vector2 = at.call(station[0])
		MapIcons.draw_station(self, centre + MinimapMath.clamp_to_frame(p - centre, inner - PIN_INSET, square),
				STATION_SIZE, station[2])
	# Each quest's targets in sight, or its nearest one pinned to the rim.
	for i in targets.size():
		var p: Vector2 = at.call(targets[i].pos)
		if MinimapMath.inside_frame(p - centre, inner - PIN_INSET, square) or QuestTargets.is_nearest(targets, i, me):
			MapIcons.draw_quest_target(self,
					centre + MinimapMath.clamp_to_frame(p - centre, inner - PIN_INSET, square),
					QUEST_SIZE * (MapIcons.MAIN_QUEST_SCALE if targets[i].main else 1.0))
	for player in _source.other_players():
		var party := _source.in_party(local.peer_id, player.peer_id)
		var p: Vector2 = at.call(MapSource.xz(player.global_position))
		if party:
			p = centre + MinimapMath.clamp_to_frame(p - centre, inner - PIN_INSET, square)
		elif not _show_nearby or not MinimapMath.inside_frame(p - centre, inner - PLAYER_SIZE / 2.0, square):
			continue
		MapIcons.draw_player(self, p, PLAYER_SIZE, party, player.state.dead)
	# Off the centre while dragged: pinned to the rim once past it, like party members.
	var you_at := centre
	if panned:
		you_at = centre + MinimapMath.clamp_to_frame(at.call(me) - centre, inner - PIN_INSET, square)
	MapIcons.draw_you(self, you_at, MinimapMath.heading(local.state.yaw, yaw), YOU_SIZE)
	_draw_rim(centre, radius, yaw, square)
	_draw_sense(centre, radius + 1.0, me, local.get_camera_yaw(), yaw, square)
	if panned:
		_draw_recentre_mark(MinimapMath.recentre_mark(centre, radius + 1.0, square))


## A sense arc on the rim toward each sense point of an open quest objective
## (SenseMath): warmer as the camera (`look_yaw`) faces it and as you (`me`)
## near it. `map_yaw` = the minimap's own turn.
func _draw_sense(centre: Vector2, half: float, me: Vector2, look_yaw: float, map_yaw: float,
		square: bool) -> void:
	var points := _source.sense_points()
	if points.is_empty():
		return
	var style := SenseMath.current()
	var time := Time.get_ticks_msec() / 1000.0
	for point in points:
		SenseMath.draw_arc(self, centre, half, MinimapMath.to_map(point, me, map_yaw, 1.0),
				SenseMath.warmth(me, look_yaw, point, style), style, square, time)


## The re-centre mark (while dragged off you): a small dark disc on the rim
## with a ringed dot, like a "you are here" target.
func _draw_recentre_mark(at: Vector2) -> void:
	draw_circle(at, MARK_RADIUS, RIM_DARK)
	draw_arc(at, MARK_RADIUS, 0.0, TAU, 24, RIM, 1.5, true)
	draw_arc(at, MARK_RADIUS * 0.5, 0.0, TAU, 16, NORTH_COLOR, 1.5, true)
	draw_circle(at, 1.8, NORTH_COLOR)
	for direction: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		draw_line(at + direction * MARK_RADIUS * 0.5, at + direction * MARK_RADIUS * 0.8, NORTH_COLOR, 1.5,
				true)


## The rim (round or square), its north marker and the map's name under it.
func _draw_rim(centre: Vector2, radius: float, yaw: float, square: bool) -> void:
	if square:
		var outer := MinimapMath.square_points(centre, radius + 3.5)
		outer.append(outer[0])
		draw_polyline(outer, Color(0, 0, 0, 0.6), 1.5, true)
		var rim := MinimapMath.square_points(centre, radius + 1.0)
		rim.append(rim[0])
		draw_polyline(rim, RIM, 3.0, true)
	else:
		draw_arc(centre, radius + 1.0, 0.0, TAU, SIDES, RIM, 3.0, true)
		draw_arc(centre, radius + 3.5, 0.0, TAU, SIDES, Color(0, 0, 0, 0.6), 1.5, true)
	var font := ThemeDB.fallback_font
	# Small ticks at the four points of the compass (where the rim is in that
	# direction); north gets the letter.
	for i in 4:
		var direction := Vector2(0, -1).rotated(yaw + i * PI / 2.0)
		var edge := centre + MinimapMath.frame_edge(direction, radius + 1.0, square)
		draw_line(edge - direction * 6.0, edge, Color(RIM.lightened(0.3), 0.9), 2.0, true)
	var north := centre + MinimapMath.frame_edge(Vector2(0, -1).rotated(yaw), radius + 1.0, square)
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
