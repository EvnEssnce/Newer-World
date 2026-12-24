class_name QuestTracker
extends PanelContainer
## The quest tracker on the HUD (client only, built in code): on the right,
## under the pinned recipes, the current objectives of the
## quests you track ("Husks slain 2/3", done ones ticked and grey), or who has
## the next main story quest while none is under way. Every
## quest under way is tracked, the main story first, then oldest accepted first, up to data/hud.cfg
## [quest_tracker] max_quests, unless its Track box in the quest log (J) is
## unticked (PlayerSettings.untracked_quests). A counter that moves glows for
## `highlight_seconds`. It sits between the boxes above it and the minimap
## (Controls in LootHud.KEEP_CLEAR_GROUP) and shows only the lines that fit
## there; it is one of those boxes itself, so the loot feed keeps clear of it.
## Which lines: QuestLogView (pure, tested).

const MARGIN_RIGHT := 16.0  # like the pinned recipes
const TITLE_COLOR := Color(1.0, 0.78, 0.45)
const OBJECTIVE_COLOR := Color(0.92, 0.92, 0.9)
const DONE_COLOR := Color(0.55, 0.6, 0.55)
const MORE_COLOR := Color(0.7, 0.7, 0.75)
const HIGHLIGHT_COLOR := Color(1.0, 0.95, 0.4)
const TITLE_SIZE := 14
const LINE_SIZE := 13
const SEPARATION := 2
const TICK_GAP := 6
const PADDING := 8
## Seconds between checks of what to show (the tracked set, the room).
const REFRESH := 0.25

var _quests: QuestSystem
var _column: VBoxContainer
var _measure: Label
var _max_quests := 3
var _max_lines := 16
var _width := 260.0
var _margin := 8.0
var _highlight_ms := 1500
var _signature := ""
var _timer := 0.0
## counter_key -> count, as last seen (QuestLogView.counters).
var _counters := {}
## counter_key -> the msec its highlight ends.
var _highlight_until := {}
## [Label, counter_key, done] for the objective lines shown.
var _objective_labels: Array[Array] = []


func setup(quests: QuestSystem) -> void:
	_quests = quests
	_quests.local_changed.connect(_on_local_changed)


func _ready() -> void:
	name = "QuestTracker"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_to_group(LootHud.KEEP_CLEAR_GROUP)  # the loot feed stays clear of it
	_max_quests = int(Tuning.get_value("hud", "quest_tracker", "max_quests"))
	_max_lines = int(Tuning.get_value("hud", "quest_tracker", "max_lines"))
	_width = float(Tuning.get_value("hud", "quest_tracker", "width"))
	_margin = float(Tuning.get_value("hud", "quest_tracker", "margin"))
	_highlight_ms = roundi(float(Tuning.get_value("hud", "quest_tracker", "highlight_seconds")) * 1000.0)
	set_anchors_preset(Control.PRESET_TOP_RIGHT)
	offset_right = -MARGIN_RIGHT
	offset_left = -MARGIN_RIGHT - _width
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.0, 0.0, 0.0, 0.45)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(PADDING)
	add_theme_stylebox_override(&"panel", style)
	_column = VBoxContainer.new()
	_column.add_theme_constant_override(&"separation", SEPARATION)
	_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_column)
	# Use the same text shaping and wrap rules as the visible labels.
	_measure = _label("", LINE_SIZE, OBJECTIVE_COLOR)
	_measure.hide()
	add_child(_measure)
	visible = false


func _on_local_changed() -> void:
	var now := QuestLogView.counters(_quests.local)
	var until := Time.get_ticks_msec() + _highlight_ms
	if not _counters.is_empty() or _signature != "":
		for key in QuestLogView.changed_keys(_counters, now):
			_highlight_until[key] = until
	_counters = now
	# Untracked quests no longer under way are forgotten (taken again: tracked).
	var settings := PlayerSettings.current()
	var kept := QuestLogView.prune_untracked(settings.untracked_quests, _quests.local)
	if kept != settings.untracked_quests:
		settings.untracked_quests = kept
		settings.save()
	_timer = 0.0


func _process(delta: float) -> void:
	if _quests == null or _quests.local == null:
		return
	_timer -= delta
	if _timer <= 0.0:
		_timer = REFRESH
		_update()
	_show_highlights()


