class_name TradePanel
extends Control
## The trade window (client only, built in code; TradeSystem fills it from the
## server's view). Three columns side by side: your bag on the left (Offer
## puts a piece of gear in, +1 / All a resource), what you give in the middle
## (- / + change a resource's count, Remove takes it back) and what the other
## player gives on the right, read only; hovering an item shows its stats. Each
## of the two offer columns says whether that side has confirmed. Under them a
## status line ("Waiting for <name>"), Cancel and Confirm (Take back once
## confirmed). The server owns everything: every button only sends a request,
## and any change to either offer clears both confirmations.
## A modal_ui panel like I and K (the mouse is free while it's open): opening it
## closes them. Closing it any way (Esc, Cancel, another panel opening) emits
## `closed`, which cancels the trade.

## The panel was closed by the player (Esc, Cancel) or hidden by another panel.
signal closed

const PANEL_WIDTH := 940.0
const COLUMN_HEIGHT := 360.0
const ICON_SIZE := 30.0
const ACCENT := Color(0.55, 0.95, 0.7)
const HINT_COLOR := Color(0.75, 0.75, 0.8)
const CONFIRMED_COLOR := Color(0.45, 0.95, 0.5)
const WAITING_COLOR := Color(0.95, 0.8, 0.45)

var _system: TradeSystem
var _title: Label
var _bag_title: Label
var _their_title: Label
var _bag_list: VBoxContainer
var _mine_list: VBoxContainer
var _theirs_list: VBoxContainer
var _mine_badge: Label
var _theirs_badge: Label
var _status: Label
var _confirm: Button
var _open := false
var _quiet := false
var _view: Dictionary = {}


func setup(system: TradeSystem) -> void:
	_system = system


func _ready() -> void:
	visible = false
	add_to_group(&"modal_ui")  # Player won't capture the mouse while it's open
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP  # clicks don't reach the game
	visibility_changed.connect(_on_visibility_changed)
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.4)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var card := PanelContainer.new()
	card.custom_minimum_size.x = PANEL_WIDTH
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.08, 0.07, 0.96)
	style.border_color = Color(ACCENT, 0.8)
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(14)
	card.add_theme_stylebox_override(&"panel", style)
	center.add_child(card)
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 8)
	card.add_child(column)
	_title = _label("", 20, ACCENT)
	column.add_child(_title)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override(&"separation", 12)
	column.add_child(columns)
	var bag := _column(columns)
	_bag_title = _label("Your bag", 15, Color.WHITE)
	bag.add_child(_bag_title)
	bag.add_child(_label("", 13, HINT_COLOR))  # lines the lists up with the badges
	_bag_list = _list(bag)
	var mine := _column(columns)
	mine.add_child(_label("You give", 15, Color.WHITE))
	_mine_badge = _label("", 13, HINT_COLOR)
	mine.add_child(_mine_badge)
	_mine_list = _list(mine)
	var theirs := _column(columns)
	_their_title = _label("", 15, Color.WHITE)
	theirs.add_child(_their_title)
	_theirs_badge = _label("", 13, HINT_COLOR)
	theirs.add_child(_theirs_badge)
	_theirs_list = _list(theirs)
	_status = _label("", 14, HINT_COLOR)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_status)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_END
	buttons.add_theme_constant_override(&"separation", 8)
	column.add_child(buttons)
	var cancel := _button("Cancel", "End the trade; nothing changes hands (Esc).")
	cancel.custom_minimum_size = Vector2(110, 36)
	cancel.pressed.connect(close)
	buttons.add_child(cancel)
	_confirm = _button("Confirm", "")
	_confirm.custom_minimum_size = Vector2(130, 36)
	_confirm.pressed.connect(_on_confirm)
	buttons.add_child(_confirm)


func open() -> void:
	_open = true
	visible = true
	InventoryPanel.hide_other_modals(self)  # one mouse panel at a time
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## Hides the panel; `notify` false = the trade already ended (no `closed`).
func close(notify: bool = true) -> void:
	if not visible:
		_open = false
		return
	_quiet = not notify
	visible = false
	_quiet = false
	if not InventoryPanel.other_modal_open(self):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED  # back to the game


func _on_visibility_changed() -> void:
	if visible or not _open:
		return
	_open = false
	if not _quiet:
		closed.emit()


