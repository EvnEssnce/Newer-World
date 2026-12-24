class_name Hud
extends CanvasLayer
## In-game overlay: health, stamina and Ember bars (Ember with a Rebirth marker
## and line), ability bar, Wing slots, current weapon, connection stats, the XP
## bar and the keybinds list (KeybindsPanel). The ability bar, Wing slots, Ember bar and crosshair (Crosshair)
## are built in code.

## The actions of the ability and Wing slots; their keys are shown as bound
## (InputActions), relabelled when the bindings change.
const SLOT_ACTIONS: Array[StringName] = [&"ability_1", &"ability_2", &"ability_3"]
const WING_ACTIONS: Array[StringName] = [&"wing_1", &"wing_2"]
## Wing slots' border, and the Ember bar's fill and Rebirth marker.
const WING_BORDER := Color(1.0, 0.5, 0.15, 0.95)
const EMBER_FILL := Color(1.0, 0.5, 0.12)
const EMBER_MARKER := Color(1.0, 1.0, 1.0, 0.95)
const UNAFFORDABLE_COLOR := Color(0.9, 0.35, 0.3)
const SLOT_SIZE := Vector2(116, 58)
const SLOT_COLOR := Color(0.08, 0.09, 0.12, 0.8)
const SLOT_BORDER := Color(0.85, 0.7, 0.35, 0.9)
const EMPTY_BORDER := Color(0.4, 0.4, 0.45, 0.6)
const COOLDOWN_COLOR := Color(0.0, 0.0, 0.0, 0.6)
## The bottom bar (health/stamina/Ember bars, ability and Wing slots, the
## weapon, Recall, XP, points and status lines): one full-screen Control moved
## left and shrunk by HudLayout.fit_bar so it stays clear of the minimap
## (LootHud.KEEP_CLEAR_GROUP boxes) at any window size and UI scale
## (data/hud.cfg [bottom_bar]). The keybinds list keeps clear of its parts
## (KeybindsPanel.bar_rects).
var _bottom: Control
var _bar_margin := 8.0
var _bar_min_scale := 0.6
## Widest text seen per label (Label -> px) at the current screen size, so the
## bar doesn't twitch as numbers change.
var _text_widths := {}
## Seconds until the bottom bar is fitted again (at once when the window's size changes).
var _fit_in := 0.0
var _bar_screen := Vector2.ZERO
## Its parts' rects on screen as last placed (UI pixels): LootHud's prompt and
## busy bar keep clear of them (Hud is in GROUP).
var bar_rects: Array[Rect2] = []
const GROUP := &"hud"
## Charge pips on a Wing slot (bottom right): size, and the colour of a used one.
const CHARGE_PIP_SIZE := Vector2(9, 9)
const CHARGE_EMPTY := Color(0.3, 0.3, 0.33, 0.9)
## Status chips: bottom edge colour.
const BUFF_BORDER := Color(0.4, 0.85, 0.45)
const DEBUFF_BORDER := Color(0.9, 0.3, 0.3)

@onready var _info: Label = %Info
@onready var _health: ProgressBar = %Health
@onready var _stamina: ProgressBar = %Stamina
@onready var _banner: Label = %Banner

