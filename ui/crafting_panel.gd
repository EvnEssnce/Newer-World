class_name CraftingPanel
extends Control
## The crafting panel (client only, built in code): F at a station opens it on
## that station's recipes (CraftingSystem.open_panel), grouped by tradeskill.
## Each recipe shows its output, its inputs as have/need (red when short), the
## level it needs (the row is dimmed and the line red when yours is too low), a
## quantity picker (1, 5, Max) and a Craft button. The numbers come from the
## bag and tradeskills the server last sent; the server checks again.
## Gear recipes add a line with what a craft can roll at your current level:
## the gear score range and each rarity's chance, in its color. The list
## scrolls when it's taller than the screen allows.
## A modal_ui panel like I, K and P: opening it closes them (and they close it),
## Esc, F or its X closes it, and CraftingSystem closes it when you walk out of
## range. Closing it cancels a craft under way (CraftingSystem._panel_closed).
## While one runs, a box under the title shows it (show_progress): the recipe,
## a bar filling over the whole batch, "3 / 5" and the time left; the Craft
## buttons wait for it.
## Tabs (tab_of): Refining (every refining tradeskill), then one per crafting
## tradeskill (Weaponforging, Armorcraft), and Pinned when any recipe is pinned
## (each row's Pin button; CraftingSystem.pins, also listed on the HUD). The tab
## you last chose stays chosen. A gear craft's results come up one at a time in
## a CraftResultDialog over the panel: OK keeps it, Discard (twice) throws it away.
## Gear rows have two pickers, a perk seal and a stat cinder (data/augments.cfg):
## every one that fits, with have/need; the craft then costs them and is sure to
## have that perk or bonus stat (AugmentDefs.augmented). A station that tempers
## adds a Temper tab: the bag's gear, what the next tempering gives and costs
## (TemperRules.plan), and a Temper button.
## Beside it, a ForgeResources side window lists every resource in the bag
## with its count (raw, then refined), refreshed with the panel.
## **One width for every tab** (panel_width): set from the viewport, never from
## what a tab lists, so switching tabs never resizes it; rows wrap inside it
## (inputs and gear odds flow onto more lines, texts wrap) and anything still
## too wide is clipped by the list, never widening the panel.

## The panel's width (px, UI units): the viewport's width less the materials
## window, the gap and SCREEN_MARGIN each side, within these.
const MAX_PANEL_WIDTH := 960.0
const MIN_PANEL_WIDTH := 480.0
const SCREEN_MARGIN := 20.0
## Between the panel and the materials window (px).
const PAIR_GAP := 8.0
## The panel's inner margin (px, each side).
const PANEL_PADDING := 14.0
## Most of the viewport's height the recipe list takes before it scrolls.
const LIST_HEIGHT_FRACTION := 0.68
const QUANTITY_CHOICES: PackedStringArray = ["1", "5", "Max"]
const HINT_COLOR := Color(0.75, 0.75, 0.8)
const DETAIL_COLOR := Color(0.7, 0.72, 0.78)
const SECTION_COLOR := Color(0.95, 0.65, 0.35)
const HAVE_COLOR := Color(0.75, 0.92, 0.7)
const SHORT_COLOR := Color(1.0, 0.45, 0.4)
const OUTPUT_COLOR := Color.WHITE
const LOCKED_ALPHA := 0.55
const PROGRESS_FILL := Color(0.95, 0.6, 0.3)

var _system: CraftingSystem
var _panel: PanelContainer
var _hint: Label
var _title: Label
## The current craft's box: its name, bar and "3 / 5   1.4 s left".
var _progress_box: PanelContainer
var _progress_name: Label
var _progress_bar: ProgressBar
var _progress_status: Label
var _list: VBoxContainer
var _scroll: ScrollContainer
## Recipe id -> {recipe, root, name, inputs (HFlowContainer), odds (gear: HFlowContainer of the gear\n## score label, then one label per rarity in rarity order; else null), status, quantity, craft, mode}.
var _rows: Dictionary[String, Dictionary] = {}
## The tab buttons, the tab shown, and the open station's recipes.
var _tabs: HFlowContainer
var _tab := ""
var _recipes: Array[RecipeDefs.Recipe] = []
var _station: RecipeDefs.StationDef
## The Temper tab's rows: bag uid -> {root, text, inputs, status, button}...
var _temper_rows: Dictionary[int, Dictionary] = {}
## ...and what they were built from (uids and gear scores), rebuilt when it changes.
var _temper_key: Array = []
## The seal and cinder last chosen per recipe id: [perk id, affix id].
var _chosen: Dictionary[String, Array] = {}
## Gear just crafted (one card at a time, over the panel).
var _result: CraftResultDialog
## The side window: the bag's resources and counts.
var _materials: ForgeResources

