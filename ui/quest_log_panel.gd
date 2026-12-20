class_name QuestLogPanel
extends Control
## The quest log (J by default, `toggle_quest_log`; client only, built in
## code). Left: the quests under way (name and level) and a collapsible list
## of completed ones. Right: the selected quest's summary, who gives it and
## who it's handed in to (data/npcs.cfg names), its steps (done ones ticked
## and grey, the current one with its counters, later ones as "..."), its
## rewards (XP, mastery XP, items with their icons), a Track box (the quest
## tracker on the HUD; PlayerSettings.untracked_quests) and Abandon (two
## clicks, like Discard: QuestSystem.request_abandon). Shows what the server
## last sent (QuestSystem.local) and redraws on `local_changed`. A modal_ui
## panel like I and K: opening it closes them, and closing it recaptures the
## mouse only if no other panel is open. Esc closes it too. The text comes
## from QuestLogView (pure, tested).

## Largest the window gets; a smaller viewport gets the viewport less
## SCREEN_MARGIN on each side.
const MAX_PANEL_SIZE := Vector2(1040, 680)
const MIN_PANEL_SIZE := Vector2(360, 260)
const SCREEN_MARGIN := 20.0
const LIST_WIDTH := 300.0
const LIST_WIDTH_SHARE := 0.36
const ICON_SIZE := 26.0
## Seconds the Abandon button waits for its second click.
const ABANDON_CONFIRM := 3.0
const BORDER_COLOR := Color(1.0, 0.78, 0.45, 0.8)
const TITLE_COLOR := Color(1.0, 0.78, 0.45)
const SECTION_COLOR := Color(0.55, 0.75, 0.9)
const TEXT_COLOR := Color(0.92, 0.92, 0.9)
const DIM_COLOR := Color(0.6, 0.62, 0.65)
const DONE_COLOR := Color(0.55, 0.6, 0.55)
const HINT_COLOR := Color(0.75, 0.75, 0.8)
const REWARD_COLOR := Color(0.95, 0.85, 0.45)
const SELECTED_COLOR := Color(0.25, 0.22, 0.14, 0.95)
const WARN_COLOR := Color(1.0, 0.55, 0.45)

var _quests: QuestSystem
var _panel: PanelContainer
var _split: HBoxContainer
var _list_scroll: ScrollContainer
var _list: VBoxContainer
var _detail: VBoxContainer
var _title: Label
var _hint: Label
var _selected := ""
var _show_completed := false
var _abandon_armed := ""
var _abandon_left := 0.0
var _abandon_button: Button


func setup(quests: QuestSystem) -> void:
	_quests = quests
	_quests.local_changed.connect(refresh)