var _weapon_label: Label
var _slot_panels: Array[Panel] = []
## The key labels of the ability slots then the Wing slots, and the
## InputActions.version they show.
var _slot_key_labels: Array[Label] = []
var _keys_version := -1
## The weapon line's two names (set_weapons), kept to relabel its swap key.
var _weapon_names: Array = []
var _slot_names: Array[Label] = []
var _slot_overlays: Array[ColorRect] = []
var _slot_timers: Array[Label] = []
var _status_row: HBoxContainer
# Wings and Ember (built in code)
var _wing_panels: Array[Panel] = []
var _wing_names: Array[Label] = []
var _wing_overlays: Array[ColorRect] = []
var _wing_timers: Array[Label] = []
var _wing_costs: Array[Label] = []
## Per Wing slot: one pip per charge (Second Step's two Ashsteps), lit while
## that use is ready; hidden for abilities without a second charge.
var _wing_pips: Array[HBoxContainer] = []
var _ember_bar: ProgressBar
var _ember_marker: ColorRect
var _ember_label: Label
## Blind statuses (Dazzled): a white haze over the whole screen.
var _blind_overlay: ColorRect
## "742 / 1000" on the health bar.
var _health_label: Label
## Character level and XP: a thin bar along the bottom edge of the screen
## and a label left of the health bar (setup_progression; World/Progression's local copy).
var _progression: ProgressionSystem
## The key list, bottom left (F1 hides it).
var _keybinds: KeybindsPanel
var _settings_panel: SettingsPanel
## The minimap (bottom right) and the full map (M), over one picture of the map
## (setup_minimap; client only).
var _minimap: Minimap
var _map_panel: MapPanel
var _xp_bar: ProgressBar
var _xp_label: Label
## "2 unspent points (K): Spear 1, Wings 1" under the level label, hidden when
## none are left (setup_points; World/Builds' local build).
var _builds: BuildService
var _points_label: Label
const POINTS_COLOR := Color(1.0, 0.85, 0.35)
const XP_FILL := Color(0.55, 0.8, 0.45)
## The XP bar's height along the bottom edge (pixels).
const XP_BAR_HEIGHT := 10.0
## Seconds between two fittings of the bottom bar (_fit_bottom).
const FIT_INTERVAL := 0.05
## Magazine readout left of the ability bar (Throwing Knives): pips, a count
## and a reload bar.
var _ammo_box: VBoxContainer
## The Recall line right of the Wing slots (setup_recall).
var _recall: RecallSystem
var _recall_label: Label
var _ammo_pips: HBoxContainer
var _ammo_label: Label
var _ammo_bar: ProgressBar
const AMMO_FULL := Color(1.0, 0.6, 0.3)
const AMMO_EMPTY := Color(0.3, 0.3, 0.33, 0.8)


func _ready() -> void:
	_bar_margin = float(Tuning.get_value("hud", "bottom_bar", "margin"))
	_bar_min_scale = float(Tuning.get_value("hud", "bottom_bar", "min_scale"))
	add_to_group(GROUP)
	_bottom = Control.new()
	_bottom.name = "BottomBar"
	_bottom.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bottom)
	_health.reparent(_bottom, false)
	_stamina.reparent(_bottom, false)
	_build_ability_bar()
	_keybinds = KeybindsPanel.new()
	add_child(_keybinds)
	_build_wing_bar()
	_build_ember_bar()
	_build_status_row()
	_build_health_label()
	_blind_overlay = ColorRect.new()
	_blind_overlay.color = Color(1.0, 0.97, 0.9, 0.0)
	_blind_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_blind_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_blind_overlay)
	move_child(_blind_overlay, 0)
	add_child(Crosshair.new())
	move_child(get_child(-1), 1)  # above the blind haze, under the bars and panels
	_info.add_to_group(KeybindsPanel.KEEP_CLEAR_GROUP)
	_build_settings_panel()


func set_info(text: String) -> void:
	_info.text = text


## max_value is the real maximum (gear's max health included).
func set_health(value: float, max_value: float) -> void:
	_health.max_value = max_value
	_health.value = value
	var text := "%d / %d" % [ceili(maxf(value, 0.0)), roundi(max_value)]
	if _health_label.text != text:
		_health_label.text = text


## The quest tracker (right side) and the quest log (J)
## for this client's quests (World calls it). `open_log`: open the log at once
## (--quest-log-panel, for screenshots).
func setup_quests(quests: QuestSystem, open_log: bool) -> void:
	var tracker := QuestTracker.new()
	tracker.setup(quests)
	add_child(tracker)
	var layer := CanvasLayer.new()
	layer.name = "QuestLog"
	layer.layer = 2  # with the other panels, above the HUD and the loot feed
	add_child(layer)
	var panel := QuestLogPanel.new()
	panel.setup(quests)
	layer.add_child(panel)
	if open_log:
		panel.toggle()


## The journal panel (H) and the "Discovered" banner; `open_journal` opens the
## panel at once (--journal-panel, for screenshots).
func setup_journal(journal: JournalSystem, open_journal: bool) -> void:
	var banner := DiscoveryBanner.new()
	banner.name = "DiscoveryBanner"
	banner.setup(journal)
	add_child(banner)
	var layer := CanvasLayer.new()
	layer.name = "Journal"
	layer.layer = 2  # with the other panels
	add_child(layer)
	var panel := JournalPanel.new()
	panel.setup(journal)
	layer.add_child(panel)
	if open_journal:
		panel.toggle()


