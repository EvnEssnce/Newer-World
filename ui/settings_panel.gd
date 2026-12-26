class_name SettingsPanel
extends Control
## The Settings panel (O, client only, built in code). General tab: the UI
## scale, whether the minimap turns with the camera and whether it's square,
## the minimap's zoom (a slider over data/minimap.cfg zoom_steps, far to
## close, showing the meters from you to its rim),
## the graphics quality (Low / Medium / High, GraphicsQuality, applied to the
## map at once) and SDFGI global illumination (a checkbox, usable only on a
## preset that allows it: High). Sound tab: a volume for everything, music,
## the wind, the world and the menus (AudioDirector), and a mute while another
## window is in front. Keys tab: every
## InputActions.KEY_BINDINGS action with its two keys; click one, press a key
## or a side mouse button (Mouse 4 / 5) (Esc cancels; right click clears a
## second key, or either key of an action with no default key: the minimap
## zoom keys). A key another action has is
## swapped (InputActions.assign); 1-9 and Esc are refused. Changes apply at
## once (InputActions.apply) and are saved on this machine (PlayerSettings,
## user://settings.cfg; keys as overrides only); nothing is sent. Defaults
## resets the General tab, Reset keys the keys. Under the tabs, Character
## select leaves the world for the character list, staying logged in
## (AccountService.leave_world; the server refuses it in combat or while
## defeated, and the line beside the button says why). A modal_ui panel like I and
## K: opening it closes them, and closing it recaptures the mouse only if no
## other panel is open.

const PANEL_WIDTH := 560.0
const KEY_BUTTON_WIDTH := 110.0
const ERROR_COLOR := Color(1.0, 0.5, 0.45)
## Rows that can't be rebound: [what it does, key].
const FIXED_ROWS: Array[Array] = [
	["Light attack (hold: heavy)", "LMB"],
	["Block", "RMB"],
	["Free the mouse, close panels", "Esc"],
]
const NAME_WIDTH := 170.0
const VOLUME_NAMES: Dictionary[String, String] = {
	"master": "Everything", "music": "Music", "ambience": "Wind, water and fires",
	"effects": "Combat and world", "menus": "Menus and dialogue",
}
const HINT_COLOR := Color(0.75, 0.75, 0.8)
const VALUE_COLOR := Color(1.0, 0.92, 0.7)

