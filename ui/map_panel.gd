class_name MapPanel
extends Control
## The full map (M; client only, built in code): the whole map, north up, in a
## square in the middle of the screen, with everything the minimap shows plus
## names (camps with their enemy kind, count and gear score, stations, NPCs
## with their quest marks), your
## view cone and a faint ring at your view radius (players and enemies past it
## aren't known to this client), the map's regions (data/regions.cfg: dashed
## borders, a faint tint, each name with its tier and gear score band), and a
## legend in its own window to the right of the map (one icon and its meaning
## a line, the controls under them; MinimapMath.full_map_layout shrinks the
## map, not the legend, to fit). An overlay, not a mouse panel (not `modal_ui`): opening it frees the
## mouse (a cursor; the camera stops turning) and closing it puts the mouse
## back as it was. While it's free, World sends no attack or block, so clicks
## never reach the game; WASD, jump, dodge and the ability keys still work, so
## you can keep moving. Every mouse button press is taken here (Player would
## recapture the mouse). M or Esc closes it; opening it closes the mouse panels
## (I, K, P, the Forge), and opening one of them closes it. The minimap hides
## while it's open, and so do the loot prompt and feed (LootHud checks
## `MapPanel.open_in`).
##
## Zoom: the mouse wheel (toward the point under the cursor,
## MinimapMath.zoom_focus) or = / - (map_zoom_in/out, about the middle), from
## 1x (the whole map) to [full_map] zoom_max. Left-drag pans
## (MinimapMath.pan_focus; right-drag does nothing); the shown square always
## stays inside the map. It
## opens centred on you and follows you until dragged or wheel-zoomed; Home
## (map_center) or a middle click centres it on you again. Icons grow by
## MinimapMath.icon_scale. --map-zoom=N opens at that zoom (screenshots).

const FRAME := Color(0.62, 0.5, 0.32)
const BACK := Color(0.07, 0.07, 0.08, 0.94)
const DIM := Color(0.0, 0.0, 0.0, 0.45)
const GROUND := Color(0.13, 0.14, 0.15)
const TITLE_COLOR := Color(0.98, 0.9, 0.7)
const TEXT_COLOR := Color(0.92, 0.92, 0.94)
const HINT_COLOR := Color(0.7, 0.7, 0.74)
const CAMP_TEXT := Color(1.0, 0.72, 0.66)
const STATION_TEXT := Color(1.0, 0.85, 0.6)
const NPC_TEXT := Color(0.98, 0.92, 0.78)
const VIEW_RING := Color(1.0, 0.86, 0.35, 0.35)
## Regions: the fill's opacity, the border's width and dash length (pixels).
const REGION_TINT := 0.06
const REGION_BORDER_WIDTH := 2.0
const REGION_DASH := 9.0
const TITLE_HEIGHT := 34.0
const PADDING := 10.0
## The legend's window: its gap from the map's, its title, the title row's
## height, a line's height, the text size and the icon column's width (pixels).
const LEGEND_GAP := 12.0
const LEGEND_TITLE := "Legend"
const LEGEND_TITLE_SIZE := 16
const LEGEND_HEADER := 26.0
const LEGEND_ROW := 24.0
const LEGEND_FONT_SIZE := 14
const LEGEND_ICON := 30.0
## The controls under the legend: the gap above them, a line's height and
## the text size (pixels).
const CONTROL_GAP := 12.0
const CONTROL_ROW := 17.0
const CONTROL_FONT_SIZE := 12
const YOU_SIZE := 18.0
const PLAYER_SIZE := 8.0
const ENEMY_SIZE := 7.0
const NODE_SIZE := 14.0
const STATION_SIZE := 13.0
const SHRINE_SIZE := 12.0
const CAMP_SIZE := 16.0
const NPC_SIZE := 12.0
## The view cone: half its angle (radians) and its length (pixels).
const CONE_HALF_ANGLE := 0.6
const CONE_LENGTH := 70.0
## The group the full map is in (open_in finds it).
const GROUP := &"full_map"

