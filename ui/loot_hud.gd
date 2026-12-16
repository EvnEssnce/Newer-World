class_name LootHud
extends CanvasLayer
## Loot overlay (client, built in code; LootSystem fills it): the "[F] Pick up"
## prompt just below the middle of the screen, and a feed on the right of what you picked up
## (in rarity colours) and loot notices (inventory full, ...), and the bar
## while gear goes on or comes off. All hidden while the full map (M) is open.
## The feed keeps clear of the boxes on the right (the minimap, the town hint over
## it, the gear box, the pinned recipes: Controls in KEEP_CLEAR_GROUP) at any
## window size and UI scale: LootFeedLayout picks its place and how many of its newest lines fit; the rest
## wait hidden, and a line's time on screen starts when it first shows. When nothing fits
## beside the boxes, the newest line shows at the top centre (data/loot.cfg [loot_feed]
## fallback_lines, fallback_top), so no notice goes unseen.

const NOTICE_COLOR := Color(1.0, 0.95, 0.8)
## Visible Controls in this group are boxes the feed never covers.
const KEEP_CLEAR_GROUP := &"loot_feed_keep_clear"
## Pixels below the middle of the screen (clear of the HUD's bars and lines at
## 1080p); where the bottom bar comes higher (a small window, a large UI scale)
## the prompt and the busy bar over it rise or shrink (_place_middle,
## HudLayout.fit_stack, data/hud.cfg [prompt]).
const PROMPT_BELOW_CENTER := 90.0
## The busy bar's top, below the middle of the screen (above the prompt).
const EQUIP_BELOW_CENTER := PROMPT_BELOW_CENTER - 50.0

var _prompt_panel: PanelContainer
var _prompt: Label
var _equip_box: VBoxContainer
var _equip_label: Label
var _equip_bar: ProgressBar
var _feed: VBoxContainer
var _feed_lines: Array[Array] = []  # [Control, expires_msec (-1: not shown yet)], oldest first
var _feed_ms := 5000
var _max_feed_lines := 6
var _feed_margin := 8.0
var _fallback_lines := 1
var _fallback_top := 8.0
var _middle_margin := 8.0
var _middle_gap := 6.0
var _crosshair_clearance := 20.0
var _middle_min_scale := 0.7