const TAB_PINNED := "pinned"
const TAB_REFINING := "refining"
const TAB_TEMPER := "temper"
const AUGMENT_COLOR := Color(1.0, 0.78, 0.4)
const PIN_COLOR := Color(1.0, 0.85, 0.35)


func setup(system: CraftingSystem) -> void:
	_system = system


## The tab a recipe is listed under: TAB_REFINING for a refining tradeskill,
## else its own tradeskill id (one tab per crafting skill).
static func tab_of(recipe: RecipeDefs.Recipe, skills: TradeskillDefs) -> String:
	var skill: TradeskillDefs.SkillDef = skills.skills.get(recipe.tradeskill)
	return TAB_REFINING if skill and skill.category == TAB_REFINING else recipe.tradeskill


## The tabs for these recipes, in order: TAB_PINNED (when `pinned`), TAB_REFINING,
## then each crafting skill in the Tradeskills panel's order (any unknown last).
static func tabs_for(recipes: Array[RecipeDefs.Recipe], skills: TradeskillDefs, pinned: bool) -> PackedStringArray:
	var present := {}
	for recipe in recipes:
		present[tab_of(recipe, skills)] = true
	var tabs := PackedStringArray()
	if pinned:
		tabs.append(TAB_PINNED)
	if present.has(TAB_REFINING):
		tabs.append(TAB_REFINING)
	for id in skills.order:
		if present.has(id) and id != TAB_REFINING:
			tabs.append(id)
	for tab: String in present:
		if not tab in tabs:
			tabs.append(tab)
	return tabs


## The panel's width for a viewport `viewport_width` px wide (UI units), the
## same on every tab: room beside the materials window, whole pixels, within
## MIN_PANEL_WIDTH..MAX_PANEL_WIDTH.
static func panel_width(viewport_width: float) -> float:
	var room := viewport_width - ForgeResources.WIDTH - PAIR_GAP - 2.0 * SCREEN_MARGIN
	return floorf(clampf(room, MIN_PANEL_WIDTH, MAX_PANEL_WIDTH))


static func tab_title(tab: String, skills: TradeskillDefs) -> String:
	match tab:
		TAB_PINNED:
			return "Pinned"
		TAB_REFINING:
			return "Refining"
		TAB_TEMPER:
			return "Temper"
	return skills.display_name(tab)


func _ready() -> void:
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
	_panel = panel
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.07, 0.07, 0.95)
	style.border_color = Color(0.95, 0.6, 0.3, 0.8)
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(PANEL_PADDING)
	panel.add_theme_stylebox_override(&"panel", style)
	# The panel with the materials window on its right, centred together.
	var pair := HBoxContainer.new()
	pair.add_theme_constant_override(&"separation", int(PAIR_GAP))
	pair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(pair)
	pair.add_child(panel)
	_materials = ForgeResources.new()
	pair.add_child(_materials)
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 6)
	panel.add_child(column)
	var header := HBoxContainer.new()
	column.add_child(header)
	_title = _label("", 20, Color.WHITE)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.clip_text = true
	header.add_child(_title)
	var close_button := Button.new()
	close_button.text = "X"
	close_button.tooltip_text = "Close (cancels a craft under way)"
	close_button.focus_mode = Control.FOCUS_NONE
	close_button.custom_minimum_size = Vector2(32, 30)
	close_button.pressed.connect(close)
	header.add_child(close_button)
	column.add_child(_build_progress_box())
	_tabs = HFlowContainer.new()  # more tabs than fit go on a second line
	_tabs.add_theme_constant_override(&"h_separation", 4)
	_tabs.add_theme_constant_override(&"v_separation", 4)
	column.add_child(_tabs)
	_scroll = ScrollContainer.new()
	# Never: a row too wide for the panel is clipped instead of widening it.
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	column.add_child(_scroll)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override(&"separation", 6)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_list)
	# Wrapped lines change the rows' height once laid out at the panel's width.
	_list.minimum_size_changed.connect(func() -> void:
		if visible:
			_fit_list.call_deferred())
	_hint = _label(_hint_text(), 12, HINT_COLOR)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_hint)
	_fit_width()
	resized.connect(_fit_width)
	_result = CraftResultDialog.new()
	_result.setup(_system.loot if _system else null)
	add_child(_result)  # last: drawn over the panel


