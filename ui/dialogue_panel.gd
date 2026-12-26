class_name DialoguePanel
extends Control
## What an NPC says (client only, built in code; NpcSystem fills it from the
## server's _receive_dialogue): a name plate over a wide card near the bottom of
## the screen. The words come a few sentences at a time (DialogueBeats), typed
## out; a click or the interact key (advance) shows
## the rest, then the next piece. With the last one come the choices: a quest to
## hear about in ember with "!", one to hand in in gold with "?", Goodbye. An
## offer also says in plain words what the job is and what it pays, and is only
## taken with its own button. A plain greeting is one of the NPC's lines, a
## different one each visit. Choosing only sends a request (NpcSystem.choose);
## the server answers with the next dialogue. A modal_ui panel like I and K (the
## mouse is free while it's open; opening it closes them). Esc, Goodbye, the
## interact key past the last piece or walking out of range (NpcSystem) close it.
## Look and pace: data/hud.cfg [dialogue].
##
## For sound (nothing here plays any): `opened`, `line_shown` as each piece
## starts, `line_finished` when it's all out, `closed`; `speaking` while letters
## come out; npc_id says who.

## An option button was pressed.
signal option_pressed(option_id: String)
## The panel opened on an NPC (not on every answer within a conversation).
signal opened(npc_id: String)
## A piece of what they say starts.
signal line_shown(npc_id: String)
## All of that piece is on screen.
signal line_finished(npc_id: String)
## The conversation is over (npc_id = who it was with).
signal closed(npc_id: String)

const SIDE_MARGIN := 16.0
## Space kept under the card for the bottom bar (px).
const BOTTOM_SPACE := 150.0
const NAME_COLOR := NpcVisual.NAME_COLOR
const HINT_COLOR := Color(0.75, 0.75, 0.8)
const LINE_COLOR := Color(0.96, 0.94, 0.9)
const TASK_COLOR := Color(0.82, 0.8, 0.74)
const ACCENT := Color(0.95, 0.62, 0.3)
const CARD_COLOR := Color(0.07, 0.06, 0.05, 0.95)

var _card: PanelContainer
var _name: Label
var _role: Label
var _title: Label
var _line: Label
var _details: VBoxContainer
var _options: VBoxContainer
var _hint: Label
var _spacer: Control
## The NPC the panel shows ("" while closed).
var npc_id := ""
## True while the letters of a piece are coming out.
var speaking := false

var _beats := PackedStringArray()
var _beat := 0
var _elapsed := 0.0
var _letters_per_second := 60.0
## NPC id -> greetings shown this run (which one comes next).
var _visits: Dictionary[String, int] = {}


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
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override(&"separation", 0)
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(stack)
	stack.add_child(_build_plate())
	_card = PanelContainer.new()
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE  # a click on it goes on, too
	var style := _box(CARD_COLOR)
	style.corner_radius_top_right = 8
	style.corner_radius_bottom_left = 8
	style.corner_radius_bottom_right = 8
	style.set_content_margin_all(18)
	_card.add_theme_stylebox_override(&"panel", style)
	stack.add_child(_card)
	var body := VBoxContainer.new()
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_theme_constant_override(&"separation", 10)
	_card.add_child(body)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(top)
	_title = _label("", 15, ACCENT)
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_title)
	var close := Button.new()
	close.text = "X"
	close.flat = true
	close.focus_mode = Control.FOCUS_NONE
	close.tooltip_text = "Close (Esc)."
	close.custom_minimum_size = Vector2(28, 24)
	close.size_flags_horizontal = Control.SIZE_SHRINK_END
	close.pressed.connect(close_panel)
	top.add_child(close)
	_line = _label("", 20, LINE_COLOR)
	_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# Wrapped as the whole piece from its first letter: words never jump lines.
	_line.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	body.add_child(_line)
	_details = VBoxContainer.new()
	_details.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_details.add_theme_constant_override(&"separation", 2)
	body.add_child(_details)
	_options = VBoxContainer.new()
	_options.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_options.add_theme_constant_override(&"separation", 4)
	body.add_child(_options)
	_hint = _label("", 12, HINT_COLOR)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	body.add_child(_hint)


## The name and role, on a tab standing on the card's left end.
func _build_plate() -> Control:
	var plate := PanelContainer.new()
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var style := _box(Color(0.16, 0.1, 0.06, 0.97))
	style.corner_radius_top_left = 8
	style.corner_radius_top_right = 8
	style.border_width_bottom = 0
	style.set_content_margin_all(8)
	style.content_margin_left = 18
	style.content_margin_right = 22
	plate.add_theme_stylebox_override(&"panel", style)
	var names := VBoxContainer.new()
	names.mouse_filter = Control.MOUSE_FILTER_IGNORE
	names.add_theme_constant_override(&"separation", -2)
	plate.add_child(names)
	_name = _label("", 21, NAME_COLOR)
	names.add_child(_name)
	_role = _label("", 13, HINT_COLOR)
	names.add_child(_role)
	return plate