## The minimap and the full map (M) for `world`'s map (World calls it).
## `open_map`: open the full map at once (--map-panel, for screenshots).
func setup_minimap(world: World, open_map: bool) -> void:
	if world.map == null:
		return
	var image := MapImage.new()
	image.name = "MapImage"
	add_child(image)
	image.setup(world.map)
	var source := MapSource.new()
	source.setup(world)
	_minimap = Minimap.new()
	_minimap.setup(source, image)
	add_child(_minimap)
	var banner := RegionBanner.new()
	banner.name = "RegionBanner"
	banner.setup(source)
	add_child(banner)
	if world.recall:
		var hint := TownHint.new()
		hint.name = "TownHint"
		hint.setup(source, world.recall)
		add_child(hint)
	_map_panel = MapPanel.new()
	_map_panel.setup(source, image, _minimap)
	add_child(_map_panel)
	if open_map:
		_map_panel.set_open(true)


## The XP bar (client), filled from World/Progression's local copy each frame.
func setup_progression(progression: ProgressionSystem) -> void:
	_progression = progression
	_xp_bar = ProgressBar.new()
	_xp_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_xp_bar.offset_top = -XP_BAR_HEIGHT
	_xp_bar.offset_bottom = 0.0
	_xp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_xp_bar.show_percentage = false
	_xp_bar.max_value = 1.0
	var background := StyleBoxFlat.new()
	background.bg_color = Color(0.0, 0.0, 0.0, 0.5)
	_xp_bar.add_theme_stylebox_override("background", background)
	var fill := StyleBoxFlat.new()
	fill.bg_color = XP_FILL
	_xp_bar.add_theme_stylebox_override("fill", fill)
	add_child(_xp_bar)
	_xp_bar.add_to_group(KeybindsPanel.KEEP_CLEAR_GROUP)
	_xp_label = Label.new()
	_xp_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_xp_label.offset_left = -520.0
	_xp_label.offset_right = -160.0
	_xp_label.offset_top = -88.0
	_xp_label.offset_bottom = -68.0
	_xp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_xp_label.add_theme_font_size_override("font_size", 14)
	_xp_label.add_theme_color_override("font_color", XP_FILL.lightened(0.3))
	_xp_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_xp_label.add_theme_constant_override("outline_size", 4)
	_xp_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_bottom.add_child(_xp_label)


## The unspent tree points line under the level label (client).
func setup_points(builds: BuildService) -> void:
	_builds = builds
	_points_label = Label.new()
	_points_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_points_label.offset_left = -620.0
	_points_label.offset_right = -160.0
	_points_label.offset_top = -66.0
	_points_label.offset_bottom = -48.0
	_points_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_points_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_points_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_points_label.add_theme_font_size_override("font_size", 13)
	_points_label.add_theme_color_override("font_color", POINTS_COLOR)
	_points_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_points_label.add_theme_constant_override("outline_size", 4)
	_points_label.visible = false
	_bottom.add_child(_points_label)
	builds.build_changed.connect(_update_points)


func _update_points() -> void:
	var build := _builds.local_build
	var text := points_text(build.unspent_points(), _tree_names(build)) if build else ""
	_points_label.text = text
	_points_label.visible = not text.is_empty()


## Weapon id -> display name for the build's equipped weapons, plus "Wings".
static func _tree_names(build: CharacterBuild) -> Dictionary:
	var names := {CharacterBuild.WINGS_KEY: "Wings"}
	for weapon_id in build.weapons:
		var weapon := PlayerParams.current().weapon(weapon_id)
		names[weapon_id] = weapon.display_name if weapon else weapon_id
	return names


## "3 unspent points (K): Spear 2, Wings 1", "" for none. `unspent`: tree key ->
## points (CharacterBuild.unspent_points), `names`: tree key -> shown name.
static func points_text(unspent: Dictionary, names: Dictionary) -> String:
	var total := 0
	var parts := PackedStringArray()
	for key: String in unspent:
		total += int(unspent[key])
		parts.append("%s %d" % [names.get(key, key), int(unspent[key])])
	if total <= 0:
		return ""
	return "%d unspent point%s (%s): %s" % [total, "" if total == 1 else "s",
			InputActions.key_label(&"toggle_mastery"), ", ".join(parts)]


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_echo() and event.is_action_pressed(&"toggle_keybinds"):
		_keybinds.visible = not _keybinds.visible
	elif not event.is_echo() and event.is_action_pressed(&"toggle_map") and _map_panel:
		_map_panel.toggle()
	elif not event.is_echo() and event.is_action_pressed(&"toggle_settings") and _settings_panel:
		_settings_panel.toggle()