## Client: gear just crafted (Item dicts), shown one card at a time.
func show_results(items: Array) -> void:
	_result.add_items(items)


func _build_progress_box() -> Control:
	_progress_box = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.2, 0.13, 0.08, 0.95)
	style.border_color = Color(0.95, 0.6, 0.3, 0.6)
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(8)
	_progress_box.add_theme_stylebox_override(&"panel", style)
	var box := VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 4)
	_progress_box.add_child(box)
	var line := HBoxContainer.new()
	box.add_child(line)
	var crafting := _label("Crafting", 13, SECTION_COLOR)
	crafting.custom_minimum_size.x = 80
	line.add_child(crafting)
	_progress_name = _label("", 15, OUTPUT_COLOR)
	_progress_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_progress_name.clip_text = true
	line.add_child(_progress_name)
	_progress_status = _label("", 14, Color.WHITE)
	line.add_child(_progress_status)
	_progress_bar = ProgressBar.new()
	_progress_bar.show_percentage = false
	_progress_bar.min_value = 0.0
	_progress_bar.max_value = 1.0
	_progress_bar.step = 0.0  # continuous: the default 0.01 moves a long batch in visible jumps
	_progress_bar.custom_minimum_size.y = 14
	_progress_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fill := StyleBoxFlat.new()
	fill.bg_color = PROGRESS_FILL
	fill.set_corner_radius_all(3)
	_progress_bar.add_theme_stylebox_override(&"fill", fill)
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.05, 0.04, 0.04, 0.9)
	back.set_corner_radius_all(3)
	_progress_bar.add_theme_stylebox_override(&"background", back)
	box.add_child(_progress_bar)
	_progress_box.visible = false
	return _progress_box


## The current craft (CraftingSystem._progress_view, every frame while open):
## [recipe name, fraction 0..1, "3 / 5   1.4 s left"], or [] to hide the box.
func show_progress(view: Array) -> void:
	if _progress_box == null:
		return
	var crafting := view.size() >= 3
	if crafting != _progress_box.visible:
		_progress_box.visible = crafting
		refresh()  # the Craft buttons wait while one runs
	if not crafting:
		return
	_progress_name.text = view[0]
	_progress_bar.value = view[1]
	_progress_status.text = view[2]


## Shows `station`'s recipes on tabs, grouped by tradeskill within a tab (in the
## Tradeskills panel's order).
## The interact key as bound (InputActions); X is the panel's close button.
static func _hint_text() -> String:
	return "Stay at the station with this panel open while you craft. The materials are only taken when the bar fills; moving, getting hit or closing the panel cancels it and nothing is lost. %s, Esc or X closes." % InputActions.key_label(&"pickup")


func open(station: RecipeDefs.StationDef, recipes: Array[RecipeDefs.Recipe]) -> void:
	_hint.text = _hint_text()
	_title.text = station.name
	_recipes = recipes
	_station = station
	_rebuild()
	if not visible:
		visible = true
		InventoryPanel.hide_other_modals(self)  # one mouse panel at a time
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_scroll.scroll_vertical = 0
	_fit_width()
	refresh()
	_fit_list.call_deferred()


func _shown_tabs() -> PackedStringArray:
	var tabs := tabs_for(_recipes, _system.tradeskills.defs, not _system.pins.ids.is_empty())
	if _station and _station.tempers:
		tabs.append(TAB_TEMPER)
	return tabs