var _source: MapSource
var _image: MapImage
var _minimap: Minimap
var _fraction := 0.86
var _show_view_radius := true
var _zoom := 1.0
var _zoom_max := 4.0
var _zoom_step := 1.25
var _icon_growth := 0.5
var _enemy_style := MapIcons.EnemyStyle.new()
var _icon_max_scale := 2.0
var _reset_zoom_on_open := false
## True: the map is centred on you (moving with you); false: on _focus (world
## x, z), where it was dragged or zoomed to.
var _follow := true
var _focus := Vector2.ZERO
## A left-drag in progress and the cursor's last spot on the map square.
var _dragging := false
var _drag_from := Vector2.ZERO
## The mouse mode before the map opened (put back when it closes).
var _mouse_before := Input.MOUSE_MODE_CAPTURED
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
	_zoom_max = float(Tuning.get_value("minimap", "full_map", "zoom_max"))
	_zoom_step = float(Tuning.get_value("minimap", "full_map", "zoom_step"))
	_icon_growth = float(Tuning.get_value("minimap", "full_map", "icon_growth"))
	_icon_max_scale = float(Tuning.get_value("minimap", "full_map", "icon_max_scale"))
	_reset_zoom_on_open = bool(Tuning.get_value("minimap", "full_map", "reset_zoom_on_open"))
	_enemy_style = MapIcons.enemy_style_from_tuning()
	var start_zoom := LaunchArgs.get_value("map-zoom")
	if start_zoom.is_valid_float():
		_zoom = clampf(start_zoom.to_float(), 1.0, maxf(_zoom_max, 1.0))
	add_to_group(GROUP)
	_view = Control.new()
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.clip_contents = true
	_view.draw.connect(_draw_map)
	add_child(_view)


## True while a full map in `tree` is open (LootHud hides under it).
static func open_in(tree: SceneTree) -> bool:
	for node in tree.get_nodes_in_group(GROUP):
		if node is CanvasItem and node.visible:
			return true
	return false


## The current zoom (1 = the whole map).
func zoom() -> float:
	return _zoom


## Zooms by `steps` (negative = out), clamped.
func zoom_by(steps: float) -> void:
	_zoom = MinimapMath.step_zoom(_zoom, steps, _zoom_step, _zoom_max)


func toggle() -> void:
	set_open(not visible)


func set_open(open: bool) -> void:
	if open == visible:
		return
	visible = open
	_dragging = false
	if open:
		_follow = true
		if _reset_zoom_on_open:
			_zoom = 1.0
		_mouse_before = Input.mouse_mode
		if InventoryPanel.other_modal_open(self):
			InventoryPanel.hide_other_modals(self)
			_mouse_before = Input.MOUSE_MODE_CAPTURED  # back to the game, like closing them
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif not InventoryPanel.other_modal_open(self):
		Input.mouse_mode = _mouse_before  # a mouse panel opening over it keeps the mouse free
	if _minimap:
		_minimap.visible = not open


## Esc closes the map (before Player's Esc handling frees the mouse); the
## wheel and = / - zoom it (held keys repeat), left-drag pans it, Home or a
## middle click centres it on you. Every mouse button press is taken.
func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed(&"ui_cancel"):
		set_open(false)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"map_zoom_in", true):
		zoom_by(1.0)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"map_zoom_out", true):
		zoom_by(-1.0)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"map_center"):
		_follow = true
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		_mouse_button(event)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and _dragging:
		var at: Vector2 = (_view.make_input_local(event) as InputEventMouseMotion).position
		_focus = MinimapMath.pan_focus(_square(), _zoom, _current_focus(), at - _drag_from, _view.size)
		_follow = false
		_drag_from = at
		get_viewport().set_input_as_handled()