## The Settings panel (O) on its own layer with the other panels, above the
## HUD; --settings-panel opens it at start, for screenshots (=keys: its Keys tab).
func _build_settings_panel() -> void:
	var settings_layer := CanvasLayer.new()
	settings_layer.layer = 2
	add_child(settings_layer)
	_settings_panel = SettingsPanel.new()
	settings_layer.add_child(_settings_panel)
	if LaunchArgs.has_flag("settings-panel") or not LaunchArgs.get_value("settings-panel").is_empty():
		_settings_panel.toggle.call_deferred()


func _process(delta: float) -> void:
	_fit_in -= delta
	if _fit_in <= 0.0 or _bottom.get_parent_area_size() != _bar_screen:
		_fit_in = FIT_INTERVAL
		_fit_bottom()
	if _keys_version != InputActions.version:
		_relabel_keys()
	if _recall_label:
		_update_recall()
	if _progression == null or _progression.local == null:
		return
	var levels := _progression.local
	var needed := levels.xp_needed()
	_xp_bar.value = 1.0 if needed <= 0 else float(levels.xp()) / needed
	var text := xp_text(levels.level(), levels.xp(), needed)
	if _xp_label.text != text:
		_xp_label.text = text


## Moves and shrinks the bottom bar to keep it clear of the minimap (HudLayout.fit_bar).
func _fit_bottom() -> void:
	var screen := _bottom.get_parent_area_size()
	if screen != _bar_screen:
		_bar_screen = screen
		_text_widths.clear()
	var items: Array[Rect2] = []
	for child in _bottom.get_children():
		var part := child as Control
		if part == null or not part.visible:
			continue
		if part == _status_row:
			for chip in _status_row.get_children():
				if (chip as Control).visible:
					items.append(Rect2(part.position + chip.position, chip.size))
			continue
		var rect := Rect2(part.position, part.size)
		var label := part as Label
		if label:
			if label.text.is_empty():
				continue
			var text := label.get_minimum_size()
			text.x = maxf(text.x, _text_widths.get(label, 0.0))
			_text_widths[label] = text.x
			rect = HudLayout.content_rect(rect, text, label.horizontal_alignment,
					label.vertical_alignment)
		items.append(rect)
	var keep_clear: Array[Rect2] = []
	for node in get_tree().get_nodes_in_group(LootHud.KEEP_CLEAR_GROUP):
		var box := node as Control
		if box and box.is_visible_in_tree():
			keep_clear.append(box.get_global_rect())
	var fit := HudLayout.fit_bar(items, keep_clear, screen, _bar_margin, _bar_min_scale)
	var scale: float = fit["scale"]
	_bottom.pivot_offset = Vector2(screen.x * 0.5, screen.y)
	_bottom.scale = Vector2(scale, scale)
	_bottom.offset_left = fit["offset"]
	_bottom.offset_right = fit["offset"]
	var shown: Array[Rect2] = []
	for item in items:
		var rect := HudLayout.scaled(item, screen, scale)
		rect.position.x += fit["offset"]
		shown.append(rect)
	_keybinds.bar_rects = shown
	bar_rects = shown


## The slots' keys and the weapon line as bound (after a rebinding in O).
func _relabel_keys() -> void:
	_keys_version = InputActions.version
	var labels := key_labels(SLOT_ACTIONS + WING_ACTIONS)
	for i in mini(labels.size(), _slot_key_labels.size()):
		_slot_key_labels[i].text = labels[i]
	if not _weapon_names.is_empty():
		set_weapons(_weapon_names[0], _weapon_names[1], _weapon_names[2])


## Each action's first key as bound ("Q", "E", "R").
static func key_labels(actions: Array) -> Array:
	return actions.map(func(action: StringName) -> String: return InputActions.key_label(action))


## "Level 3   120 / 1039 XP", or "Level 20 (max)" at the cap.
static func xp_text(level: int, xp: int, needed: int) -> String:
	if needed <= 0:
		return "Level %d (max)" % level
	return "Level %d   %d / %d XP" % [level, xp, needed]


func _build_health_label() -> void:
	_health_label = Label.new()
	_health_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_health_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_health_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_health_label.add_theme_font_size_override(&"font_size", 12)
	_health_label.add_theme_constant_override(&"outline_size", 3)
	_health_label.add_theme_color_override(&"font_outline_color", Color.BLACK)
	_health_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_health.add_child(_health_label)


