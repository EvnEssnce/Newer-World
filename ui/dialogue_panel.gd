class_name DialoguePanel
extends Control
## What an NPC says (client only, built in code; NpcSystem fills it from the
## server's _receive_dialogue): a card near the bottom of the screen with the
## NPC's name and role, the quest being talked about (each quest is its own
## conversation), the lines, one button per option the server offered
## (a quest to take in ember with "!", one to hand in in gold with "?") and
## Goodbye. Choosing an option only sends a request (NpcSystem.choose); the
## server answers with the next dialogue. A modal_ui panel like I and K (the
## mouse is free while it's open; opening it closes them). Esc, Goodbye, the
## interact key (LootSystem) or walking out of range (NpcSystem) close it.

## An option button was pressed.
signal option_pressed(option_id: String)

## Widest the card gets (px at UI scale 1); narrower windows leave a margin.
const CARD_WIDTH := 640.0
const SIDE_MARGIN := 16.0
## Space kept under the card for the bottom bar (px).
const BOTTOM_SPACE := 150.0
const NAME_COLOR := NpcVisual.NAME_COLOR
const HINT_COLOR := Color(0.75, 0.75, 0.8)
const LINE_COLOR := Color(0.93, 0.92, 0.88)
const ACCENT := Color(0.95, 0.62, 0.3)

var _card: PanelContainer
var _name: Label
var _role: Label
var _title: Label
var _lines: VBoxContainer
var _options: VBoxContainer
var _hint: Label
var _spacer: Control
## The NPC the panel shows ("" while closed).
var npc_id := ""


func _ready() -> void:
	visible = false
	add_to_group(&"modal_ui")  # Player won't capture the mouse while it's open
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP  # clicks don't reach the game
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.alignment = BoxContainer.ALIGNMENT_END
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(column)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(row)
	_spacer = Control.new()
	_spacer.custom_minimum_size.y = BOTTOM_SPACE
	_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_spacer)
	_card = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.06, 0.05, 0.95)
	style.border_color = Color(ACCENT, 0.85)
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(16)
	_card.add_theme_stylebox_override(&"panel", style)
	row.add_child(_card)
	var body := VBoxContainer.new()
	body.add_theme_constant_override(&"separation", 8)
	_card.add_child(body)
	var top := HBoxContainer.new()
	body.add_child(top)
	var names := VBoxContainer.new()
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.add_theme_constant_override(&"separation", 0)
	top.add_child(names)
	_name = _label("", 20, NAME_COLOR)
	names.add_child(_name)
	_role = _label("", 13, HINT_COLOR)
	names.add_child(_role)
	var close := Button.new()
	close.text = "X"
	close.focus_mode = Control.FOCUS_NONE
	close.tooltip_text = "Close (Esc)."
	close.custom_minimum_size = Vector2(30, 30)
	close.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	close.pressed.connect(close_panel)
	top.add_child(close)
	body.add_child(HSeparator.new())
	_title = _label("", 16, ACCENT)
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(_title)
	_lines = VBoxContainer.new()
	_lines.add_theme_constant_override(&"separation", 6)
	body.add_child(_lines)
	_options = VBoxContainer.new()
	_options.add_theme_constant_override(&"separation", 4)
	body.add_child(_options)
	_hint = _label("", 12, HINT_COLOR)
	body.add_child(_hint)


static func _label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", color)
	return label


## Shows a dialogue (NpcDefs.dialogue's Dictionary) and opens the panel.
func show_dialogue(data: Dictionary) -> void:
	npc_id = str(data.get("npc", ""))
	_name.text = str(data.get("name", ""))
	_role.text = str(data.get("role", ""))
	_role.visible = not _role.text.is_empty()
	_title.text = str(data.get("title", ""))
	_title.visible = not _title.text.is_empty()
	_fit()
	for child in _lines.get_children() + _options.get_children():
		child.get_parent().remove_child(child)
		child.queue_free()
	for line: Variant in data.get("lines", []):
		var label := _label(InputActions.fill_keys(str(line)), 15, LINE_COLOR)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_lines.add_child(label)
	for option: Variant in data.get("options", []):
		if option is Dictionary:
			_options.add_child(_option_button(option))
	var goodbye := _button("Goodbye", Color.WHITE)
	goodbye.pressed.connect(close_panel)
	_options.add_child(goodbye)
	_hint.text = "%s or Esc closes." % InputActions.key_label(&"pickup")
	if not visible:
		visible = true
		InventoryPanel.hide_other_modals(self)  # one mouse panel at a time
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _option_button(option: Dictionary) -> Button:
	var kind := str(option.get("kind", NpcDefs.KIND_TALK))
	var prefix := ""
	var color := LINE_COLOR
	match kind:
		NpcDefs.KIND_OFFER:
			prefix = "! "
			color = NpcVisual.OFFER_COLOR
		NpcDefs.KIND_TURN_IN:
			prefix = "? "
			color = NpcVisual.TURN_IN_COLOR
	var button := _button(prefix + str(option.get("text", "")), color)
	var id := str(option.get("id", ""))
	button.pressed.connect(func() -> void: option_pressed.emit(id))
	return button


func _button(text: String, color: Color) -> Button:
	var button := Button.new()
	button.text = text
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size.y = 32
	button.add_theme_color_override(&"font_color", color)
	button.add_theme_color_override(&"font_hover_color", color.lightened(0.3))
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return button


## The card's width for the window (UI scale included: the viewport's size is
## in scaled pixels).
func _fit() -> void:
	var room := get_viewport_rect().size
	_card.custom_minimum_size.x = minf(CARD_WIDTH, room.x - 2.0 * SIDE_MARGIN)
	_card.size.x = 0.0
	_spacer.custom_minimum_size.y = minf(BOTTOM_SPACE, room.y * 0.15)


func close_panel() -> void:
	if not visible:
		return
	visible = false
	npc_id = ""
	if not InventoryPanel.other_modal_open(self):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED  # back to the game


## Esc closes it (before Player's Esc handling frees the mouse).
func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed(&"ui_cancel"):
		close_panel()
		get_viewport().set_input_as_handled()
