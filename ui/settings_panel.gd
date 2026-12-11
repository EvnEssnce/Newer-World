class_name SettingsPanel
extends Control
## The Settings panel (O, client only, built in code): the UI scale and whether
## the minimap turns with the camera. Changes apply at once and are saved on
## this machine (PlayerSettings, user://settings.cfg); nothing is sent. A
## modal_ui panel like I and K: opening it closes them, and closing it
## recaptures the mouse only if no other panel is open. Rebindable keys come
## later (KeybindsPanel's list is where they'd be read from).

const PANEL_WIDTH := 460.0
const NAME_WIDTH := 170.0
const HINT_COLOR := Color(0.75, 0.75, 0.8)
const VALUE_COLOR := Color(1.0, 0.92, 0.7)

var _settings: PlayerSettings
var _scale_slider: HSlider
var _scale_label: Label
var _rotate_box: CheckBox
var _dragging := false


func _ready() -> void:
	_settings = PlayerSettings.current()
	visible = false
	add_to_group(&"modal_ui")  # Player won't capture the mouse while it's open
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP  # clicks don't reach the game
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.45)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = PANEL_WIDTH
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.08, 0.1, 0.95)
	style.border_color = Color(0.85, 0.75, 0.5, 0.8)
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(14)
	panel.add_theme_stylebox_override(&"panel", style)
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 10)
	panel.add_child(column)
	column.add_child(_label("Settings", 20, Color.WHITE))

	var scale_row := HBoxContainer.new()
	scale_row.add_theme_constant_override(&"separation", 10)
	column.add_child(scale_row)
	var scale_name := _label("UI scale", 15, Color.WHITE)
	scale_name.custom_minimum_size.x = NAME_WIDTH
	scale_row.add_child(scale_name)
	_scale_slider = HSlider.new()
	_scale_slider.min_value = float(Tuning.get_value("settings", "ui_scale", "min"))
	_scale_slider.max_value = float(Tuning.get_value("settings", "ui_scale", "max"))
	_scale_slider.step = float(Tuning.get_value("settings", "ui_scale", "step"))
	_scale_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scale_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_scale_slider.focus_mode = Control.FOCUS_NONE  # arrow keys keep moving the player
	scale_row.add_child(_scale_slider)
	_scale_label = _label("", 15, VALUE_COLOR)
	_scale_label.custom_minimum_size.x = 52
	_scale_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	scale_row.add_child(_scale_label)
	# Applied when a drag ends (rescaling under the mouse mid-drag would move the
	# slider away from it), at once for a wheel step.
	_scale_slider.value_changed.connect(_on_scale_changed)
	_scale_slider.drag_started.connect(func() -> void: _dragging = true)
	_scale_slider.drag_ended.connect(func(_changed: bool) -> void:
		_dragging = false
		_apply_scale())

	_rotate_box = CheckBox.new()
	_rotate_box.text = "Minimap turns with the camera"
	_rotate_box.add_theme_font_size_override(&"font_size", 15)
	_rotate_box.focus_mode = Control.FOCUS_NONE
	_rotate_box.toggled.connect(_on_rotate_toggled)
	column.add_child(_rotate_box)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_END
	column.add_child(buttons)
	var reset := Button.new()
	reset.text = "Defaults"
	reset.focus_mode = Control.FOCUS_NONE
	reset.pressed.connect(_reset)
	buttons.add_child(reset)

	var hint := _label("Saved on this computer only. %s or Esc closes." \
			% KeybindsPanel.key_name(&"toggle_settings"), 12, HINT_COLOR)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size.x = PANEL_WIDTH - 28.0
	column.add_child(hint)
	_refresh()


func toggle() -> void:
	visible = not visible
	if visible:
		InventoryPanel.hide_other_modals(self)  # one mouse panel at a time
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_refresh()
	elif not InventoryPanel.other_modal_open(self):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED  # back to the game


## Esc closes the panel like O (before Player's Esc handling frees the mouse).
func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed(&"ui_cancel"):
		toggle()
		get_viewport().set_input_as_handled()


## Shows the settings in use (the data defaults for untouched ones).
func _refresh() -> void:
	_scale_slider.set_value_no_signal(_settings.tuned_ui_scale())
	_scale_label.text = _percent(_scale_slider.value)
	_rotate_box.set_pressed_no_signal(_settings.minimap_rotate_or(_data_rotate()))


func _on_scale_changed(value: float) -> void:
	_scale_label.text = _percent(value)
	if not _dragging:
		_apply_scale()


func _apply_scale() -> void:
	_settings.ui_scale = _scale_slider.value
	PlayerSettings.apply_ui_scale(get_window(), _settings.tuned_ui_scale())
	_settings.save()


func _on_rotate_toggled(on: bool) -> void:
	_settings.minimap_rotate = on
	_settings.save()


## Forgets both choices: the data defaults again.
func _reset() -> void:
	_settings.ui_scale = null
	_settings.minimap_rotate = null
	_settings.save()
	PlayerSettings.apply_ui_scale(get_window(), _settings.tuned_ui_scale())
	_refresh()


static func _data_rotate() -> bool:
	return bool(Tuning.get_value("minimap", "minimap", "rotate"))


static func _percent(value: float) -> String:
	return "%d%%" % roundi(value * 100.0)


func _label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override(&"font_size", size)
	label.add_theme_color_override(&"font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label