## Big centered message (e.g. the respawn countdown); empty hides it.
func set_banner(text: String) -> void:
	_banner.text = text
	_banner.visible = not text.is_empty()


func set_stamina(value: float, max_value: float) -> void:
	_stamina.max_value = max_value
	_stamina.value = value


## The weapon that's out, the other one (X swaps to it; "" if none), and
## whether a swap is in progress.
func set_weapons(current: String, other: String, swapping: bool) -> void:
	_weapon_names = [current, other, swapping]
	if swapping:
		_weapon_label.text = "Drawing %s..." % current
	elif other.is_empty():
		_weapon_label.text = current
	else:
		_weapon_label.text = "%s      [%s] %s" % [current, InputActions.key_label(&"swap_weapon"), other]


## One ability slot: name ("" = empty), cooldown left as a fraction (0 = ready)
## and in seconds.
func set_ability(slot: int, ability_name: String, cooldown_fraction: float,
		seconds_left: float) -> void:
	_slot_names[slot].text = ability_name if not ability_name.is_empty() else "(empty)"
	_slot_names[slot].modulate.a = 1.0 if not ability_name.is_empty() else 0.45
	var style := _slot_panels[slot].get_theme_stylebox("panel") as StyleBoxFlat
	style.border_color = SLOT_BORDER if not ability_name.is_empty() and cooldown_fraction <= 0.0 else EMPTY_BORDER
	var overlay := _slot_overlays[slot]
	overlay.visible = cooldown_fraction > 0.0
	overlay.anchor_top = 1.0 - clampf(cooldown_fraction, 0.0, 1.0)
	_slot_timers[slot].visible = cooldown_fraction > 0.0
	_slot_timers[slot].text = "%.1f" % seconds_left if seconds_left < 10.0 else str(ceili(seconds_left))


## One Wing slot (0 = Z, 1 = C): name ("" = empty), cooldown left as a fraction
## and in seconds, Ember cost, and whether there's enough Ember for it.
## charges > 0 (an ability with a second charge): that many pips, the first
## charges_ready of them lit; a spare charge makes it usable while its cooldown runs.
func set_wing(slot: int, ability_name: String, cooldown_fraction: float, seconds_left: float,
		cost: float, affordable: bool, charges := 0, charges_ready := 0) -> void:
	_wing_names[slot].text = ability_name if not ability_name.is_empty() else "(empty)"
	_wing_names[slot].modulate.a = 1.0 if not ability_name.is_empty() else 0.45
	var usable := cooldown_fraction <= 0.0 or charges_ready > 0
	var ready := not ability_name.is_empty() and usable and affordable
	_set_charge_pips(_wing_pips[slot], charges, charges_ready)
	var style := _wing_panels[slot].get_theme_stylebox("panel") as StyleBoxFlat
	style.border_color = WING_BORDER if ready else EMPTY_BORDER
	_wing_overlays[slot].visible = cooldown_fraction > 0.0
	_wing_overlays[slot].anchor_top = 1.0 - clampf(cooldown_fraction, 0.0, 1.0)
	_wing_timers[slot].visible = cooldown_fraction > 0.0
	_wing_timers[slot].text = "%.1f" % seconds_left if seconds_left < 10.0 else str(ceili(seconds_left))
	_wing_costs[slot].visible = not ability_name.is_empty()
	_wing_costs[slot].text = "%d" % roundi(cost)
	_wing_costs[slot].add_theme_color_override("font_color",
			EMBER_FILL if affordable else UNAFFORDABLE_COLOR)


## Shows `count` charge pips (0 hides the row), the first `lit` of them lit.
func _set_charge_pips(row: HBoxContainer, count: int, lit: int) -> void:
	row.visible = count > 0
	while row.get_child_count() < count:
		var pip := ColorRect.new()
		pip.custom_minimum_size = CHARGE_PIP_SIZE
		pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(pip)
	for i in row.get_child_count():
		var pip := row.get_child(i) as ColorRect
		pip.visible = i < count
		pip.color = EMBER_FILL if i < lit else CHARGE_EMPTY