## The tab buttons and the shown tab's rows.
func _rebuild() -> void:
	var skills := _system.tradeskills.defs
	var pins := _system.pins
	var tabs := _shown_tabs()
	if not _tab in tabs:
		_tab = tabs[1] if tabs.size() > 1 and tabs[0] == TAB_PINNED else (tabs[0] if not tabs.is_empty() else "")
	for child in _tabs.get_children():
		_tabs.remove_child(child)
		child.queue_free()
	var group := ButtonGroup.new()
	for tab in tabs:
		var button := Button.new()
		button.text = tab_title(tab, skills)
		button.toggle_mode = true
		button.button_group = group
		button.button_pressed = tab == _tab
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size = Vector2(110, 30)
		if tab == TAB_PINNED:
			button.add_theme_color_override(&"font_color", PIN_COLOR)
		button.pressed.connect(_select_tab.bind(tab))
		_tabs.add_child(button)
	_tabs.visible = tabs.size() > 1
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	_rows.clear()
	_temper_rows.clear()
	if _tab == TAB_TEMPER:
		_build_temper_rows()
		if visible:
			refresh()
			_fit_list.call_deferred()
		return
	var shown: Array[RecipeDefs.Recipe] = []
	if _tab == TAB_PINNED:
		for id in pins.ids:
			for recipe in _recipes:
				if recipe.id == id:
					shown.append(recipe)
	else:
		shown.assign(_recipes.filter(func(r: RecipeDefs.Recipe) -> bool: return tab_of(r, skills) == _tab))
	var skill_ids: Array[String] = []
	for id in skills.order:
		skill_ids.append(id)
	for recipe in shown:
		if not recipe.tradeskill in skill_ids:
			skill_ids.append(recipe.tradeskill)
	for skill in skill_ids:
		var in_skill := shown.filter(func(r: RecipeDefs.Recipe) -> bool: return r.tradeskill == skill)
		if in_skill.is_empty():
			continue
		var header := _label("", 15, SECTION_COLOR)
		header.set_meta(&"skill", skill)
		header.custom_minimum_size.y = 24
		header.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		_list.add_child(header)
		for recipe: RecipeDefs.Recipe in in_skill:
			_list.add_child(_recipe_row(recipe))
	if shown.is_empty():
		_list.add_child(_label("Nothing to make here yet." if _tab != TAB_PINNED
				else "No pinned recipes here.", 14, DETAIL_COLOR))
	if visible:
		refresh()
		_fit_list.call_deferred()


## The tab after the one shown (the last wraps to the first): screenshot checks
## (--crafting-panel-tabs).
func show_next_tab() -> void:
	var tabs := _shown_tabs()
	if not tabs.is_empty():
		_select_tab(tabs[(tabs.find(_tab) + 1) % tabs.size()])


func _select_tab(tab: String) -> void:
	if tab == _tab:
		return
	_tab = tab
	_rebuild()
	_scroll.scroll_vertical = 0


func _toggle_pin(recipe_id: String) -> void:
	if not _system.toggle_pin(recipe_id):
		_system.loot.notice("You can pin at most %d recipes." % RecipePins.MAX_PINS)
		return
	if _tab == TAB_PINNED or _system.pins.ids.size() <= 1:
		_rebuild()  # the Pinned tab appears, disappears or loses a row
	else:
		refresh()


## The panel's width from the viewport (panel_width), on opening and whenever
## the window or the UI scale changes it; never from a tab's rows.
func _fit_width() -> void:
	if _panel == null:
		return
	var width := panel_width(get_viewport_rect().size.x)
	_panel.custom_minimum_size.x = width
	_hint.custom_minimum_size.x = width - 2.0 * PANEL_PADDING


## The list as tall as its rows, up to LIST_HEIGHT_FRACTION of the viewport (then it scrolls).
func _fit_list() -> void:
	var most := get_viewport_rect().size.y * LIST_HEIGHT_FRACTION
	_scroll.custom_minimum_size.y = minf(_list.get_combined_minimum_size().y, most)


func close() -> void:
	if not visible:
		return
	visible = false
	_result.clear()
	if not InventoryPanel.other_modal_open(self):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED  # back to the game


## Esc and the interact key close the panel (before Player's Esc handling frees
## the mouse; the interact key may be a mouse button, which the panel would keep
## from _unhandled_input).
func _input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed(&"ui_cancel") or event.is_action_pressed(&"pickup")):
		close()
		get_viewport().set_input_as_handled()