func _mouse_button(event: InputEventMouseButton) -> void:
	var at: Vector2 = (_view.make_input_local(event) as InputEventMouseButton).position
	var on_map := Rect2(Vector2.ZERO, _view.size).has_point(at)
	match event.button_index:
		MOUSE_BUTTON_LEFT:
			_dragging = event.pressed and on_map
			_drag_from = at
		MOUSE_BUTTON_MIDDLE:
			if event.pressed:
				_follow = true
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			if not event.pressed:
				return
			var steps: float = event.factor if event.factor > 0.0 else 1.0
			if event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				steps = -steps
			if not on_map:
				zoom_by(steps)
				return
			var new_zoom := MinimapMath.step_zoom(_zoom, steps, _zoom_step, _zoom_max)
			_focus = MinimapMath.zoom_focus(_square(), _zoom, new_zoom, _current_focus(), at, _view.size)
			_follow = false
			_zoom = new_zoom


## The world square the map picture covers.
func _square() -> Rect2:
	return _image.square if _image else Rect2(-30, -30, 60, 60)


## Where the map is centred (world x, z): you while it follows you, else
## where it was dragged or zoomed to.
func _current_focus() -> Vector2:
	if _follow:
		var local: Player = _source.local_player() if _source else null
		return MapSource.xz(local.global_position) if local else _square().get_center()
	return _focus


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
	return layout(screen)["map"]


