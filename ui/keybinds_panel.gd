class_name KeybindsPanel
extends PanelContainer
## The key list on the left side of the HUD (client, built in code; F1 shows or
## hides it). Keys are read from the bindings in use (InputActions.key_label),
## and the list rebuilds when they change (the settings panel's Keys tab).
## Placed every frame (HudLayout.place_list) in the lowest gap on the left clear
## of the debug text, the party box (visible Controls in KEEP_CLEAR_GROUP) and the
## bottom bar (`bar_rects`, set by Hud); rows that don't fit are left out, the last
## ("hide") line saying how many (data/hud.cfg [keybinds]).

const TITLE_COLOR := Color(0.85, 0.75, 0.5)
const KEY_COLOR := Color(1.0, 0.92, 0.7)
const TEXT_COLOR := Color(0.85, 0.85, 0.88)
## Pixels from the screen's left edge.
const MARGIN_LEFT := 12.0
## Visible Controls in this group are boxes the list never covers.
const KEEP_CLEAR_GROUP := &"keybinds_keep_clear"

## The bottom bar's parts on screen (UI pixels), set by Hud each frame.
var bar_rects: Array[Rect2] = []
var _grid: GridContainer
var _version := -1
var _margin := 6.0
## The full list's height less its rows, one row's height and its width
## (measured after each _fill).
var _fixed_height := 0.0
var _row_height := 0.0
var _full_width := 0.0
var _shown_count := -1

## [what it does, keys]: a key entry is an action name (its first key),
## anything else is shown as written.
const ENTRIES: Array[Array] = [
	["Move", [&"move_forward", &"move_left", &"move_back", &"move_right"]],
	["Jump", [&"jump"]],
	["Dodge", [&"dodge"]],
	["Light attack (hold: heavy)", ["LMB"]],
	["Block", ["RMB"]],
	["Abilities", [&"ability_1", &"ability_2", &"ability_3"]],
	["Wing abilities", [&"wing_1", &"wing_2"]],
	["Swap weapon", [&"swap_weapon"]],
	["Interact", [&"pickup"]],
	["Inventory", [&"toggle_inventory"]],
	["Mastery trees", [&"toggle_mastery"]],
	["Tradeskills", [&"toggle_tradeskills"]],
	["Quest log", [&"toggle_quest_log"]],
	["Journal", [&"toggle_journal"]],
	["Map", [&"toggle_map"]],
	["Settings", [&"toggle_settings"]],
	["Recall to town", [&"recall"]],
	["Party invite / join / decline", [&"party_invite", &"party_accept", &"party_decline"]],
	["Party leave / kick", [&"party_leave", &"party_kick"]],
	["Trade (player at crosshair)", [&"trade_request"]],
	["Hitboxes", [&"toggle_hitboxes"]],
	["Free the mouse", ["Esc"]],
	["Hide this list", [&"toggle_keybinds"]],
]


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.06, 0.08, 0.6)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(8)
	add_theme_stylebox_override(&"panel", style)
	_margin = float(Tuning.get_value("hud", "keybinds", "margin"))
	set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE)
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	offset_left = MARGIN_LEFT
	offset_bottom = -16.0

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override(&"h_separation", 10)
	grid.add_theme_constant_override(&"v_separation", 0)
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_label("Keybinds", TITLE_COLOR, 14))
	box.add_child(grid)
	add_child(box)
	_grid = grid
	_fill()


## Rebuilt when the keys change (InputActions.version).
func _process(_delta: float) -> void:
	if _version != InputActions.version:
		_fill()
	if visible:
		_place()


func _fill() -> void:
	_version = InputActions.version
	for child in _grid.get_children():
		_grid.remove_child(child)
		child.queue_free()
	for entry in ENTRIES:
		var key := _label(keys_text(entry[1]), KEY_COLOR, 13)
		key.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_grid.add_child(key)
		_grid.add_child(_label(entry[0], TEXT_COLOR, 13))
	custom_minimum_size = Vector2.ZERO
	var full := get_combined_minimum_size()
	_row_height = _grid.get_child(0).get_combined_minimum_size().y
	_fixed_height = full.y - _row_height * ENTRIES.size()
	_full_width = full.x
	custom_minimum_size.x = _full_width  # as wide when rows are left out
	_shown_count = -1


## Shows the rows that fit in the lowest free gap on the left, at its bottom.
func _place() -> void:
	var screen := get_parent_area_size()
	var obstacles: Array[Rect2] = bar_rects.duplicate()
	for node in get_tree().get_nodes_in_group(KEEP_CLEAR_GROUP):
		var box := node as Control
		if box and box.is_visible_in_tree():
			obstacles.append(HudLayout.shown_rect(box))
	var spot := HudLayout.place_list(_fixed_height, _row_height, ENTRIES.size(),
			Vector2(MARGIN_LEFT, MARGIN_LEFT + _full_width), obstacles, screen.y, _margin)
	var count: int = spot["count"]
	modulate.a = 1.0 if count > 0 else 0.0  # nothing fits: hidden, F1 still toggles it
	if count != _shown_count:
		_show_rows(count)
	offset_bottom = spot["bottom"] - screen.y
	offset_top = offset_bottom - get_combined_minimum_size().y


func _show_rows(count: int) -> void:
	_shown_count = count
	var shown := HudLayout.shown_rows(ENTRIES.size(), count)
	var last := ENTRIES.size() - 1
	for i in ENTRIES.size():
		_grid.get_child(i * 2).visible = i in shown
		_grid.get_child(i * 2 + 1).visible = i in shown
	var hidden := ENTRIES.size() - shown.size()
	(_grid.get_child(last * 2 + 1) as Label).text = ENTRIES[last][0] if hidden == 0 \
			else hidden_text(hidden)


## The hide line when `hidden` rows are left out.
static func hidden_text(hidden: int) -> String:
	return "Hide (+%d more: Settings)" % hidden


## "Q / E / R", "WASD" (four single-letter keys run together), "LMB".
static func keys_text(keys: Array) -> String:
	var names := PackedStringArray()
	for key: Variant in keys:
		names.append(key_name(key) if key is StringName else str(key))
	var single := names.size() == 4
	for name in names:
		single = single and name.length() == 1
	return "".join(names) if single else " / ".join(names)


## An action's first key as bound ("?" if it has none).
static func key_name(action: StringName) -> String:
	return InputActions.key_label(action)


static func _label(text: String, color: Color, size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override(&"font_size", size)
	label.add_theme_color_override(&"font_color", color)
	label.add_theme_color_override(&"font_outline_color", Color.BLACK)
	label.add_theme_constant_override(&"outline_size", 3)
	return label