## The Ember bar: value out of cap, with a marker at the Rebirth threshold, and
## the Rebirth line (e.g. "Rebirth ready", "Rebirth in 4:32"). rebirth_ready
## brightens the marker.
func set_ember(value: float, cap: float, threshold: float, rebirth_text: String,
		rebirth_ready: bool) -> void:
	_ember_bar.max_value = maxf(cap, 1.0)
	_ember_bar.value = value
	_ember_marker.anchor_left = clampf(threshold / maxf(cap, 1.0), 0.0, 1.0)
	_ember_marker.anchor_right = _ember_marker.anchor_left
	_ember_marker.color = EMBER_MARKER if rebirth_ready else Color(EMBER_MARKER, 0.4)
	_ember_label.text = "Ember %d   %s" % [floori(value), rebirth_text]


## How blind the local player is (0..1, StatusEffects.blind_amount): the haze's
## opacity. Drawn under the HUD's own widgets, so bars stay readable.
func set_blind(amount: float) -> void:
	_blind_overlay.color.a = clampf(amount, 0.0, 1.0)
	_blind_overlay.visible = amount > 0.0


## The local player's statuses, one chip each: [name, stacks, seconds left,
## is_debuff] per entry. Buffs have a green edge, debuffs red.
func set_statuses(entries: Array) -> void:
	while _status_row.get_child_count() < entries.size():
		_status_row.add_child(_build_status_chip())
	for i in _status_row.get_child_count():
		var chip := _status_row.get_child(i) as PanelContainer
		chip.visible = i < entries.size()
		if not chip.visible:
			continue
		var entry: Array = entries[i]
		var text: String = entry[0]
		if entry[1] > 1:
			text += " x%d" % entry[1]
		text += "  " + Meals.time_text(entry[2])
		(chip.get_child(0) as Label).text = text
		var style := chip.get_theme_stylebox("panel") as StyleBoxFlat
		style.border_color = DEBUFF_BORDER if entry[3] else BUFF_BORDER


func _build_status_row() -> void:
	_status_row = HBoxContainer.new()
	_status_row.add_theme_constant_override("separation", 6)
	_status_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_status_row.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_status_row.offset_left = -400.0
	_status_row.offset_right = 400.0
	_status_row.offset_top = _weapon_label.offset_top - 30.0
	_status_row.offset_bottom = _weapon_label.offset_top - 4.0
	_status_row.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_status_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bottom.add_child(_status_row)


func _build_status_chip() -> PanelContainer:
	var chip := PanelContainer.new()
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = SLOT_COLOR
	style.set_border_width_all(0)
	style.border_width_bottom = 3
	style.set_corner_radius_all(3)
	style.content_margin_left = 8.0
	style.content_margin_right = 8.0
	style.content_margin_top = 2.0
	style.content_margin_bottom = 2.0
	chip.add_theme_stylebox_override("panel", style)
	var label := Label.new()
	label.add_theme_font_size_override("font_size", 13)
	chip.add_child(label)
	return chip


## Three slots centered above the health bar, with the weapon line above them.
func _build_ability_bar() -> void:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 8)
	bar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	var width := SLOT_SIZE.x * 3 + 16
	bar.offset_left = -width / 2.0
	bar.offset_right = width / 2.0
	bar.offset_top = -96.0 - SLOT_SIZE.y
	bar.offset_bottom = -96.0
	bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_bottom.add_child(bar)
	for slot in SLOT_ACTIONS.size():
		bar.add_child(_build_slot(slot))

	_weapon_label = Label.new()
	_weapon_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_weapon_label.offset_left = -300.0
	_weapon_label.offset_right = 300.0
	_weapon_label.offset_top = bar.offset_top - 28.0
	_weapon_label.offset_bottom = bar.offset_top - 4.0
	_weapon_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_weapon_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_weapon_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_weapon_label.add_theme_constant_override("outline_size", 4)
	_bottom.add_child(_weapon_label)
	_build_ammo(bar)


## The Recall line, over the Wing slots (from the Z slot's left edge, on the
## weapon line's row, clear of the minimap at 1280 x 720): "[B] Recall 3:12" while the cooldown runs
## (RecallSystem.cooldown_seconds_left, as the server last said), hidden
## while Recall is ready (RecallRules.hud_text gives "").
func setup_recall(recall: RecallSystem) -> void:
	_recall = recall
	_recall_label = Label.new()
	_recall_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	var left := (SLOT_SIZE.x * 3 + 16) / 2.0 + 28.0
	_recall_label.offset_left = left + 2.0
	_recall_label.offset_right = left + 200.0
	_recall_label.offset_top = -96.0 - SLOT_SIZE.y - 28.0
	_recall_label.offset_bottom = -96.0 - SLOT_SIZE.y - 4.0
	_recall_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_recall_label.add_theme_font_size_override("font_size", 14)
	_recall_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_recall_label.add_theme_constant_override("outline_size", 3)
	_recall_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_recall_label.visible = false
	_bottom.add_child(_recall_label)
	_update_recall()