func _ready() -> void:
	layer = 2  # above the HUD, so the inventory panel covers the ability bar
	_feed_ms = roundi(float(Tuning.get_value("loot", "loot_feed", "line_seconds")) * 1000.0)
	_max_feed_lines = int(Tuning.get_value("loot", "loot_feed", "max_lines"))
	_feed_margin = float(Tuning.get_value("loot", "loot_feed", "margin"))
	_fallback_lines = int(Tuning.get_value("loot", "loot_feed", "fallback_lines"))
	_fallback_top = float(Tuning.get_value("loot", "loot_feed", "fallback_top"))
	_middle_margin = float(Tuning.get_value("hud", "prompt", "margin"))
	_middle_gap = float(Tuning.get_value("hud", "prompt", "gap"))
	_crosshair_clearance = float(Tuning.get_value("hud", "prompt", "crosshair_clearance"))
	_middle_min_scale = float(Tuning.get_value("hud", "prompt", "min_scale"))
	_prompt_panel = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.06, 0.08, 0.8)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(8)
	_prompt_panel.add_theme_stylebox_override(&"panel", style)
	_prompt_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	_prompt_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_prompt_panel.grow_vertical = Control.GROW_DIRECTION_END
	_prompt_panel.offset_top = PROMPT_BELOW_CENTER
	_prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_panel.visible = false
	add_child(_prompt_panel)
	_prompt = Label.new()
	_prompt.add_theme_font_size_override(&"font_size", 18)
	_prompt.add_theme_constant_override(&"outline_size", 4)
	_prompt.add_theme_color_override(&"font_outline_color", Color.BLACK)
	_prompt_panel.add_child(_prompt)

	_equip_box = VBoxContainer.new()
	_equip_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	_equip_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_equip_box.grow_vertical = Control.GROW_DIRECTION_END
	_equip_box.offset_top = EQUIP_BELOW_CENTER  # above the prompt, clear of the status row
	_equip_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_equip_box.visible = false
	add_child(_equip_box)
	_equip_label = Label.new()
	_equip_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_equip_label.add_theme_font_size_override(&"font_size", 15)
	_equip_label.add_theme_constant_override(&"outline_size", 4)
	_equip_label.add_theme_color_override(&"font_outline_color", Color.BLACK)
	_equip_box.add_child(_equip_label)
	_equip_bar = ProgressBar.new()
	_equip_bar.custom_minimum_size = Vector2(220, 10)
	_equip_bar.max_value = 1.0
	_equip_bar.step = 0.0  # continuous: the default 0.01 moves a long batch in visible jumps
	_equip_bar.show_percentage = false
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.05, 0.06, 0.08, 0.85)
	track.set_corner_radius_all(3)
	_equip_bar.add_theme_stylebox_override(&"background", track)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.95, 0.75, 0.3)
	fill.set_corner_radius_all(3)
	_equip_bar.add_theme_stylebox_override(&"fill", fill)
	_equip_box.add_child(_equip_bar)

	_feed = VBoxContainer.new()
	# Placed every frame (_place_feed): right edge 16 px in, top and height from LootFeedLayout.
	_feed.anchor_left = 1.0
	_feed.anchor_right = 1.0
	_feed.anchor_top = 0.0
	_feed.anchor_bottom = 0.0
	_feed.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_feed.offset_right = -16.0
	_feed.offset_left = -16.0
	_feed.alignment = BoxContainer.ALIGNMENT_END
	_feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_feed)


func _process(_delta: float) -> void:
	visible = not MapPanel.open_in(get_tree())  # the full map (M) covers the middle and the right
	var now := Time.get_ticks_msec()
	for i in range(_feed_lines.size() - 1, -1, -1):
		var expires: int = _feed_lines[i][1]
		if expires >= 0 and expires <= now:
			_drop_line(i)
	if visible:
		_place_feed()
		_place_middle()


func _drop_line(index: int) -> void:
	var line: Control = _feed_lines.pop_at(index)[0]
	line.visible = false  # out of the feed's layout now, not at the end of the frame
	line.queue_free()


## Puts the feed in the free gap beside the right-side boxes (its middle at the
## screen's middle when that gap allows) and shows the newest lines that fit;
## with no room there, the newest line at the top centre (LootFeedLayout.place_with_fallback).
func _place_feed() -> void:
	var screen := _feed.get_parent_area_size()
	var heights := PackedFloat32Array()
	for entry in _feed_lines:
		heights.append((entry[0] as Control).get_combined_minimum_size().y)
	var obstacles: Array[Vector2] = []
	for node in get_tree().get_nodes_in_group(KEEP_CLEAR_GROUP):
		var box := node as Control
		if box and box.is_visible_in_tree():
			var rect := box.get_global_rect()
			obstacles.append(Vector2(rect.position.y, rect.end.y))
	var separation := float(_feed.get_theme_constant(&"separation"))
	var spot := LootFeedLayout.place_with_fallback(heights, separation, _max_feed_lines,
			obstacles, screen.y, _feed_margin, screen.y * 0.5, _fallback_lines, _fallback_top)
	var count: int = spot["count"]
	var now := Time.get_ticks_msec()
	for i in _feed_lines.size():
		var shown := i >= _feed_lines.size() - count
		(_feed_lines[i][0] as Control).visible = shown
		if shown and visible and _feed_lines[i][1] < 0:
			_feed_lines[i][1] = now + _feed_ms  # its time on screen starts now
	# Right edge 16 px in, or (the fallback) centred at the top.
	var anchor := 0.5 if spot["fallback"] else 1.0
	if _feed.anchor_left != anchor:
		_feed.anchor_left = anchor
		_feed.anchor_right = anchor
		_feed.grow_horizontal = Control.GROW_DIRECTION_BOTH if anchor < 1.0 \
				else Control.GROW_DIRECTION_BEGIN
		_feed.offset_left = 0.0 if anchor < 1.0 else -16.0
		_feed.offset_right = _feed.offset_left
	var top: float = spot["top"]
	_feed.offset_top = top
	_feed.offset_bottom = top + LootFeedLayout.lines_height(heights, separation, count)


