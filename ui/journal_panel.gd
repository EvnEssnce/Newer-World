class_name JournalPanel
extends Control
## The journal (H by default, `toggle_journal`; client only, built in code):
## places, lore pages and first-time bonuses, found and still to find
## (JournalView, from JournalSystem.local). Left: the five lists with their
## counts. Right: the chosen list, or a lore page's words. Reading a page in
## the world opens it here. A modal_ui panel like the quest log.

const MAX_PANEL_SIZE := Vector2(980, 660)
const MIN_PANEL_SIZE := Vector2(360, 260)
const SCREEN_MARGIN := 20.0
const LIST_WIDTH := 210.0
const TITLE_COLOR := Color(0.72, 0.86, 1.0)
const TEXT_COLOR := Color(0.92, 0.92, 0.9)
const DIM_COLOR := Color(0.6, 0.62, 0.65)
const REGION_COLOR := Color(1.0, 0.78, 0.45)
const PAPER_COLOR := Color(0.86, 0.79, 0.63)
const INK_COLOR := Color(0.17, 0.12, 0.08)

var _journal: JournalSystem
var _panel: PanelContainer
var _list: VBoxContainer
var _detail: VBoxContainer
var _scroll: ScrollContainer
var _hint: Label
var _category := JournalDefs.PLACES
## The lore page shown ("" = the list).
var _page := ""


func setup(journal: JournalSystem) -> void:
	_journal = journal
	journal.local_changed.connect(refresh)
	journal.found.connect(_on_found)


func _ready() -> void:
	name = "JournalPanel"
	visible = false
	add_to_group(&"modal_ui")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	var style := _box(Color(0.07, 0.08, 0.1, 0.95), 14)
	style.border_color = Color(TITLE_COLOR, 0.8)
	style.set_border_width_all(2)
	_panel.add_theme_stylebox_override(&"panel", style)
	add_child(_panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 8)
	_panel.add_child(column)
	var header := HBoxContainer.new()
	column.add_child(header)
	var title := _label("Journal", 20, Color.WHITE)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	_hint = _label("", 12, DIM_COLOR)
	header.add_child(_hint)
	var split := HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override(&"separation", 14)
	column.add_child(split)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override(&"separation", 4)
	split.add_child(_list)
	split.add_child(VSeparator.new())
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(_scroll)
	_detail = VBoxContainer.new()
	_detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail.add_theme_constant_override(&"separation", 5)
	var inset := MarginContainer.new()  # clear of the scroll bar
	inset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inset.add_theme_constant_override(&"margin_right", 14)
	inset.add_child(_detail)
	_scroll.add_child(inset)
	resized.connect(_fit)
	_fit()


func _fit() -> void:
	var half := (size - Vector2.ONE * SCREEN_MARGIN * 2.0).min(MAX_PANEL_SIZE).max(MIN_PANEL_SIZE) / 2.0
	_panel.offset_left = -half.x
	_panel.offset_right = half.x
	_panel.offset_top = -half.y
	_panel.offset_bottom = half.y
	_list.custom_minimum_size.x = minf(LIST_WIDTH, half.x * 0.7)


func toggle() -> void:
	visible = not visible
	if visible:
		InventoryPanel.hide_other_modals(self)
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		refresh()
	elif not InventoryPanel.other_modal_open(self):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## A page just read opens here (not for bots, nor over another open panel).
func _on_found(category: String, id: String, _xp: int) -> void:
	if category != JournalDefs.PAGES or LaunchArgs.has_flag("bot") or InventoryPanel.other_modal_open(self):
		return
	_category = JournalDefs.PAGES
	_page = id
	if visible:
		refresh()
	else:
		toggle()


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_echo() and event.is_action_pressed(&"toggle_journal"):
		_page = ""
		toggle()
		get_viewport().set_input_as_handled()