## The map's square, its window ("frame") and the legend's window ("legend")
## for a screen of `screen` (MinimapMath.full_map_layout).
func layout(screen: Vector2) -> Dictionary:
	return MinimapMath.full_map_layout(screen, _fraction, TITLE_HEIGHT, PADDING, LEGEND_GAP,
			legend_size(ThemeDB.fallback_font))


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), DIM)
	var parts := layout(size)
	var area: Rect2 = parts["map"]
	var outer: Rect2 = parts["frame"]
	draw_rect(outer, BACK)
	draw_rect(outer, FRAME, false, 2.0)
	draw_rect(area.grow(1.0), Color(FRAME, 0.8), false, 1.5)
	var font := ThemeDB.fallback_font
	var title := _source.map_name if _source else "Map"
	var local: Player = _source.local_player() if _source else null
	var here := _source.regions.region_at(local.global_position) if local else null
	# The title row: the map's name (and the region you're in, when it fits)
	# and the zoom on the right; the controls are in the legend's window.
	var zoom_text := "" if _zoom <= 1.0 else "%.1fx" % _zoom
	var row := outer.size.x - PADDING * 2.0 - 28.0
	var long_title := title
	if here and here.name != title:
		long_title += "  -  %s (%s)" % [here.name, here.band_text()]
	if font.get_string_size(long_title, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x \
			+ font.get_string_size(zoom_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x <= row:
		title = long_title
	_text(self, font, outer.position + Vector2(PADDING + 4.0, PADDING + 18.0), title, 20, TITLE_COLOR,
			row, HORIZONTAL_ALIGNMENT_LEFT)
	var zoom_width := outer.size.x - PADDING * 2.0 - 8.0
	_text(self, font, Vector2(outer.end.x - PADDING - zoom_width, outer.position.y + PADDING + 17.0),
			zoom_text, 14, HINT_COLOR, zoom_width, HORIZONTAL_ALIGNMENT_RIGHT)
	_draw_legend(font, parts["legend"])


## The map itself, on _view (its own coordinates: the square from the origin).
func _draw_map() -> void:
	var c := _view
	var area := Rect2(Vector2.ZERO, _view.size)
	c.draw_rect(area, GROUND)
	var square := _square()
	var local: Player = _source.local_player() if _source else null
	var view := MinimapMath.zoomed_square(square, _zoom, _current_focus())
	if _image and _image.texture:
		var texels := _image.texture.get_size()
		var region := Rect2(MinimapMath.uv(view.position, square) * texels, view.size / square.size * texels)
		c.draw_texture_rect_region(_image.texture, area, region)
	if _source == null:
		return
	var font := ThemeDB.fallback_font
	var scale := MinimapMath.fit_scale(view, area.size)
	var at := func(xz: Vector2) -> Vector2:
		return MinimapMath.to_panel(xz, view, area.size)
	# Icons and names grow with the zoom (names by less, so they don't crowd).
	var k := MinimapMath.icon_scale(_zoom, _icon_growth, _icon_max_scale)
	var text_k := sqrt(k)
	_draw_regions(c, font, view, area, text_k)
	var camp_size := CAMP_SIZE * k
	var station_size := STATION_SIZE * k
	var player_size := PLAYER_SIZE * k
	# Camps, shrines and stations with their names.
	for camp in _source.camps:
		var p: Vector2 = at.call(camp["pos"])
		MapIcons.draw_camp(c, p, camp_size, 0.95)
		var count := int(camp["count"])
		var label := "%s%s" % [camp["name"], "" if count <= 1 else " x%d" % count]
		_text(c, font, p + Vector2(-100.0, camp_size * 0.5 + 14.0 * text_k), label, roundi(12 * text_k),
				CAMP_TEXT, 200.0)
		_text(c, font, p + Vector2(-100.0, camp_size * 0.5 + 27.0 * text_k), camp["gs_text"],
				roundi(11 * text_k), HINT_COLOR, 200.0)
	for shrine in _source.shrines:
		MapIcons.draw_shrine(c, at.call(shrine), SHRINE_SIZE * k)
	for i in _source.nodes.size():
		var node := _source.nodes[i]
		MapIcons.draw_node(c, at.call(MapSource.xz(node.position)), NODE_SIZE * k,
				_source.node_visuals[i], node.is_available(), _source.node_tiers[i], _source.node_locked_level(i))
	for station: Array in _source.stations:
		var p: Vector2 = at.call(station[0])
		MapIcons.draw_station(c, p, station_size)
		_text(c, font, p + Vector2(-100.0, -station_size - 2.0), station[1], roundi(12 * text_k),
				STATION_TEXT, 200.0)
	for i in _source.npcs.size():
		var p: Vector2 = at.call(_source.npcs[i][0])
		var npc_size := NPC_SIZE * k
		MapIcons.draw_npc(c, p, npc_size, _source.npc_mark(i))
		_text(c, font, p + Vector2(-100.0, npc_size * 0.5 + 13.0 * text_k), _source.npcs[i][1],
				roundi(11 * text_k), NPC_TEXT, 200.0)
	# Idle enemies first, so fighting ones are drawn on top of them.
	for fighting_pass: bool in [false, true]:
		for enemy in _source.enemies():
			var fighting := MapIcons.enemy_fighting(enemy.drawn_mode) and not enemy.params.stationary
			if not enemy.dead and fighting == fighting_pass:
				MapIcons.draw_enemy(c, at.call(MapSource.xz(enemy.global_position)), ENEMY_SIZE * k,
						enemy.params.stationary, fighting, _enemy_style)
	if local == null:
		return
	var pin_area := area.grow(-player_size)
	for player in _source.other_players():
		var party := _source.in_party(local.peer_id, player.peer_id)
		var p := MinimapMath.clamp_to_rect(at.call(MapSource.xz(player.global_position)), pin_area)
		MapIcons.draw_player(c, p, player_size, party, player.state.dead)
	var here: Vector2 = at.call(MapSource.xz(local.global_position))
	if _show_view_radius:
		c.draw_arc(here, _source.view_radius * scale, 0.0, TAU, 96, VIEW_RING, 1.5, true)
	MapIcons.draw_view_cone(c, here, MinimapMath.heading(local.get_camera_yaw(), 0.0),
			CONE_HALF_ANGLE, CONE_LENGTH * k)
	MapIcons.draw_you(c, here, MinimapMath.heading(local.state.yaw, 0.0), YOU_SIZE * k)
	# Quest sense arcs round your arrow (north up: no turn), like the minimap's rim.
	var sense_style := SenseMath.current()
	var me := MapSource.xz(local.global_position)
	for point in _source.sense_points():
		SenseMath.draw_arc(c, here, sense_style.full_map_radius * k, point - me,
				SenseMath.warmth(me, local.get_camera_yaw(), point, sense_style), sense_style, false,
				Time.get_ticks_msec() / 1000.0, k)


## The regions under the icons: a faint tint, a dashed border in the region's
## colour, and its name with "Tier N  GS a-b" near the top of the part shown.
func _draw_regions(c: Control, font: Font, view: Rect2, area: Rect2, text_k: float) -> void:
	for region in _source.regions.regions:
		var shown := region.rect.intersection(view)
		if not shown.has_area():
			continue
		var top_left := MinimapMath.to_panel(region.rect.position, view, area.size)
		var bottom_right := MinimapMath.to_panel(region.rect.end, view, area.size)
		var box := Rect2(top_left, bottom_right - top_left).abs()
		c.draw_rect(box, Color(region.color, REGION_TINT))
		var corners := [box.position, Vector2(box.end.x, box.position.y), box.end,
				Vector2(box.position.x, box.end.y)]
		for i in 4:
			c.draw_dashed_line(corners[i], corners[(i + 1) % 4], Color(region.color, 0.75),
					REGION_BORDER_WIDTH, REGION_DASH, true)
		var on_panel := Rect2(MinimapMath.to_panel(shown.position, view, area.size),
				MinimapMath.to_panel(shown.end, view, area.size) - MinimapMath.to_panel(shown.position, view, area.size)).abs()
		if on_panel.size.x < 60.0 or on_panel.size.y < 40.0:
			continue
		var name_at := Vector2(on_panel.position.x, on_panel.position.y + 26.0 * text_k)
		_text(c, font, name_at, region.name.to_upper(), roundi(18 * text_k), Color(region.color, 0.95),
				on_panel.size.x)
		_text(c, font, name_at + Vector2(0.0, 16.0 * text_k), "Tier %d   %s" % [region.tier,
				region.band_text()], roundi(12 * text_k), HINT_COLOR, on_panel.size.x)


## The legend's entries, in order (the region border only on a map with
## regions).
func legend_entries() -> Array[String]:
	var entries: Array[String] = ["You", "Party member", "Other player", "Enemy", "Enemy fighting", "Camp",
			"Ore", "Wood", "Fiber", "Tier 2 node", "Station", "NPC", "Shrine", "View range"]
	if _source and not _source.regions.regions.is_empty():
		entries.append("Region border")
	if _source and _source.any_npc_mark():
		entries.insert(entries.find("NPC") + 1, "Quest giver")
	return entries


## The controls, one a line, under the legend (keys as bound).
func control_lines() -> Array[String]:
	return ["Drag: move", "Wheel or %s / %s: zoom" % [InputActions.key_label(&"map_zoom_in"),
			InputActions.key_label(&"map_zoom_out")],
			"%s or middle click: centre" % InputActions.key_label(&"map_center"),
			"%s or Esc: close" % InputActions.key_label(&"toggle_map")]


## The legend window's size (pixels) for its entries, one a line, and the
## controls under them.
func legend_size(font: Font) -> Vector2:
	var widest := font.get_string_size(LEGEND_TITLE, HORIZONTAL_ALIGNMENT_LEFT, -1, LEGEND_TITLE_SIZE).x
	var entries := legend_entries()
	for entry in entries:
		widest = maxf(widest, LEGEND_ICON + font.get_string_size(entry, HORIZONTAL_ALIGNMENT_LEFT, -1,
				LEGEND_FONT_SIZE).x)
	var controls := control_lines()
	for line in controls:
		widest = maxf(widest, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, CONTROL_FONT_SIZE).x)
	return Vector2(ceilf(widest + PADDING * 2.0 + 6.0), PADDING * 2.0 + LEGEND_HEADER
			+ entries.size() * LEGEND_ROW + CONTROL_GAP + controls.size() * CONTROL_ROW)


## The legend in its own window right of the map (`rect`): a title, then one
## icon and what it means a line (lines closer together if the window is
## shorter than they need), then the map's controls.
func _draw_legend(font: Font, rect: Rect2) -> void:
	draw_rect(rect, BACK)
	draw_rect(rect, FRAME, false, 2.0)
	var entries := legend_entries()
	var x := rect.position.x + PADDING
	_text(self, font, Vector2(x + 2.0, rect.position.y + PADDING + 16.0), LEGEND_TITLE, LEGEND_TITLE_SIZE,
			TITLE_COLOR, rect.size.x - PADDING * 2.0, HORIZONTAL_ALIGNMENT_LEFT)
	var controls := control_lines()
	var controls_height := CONTROL_GAP + controls.size() * CONTROL_ROW
	var row := minf(LEGEND_ROW, (rect.size.y - PADDING * 2.0 - LEGEND_HEADER - controls_height)
			/ maxf(entries.size(), 1.0))
	var y := rect.position.y + PADDING + LEGEND_HEADER + row / 2.0
	for entry in entries:
		var icon := Vector2(x + LEGEND_ICON / 2.0 - 2.0, y)
		match entry:
			"You": MapIcons.draw_you(self, icon, Vector2(0, -1), 14.0)
			"Party member": MapIcons.draw_player(self, icon, PLAYER_SIZE, true, false)
			"Other player": MapIcons.draw_player(self, icon, PLAYER_SIZE, false, false)
			"Enemy": MapIcons.draw_enemy(self, icon, ENEMY_SIZE + 1.0, false, false, _enemy_style)
			"Enemy fighting": MapIcons.draw_enemy(self, icon, ENEMY_SIZE + 1.0, false, true, _enemy_style)
			"Camp": MapIcons.draw_camp(self, icon, 13.0, 0.95)
			"Ore": MapIcons.draw_node(self, icon, NODE_SIZE, "ore", true)
			"Wood": MapIcons.draw_node(self, icon, NODE_SIZE, "wood", true)
			"Fiber": MapIcons.draw_node(self, icon, NODE_SIZE, "fiber", true)
			"Tier 2 node": MapIcons.draw_node(self, icon + Vector2(0.0, 2.0), NODE_SIZE * 0.72, "ore", true, 2)
			"Station": MapIcons.draw_station(self, icon, 11.0)
			"NPC": MapIcons.draw_npc(self, icon, 11.0)
			"Quest giver": MapIcons.draw_quest_mark(self, icon, 11.0, NpcDefs.MARK_OFFER)
			"Shrine": MapIcons.draw_shrine(self, icon, 11.0)
			"View range": draw_arc(icon, 7.0, 0.0, TAU, 20, Color(VIEW_RING, 0.8), 1.5, true)
			"Region border": draw_dashed_line(icon + Vector2(-8.0, 0.0), icon + Vector2(8.0, 0.0),
					Color(0.85, 0.85, 0.85, 0.85), REGION_BORDER_WIDTH, 4.0, true)
		_text(self, font, Vector2(x + LEGEND_ICON, y + 5.0), entry, LEGEND_FONT_SIZE, TEXT_COLOR,
				rect.size.x - PADDING * 2.0 - LEGEND_ICON, HORIZONTAL_ALIGNMENT_LEFT)
		y += row
	y = rect.end.y - PADDING - controls.size() * CONTROL_ROW
	draw_line(Vector2(x, y - CONTROL_GAP / 2.0), Vector2(rect.end.x - PADDING, y - CONTROL_GAP / 2.0),
			Color(FRAME, 0.5), 1.0)
	for line in controls:
		_text(self, font, Vector2(x + 2.0, y + CONTROL_ROW - 5.0), line, CONTROL_FONT_SIZE, HINT_COLOR,
				rect.size.x - PADDING * 2.0, HORIZONTAL_ALIGNMENT_LEFT)
		y += CONTROL_ROW


static func _text(ci: CanvasItem, font: Font, at: Vector2, text: String, font_size: int, color: Color,
		width := 200.0, align := HORIZONTAL_ALIGNMENT_CENTER) -> void:
	ci.draw_string_outline(font, at, text, align, width, font_size, 4, Color(0, 0, 0, 0.85))
	ci.draw_string(font, at, text, align, width, font_size, color)