static func _box(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = Color(ACCENT, 0.85)
	style.set_border_width_all(2)
	return style


static func _label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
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
	_fit()
	for child in _details.get_children() + _options.get_children():
		child.get_parent().remove_child(child)
		child.queue_free()
	var lines := PackedStringArray()
	for line: Variant in data.get("lines", []):
		lines.append(InputActions.fill_keys(str(line)))
	if str(data.get("stage", "")).is_empty() and _title.text.is_empty():
		var visit: int = _visits.get(npc_id, 0)
		_visits[npc_id] = visit + 1
		lines = PackedStringArray([DialogueBeats.greeting(lines, visit)])
	_letters_per_second = float(Tuning.get_optional("hud", "dialogue", "letters_per_second", 60.0))
	_line.add_theme_font_size_override(&"font_size",
			int(Tuning.get_optional("hud", "dialogue", "font_size", 20)))
	_beats = DialogueBeats.of_lines(lines, int(Tuning.get_optional("hud", "dialogue", "beat_letters", 170)))
	_fill_details(QuestDefs.current().get_quest(str(data.get("quest", ""))), str(data.get("stage", "")))
	if not str(data.get("hint", "")).is_empty():
		_details.add_child(_detail(str(data["hint"]), TASK_COLOR))
	for option: Variant in data.get("options", []):
		if option is Dictionary:
			_options.add_child(_option_button(option))
	if str(data.get("stage", "")) != NpcDefs.STAGE_OFFER:  # it has its own "Not now"
		var note := str(data.get("stage", "")) == NpcDefs.STAGE_NOTE
		var goodbye := _button("Put it down" if note else "Goodbye", Color.WHITE)
		goodbye.pressed.connect(close_panel)
		_options.add_child(goodbye)
	if not visible:
		visible = true
		InventoryPanel.hide_other_modals(self)  # one mouse panel at a time
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		opened.emit(npc_id)
	_show_beat(0)


## The plain facts under a quest's words: the job and its reward on an offer,
## the reward on its thanks.
func _fill_details(quest: QuestDefs.Quest, stage: String) -> void:
	if quest == null or not stage in [NpcDefs.STAGE_OFFER, NpcDefs.STAGE_COMPLETE]:
		return
	var offer := stage == NpcDefs.STAGE_OFFER
	if offer:
		_details.add_child(_detail(quest.summary, TASK_COLOR))
	var rewards := QuestLogView.reward_lines(quest, ItemDatabase.current())
	if not rewards.is_empty():
		_details.add_child(_detail(("Reward: %s" if offer else "Received: %s") % ", ".join(rewards),
				QuestMark.GOLD))


static func _detail(text: String, color: Color) -> Label:
	var label := _label(text, 14, color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


func _show_beat(index: int) -> void:
	_beat = index
	_elapsed = 0.0
	_line.text = _beats[index] if index < _beats.size() else ""
	_line.visible = not _line.text.is_empty()
	speaking = _line.visible
	_line.visible_characters = 0
	_refresh()
	if speaking:
		line_shown.emit(npc_id)


func _process(delta: float) -> void:
	if not visible or not speaking:
		return
	_elapsed += delta
	_line.visible_characters = DialogueBeats.letters_out(_line.text.length(), _elapsed, _letters_per_second)
	if _line.visible_characters >= _line.text.length():
		_finish_beat()


func _finish_beat() -> void:
	speaking = false
	_line.visible_characters = -1
	_refresh()
	line_finished.emit(npc_id)


## On with it: the rest of the piece being typed, else the next piece. False
## when all of it has been said (the choices are up).
func advance() -> bool:
	if speaking:
		_finish_beat()
		return true
	if _beat + 1 < _beats.size():
		_show_beat(_beat + 1)
		return true
	return false


## The choices and facts are kept back until the last piece is out; the hint
## says what the interact key does now.
func _refresh() -> void:
	var done := not speaking and _beat + 1 >= _beats.size()
	_details.visible = done and _details.get_child_count() > 0
	_options.visible = done
	var key := InputActions.key_label(&"pickup")
	if done:
		_hint.text = "%s or Esc: close" % key
	elif _beats.size() > 1:
		_hint.text = "%d of %d    %s or click: go on" % [_beat + 1, _beats.size(), key]
	else:
		_hint.text = "%s or click: go on" % key


## A click anywhere but a button goes on (never closes).
func _gui_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		advance()
		accept_event()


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
			color = QuestMark.GOLD
	var button := _button(prefix + str(option.get("text", "")), color)
	var id := str(option.get("id", ""))
	button.pressed.connect(func() -> void: option_pressed.emit(id))
	return button


func _button(text: String, color: Color) -> Button:
	var button := Button.new()
	button.text = text
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size.y = 34
	button.add_theme_color_override(&"font_color", color)
	button.add_theme_color_override(&"font_hover_color", color.lightened(0.3))
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return button


## The card's width for the window (UI scale included: the viewport's size is
## in scaled pixels).
func _fit() -> void:
	var room := get_viewport_rect().size
	_card.custom_minimum_size.x = minf(float(Tuning.get_optional("hud", "dialogue", "width", 760.0)),
			room.x - 2.0 * SIDE_MARGIN)
	_card.size.x = 0.0
	_spacer.custom_minimum_size.y = minf(BOTTOM_SPACE, room.y * 0.15)


func close_panel() -> void:
	if not visible:
		return
	var who := npc_id
	visible = false
	speaking = false
	npc_id = ""
	if not InventoryPanel.other_modal_open(self):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED  # back to the game
	closed.emit(who)


## The interact key: on to the next words, or past the last ones close it.
func advance_or_close() -> void:
	if not advance():
		close_panel()


## Esc closes it (before Player's Esc handling frees the mouse). The interact
## key is read here too, not in _unhandled_input: bound to a mouse button, it
## would stop at this full-screen panel and never get there.
func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed(&"ui_cancel"):
		close_panel()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"pickup"):
		advance_or_close()
		get_viewport().set_input_as_handled()
