class_name MapPanel
extends Control
## The full map (M; client only, built in code): the whole map, north up, in a
## square in the middle of the screen, with everything the minimap shows plus
## names (camps with their enemy kind, count and gear score, stations), your
## view cone and a faint ring at your view radius (players and enemies past it
## aren't known to this client), and a legend. An overlay, not a mouse panel:
## the mouse stays captured and you can keep moving. M or Esc closes it;
## opening it closes the mouse panels (I, K, P, the Forge), and opening one of
## them closes it. The minimap hides while it's open.

const FRAME := Color(0.62, 0.5, 0.32)
const BACK := Color(0.07, 0.07, 0.08, 0.94)
const DIM := Color(0.0, 0.0, 0.0, 0.45)
const GROUND := Color(0.13, 0.14, 0.15)
const TITLE_COLOR := Color(0.98, 0.9, 0.7)
const TEXT_COLOR := Color(0.92, 0.92, 0.94)
const HINT_COLOR := Color(0.7, 0.7, 0.74)
const CAMP_TEXT := Color(1.0, 0.72, 0.66)
const STATION_TEXT := Color(1.0, 0.85, 0.6)
const VIEW_RING := Color(1.0, 0.86, 0.35, 0.35)
const TITLE_HEIGHT := 34.0
const LEGEND_HEIGHT := 30.0
const PADDING := 10.0
const YOU_SIZE := 18.0
const PLAYER_SIZE := 8.0
const ENEMY_SIZE := 7.0
const NODE_SIZE := 14.0
const STATION_SIZE := 13.0
const SHRINE_SIZE := 12.0
const CAMP_SIZE := 16.0
## The view cone: half its angle (radians) and its length (pixels).
const CONE_HALF_ANGLE := 0.6
const CONE_LENGTH := 70.0

var _source: MapSource
var _image: MapImage
var _minimap: Minimap
var _fraction := 0.86
var _show_view_radius := true
## The map square: icons, names and rings are drawn on it, clipped to it.
var _view: Control


func setup(source: MapSource, image: MapImage, minimap: Minimap) -> void:
	_source = source
	_image = image
	_minimap = minimap


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fraction = float(Tuning.get_value("minimap", "full_map", "screen_fraction"))
	_show_view_radius = bool(Tuning.get_value("minimap", "full_map", "show_view_radius"))
	_view = Control.new()
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.clip_contents = true
	_view.draw.connect(_draw_map)
	add_child(_view)


func toggle() -> void:
	set_open(not visible)


func set_open(open: bool) -> void:
	if open == visible:
		return
	visible = open
	if open and InventoryPanel.other_modal_open(self):
		InventoryPanel.hide_other_modals(self)
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED  # back to the game, like closing them
	if _minimap:
		_minimap.visible = not open


## Esc closes the map (before Player's Esc handling frees the mouse).
func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed(&"ui_cancel"):
		set_open(false)
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if not visible:
		return
	if InventoryPanel.other_modal_open(self):
		set_open(false)  # a mouse panel opened over it
		return
	var area := map_rect(size)
	_view.position = area.position
	_view.size = area.size
	queue_redraw()
	_view.queue_redraw()


## The square the map is drawn in (canvas pixels) for a screen of `screen`.
func map_rect(screen: Vector2) -> Rect2:
	var room := Vector2(screen.x, screen.y - TITLE_HEIGHT - LEGEND_HEIGHT)
	var side := floorf(minf(screen.y * _fraction - TITLE_HEIGHT - LEGEND_HEIGHT, room.x * _fraction))
	side = maxf(side, 100.0)
	var top_left := Vector2((screen.x - side) / 2.0,
			(screen.y - side - TITLE_HEIGHT - LEGEND_HEIGHT) / 2.0 + TITLE_HEIGHT)
	return Rect2(top_left.round(), Vector2(side, side))


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), DIM)
	var area := map_rect(size)
	var outer := Rect2(area.position - Vector2(PADDING, PADDING + TITLE_HEIGHT),
			area.size + Vector2(PADDING * 2.0, PADDING * 2.0 + TITLE_HEIGHT + LEGEND_HEIGHT))
	draw_rect(outer, BACK)
	draw_rect(outer, FRAME, false, 2.0)
	draw_rect(area.grow(1.0), Color(FRAME, 0.8), false, 1.5)
	var font := ThemeDB.fallback_font
	var title := _source.map_name if _source else "Map"
	_text(self, font, outer.position + Vector2(PADDING + 4.0, PADDING + 18.0), title, 20, TITLE_COLOR,
			400.0, HORIZONTAL_ALIGNMENT_LEFT)
	_text(self, font, Vector2(outer.end.x - PADDING - 200.0, outer.position.y + PADDING + 16.0),
			"%s or Esc: close" % KeybindsPanel.key_name(&"toggle_map"), 13, HINT_COLOR, 200.0,
			HORIZONTAL_ALIGNMENT_RIGHT)
	_draw_legend(font, Vector2(area.position.x, area.end.y + 8.0), area.size.x)