func _recipe_row(recipe: RecipeDefs.Recipe) -> Control:
	var frame := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.14, 0.12, 0.11, 0.9)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(8)
	frame.add_theme_stylebox_override(&"panel", style)
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 10)
	frame.add_child(row)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override(&"separation", 2)
	row.add_child(info)
	var name_label := _wrapping(_label("", 15, OUTPUT_COLOR))
	info.add_child(name_label)
	# Flows: the inputs and the gear odds go on more lines in a narrow panel
	# rather than widening it.
	var inputs := HFlowContainer.new()
	inputs.add_theme_constant_override(&"h_separation", 14)
	info.add_child(inputs)
	for item_id in recipe.inputs:
		var input_label := _label("", 13, HAVE_COLOR)
		input_label.set_meta(&"item", item_id)
		inputs.add_child(input_label)
	var odds: HFlowContainer = null
	if recipe.output_kind == RecipeDefs.OUTPUT_GEAR:
		odds = HFlowContainer.new()
		odds.add_theme_constant_override(&"h_separation", 12)
		info.add_child(odds)
		odds.add_child(_label("", 13, OUTPUT_COLOR))  # the gear score range
		var db := ItemDatabase.current()
		for rarity in db.rarity_order:
			var rarity_label := _label("", 13, db.rarities[rarity].color)
			rarity_label.set_meta(&"rarity", rarity)
			odds.add_child(rarity_label)
	var seal: OptionButton = null
	var cinder: OptionButton = null
	if recipe.output_kind == RecipeDefs.OUTPUT_GEAR:
		var db := ItemDatabase.current()
		var chosen: Array = _chosen.get(recipe.id, ["", ""])
		var pickers := HFlowContainer.new()
		pickers.add_theme_constant_override(&"h_separation", 8)
		info.add_child(pickers)
		var perks := db.augments.perks_for(recipe, db)
		seal = _augment_picker("Perk: by chance", perks.map(func(p: PerkDefs.PerkDef) -> Array:
			return [p.id, AugmentDefs.seal_id(p.id), p.text()]), chosen[0])
		seal.tooltip_text = "Seals come from salvaging gear that has a perk. %d of one kind make sure of that perk, and of at least %s." % [
				db.augments.seals_per_craft, db.rarities[db.augments.min_rarity].name]
		pickers.add_child(seal)
		var stats := db.augments.affixes_for(recipe, db)
		cinder = _augment_picker("Bonus: by chance", stats.map(func(a: ItemDatabase.AffixDef) -> Array:
			return [a.id, AugmentDefs.cinder_id(a.id), Item.stat_name(a.stat)]), chosen[1])
		cinder.tooltip_text = "Cinders turn up now and then while gathering. One makes sure of that bonus stat, and of at least %s." % \
				db.rarities[db.augments.min_rarity].name
		pickers.add_child(cinder)
		for button: OptionButton in [seal, cinder]:
			button.item_selected.connect(func(_index: int) -> void:
				_chosen[recipe.id] = [_picked(seal), _picked(cinder)]
				refresh())
	var status := _wrapping(_label("", 12, DETAIL_COLOR))
	info.add_child(status)
	var picker := HBoxContainer.new()
	picker.add_theme_constant_override(&"separation", 2)
	picker.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(picker)
	var group := ButtonGroup.new()
	for i in QUANTITY_CHOICES.size():
		var choice := Button.new()
		choice.text = QUANTITY_CHOICES[i]
		choice.toggle_mode = true
		choice.button_group = group
		choice.button_pressed = i == 0
		choice.focus_mode = Control.FOCUS_NONE  # Space/Enter stay the game's
		choice.custom_minimum_size = Vector2(44, 30)
		choice.pressed.connect(_set_mode.bind(recipe.id, i))
		picker.add_child(choice)
	var quantity := _label("", 14, Color.WHITE)
	quantity.custom_minimum_size.x = 44
	quantity.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	quantity.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(quantity)
	var craft := Button.new()
	craft.text = "Craft"
	craft.focus_mode = Control.FOCUS_NONE
	craft.custom_minimum_size = Vector2(84, 34)
	craft.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	craft.pressed.connect(_craft.bind(recipe.id))
	row.add_child(craft)
	var pin := Button.new()
	pin.focus_mode = Control.FOCUS_NONE
	pin.custom_minimum_size = Vector2(64, 34)
	pin.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pin.tooltip_text = "Pin: list it on the HUD with what you have of each material, and in the Pinned tab."
	pin.pressed.connect(_toggle_pin.bind(recipe.id))
	row.add_child(pin)
	_rows[recipe.id] = {"recipe": recipe, "root": frame, "name": name_label, "inputs": inputs, "odds": odds,
			"status": status, "quantity": quantity, "craft": craft, "pin": pin, "mode": 0,
			"seal": seal, "cinder": cinder}
	return frame