func _ready() -> void:
	name = "QuestLogPanel"
	visible = false
	add_to_group(&"modal_ui")  # Player won't capture the mouse while it's open
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP  # clicks don't reach the game
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.45)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.08, 0.1, 0.95)
	style.border_color = BORDER_COLOR
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(14)
	_panel.add_theme_stylebox_override(&"panel", style)
	add_child(_panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 8)
	_panel.add_child(column)
	var header := HBoxContainer.new()
	column.add_child(header)
	_title = _label("Quest log", 20, Color.WHITE)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_title)
	_hint = _label("", 12, HINT_COLOR)
	header.add_child(_hint)
	_split = HBoxContainer.new()
	_split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_split.add_theme_constant_override(&"separation", 14)
	column.add_child(_split)
	_list_scroll = ScrollContainer.new()
	_list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_list_scroll.custom_minimum_size.x = LIST_WIDTH
	_split.add_child(_list_scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override(&"separation", 3)
	_list_scroll.add_child(_list)
	_split.add_child(VSeparator.new())
	var detail_scroll := ScrollContainer.new()
	detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	detail_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_split.add_child(detail_scroll)
	_detail = VBoxContainer.new()
	_detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail.add_theme_constant_override(&"separation", 6)
	detail_scroll.add_child(_detail)
	resized.connect(_fit)
	_fit()


## Sizes the window to the viewport, up to MAX_PANEL_SIZE.
func _fit() -> void:
	var room := size - Vector2.ONE * SCREEN_MARGIN * 2.0
	var panel_size := room.min(MAX_PANEL_SIZE).max(MIN_PANEL_SIZE)
	_panel.offset_left = -panel_size.x / 2.0
	_panel.offset_right = panel_size.x / 2.0
	_panel.offset_top = -panel_size.y / 2.0
	_panel.offset_bottom = panel_size.y / 2.0
	_list_scroll.custom_minimum_size.x = minf(LIST_WIDTH, panel_size.x * LIST_WIDTH_SHARE)


func toggle() -> void:
	visible = not visible
	_abandon_armed = ""
	if visible:
		InventoryPanel.hide_other_modals(self)  # one mouse panel at a time
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		refresh()
	elif not InventoryPanel.other_modal_open(self):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED  # back to the game


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_echo() and event.is_action_pressed(&"toggle_quest_log"):
		toggle()
		get_viewport().set_input_as_handled()


## Esc closes the panel like J (before Player's Esc handling frees the mouse).
func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed(&"ui_cancel"):
		toggle()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if _abandon_armed.is_empty():
		return
	_abandon_left -= delta
	if _abandon_left <= 0.0:
		_abandon_armed = ""
		if _abandon_button and is_instance_valid(_abandon_button):
			_abandon_button.text = "Abandon"


func refresh() -> void:
	if _quests == null or _quests.local == null or not visible:
		return
	var rules := _quests.local
	var active := QuestLogView.active_ids(rules)
	var done := QuestLogView.completed_ids(rules)
	if not (active.has(_selected) or (_show_completed and done.has(_selected))):
		_selected = active[0] if not active.is_empty() else ""
	if not rules.is_active(_abandon_armed):
		_abandon_armed = ""
	_title.text = "Quest log   %d / %d" % [active.size(), rules.defs.max_active]
	_hint.text = "%s or Esc closes" % InputActions.key_label(&"toggle_quest_log")
	_fill_list(active, done)
	_fill_detail()


func _fill_list(active: PackedStringArray, done: PackedStringArray) -> void:
	_clear(_list)
	var defs := _quests.local.defs
	_list.add_child(_label("Under way", 15, SECTION_COLOR))
	if active.is_empty():
		_list.add_child(_label("  None", 13, DIM_COLOR))
	for id in active:
		_list.add_child(_quest_button(defs.get_quest(id), false))
	_list.add_child(HSeparator.new())
	var toggle_done := Button.new()
	toggle_done.flat = true
	toggle_done.alignment = HORIZONTAL_ALIGNMENT_LEFT
	toggle_done.text = "%s Completed (%d)" % ["-" if _show_completed else "+", done.size()]
	toggle_done.add_theme_color_override(&"font_color", SECTION_COLOR)
	toggle_done.add_theme_font_size_override(&"font_size", 15)
	toggle_done.disabled = done.is_empty()
	toggle_done.pressed.connect(func() -> void:
		_show_completed = not _show_completed
		refresh())
	_list.add_child(toggle_done)
	if _show_completed:
		for id in done:
			_list.add_child(_quest_button(defs.get_quest(id), true))
	# What opens the next loot tier ("Tier 2 loot: complete <quest>"), if any quest does.
	var next_tier := LootRules.next_unlock_text(_quests.local.completed, defs,
			_quests.local.kept_loot_tiers)
	if not next_tier.is_empty():
		_list.add_child(HSeparator.new())
		var hint := _label(next_tier, 13, DIM_COLOR)
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_list.add_child(hint)


func _quest_button(quest: QuestDefs.Quest, completed: bool) -> Button:
	var button := Button.new()
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.clip_text = true
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.custom_minimum_size.x = 0.0
	var tracked := not completed and QuestLogView.tracked_ids(_quests.local,
			PlayerSettings.current().untracked_quests, 999).has(quest.id)
	button.text = "%s%s   %s" % ["" if not tracked else "> ", quest.name, QuestLogView.level_text(quest)]
	button.tooltip_text = quest.summary
	button.add_theme_color_override(&"font_color", DONE_COLOR if completed else TEXT_COLOR)
	button.add_theme_font_size_override(&"font_size", 14)
	var normal := StyleBoxFlat.new()
	normal.bg_color = SELECTED_COLOR if quest.id == _selected else Color(0.12, 0.13, 0.16, 0.9)
	normal.set_corner_radius_all(3)
	normal.set_content_margin_all(6)
	button.add_theme_stylebox_override(&"normal", normal)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = normal.bg_color.lightened(0.1)
	button.add_theme_stylebox_override(&"hover", hover)
	button.add_theme_stylebox_override(&"pressed", hover)
	button.add_theme_stylebox_override(&"focus", StyleBoxEmpty.new())
	button.pressed.connect(func() -> void:
		_selected = quest.id
		_abandon_armed = ""
		refresh())
	return button


func _fill_detail() -> void:
	_clear(_detail)
	_abandon_button = null
	var rules := _quests.local
	var quest := rules.defs.get_quest(_selected)
	if quest == null:
		var none := _label("No quests under way. People in town have work for you: talk to them (%s)." % \
				InputActions.key_label(&"pickup"), 14, DIM_COLOR)
		none.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_detail.add_child(none)
		return
	var active := rules.is_active(quest.id)
	var npcs := NpcDefs.current()
	_detail.add_child(_label(quest.name, 20, TITLE_COLOR))
	var facts := PackedStringArray(["Level %d" % quest.min_level])
	if not quest.giver.is_empty():
		facts.append("Given by %s" % QuestLogView.npc_name(npcs, quest.giver))
	if not quest.turn_in.is_empty():
		facts.append("Hand in to %s" % QuestLogView.npc_name(npcs, quest.turn_in))
	if not active:
		facts.append("Completed")
	_detail.add_child(_label("   ·   ".join(facts), 13, DIM_COLOR))
	if not quest.summary.is_empty():
		var summary := _label(quest.summary, 14, TEXT_COLOR)
		summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_detail.add_child(summary)
	_detail.add_child(_section("Objectives"))
	for row in QuestLogView.step_rows(rules, quest.id, npcs):
		var state: int = row["state"]
		if state == QuestLogView.STEP_LATER:
			_detail.add_child(_label("%s   %s" % [row["title"], QuestLogView.LATER_TEXT], 13, DIM_COLOR))
			continue
		var shown_title: String = row["title"] if state == QuestLogView.STEP_CURRENT \
				else "%s (done)" % row["title"]
		_detail.add_child(_label(shown_title, 13, TEXT_COLOR if state == QuestLogView.STEP_CURRENT \
				else DONE_COLOR))
		for line: Dictionary in row["lines"]:
			_detail.add_child(_objective_row(line["text"], line["done"]))
	var rewards := QuestLogView.reward_lines(quest, ItemDatabase.current())
	if not rewards.is_empty():
		_detail.add_child(_section("Rewards"))
		var first_item := rewards.size() - quest.items.size()
		for i in rewards.size():
			var row := HBoxContainer.new()
			row.add_theme_constant_override(&"separation", 8)
			if i >= first_item:
				row.add_child(_reward_icon(quest.items[i - first_item]))
			var text := _label(rewards[i], 14, REWARD_COLOR if i < first_item else TEXT_COLOR)
			text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(text)
			_detail.add_child(row)
	if not active:
		return
	_detail.add_child(HSeparator.new())
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override(&"separation", 16)
	_detail.add_child(actions)
	var track := CheckBox.new()
	track.text = "Track"
	track.tooltip_text = "Show its objectives on the right of the screen (at most %d quests)." % \
			int(Tuning.get_value("hud", "quest_tracker", "max_quests"))
	track.button_pressed = not PlayerSettings.current().untracked_quests.has(quest.id)
	track.toggled.connect(func(on: bool) -> void: _set_tracked(quest.id, on))
	actions.add_child(track)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(spacer)
	_abandon_button = Button.new()
	_abandon_button.text = "Click again to abandon" if _abandon_armed == quest.id else "Abandon"
	_abandon_button.add_theme_color_override(&"font_color", WARN_COLOR)
	_abandon_button.tooltip_text = "Drop this quest. Its progress is lost; you can take it again."
	_abandon_button.pressed.connect(func() -> void: _on_abandon(quest.id))
	actions.add_child(_abandon_button)


func _set_tracked(id: String, on: bool) -> void:
	var settings := PlayerSettings.current()
	var untracked := settings.untracked_quests
	var at := untracked.find(id)
	if on and at >= 0:
		untracked.remove_at(at)
	elif not on and at < 0:
		untracked.append(id)
	settings.untracked_quests = untracked
	settings.save()
	refresh()


func _on_abandon(id: String) -> void:
	if _abandon_armed != id:
		_abandon_armed = id
		_abandon_left = ABANDON_CONFIRM
		if _abandon_button:
			_abandon_button.text = "Click again to abandon"
		return
	_abandon_armed = ""
	_quests.request_abandon(id)  # the server's reply redraws the log


func _objective_row(text: String, done: bool) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 8)
	var indent := Control.new()
	indent.custom_minimum_size.x = 6.0
	row.add_child(indent)
	var tick := QuestTick.new()
	tick.done = done
	row.add_child(tick)
	row.add_child(_label(text, 14, DONE_COLOR if done else TEXT_COLOR))
	return row


func _reward_icon(reward: QuestDefs.RewardItem) -> Control:
	var db := ItemDatabase.current()
	# A class weapon: drawn as the tier's Broadsword-line weapon (crossed swords).
	var item_id := QuestRules.class_weapon_item(db, "broadsword", reward.tier) \
			if reward.class_weapon else reward.item_id
	var def: ItemDatabase.ItemDef = db.items.get(item_id)
	var item: Item
	if def != null and def.is_resource():
		item = Item.resource(item_id, reward.count)
	else:
		item = Item.new()
		item.item_id = item_id
		item.rarity = reward.rarity
	return ItemIcon.for_item(item, db, ICON_SIZE)


func _section(text: String) -> Label:
	var label := _label(text, 15, SECTION_COLOR)
	label.custom_minimum_size.y = 26
	label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	return label


static func _clear(box: Container) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()


func _label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label