## Esc closes it (before Player's Esc handling frees the mouse).
func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed(&"ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


## Rebuilds everything from the server's view (TradeRules.view_for + the
## offered items) and the bag the server last sent.
func show_view(view: Dictionary) -> void:
	_view = view
	var db := ItemDatabase.current()
	var partner: int = view.get("partner", 0)
	var partner_name := _system.name_of(partner) if partner != 0 else ""
	var mine: Dictionary = view.get("mine", {})
	var mine_items := Inventory.items_from_array(view.get("mine_items", []))
	var theirs_items := Inventory.items_from_array(view.get("theirs_items", []))
	var my_confirmed: bool = view.get("my_confirmed", false)
	var their_confirmed: bool = view.get("their_confirmed", false)
	_title.text = "Trading with %s" % partner_name
	_their_title.text = "%s gives" % partner_name
	var inventory := _system.loot.inventory
	_bag_title.text = "Your bag   %d / %d" % [inventory.size(), _system.loot.capacity]
	_clear(_bag_list)
	for item in inventory:
		var left := item.count - int(mine.get(item.uid, 0))
		if left > 0:
			_bag_list.add_child(_bag_row(item, left, mine.size() < int(view.get("max_slots", 0))
					or mine.has(item.uid), db))
	if _bag_list.get_child_count() == 0:
		_bag_list.add_child(_label("Nothing left to offer.", 13, HINT_COLOR))
	_clear(_mine_list)
	for item in mine_items:
		var held := _bag_item(item.uid)
		_mine_list.add_child(_offer_row(item, held.count if held else item.count, db))
	if mine_items.is_empty():
		_mine_list.add_child(_label("Nothing yet: offer items from your bag.", 13, HINT_COLOR))
	_clear(_theirs_list)
	for item in theirs_items:
		_theirs_list.add_child(_their_row(item, db))
	if theirs_items.is_empty():
		_theirs_list.add_child(_label("Nothing yet.", 13, HINT_COLOR))
	_badge(_mine_badge, my_confirmed)
	_badge(_theirs_badge, their_confirmed)
	var empty := mine_items.is_empty() and theirs_items.is_empty()
	_confirm.disabled = empty and not my_confirmed
	_confirm.text = "Take back" if my_confirmed else "Confirm"
	_confirm.tooltip_text = "Withdraw your confirmation." if my_confirmed \
			else "Agree to this exact trade. Any change to either side clears it."
	if empty:
		_status.text = "Offer items from your bag. Once you both confirm, the items change hands at once."
	elif my_confirmed and not their_confirmed:
		_status.text = "Waiting for %s to confirm..." % partner_name
	elif their_confirmed and not my_confirmed:
		_status.text = "%s has confirmed. Check what they give, then confirm." % partner_name
	else:
		_status.text = "Both of you confirm to trade. Any change to either side clears both confirmations."
	_status.add_theme_color_override(&"font_color", WAITING_COLOR if my_confirmed != their_confirmed else HINT_COLOR)


func _on_confirm() -> void:
	_system.confirm(not bool(_view.get("my_confirmed", false)))


func _bag_row(item: Item, left: int, can_add: bool, db: ItemDatabase) -> Control:
	var row := _row(item, left, db)
	var offered := item.count - left
	if item.count > 1:
		var one := _button("+1", "Offer one more.")
		one.disabled = not can_add
		one.pressed.connect(_system.offer.bind(item.uid, offered + 1))
		row.add_child(one)
		var all := _button("All", "Offer the whole stack.")
		all.disabled = not can_add
		all.pressed.connect(_system.offer.bind(item.uid, item.count))
		row.add_child(all)
	else:
		var add := _button("Offer", "Put it in the trade.")
		add.disabled = not can_add
		add.pressed.connect(_system.offer.bind(item.uid, 1))
		row.add_child(add)
	return row


## A row of our offer: `held` = how many the bag has of that uid.
func _offer_row(item: Item, held: int, db: ItemDatabase) -> Control:
	var row := _row(item, item.count, db)
	if held > 1:
		var less := _button("-", "Offer one fewer.")
		less.disabled = item.count <= 1
		less.pressed.connect(_system.offer.bind(item.uid, item.count - 1))
		row.add_child(less)
		var more := _button("+", "Offer one more.")
		more.disabled = item.count >= held
		more.pressed.connect(_system.offer.bind(item.uid, item.count + 1))
		row.add_child(more)
	var remove := _button("Remove", "Take it back out of the trade.")
	remove.pressed.connect(_system.offer.bind(item.uid, 0))
	row.add_child(remove)
	return row


func _their_row(item: Item, db: ItemDatabase) -> Control:
	return _row(item, item.count, db)


## Icon, name in its rarity's colour (xN for a stack) and a stats tooltip.
func _row(item: Item, count: int, db: ItemDatabase) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 6)
	row.tooltip_text = _tooltip(item, db)
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	var icon := ItemIcon.for_item(item, db, ICON_SIZE)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(icon)
	var text := item.display_name(db)
	var def: ItemDatabase.ItemDef = db.items.get(item.item_id)
	if count > 1 or (def and def.is_resource()):
		text += "  x%d" % count
	var title := _label(text, 14, item.rarity_color(db))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.clip_text = true
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(title)
	return row


static func _tooltip(item: Item, db: ItemDatabase) -> String:
	var def: ItemDatabase.ItemDef = db.items.get(item.item_id)
	var lines := PackedStringArray([item.display_name(db), item.kind_text(db)])
	var use := db.augments.item_text(item.item_id, db)
	if not use.is_empty():
		lines.append(use)
	if def and not def.is_resource():
		lines.append("Gear score %d" % item.gear_score)
		lines.append_array(item.stat_lines(db))
	return "\n".join(lines)


func _bag_item(uid: int) -> Item:
	for item in _system.loot.inventory:
		if item.uid == uid:
			return item
	return null


func _badge(label: Label, confirmed: bool) -> void:
	label.text = "Confirmed" if confirmed else "Not confirmed"
	label.add_theme_color_override(&"font_color", CONFIRMED_COLOR if confirmed else HINT_COLOR)


func _column(parent: Control) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override(&"separation", 4)
	parent.add_child(box)
	return box


func _list(parent: Control) -> VBoxContainer:
	var frame := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.0, 0.0, 0.0, 0.25)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(6)
	frame.add_theme_stylebox_override(&"panel", style)
	parent.add_child(frame)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = COLUMN_HEIGHT
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	frame.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override(&"separation", 4)
	scroll.add_child(list)
	return list


func _clear(list: Control) -> void:
	for child in list.get_children():
		list.remove_child(child)
		child.queue_free()


func _button(text: String, tooltip: String) -> Button:
	var button := Button.new()
	button.text = text
	button.tooltip_text = tooltip
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(0, 28)
	return button


func _label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override(&"font_size", size)
	label.add_theme_color_override(&"font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label