var _settings: PlayerSettings
var _scale_slider: HSlider
var _scale_label: Label
var _rotate_box: CheckBox
var _square_box: CheckBox
var _areas_box: CheckBox
## Slider values index the zoom steps from the farthest (0, left) to the
## closest (right); _zoom_steps is closest first (MinimapMath.zoom_steps).
var _zoom_slider: HSlider
var _zoom_label: Label
var _zoom_steps: Array[float] = []
var _quality: OptionButton
var _quality_note: Label
var _sdfgi_box: CheckBox
var _sdfgi_note: Label
## Volume name (PlayerSettings.VOLUMES) -> [HSlider, its percent Label].
var _volume_rows: Dictionary[String, Array] = {}
var _mute_box: CheckBox
var _dragging := false
var _hint: Label
var _key_scroll: ScrollContainer
## action -> [first key Button, second key Button].
var _key_buttons: Dictionary = {}
var _key_message: Label
## [action, slot] while waiting for a key, else [].
var _capturing: Array = []
var _leave_button: Button
var _leave_message: Label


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
	var tabs := TabContainer.new()
	tabs.focus_mode = Control.FOCUS_NONE
	tabs.get_tab_bar().focus_mode = Control.FOCUS_NONE
	tabs.tab_changed.connect(func(_tab: int) -> void: _cancel_capture())
	column.add_child(tabs)
	var general := VBoxContainer.new()
	general.name = "General"
	general.add_theme_constant_override(&"separation", 10)
	tabs.add_child(general)
	tabs.add_child(_build_sound_tab())
	tabs.add_child(_build_keys_tab())
	# --settings-panel=sound or =keys, for screenshots
	tabs.current_tab = maxi(["general", "sound", "keys"].find(LaunchArgs.get_value("settings-panel")), 0)

	var scale_row := HBoxContainer.new()
	scale_row.add_theme_constant_override(&"separation", 10)
	general.add_child(scale_row)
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

	_rotate_box = _check_box("Minimap turns with the camera")
	_rotate_box.toggled.connect(_on_rotate_toggled)
	general.add_child(_rotate_box)

	_square_box = _check_box("Square minimap")
	_square_box.toggled.connect(_on_square_toggled)
	general.add_child(_square_box)

	_areas_box = _check_box("Show the area your attacks hit")
	_areas_box.toggled.connect(_on_areas_toggled)
	general.add_child(_areas_box)

	_zoom_steps = PlayerSettings.tuned_zoom_steps()
	var zoom_row := HBoxContainer.new()
	zoom_row.add_theme_constant_override(&"separation", 10)
	general.add_child(zoom_row)
	var zoom_name := _label("Minimap zoom", 15, Color.WHITE)
	zoom_name.custom_minimum_size.x = NAME_WIDTH
	zoom_row.add_child(zoom_name)
	_zoom_slider = HSlider.new()
	_zoom_slider.min_value = 0
	_zoom_slider.max_value = maxi(_zoom_steps.size() - 1, 0)
	_zoom_slider.step = 1
	_zoom_slider.tick_count = _zoom_steps.size()
	_zoom_slider.ticks_on_borders = true
	_zoom_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_zoom_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_zoom_slider.focus_mode = Control.FOCUS_NONE
	_zoom_slider.tooltip_text = "Meters from you to the minimap's edge. Right: closer in."
	_zoom_slider.value_changed.connect(_on_zoom_changed)
	zoom_row.add_child(_zoom_slider)
	_zoom_label = _label("", 15, VALUE_COLOR)
	_zoom_label.custom_minimum_size.x = 52
	_zoom_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	zoom_row.add_child(_zoom_label)

	var quality_row := HBoxContainer.new()
	quality_row.add_theme_constant_override(&"separation", 10)
	general.add_child(quality_row)
	var quality_name := _label("Graphics quality", 15, Color.WHITE)
	quality_name.custom_minimum_size.x = NAME_WIDTH
	quality_row.add_child(quality_name)
	_quality = OptionButton.new()
	_quality.focus_mode = Control.FOCUS_NONE
	_quality.add_theme_font_size_override(&"font_size", 15)
	for id in GraphicsQuality.PRESETS:
		_quality.add_item(GraphicsQuality.NAMES[id])
	_quality.item_selected.connect(_on_quality_selected)
	quality_row.add_child(_quality)
	_sdfgi_box = _check_box("Global illumination (SDFGI)")
	_sdfgi_box.toggled.connect(_on_sdfgi_toggled)
	general.add_child(_sdfgi_box)
	_sdfgi_note = _label("", 12, HINT_COLOR)
	_sdfgi_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sdfgi_note.custom_minimum_size.x = PANEL_WIDTH - 28.0
	general.add_child(_sdfgi_note)
	_quality_note = _label("", 12, HINT_COLOR)
	_quality_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_quality_note.custom_minimum_size.x = PANEL_WIDTH - 28.0
	general.add_child(_quality_note)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_END
	general.add_child(buttons)
	var reset := Button.new()
	reset.text = "Defaults"
	reset.focus_mode = Control.FOCUS_NONE
	reset.pressed.connect(_reset)
	buttons.add_child(reset)

	_hint = _label("", 12, HINT_COLOR)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.custom_minimum_size.x = PANEL_WIDTH - 28.0
	column.add_child(_hint)
	_build_leave_row(column)
	get_viewport().size_changed.connect(_fit)
	_fit()
	_refresh()