func _update_recall() -> void:
	var seconds := _recall.cooldown_seconds_left()
	var text := RecallRules.hud_text(InputActions.key_label(&"recall"), seconds)
	if _recall_label.text != text:
		_recall_label.text = text
		_recall_label.visible = not text.is_empty()
		_recall_label.modulate = Color(1.0, 0.85, 0.55)


## The magazine readout, right-aligned just left of the ability bar.
func _build_ammo(bar: Control) -> void:
	_ammo_box = VBoxContainer.new()
	_ammo_box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_ammo_box.offset_left = bar.offset_left - 170.0
	_ammo_box.offset_right = bar.offset_left - 12.0
	_ammo_box.offset_top = bar.offset_top + 4.0
	_ammo_box.offset_bottom = bar.offset_bottom
	_ammo_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_ammo_box.add_theme_constant_override("separation", 4)
	_ammo_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ammo_box.visible = false
	_bottom.add_child(_ammo_box)
	_ammo_label = Label.new()
	_ammo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_ammo_label.add_theme_font_size_override("font_size", 13)
	_ammo_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_ammo_label.add_theme_constant_override("outline_size", 3)
	_ammo_box.add_child(_ammo_label)
	_ammo_pips = HBoxContainer.new()
	_ammo_pips.alignment = BoxContainer.ALIGNMENT_END
	_ammo_pips.add_theme_constant_override("separation", 4)
	_ammo_box.add_child(_ammo_pips)
	_ammo_bar = ProgressBar.new()
	_ammo_bar.custom_minimum_size = Vector2(0, 5)
	_ammo_bar.show_percentage = false
	_ammo_bar.max_value = 1.0
	var fill := StyleBoxFlat.new()
	fill.bg_color = AMMO_FULL
	_ammo_bar.add_theme_stylebox_override("fill", fill)
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.0, 0.0, 0.0, 0.5)
	_ammo_bar.add_theme_stylebox_override("background", back)
	_ammo_box.add_child(_ammo_bar)


## The magazine of the weapon that's out: shots left of capacity (capacity 0
## hides it: no magazine), and while it reloads or refills, how far along
## (0..1; below 0 = not counting). reloading: empty, so the count reads
## "Reloading".
func set_ammo(left: int, capacity: int, progress: float, reloading: bool) -> void:
	_ammo_box.visible = capacity > 0
	if capacity <= 0:
		return
	while _ammo_pips.get_child_count() < capacity:
		var pip := ColorRect.new()
		pip.custom_minimum_size = Vector2(7, 16)
		pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_ammo_pips.add_child(pip)
	for i in _ammo_pips.get_child_count():
		var pip := _ammo_pips.get_child(i) as ColorRect
		pip.visible = i < capacity
		pip.color = AMMO_FULL if i < left else AMMO_EMPTY
	_ammo_label.text = "Reloading" if reloading else "%d / %d" % [left, capacity]
	_ammo_bar.modulate.a = 1.0 if progress >= 0.0 else 0.0
	_ammo_bar.value = clampf(progress, 0.0, 1.0)


func _build_slot(slot: int) -> Panel:
	var parts := _make_slot(SLOT_BORDER)
	_slot_panels.append(parts[0])
	_slot_names.append(parts[1])
	_slot_overlays.append(parts[2])
	_slot_timers.append(parts[3])
	return parts[0]