## A seal or cinder picker: `none_text`, then one line per choice [id, item id,
## what it does], whose have/need refresh fills in.
func _augment_picker(none_text: String, choices: Array, chosen: String) -> OptionButton:
	var button := OptionButton.new()
	button.focus_mode = Control.FOCUS_NONE
	button.fit_to_longest_item = false
	button.add_theme_font_size_override(&"font_size", 12)
	button.get_popup().add_theme_font_size_override(&"font_size", 13)
	button.add_item(none_text)
	button.set_item_metadata(0, ["", ""])
	for choice: Array in choices:
		button.add_item(choice[1])
		var index := button.item_count - 1
		button.set_item_metadata(index, [choice[0], choice[1]])
		button.set_item_tooltip(index, choice[2])
		if choice[0] == chosen:
			button.select(index)
	button.disabled = choices.is_empty()
	return button


## The perk or affix id a picker is on, "" = none.
static func _picked(button: OptionButton) -> String:
	return button.get_selected_metadata()[0] if button and button.selected >= 0 else ""


## A picker's have/need for `quantity` crafts using `each` apiece. The one
## chosen is red when short.
static func _show_counts(button: OptionButton, bag: Inventory, db: ItemDatabase, each: int,
		quantity: int) -> void:
	var color := Color.WHITE
	for i in range(1, button.item_count):
		var item_id: String = button.get_item_metadata(i)[1]
		var have := bag.count_of(item_id)
		var need := each * quantity
		button.set_item_text(i, "%s  %d/%d" % [db.items[item_id].name, have, need])
		if i == button.selected:
			color = AUGMENT_COLOR if have >= need else SHORT_COLOR
	for state: StringName in [&"font_color", &"font_hover_color", &"font_pressed_color"]:
		button.add_theme_color_override(state, color)


## The recipe a row crafts now: its own, or with the seal and cinder chosen.
func _row_recipe(row: Dictionary) -> RecipeDefs.Recipe:
	var db := ItemDatabase.current()
	var recipe: RecipeDefs.Recipe = row["recipe"]
	var augmented := db.augments.augmented(recipe, _picked(row["seal"]), _picked(row["cinder"]), db)
	return augmented if augmented else recipe


# --- Temper tab ---

func _temper_items() -> Array[Item]:
	var db := ItemDatabase.current()
	var items: Array[Item] = []
	for item in _system.local_bag().items:
		if TemperRules.plan(item, db, _system.defs, _system.tradeskills.defs, _system.local_level):
			items.append(item)
	return items


func _build_temper_rows() -> void:
	var db := ItemDatabase.current()
	var items := _temper_items()
	_temper_key = _key_of(items)
	_list.add_child(_wrapping(_label("Tempering raises the gear score of gear in your bag, up to the best your level could craft. It keeps its rarity, bonus stats and perk. Take off what you wear to temper it, or trade it to a better crafter.",
			13, DETAIL_COLOR)))
	if items.is_empty():
		_list.add_child(_label("No gear in your bag.", 14, DETAIL_COLOR))
	for item in items:
		var frame := PanelContainer.new()
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.14, 0.12, 0.11, 0.9)
		style.set_corner_radius_all(4)
		style.set_content_margin_all(8)
		frame.add_theme_stylebox_override(&"panel", style)
		var row := HBoxContainer.new()
		row.add_theme_constant_override(&"separation", 10)
		frame.add_child(row)
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_constant_override(&"separation", 2)
		row.add_child(info)
		var text := _wrapping(_label("", 15, item.rarity_color(db)))
		info.add_child(text)
		var inputs := HFlowContainer.new()
		inputs.add_theme_constant_override(&"h_separation", 14)
		info.add_child(inputs)
		var status := _wrapping(_label("", 12, DETAIL_COLOR))
		info.add_child(status)
		var button := Button.new()
		button.text = "Temper"
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size = Vector2(84, 34)
		button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		button.pressed.connect(func() -> void:
			_system.request_temper(item.uid)
			refresh())
		row.add_child(button)
		_list.add_child(frame)
		_temper_rows[item.uid] = {"root": frame, "text": text, "inputs": inputs, "status": status,
				"button": button}