## Character select: a button and a line for the server's refusal. Only with
## an AccountService (not in a scene run on its own).
func _build_leave_row(column: VBoxContainer) -> void:
	var accounts := get_node_or_null("/root/Main/Accounts") as AccountService
	if accounts == null:
		return
	column.add_child(HSeparator.new())
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 10)
	column.add_child(row)
	_leave_button = Button.new()
	_leave_button.text = "Character select"
	_leave_button.focus_mode = Control.FOCUS_NONE
	_leave_button.tooltip_text = "Save and go back to your characters (not in combat)."
	_leave_button.pressed.connect(func() -> void:
		_leave_button.disabled = true
		_leave_message.add_theme_color_override(&"font_color", HINT_COLOR)
		_leave_message.text = "Saving..."
		accounts.leave_world())
	row.add_child(_leave_button)
	_leave_message = _label("", 13, HINT_COLOR)
	_leave_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_leave_message.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_leave_message.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_leave_message)
	accounts.left_world.connect(_on_left_world)


## The server's answer to Character select: a refusal stays on the panel (a
## success frees the World, this panel with it).
func _on_left_world(error: String, _characters: Array) -> void:
	if error.is_empty() or not is_instance_valid(_leave_button):
		return
	_leave_button.disabled = false
	_leave_message.add_theme_color_override(&"font_color", ERROR_COLOR)
	_leave_message.text = error


## The Sound tab: a slider per volume (heard and saved at once), a
## mute for when the game isn't in front, and Defaults.
func _build_sound_tab() -> Control:
	var tab := VBoxContainer.new()
	tab.name = "Sound"
	tab.add_theme_constant_override(&"separation", 10)
	for key in PlayerSettings.VOLUMES:
		var row := HBoxContainer.new()
		row.add_theme_constant_override(&"separation", 10)
		tab.add_child(row)
		var title := _label(VOLUME_NAMES[key], 15, Color.WHITE)
		title.custom_minimum_size.x = NAME_WIDTH
		row.add_child(title)
		var slider := HSlider.new()
		slider.max_value = 1.0
		slider.step = 0.05
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slider.focus_mode = Control.FOCUS_NONE
		slider.value_changed.connect(_on_volume_changed.bind(key))
		row.add_child(slider)
		var amount := _label("", 15, VALUE_COLOR)
		amount.custom_minimum_size.x = 52
		amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(amount)
		_volume_rows[key] = [slider, amount]
	_mute_box = _check_box("Mute while the game isn't in front")
	_mute_box.toggled.connect(func(on: bool) -> void:
		_settings.mute_unfocused = on
		_settings.save())
	tab.add_child(_mute_box)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_END
	tab.add_child(buttons)
	var reset := Button.new()
	reset.text = "Defaults"
	reset.focus_mode = Control.FOCUS_NONE
	reset.pressed.connect(func() -> void:
		_settings.volumes.clear()
		_settings.mute_unfocused = null
		_settings.save()
		_refresh_sound())
	buttons.add_child(reset)
	_refresh_sound()
	return tab


func _on_volume_changed(value: float, key: String) -> void:
	_settings.volumes[key] = value
	(_volume_rows[key][1] as Label).text = "%d%%" % roundi(value * 100.0)
	_settings.save()
	Sfx.volumes_changed()


func _refresh_sound() -> void:
	for key: String in _volume_rows:
		var value := _settings.tuned_volume(key)
		(_volume_rows[key][0] as HSlider).set_value_no_signal(value)
		(_volume_rows[key][1] as Label).text = "%d%%" % roundi(value * 100.0)
	_mute_box.set_pressed_no_signal(_settings.tuned_mute_unfocused())
	Sfx.volumes_changed()