## What to show now, in the room there is; rebuilt only when it changed.
func _update() -> void:
	var screen := get_parent_area_size()
	var line_height := ceilf(get_theme_default_font().get_height(TITLE_SIZE)) + SEPARATION
	var ids := QuestLogView.tracked_ids(_quests.local, PlayerSettings.current().untracked_quests,
			_max_quests)
	var suffixes := _quests.tracker_suffixes()
	# The next story quest first, while none is under way.
	var next := QuestLogView.next_main_lines(_quests.local, _quests.local_level(), NpcDefs.current())
	var next_rows := _rows_of(next)
	var lines := next + QuestLogView.tracker_lines(_quests.local, ids, _max_lines - next_rows, null,
			suffixes, _rows_for)
	var rows := _rows_of(lines)
	var extra := PADDING * 2.0 - SEPARATION
	var gap := QuestLogView.tracker_gap(_boxes_in_column(screen), screen.y, _margin,
			rows * line_height + extra)
	var fit := floori((gap.y - gap.x - extra) / line_height)
	if fit < rows:
		if next_rows > fit:
			next.clear()
			next_rows = 0
		lines = next + QuestLogView.tracker_lines(_quests.local, ids, fit - next_rows, null, suffixes,
				_rows_for)
	var show := not lines.is_empty() and not MapPanel.open_in(get_tree())
	offset_top = gap.x
	var signature := str(lines)
	if signature != _signature:
		_signature = signature
		_rebuild(lines)
	visible = show
	if show:
		offset_bottom = gap.x + get_combined_minimum_size().y


func _rows_of(lines: Array[Dictionary]) -> int:
	var rows := 0
	for line in lines:
		rows += _rows_for(line["text"], line["kind"] == "title")
	return rows


func _rows_for(text: String, title: bool) -> int:
	_measure.add_theme_font_size_override(&"font_size", TITLE_SIZE if title else LINE_SIZE)
	_measure.size.x = _text_width(title)
	_measure.text = text
	return maxi(1, _measure.get_line_count())


func _text_width(title: bool) -> float:
	return floorf(_width - 2 * PADDING - (0.0 if title else QuestTick.SIDE + TICK_GAP))


## (top, bottom) of every visible keep-clear box (pinned recipes,
## town hint, minimap...) that shares the tracker's column.
func _boxes_in_column(screen: Vector2) -> Array[Vector2]:
	var left := screen.x - MARGIN_RIGHT - _width
	var right := screen.x - MARGIN_RIGHT
	var boxes: Array[Vector2] = []
	for node in get_tree().get_nodes_in_group(LootHud.KEEP_CLEAR_GROUP):
		var box := node as Control
		if box == null or box == self or not box.is_visible_in_tree():
			continue
		var rect := box.get_global_rect()
		if rect.end.x > left and rect.position.x < right:
			boxes.append(Vector2(rect.position.y, rect.end.y))
	return boxes


func _rebuild(lines: Array[Dictionary]) -> void:
	for child in _column.get_children():
		_column.remove_child(child)
		child.queue_free()
	_objective_labels.clear()
	for line in lines:
		match line["kind"]:
			"title":
				_column.add_child(_label(line["text"], TITLE_SIZE, TITLE_COLOR))
			"more":
				_column.add_child(_label("   " + line["text"], LINE_SIZE, MORE_COLOR))
			_:
				var row := HBoxContainer.new()
				row.add_theme_constant_override(&"separation", TICK_GAP)
				row.mouse_filter = Control.MOUSE_FILTER_IGNORE
				var tick := QuestTick.new()
				tick.done = line["done"]
				row.add_child(tick)
				var label := _label(line["text"], LINE_SIZE, DONE_COLOR if line["done"] else OBJECTIVE_COLOR)
				label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				row.add_child(label)
				_column.add_child(row)
				_objective_labels.append([label, line["key"], line["done"]])
	_show_highlights()


func _show_highlights() -> void:
	var now := Time.get_ticks_msec()
	for entry in _objective_labels:
		var label: Label = entry[0]
		var base := DONE_COLOR if entry[2] else OBJECTIVE_COLOR
		var until: int = _highlight_until.get(entry[1], 0)
		var left := clampf(float(until - now) / float(maxi(1, _highlight_ms)), 0.0, 1.0)
		label.add_theme_color_override(&"font_color", base.lerp(HIGHLIGHT_COLOR, left))
	for key: String in _highlight_until.keys():
		if _highlight_until[key] <= now:
			_highlight_until.erase(key)


func _label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	# The panel asks for its minimum height before containers arrange children.
	# A zero-width wrapped label would report one line per character.
	label.size.x = _text_width(size == TITLE_SIZE)
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_constant_override(&"line_spacing", SEPARATION)
	label.add_theme_font_size_override(&"font_size", size)
	label.add_theme_color_override(&"font_color", color)
	label.add_theme_color_override(&"font_outline_color", Color.BLACK)
	label.add_theme_constant_override(&"outline_size", 3)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label