static func _key_of(items: Array[Item]) -> Array:
	return items.map(func(item: Item) -> Array: return [item.uid, item.gear_score])


func _refresh_temper(bag: Inventory, db: ItemDatabase) -> void:
	if _key_of(_temper_items()) != _temper_key:
		_rebuild.call_deferred()  # an item came, went or was tempered
		return
	var skills := _system.tradeskills.defs
	for uid: int in _temper_rows:
		var row := _temper_rows[uid]
		var item := bag.get_item(uid)
		var next := TemperRules.plan(item, db, _system.defs, skills, _system.local_level)
		var error := TemperRules.check(uid, bag, db, _system.defs, skills, _system.local_level)
		var can_rise := next.gear_score > item.gear_score
		(row["text"] as Label).text = "%s  GS %d" % [item.display_name(db), item.gear_score] \
				+ (" to %d" % next.gear_score if can_rise else "")
		(row["root"] as Control).modulate.a = 1.0 if can_rise else LOCKED_ALPHA
		var inputs := row["inputs"] as Container
		inputs.visible = can_rise
		if inputs.get_child_count() == 0:
			for item_id in next.inputs:
				inputs.add_child(_label("", 13, HAVE_COLOR))
		var index := 0
		for item_id in next.inputs:
			var have := bag.count_of(item_id)
			var label := inputs.get_child(index) as Label
			label.text = "%s  %d/%d" % [db.items[item_id].name, have, next.inputs[item_id]]
			label.add_theme_color_override(&"font_color",
					HAVE_COLOR if have >= next.inputs[item_id] else SHORT_COLOR)
			index += 1
		var status := row["status"] as Label
		var short := error.begins_with("Not enough")
		status.text = "%s   %.1f s   +%d XP" % [skills.display_name(next.skill),
				next.ticks / float(Engine.physics_ticks_per_second), next.xp] \
				if error.is_empty() or short else error
		status.add_theme_color_override(&"font_color",
				DETAIL_COLOR if error.is_empty() or short else SHORT_COLOR)
		(row["button"] as Button).disabled = not error.is_empty() or _system.crafting()


func _set_mode(recipe_id: String, mode: int) -> void:
	if _rows.has(recipe_id):
		_rows[recipe_id]["mode"] = mode
		refresh()


func _craft(recipe_id: String) -> void:
	var quantity := _quantity(_rows[recipe_id])
	if quantity > 0:
		_system.request_craft(recipe_id, quantity, _picked(_rows[recipe_id]["seal"]),
				_picked(_rows[recipe_id]["cinder"]))
		refresh()


## The quantity a row's picker means now (Max = as many as you can, 0 if none).
func _quantity(row: Dictionary) -> int:
	var recipe := _row_recipe(row)
	match int(row["mode"]):
		0:
			return 1
		1:
			return mini(5, _system.defs.max_batch)
	return CraftingRules.max_quantity(recipe, _system.local_bag(),
			_system.local_level(recipe.tradeskill), ItemDatabase.current(), _system.defs.max_batch)