## The map itself, on _view (its own coordinates: the square from the origin).
func _draw_map() -> void:
	var c := _view
	var area := Rect2(Vector2.ZERO, _view.size)
	c.draw_rect(area, GROUND)
	var square := _image.square if _image else Rect2(-30, -30, 60, 60)
	if _image and _image.texture:
		c.draw_texture_rect(_image.texture, area, false)
	if _source == null:
		return
	var font := ThemeDB.fallback_font
	var scale := MinimapMath.fit_scale(square, area.size)
	var at := func(xz: Vector2) -> Vector2:
		return (xz - square.position) * scale
	var local := _source.local_player()
	# Camps, shrines and stations with their names.
	for camp in _source.camps:
		var p: Vector2 = at.call(camp["pos"])
		MapIcons.draw_camp(c, p, CAMP_SIZE, 0.95)
		var count := int(camp["count"])
		var label := "%s%s" % [camp["name"], "" if count <= 1 else " x%d" % count]
		_text(c, font, p + Vector2(-100.0, CAMP_SIZE * 0.5 + 14.0), label, 12, CAMP_TEXT, 200.0)
		_text(c, font, p + Vector2(-100.0, CAMP_SIZE * 0.5 + 27.0), camp["gs_text"], 11, HINT_COLOR,
				200.0)
	for shrine in _source.shrines:
		MapIcons.draw_shrine(c, at.call(shrine), SHRINE_SIZE)
	for i in _source.nodes.size():
		var node := _source.nodes[i]
		MapIcons.draw_node(c, at.call(MapSource.xz(node.position)), NODE_SIZE,
				_source.node_visuals[i], node.is_available())
	for station: Array in _source.stations:
		var p: Vector2 = at.call(station[0])
		MapIcons.draw_station(c, p, STATION_SIZE)
		_text(c, font, p + Vector2(-100.0, -STATION_SIZE - 2.0), station[1], 12, STATION_TEXT, 200.0)
	for enemy in _source.enemies():
		if not enemy.dead:
			MapIcons.draw_enemy(c, at.call(MapSource.xz(enemy.global_position)), ENEMY_SIZE,
					enemy.params.stationary)
	if local == null:
		return
	var pin_area := area.grow(-PLAYER_SIZE)
	for player in _source.other_players():
		var party := _source.in_party(local.peer_id, player.peer_id)
		var p := MinimapMath.clamp_to_rect(at.call(MapSource.xz(player.global_position)), pin_area)
		MapIcons.draw_player(c, p, PLAYER_SIZE, party, player.state.dead)
	var here: Vector2 = at.call(MapSource.xz(local.global_position))
	if _show_view_radius:
		c.draw_arc(here, _source.view_radius * scale, 0.0, TAU, 96, VIEW_RING, 1.5, true)
	MapIcons.draw_view_cone(c, here, MinimapMath.heading(local.get_camera_yaw(), 0.0),
			CONE_HALF_ANGLE, CONE_LENGTH)
	MapIcons.draw_you(c, here, MinimapMath.heading(local.state.yaw, 0.0), YOU_SIZE)


## One row of icons with what they mean, under the map, spread across `width`
## (smaller text if it doesn't fit).
func _draw_legend(font: Font, at: Vector2, width: float) -> void:
	var entries := ["You", "Party", "Player", "Enemy", "Camp", "Ore", "Wood", "Fiber", "Station",
			"Shrine", "View range"]
	var font_size := 12
	var icon_width := 22.0
	var widths: Array[float] = []
	var total := 0.0
	while true:
		widths.clear()
		total = 0.0
		for entry: String in entries:
			var w := icon_width + font.get_string_size(entry, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
			widths.append(w)
			total += w
		if total <= width * 0.92 or font_size <= 9:
			break
		font_size -= 1
	var gap := (width - total) / entries.size()
	var x := at.x + gap / 2.0
	for i in entries.size():
		var icon := Vector2(x + 8.0, at.y + 10.0)
		match entries[i]:
			"You": MapIcons.draw_you(self, icon, Vector2(0, -1), 14.0)
			"Party": MapIcons.draw_player(self, icon, PLAYER_SIZE, true, false)
			"Player": MapIcons.draw_player(self, icon, PLAYER_SIZE, false, false)
			"Enemy": MapIcons.draw_enemy(self, icon, ENEMY_SIZE + 1.0, false)
			"Camp": MapIcons.draw_camp(self, icon, 13.0, 0.95)
			"Ore": MapIcons.draw_node(self, icon, NODE_SIZE, "ore", true)
			"Wood": MapIcons.draw_node(self, icon, NODE_SIZE, "wood", true)
			"Fiber": MapIcons.draw_node(self, icon, NODE_SIZE, "fiber", true)
			"Station": MapIcons.draw_station(self, icon, 11.0)
			"Shrine": MapIcons.draw_shrine(self, icon, 11.0)
			"View range": draw_arc(icon, 7.0, 0.0, TAU, 20, Color(VIEW_RING, 0.8), 1.5, true)
		_text(self, font, Vector2(x + icon_width - 4.0, at.y + 15.0), entries[i], font_size, TEXT_COLOR,
				widths[i], HORIZONTAL_ALIGNMENT_LEFT)
		x += widths[i] + gap


static func _text(ci: CanvasItem, font: Font, at: Vector2, text: String, font_size: int, color: Color,
		width := 200.0, align := HORIZONTAL_ALIGNMENT_CENTER) -> void:
	ci.draw_string_outline(font, at, text, align, width, font_size, 4, Color(0, 0, 0, 0.85))
	ci.draw_string(font, at, text, align, width, font_size, color)