## Esc closes it (before Player's Esc handling frees the mouse); so does the
## interact key on an open page, the key that opened it.
func _input(event: InputEvent) -> void:
	if not visible or event.is_echo():
		return
	if event.is_action_pressed(&"ui_cancel") or (not _page.is_empty() and event.is_action_pressed(&"pickup")):
		toggle()
		get_viewport().set_input_as_handled()


func refresh() -> void:
	if _journal == null or not visible:
		return
	_hint.text = "%s or Esc closes" % InputActions.key_label(&"toggle_journal")
	var map_id := _journal.map.map_id if _journal.map else ""
	QuestLogPanel._clear(_list)
	for category in JournalDefs.CATEGORIES:
		var rows := JournalView.rows(_journal.defs, _journal.local, category, map_id)
		_list.add_child(_button("%s   %s" % [JournalView.TITLES[category], JournalView.count_text(rows)],
				category == _category, func() -> void: _open(category, "")))
	QuestLogPanel._clear(_detail)
	_scroll.scroll_vertical = 0
	if not _page.is_empty():
		_fill_page()
		return
	_detail.add_child(_label(JournalView.TITLES[_category], 20, TITLE_COLOR))
	_detail.add_child(_wrapped(JournalView.HINTS[_category], 13, DIM_COLOR))
	var rows := JournalView.rows(_journal.defs, _journal.local, _category, map_id)
	if _category != JournalDefs.PLACES and _category != JournalDefs.PAGES:
		for row in rows:
			_detail.add_child(_row(row))
		return
	for group in JournalView.by_region(_journal.defs, _category, rows):
		_detail.add_child(_label(group["region"], 15, REGION_COLOR))
		for row: Dictionary in group["found"]:
			_detail.add_child(_row(row))
		if not group["left"].is_empty():
			_detail.add_child(_label(group["left"], 13, DIM_COLOR))


func _open(category: String, page: String) -> void:
	_category = category
	_page = page
	refresh()


func _row(row: Dictionary) -> Control:
	var box := HBoxContainer.new()
	box.add_theme_constant_override(&"separation", 8)
	var tick := QuestTick.new()
	tick.done = row["found"]
	box.add_child(tick)
	var color := TEXT_COLOR if row["found"] else DIM_COLOR
	if _category == JournalDefs.PAGES and row["found"]:
		var open := _button(row["name"], false, func() -> void: _open(JournalDefs.PAGES, row["id"]))
		open.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.add_child(open)
	else:
		var text := _label(row["name"], 14, color)
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.add_child(text)
	box.add_child(_label("%d XP" % row["xp"], 13, DIM_COLOR))
	return box


func _fill_page() -> void:
	var page := _journal.defs.find(JournalDefs.PAGES, _page)
	if page == null:
		return
	var back := _button("< All lore pages", false, func() -> void: _open(JournalDefs.PAGES, ""))
	back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_detail.add_child(back)
	var paper := PanelContainer.new()
	paper.add_theme_stylebox_override(&"panel", _box(PAPER_COLOR, 28))
	_detail.add_child(paper)
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 14)
	paper.add_child(column)
	column.add_child(_wrapped(page.name, 22, INK_COLOR))
	column.add_child(_wrapped(page.text, 17, INK_COLOR))
	var where := JournalView.region_name(page)
	if not where.is_empty():
		_detail.add_child(_label("Found in %s" % where, 13, DIM_COLOR))


func _button(text: String, selected: bool, pressed: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override(&"font_size", 14)
	var normal := _box(Color(0.16, 0.22, 0.29, 0.95) if selected else Color(0.12, 0.13, 0.16, 0.9), 7)
	button.add_theme_stylebox_override(&"normal", normal)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = normal.bg_color.lightened(0.1)
	button.add_theme_stylebox_override(&"hover", hover)
	button.add_theme_stylebox_override(&"pressed", hover)
	button.pressed.connect(pressed)
	return button


static func _box(color: Color, margin: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(5)
	style.set_content_margin_all(margin)
	return style


static func _label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


static func _wrapped(text: String, font_size: int, color: Color) -> Label:
	var label := _label(text, font_size, color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label