## The Keys tab: a scrolling list of every action's keys, a message line and
## Reset keys.
func _build_keys_tab() -> Control:
	var keys := VBoxContainer.new()
	keys.name = "Keys"
	keys.add_theme_constant_override(&"separation", 8)
	_key_scroll = ScrollContainer.new()
	_key_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_key_scroll.focus_mode = Control.FOCUS_NONE
	keys.add_child(_key_scroll)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override(&"h_separation", 8)
	grid.add_theme_constant_override(&"v_separation", 3)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_key_scroll.add_child(grid)
	for action: StringName in InputActions.ACTION_NAMES:
		var name_label := _label(InputActions.ACTION_NAMES[action], 14, Color.WHITE)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(name_label)
		var pair: Array[Button] = []
		for slot in InputActions.MAX_KEYS:
			var button := Button.new()
			button.custom_minimum_size = Vector2(KEY_BUTTON_WIDTH, 26)
			button.focus_mode = Control.FOCUS_NONE  # Space/Enter mustn't press it
			button.add_theme_font_size_override(&"font_size", 14)
			_style_key_button(button)
			button.pressed.connect(_start_capture.bind(action, slot))
			if slot > 0 or InputActions.is_optional(action):
				button.tooltip_text = "Right click clears it."
				button.gui_input.connect(_on_key_right_click.bind(action, slot))
			grid.add_child(button)
			pair.append(button)
		_key_buttons[action] = pair
	for row in FIXED_ROWS:
		grid.add_child(_label(row[0], 14, HINT_COLOR))
		var fixed := _label(row[1], 14, HINT_COLOR)
		fixed.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		grid.add_child(fixed)
		grid.add_child(_label("(fixed)", 12, HINT_COLOR))
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override(&"separation", 10)
	keys.add_child(bottom)
	_key_message = _label("", 13, VALUE_COLOR)
	_key_message.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_key_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bottom.add_child(_key_message)
	var reset_keys := Button.new()
	reset_keys.text = "Reset keys"
	reset_keys.focus_mode = Control.FOCUS_NONE
	reset_keys.pressed.connect(_reset_keys)
	bottom.add_child(reset_keys)
	return keys


## A General tab check box, with an unchecked box outlined light enough to
## see on the panel's dark (the default one all but vanishes there).
static func _check_box(text: String) -> CheckBox:
	var box := CheckBox.new()
	box.text = text
	box.add_theme_font_size_override(&"font_size", 15)
	box.add_theme_icon_override(&"unchecked", _unchecked_icon())
	box.focus_mode = Control.FOCUS_NONE
	return box


## A 16 px empty box with a light 2 px outline. An SVG DPITexture, redrawn at the
## UI scale (like the default theme's own icons): an Image scaled up blurred.
static func _unchecked_icon() -> Texture2D:
	const SVG := "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"16\" height=\"16\">" \
			+ "<rect x=\"1\" y=\"1\" width=\"14\" height=\"14\" fill=\"#1a1a1f\" fill-opacity=\"0.9\"" \
			+ " stroke=\"#d9ccb3\" stroke-width=\"2\"/></svg>"
	return DPITexture.create_from_string(SVG)


## A key cap look: the buttons read as text otherwise under the panel's dark.
static func _style_key_button(button: Button) -> void:
	for state: Array in [[&"normal", 0.16], [&"hover", 0.24], [&"pressed", 0.3]]:
		var box := StyleBoxFlat.new()
		box.bg_color = Color(state[1], state[1], state[1] + 0.03, 0.95)
		box.border_color = Color(0.85, 0.75, 0.5, 0.55)
		box.set_border_width_all(1)
		box.set_corner_radius_all(3)
		button.add_theme_stylebox_override(state[0], box)


## The key list's height: what the (scaled) viewport leaves.
func _fit() -> void:
	var room := get_viewport_rect().size.y - 250.0
	_key_scroll.custom_minimum_size = Vector2(PANEL_WIDTH - 40.0, clampf(room, 140.0, 620.0))


func toggle() -> void:
	visible = not visible
	_cancel_capture()
	if visible:
		InventoryPanel.hide_other_modals(self)  # one mouse panel at a time
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_key_message.text = ""
		if _leave_message:
			_leave_message.text = ""
			_leave_button.disabled = false
		_refresh()
	elif not InventoryPanel.other_modal_open(self):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED  # back to the game