## Updates every number from the local bag and tradeskills.
func refresh() -> void:
	if _system == null or not visible:
		return
	var db := ItemDatabase.current()
	var skills := _system.tradeskills.defs
	var bag := _system.local_bag()
	_materials.show_bag(bag, db, ForgeResources.refined_ids_of(_system.defs),
			get_viewport_rect().size.y * LIST_HEIGHT_FRACTION)
	for child in _list.get_children():
		if child.has_meta(&"skill"):
			var skill: String = child.get_meta(&"skill")
			(child as Label).text = "%s   Lv %d" % [skills.display_name(skill), _system.local_level(skill)]
	if _tab == TAB_TEMPER:
		_refresh_temper(bag, db)
	for recipe_id: String in _rows:
		var row := _rows[recipe_id]
		var recipe := _row_recipe(row)
		var level := _system.local_level(recipe.tradeskill)
		var learned := CraftingRules.learned_error(recipe, _system.completed_quests())
		var locked := level < recipe.level or not learned.is_empty()
		var quantity := _quantity(row) if learned.is_empty() else 0
		var shown := maxi(1, quantity)
		(row["root"] as Control).modulate.a = LOCKED_ALPHA if locked else 1.0
		var made := CraftingRules.made(recipe, shown)
		(row["name"] as Label).text = "%s  x%d" % [recipe.display_name(db), made]
		for input_label: Label in (row["inputs"] as Container).get_children():
			var item_id: String = input_label.get_meta(&"item")
			var need: int = recipe.inputs[item_id] * shown
			var have := bag.count_of(item_id)
			var def: ItemDatabase.ItemDef = db.items.get(item_id)
			input_label.text = "%s  %d/%d" % [def.name if def else item_id, have, need]
			input_label.add_theme_color_override(&"font_color", HAVE_COLOR if have >= need else SHORT_COLOR)
		if row["odds"] != null:
			_show_odds(row["odds"], skills, level, recipe, db)
			_show_counts(row["seal"], bag, db, db.augments.seals_per_craft, shown)
			_show_counts(row["cinder"], bag, db, db.augments.cinders_per_craft, shown)
		var error := CraftingRules.check(recipe, shown, bag, level, db, _system.defs.max_batch, skills)
		if not learned.is_empty():
			error = learned
		if quantity == 0 and error.is_empty():
			error = "Nothing to craft."
		var status: Label = row["status"]
		if not learned.is_empty():
			status.text = learned
			status.add_theme_color_override(&"font_color", SHORT_COLOR)
		elif locked:
			status.text = "Requires %s %d (you have %d)" % [skills.display_name(recipe.tradeskill), recipe.level, level]
			status.add_theme_color_override(&"font_color", SHORT_COLOR)
		elif not error.is_empty() and not error.begins_with("Not enough"):
			status.text = error  # the bag is full, mostly (short inputs are red above)
			status.add_theme_color_override(&"font_color", SHORT_COLOR)
		else:
			status.text = "Requires %s %d   %.1f s each   +%d XP each" % [
					skills.display_name(recipe.tradeskill), recipe.level,
					recipe.craft_ticks / float(Engine.physics_ticks_per_second), recipe.xp]
			var effect := Meals.item_text(db.items.get(recipe.output))
			if not effect.is_empty():
				status.text += "\n" + effect
			status.add_theme_color_override(&"font_color", DETAIL_COLOR)
		(row["quantity"] as Label).text = "x%d" % quantity
		var pin := row["pin"] as Button
		var pinned := _system.pins.is_pinned(recipe_id)
		pin.text = "Unpin" if pinned else "Pin"
		pin.add_theme_color_override(&"font_color", PIN_COLOR if pinned else Color.WHITE)
		(row["craft"] as Button).disabled = quantity == 0 or not error.is_empty() or _system.crafting()


## A gear recipe's roll at `level`: "Tier 2 · GS 175-185", then "Rare 14%"
## per rarity that can roll (others hidden; with a seal or a cinder the ones
## below its min_rarity count as that one).
func _show_odds(odds: HFlowContainer, skills: TradeskillDefs, level: int,
		recipe: RecipeDefs.Recipe, db: ItemDatabase) -> void:
	var tier := recipe.gear_tier(db)
	var gs_range := skills.gear_score_range(level, tier)
	(odds.get_child(0) as Label).text = "Tier %d · GS %d–%d" % [tier, gs_range.x, gs_range.y]
	var chances := skills.gear_rarity_odds(level)
	var lowest := db.rarity_order.find(recipe.min_rarity)
	for i in lowest:
		var below := db.rarity_order[i]
		chances[recipe.min_rarity] = chances.get(recipe.min_rarity, 0.0) + chances.get(below, 0.0)
		chances[below] = 0.0
	for i in range(1, odds.get_child_count()):
		var label := odds.get_child(i) as Label
		var rarity: String = label.get_meta(&"rarity")
		var chance: float = chances.get(rarity, 0.0)
		label.visible = chance > 0.0
		var rarity_def: ItemDatabase.RarityDef = db.rarities.get(rarity)
		label.text = "%s %s%%" % [rarity_def.name if rarity_def else rarity, _percent(chance)]


## A chance as a short percent: "14", "2.7", "0.4".
static func _percent(chance: float) -> String:
	var percent := chance * 100.0
	if percent >= 10.0 or is_equal_approx(percent, roundf(percent)):
		return str(roundi(percent))
	return "%.1f" % percent


## A label that wraps at its container's width (so it never widens the panel).
static func _wrapping(label: Label) -> Label:
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return label


func _label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override(&"font_size", size)
	label.add_theme_color_override(&"font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label