## Keeps the prompt and the busy bar clear of the HUD's bottom bar and of each
## other: each rises only as far as it must, and both shrink when there's no
## room between the bar and the crosshair (HudLayout.fit_stack). At 1080p they
## stay as laid out.
func _place_middle() -> void:
	var parts: Array[Control] = []
	var defaults := PackedFloat32Array()
	for entry: Array in [[_equip_box, EQUIP_BELOW_CENTER], [_prompt_panel, PROMPT_BELOW_CENTER]]:
		if (entry[0] as Control).visible:
			parts.append(entry[0])
			defaults.append(entry[1])
	if parts.is_empty():
		return
	var screen := _prompt_panel.get_parent_area_size()
	var middle := screen * 0.5
	var boxes: Array[Rect2] = []
	for i in parts.size():
		var size := parts[i].get_combined_minimum_size()
		boxes.append(Rect2(middle.x - size.x * 0.5, middle.y + defaults[i], size.x, size.y))
	var obstacles: Array[Rect2] = []
	var hud := get_tree().get_first_node_in_group(Hud.GROUP) as Hud
	if hud:
		obstacles = hud.bar_rects
	var pivot := Vector2(middle.x, middle.y + _crosshair_clearance)
	var fit := HudLayout.fit_stack(boxes, obstacles, pivot, _middle_margin, _middle_gap,
			_middle_min_scale)
	var scale: float = fit["scale"]
	for i in parts.size():
		var part := parts[i]
		var top: float = fit["tops"][i]
		part.offset_top = top - middle.y
		part.offset_bottom = part.offset_top  # grows down to its minimum height
		part.pivot_offset = Vector2(boxes[i].size.x * 0.5, 0.0)  # its top centre stays put
		part.scale = Vector2(scale, scale)


## Empty text hides it.
func set_prompt(text: String, color: Color) -> void:
	_prompt_panel.visible = not text.is_empty()
	if _prompt.text != text:
		_prompt.text = text
	_prompt.add_theme_color_override(&"font_color", color)


## The equip bar: "Equipping Padded Cap" and how far along (0-1); empty text hides it.
func set_equip_progress(text: String, fraction: float) -> void:
	_equip_box.visible = not text.is_empty()
	if _equip_box.visible:
		_equip_label.text = text
		_equip_bar.value = fraction


## `icon` (an ItemIcon, optional) goes left of the text. Key tokens in the
## text (a server notice's {key:<action>}) show this machine's bound key.
func add_feed_line(text: String, color: Color, icon: Control = null) -> void:
	var label := Label.new()
	label.text = InputActions.fill_keys(text)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.add_theme_font_size_override(&"font_size", 16)
	label.add_theme_color_override(&"font_color", color)
	label.add_theme_constant_override(&"outline_size", 4)
	label.add_theme_color_override(&"font_outline_color", Color.BLACK)
	var line: Control = label
	if icon:
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_END
		row.add_theme_constant_override(&"separation", 6)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(icon)
		row.add_child(label)
		line = row
	_feed.add_child(line)
	_feed_lines.append([line, -1])  # its clock starts when it shows (_place_feed)
	while _feed_lines.size() > _max_feed_lines:
		_drop_line(0)
	_place_feed()