## Esc closes the panel like O (before Player's Esc handling frees the mouse).
## While a key button waits, the next key press is the new key (Esc cancels
## the wait and leaves the panel open) and goes nowhere else: handled here for
## the _unhandled_input keys, and released from Input for the polled ones
## (InputActions.release_key).
func _input(event: InputEvent) -> void:
	if not visible:
		return
	if not _capturing.is_empty() and event is InputEventKey:
		get_viewport().set_input_as_handled()
		var key_event := event as InputEventKey
		if not key_event.pressed or key_event.echo:
			return
		var key := int(key_event.physical_keycode)
		if key == 0:
			key = int(key_event.keycode)
		if key == KEY_ESCAPE:
			_cancel_capture()
			_key_message.text = ""
		else:
			var before := InputActions.current()
			_bind(_capturing[0], _capturing[1], key)
			InputActions.release_key(key, before)
		return
	if not _capturing.is_empty() and event is InputEventMouseButton \
			and InputActions.BINDABLE_MOUSE.has((event as InputEventMouseButton).button_index):
		# A side mouse button (Mouse 4 / 5) binds like a key; left and right
		# click keep working the panel (attack and block are fixed).
		get_viewport().set_input_as_handled()
		if not (event as InputEventMouseButton).pressed:
			return
		var code := InputActions.mouse_code((event as InputEventMouseButton).button_index)
		var before_mouse := InputActions.current()
		_bind(_capturing[0], _capturing[1], code)
		InputActions.release_key(code, before_mouse)
		return
	if event.is_action_pressed(&"ui_cancel"):
		toggle()
		get_viewport().set_input_as_handled()


func _start_capture(action: StringName, slot: int) -> void:
	_cancel_capture()
	_capturing = [action, slot]
	(_key_buttons[action][slot] as Button).text = "Press a key"
	_key_message.remove_theme_color_override(&"font_color")
	_key_message.add_theme_color_override(&"font_color", VALUE_COLOR)
	_key_message.text = "Press a key or a side mouse button for %s (Esc cancels)." \
			% InputActions.ACTION_NAMES[action]


func _cancel_capture() -> void:
	if _capturing.is_empty():
		return
	_capturing = []
	_refresh_keys()


func _bind(action: StringName, slot: int, key: int) -> void:
	_capturing = []
	var result := InputActions.assign(InputActions.current(), action, slot, key)
	var error: String = result["error"]
	if error.is_empty():
		_use_bindings(result["bindings"])
		var swapped: StringName = result["swapped"]
		_show_message("%s: %s%s" % [InputActions.ACTION_NAMES[action], InputActions.key_text(key),
				"" if swapped == &"" else "   (swapped with %s)" % InputActions.ACTION_NAMES[swapped]],
				VALUE_COLOR)
	else:
		_show_message(error, ERROR_COLOR)
	_refresh_keys()


## Right click on a second key (or either key of an optional action) clears it.
func _on_key_right_click(event: InputEvent, action: StringName, slot: int) -> void:
	if event is InputEventMouseButton and event.pressed \
			and event.button_index == MOUSE_BUTTON_RIGHT:
		_cancel_capture()
		_use_bindings(InputActions.clear_key(InputActions.current(), action, slot))
		_show_message("", VALUE_COLOR)
		_refresh_keys()
		accept_event()


## Applies `bindings` to the InputMap and saves them as overrides.
func _use_bindings(bindings: Dictionary) -> void:
	InputActions.apply(bindings)
	_settings.key_overrides = InputActions.overrides_of(bindings)
	_settings.save()


func _reset_keys() -> void:
	_capturing = []
	_use_bindings(InputActions.defaults())
	_show_message("Keys reset to the defaults.", VALUE_COLOR)
	_refresh_keys()


func _show_message(text: String, color: Color) -> void:
	_key_message.add_theme_color_override(&"font_color", color)
	_key_message.text = text


func _refresh_keys() -> void:
	var bindings := InputActions.current()
	for action: StringName in _key_buttons:
		var keys: Array = bindings.get(action, [])
		var pair: Array = _key_buttons[action]
		for slot in pair.size():
			(pair[slot] as Button).text = InputActions.key_text(keys[slot]) \
					if slot < keys.size() else "-"
	_hint.text = "Saved on this computer only. %s or Esc closes." \
			% InputActions.key_label(&"toggle_settings")