## Two Wing slots (Z, C) to the right of the ability bar, each with its Ember
## cost in the top-right corner.
func _build_wing_bar() -> void:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 8)
	bar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	var left := (SLOT_SIZE.x * 3 + 16) / 2.0 + 28.0
	bar.offset_left = left
	bar.offset_right = left + SLOT_SIZE.x * 2 + 8
	bar.offset_top = -96.0 - SLOT_SIZE.y
	bar.offset_bottom = -96.0
	_bottom.add_child(bar)
	for slot in WING_ACTIONS.size():
		var parts := _make_slot(WING_BORDER)
		var panel: Panel = parts[0]
		var cost := Label.new()
		cost.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		cost.offset_left = -40.0
		cost.offset_right = -6.0
		cost.offset_top = 1.0
		cost.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		cost.add_theme_font_size_override("font_size", 13)
		cost.add_theme_color_override("font_outline_color", Color.BLACK)
		cost.add_theme_constant_override("outline_size", 3)
		panel.add_child(cost)
		var pips := HBoxContainer.new()
		pips.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
		pips.offset_left = -40.0
		pips.offset_right = -6.0
		pips.offset_top = -6.0 - CHARGE_PIP_SIZE.y
		pips.offset_bottom = -6.0
		pips.alignment = BoxContainer.ALIGNMENT_END
		pips.add_theme_constant_override("separation", 3)
		pips.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pips.visible = false
		panel.add_child(pips)
		bar.add_child(panel)
		_wing_pips.append(pips)
		_wing_panels.append(panel)
		_wing_names.append(parts[1])
		_wing_overlays.append(parts[2])
		_wing_timers.append(parts[3])
		_wing_costs.append(cost)


## The Ember bar under the stamina bar, with a marker at the Rebirth threshold
## and a label (Ember, Rebirth state) to its right.
func _build_ember_bar() -> void:
	_ember_bar = ProgressBar.new()
	_ember_bar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_ember_bar.offset_left = -150.0
	_ember_bar.offset_right = 150.0
	_ember_bar.offset_top = -47.0
	_ember_bar.offset_bottom = -39.0
	_ember_bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_ember_bar.show_percentage = false
	var background := StyleBoxFlat.new()
	background.bg_color = Color(0.0, 0.0, 0.0, 0.5)
	background.set_corner_radius_all(3)
	_ember_bar.add_theme_stylebox_override("background", background)
	var fill := StyleBoxFlat.new()
	fill.bg_color = EMBER_FILL
	fill.set_corner_radius_all(3)
	_ember_bar.add_theme_stylebox_override("fill", fill)
	_bottom.add_child(_ember_bar)
	_ember_marker = ColorRect.new()
	_ember_marker.color = EMBER_MARKER
	_ember_marker.anchor_top = 0.0
	_ember_marker.anchor_bottom = 1.0
	_ember_marker.offset_left = -1.0
	_ember_marker.offset_right = 1.0
	_ember_marker.offset_top = -3.0
	_ember_marker.offset_bottom = 3.0
	_ember_marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ember_bar.add_child(_ember_marker)
	_ember_label = Label.new()
	_ember_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_ember_label.offset_left = 158.0
	_ember_label.offset_right = 520.0
	_ember_label.offset_top = -52.0
	_ember_label.offset_bottom = -34.0
	_ember_label.add_theme_font_size_override("font_size", 13)
	_ember_label.add_theme_color_override("font_color", Color(1.0, 0.75, 0.45))
	_ember_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_ember_label.add_theme_constant_override("outline_size", 4)
	_ember_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_bottom.add_child(_ember_label)


## One slot panel: [panel, name label, cooldown overlay, timer label].
func _make_slot(key_color: Color) -> Array:
	var panel := Panel.new()
	panel.custom_minimum_size = SLOT_SIZE
	var style := StyleBoxFlat.new()
	style.bg_color = SLOT_COLOR
	style.border_color = EMPTY_BORDER
	style.set_border_width_all(2)
	style.set_corner_radius_all(4)
	panel.add_theme_stylebox_override("panel", style)

	var ability_name := Label.new()
	ability_name.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ability_name.offset_top = 14.0
	ability_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ability_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ability_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ability_name.add_theme_font_size_override("font_size", 13)
	panel.add_child(ability_name)

	var overlay := ColorRect.new()
	overlay.color = COOLDOWN_COLOR
	overlay.anchor_right = 1.0
	overlay.anchor_bottom = 1.0
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.visible = false
	panel.add_child(overlay)

	var timer := Label.new()
	timer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	timer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	timer.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	timer.add_theme_font_size_override("font_size", 22)
	timer.add_theme_color_override("font_outline_color", Color.BLACK)
	timer.add_theme_constant_override("outline_size", 5)
	timer.visible = false
	panel.add_child(timer)

	var key := Label.new()
	_slot_key_labels.append(key)  # text from _relabel_keys
	key.position = Vector2(6, 1)
	key.add_theme_color_override("font_color", key_color)
	key.add_theme_font_size_override("font_size", 13)
	panel.add_child(key)
	return [panel, ability_name, overlay, timer]