## Shows the settings in use (the data defaults for untouched ones).
func _refresh() -> void:
	_scale_slider.set_value_no_signal(_settings.tuned_ui_scale())
	_scale_label.text = _percent(_scale_slider.value)
	_rotate_box.set_pressed_no_signal(_settings.minimap_rotate_or(_data_rotate()))
	_square_box.set_pressed_no_signal(_settings.minimap_square_or(_data_square()))
	_areas_box.set_pressed_no_signal(_settings.attack_areas_or(_data_areas()))
	_refresh_zoom()
	_quality.select(GraphicsQuality.PRESETS.find(GraphicsQuality.current_preset()))
	_quality_note.text = GraphicsQuality.renderer_note()
	_refresh_sdfgi()
	_refresh_keys()


## The zoom slider at the radius in use (the Minimap zoom keys may change it
## while the panel is open: _process).
func _refresh_zoom() -> void:
	var radius := _settings.tuned_minimap_radius()
	var index := MinimapMath.nearest_zoom_step(radius, _zoom_steps)
	_zoom_slider.set_value_no_signal(_zoom_steps.size() - 1 - index)
	_zoom_label.text = "%d m" % roundi(radius)


func _process(_delta: float) -> void:
	if visible and _zoom_label.text != "%d m" % roundi(_settings.tuned_minimap_radius()):
		_refresh_zoom()


func _on_zoom_changed(value: float) -> void:
	var index := _zoom_steps.size() - 1 - roundi(value)
	if index < 0 or index >= _zoom_steps.size():
		return
	_settings.minimap_radius = _zoom_steps[index]
	_settings.save()
	_zoom_label.text = "%d m" % roundi(_zoom_steps[index])


## The SDFGI checkbox: greyed with a hint unless the preset allows it.
func _refresh_sdfgi() -> void:
	var allowed := GraphicsQuality.sdfgi_allowed()
	_sdfgi_box.disabled = not allowed
	_sdfgi_box.set_pressed_no_signal(allowed and GraphicsQuality.sdfgi_wanted())
	_sdfgi_note.text = "Bounced light from the sun and sky. Costly: try it and watch the frame rate." \
			if allowed else "Only on High quality."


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


func _on_square_toggled(on: bool) -> void:
	_settings.minimap_square = on
	_settings.save()


func _on_areas_toggled(on: bool) -> void:
	_settings.attack_areas = on
	_settings.save()


func _on_quality_selected(index: int) -> void:
	_settings.graphics_preset = GraphicsQuality.PRESETS[index]
	_settings.save()
	GraphicsQuality.apply_in(get_tree())
	_refresh_sdfgi()
	_quality_note.text = GraphicsQuality.renderer_note()


func _on_sdfgi_toggled(on: bool) -> void:
	_settings.sdfgi = on
	_settings.save()
	GraphicsQuality.clear_run_sdfgi()
	GraphicsQuality.apply_in(get_tree())
	_quality_note.text = GraphicsQuality.renderer_note()


## Forgets the General tab's choices: the data defaults again (keys have
## their own Reset keys).
func _reset() -> void:
	_settings.ui_scale = null
	_settings.minimap_rotate = null
	_settings.minimap_square = null
	_settings.attack_areas = null
	_settings.minimap_radius = null
	_settings.graphics_preset = null
	_settings.sdfgi = null
	_settings.save()
	GraphicsQuality.clear_run_sdfgi()
	PlayerSettings.apply_ui_scale(get_window(), _settings.tuned_ui_scale())
	GraphicsQuality.apply_in(get_tree())
	_refresh()


static func _data_rotate() -> bool:
	return bool(Tuning.get_value("minimap", "minimap", "rotate"))


static func _data_areas() -> bool:
	return bool(Tuning.get_value("combat", "attack_area", "enabled"))


static func _data_square() -> bool:
	return bool(Tuning.get_value("minimap", "minimap", "square"))


static func _percent(value: float) -> String:
	return "%d%%" % roundi(value * 100.0)


func _label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override(&"font_size", size)
	label.add_theme_color_override(&"font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label
