class_name InventoryPanel
extends Control
## The inventory (I, client only, built in code). Left column (~a quarter of
## the window): your equipped gear, one detailed card per equip slot (the
## item's name in its rarity colour, rarity, tier, gear score, Crafted, its
## primary stat, every affix and its perk; a Take off button; "Empty" for an
## empty slot), then what your gear adds up to (armor and its damage
## reduction, bonuses). Right: the bag in four sections (Resources, Weapons,
## Armor with the Wing Enhancements, Other for quest items: section_of; an
## empty one isn't shown), each two columns of cards, scrolling down together
## (an ItemIcon symbol, with an anvil badge and "Crafted" for
## crafted gear; name in its rarity colour, tier, gear score, perk, how it
## compares with what you wear, affixes included, Equip and a Salvage... menu
## with what salvaging gives back and Discard, or which class it's for); hover
## a card for every stat, beside what you wear now. Double-click a bag card to
## equip it, an equipped one to take it off; or drag it across (the slot it
## goes in lights up). The slot shows the change under way, then flashes. The sections, the filters (item type, class) and the
## sort (within each section) only change what this panel shows, never the
## server's bag: its slots are shared by every section. Shows what the server last
## sent (LootSystem.inventory / equipment), so it always shows the real gear;
## the server checks every request.

## Largest the window gets. A smaller viewport gets the viewport minus
## SCREEN_MARGIN on each side, and the panel scrolls only then.
const MAX_PANEL_SIZE := Vector2(1560, 840)
const MIN_PANEL_SIZE := Vector2(360, 260)
const SCREEN_MARGIN := 20.0
## Narrowest a bag card gets; the bag uses as many columns as fit, up to MAX_COLUMNS.
const CARD_MIN_WIDTH := 360.0
const MAX_COLUMNS := 2
## The equipped column's share of the window's inner width, and its narrowest (px).
const EQUIPPED_SHARE := 0.25
const EQUIPPED_MIN_WIDTH := 240.0
## Between the equipped column and the bag (px).
const COLUMN_GAP := 10.0
const GAP := 6
## Width kept free beside the bag for the scroll bar (px), so the cards fit
## whether or not it shows.
const SCROLL_BAR_ROOM := 14.0
## Item symbols (ItemIcon), px: a bag card's height, an equipped card's.
const BAG_ICON_SIZE := 60.0
const EQUIPPED_ICON_SIZE := 50.0
## Panel border + content margin, each side.
const PANEL_PADDING := 14.0
const HINT_COLOR := Color(0.75, 0.75, 0.8)
const STAT_COLOR := Color(0.88, 0.88, 0.9)
const BETTER_COLOR := Color(0.5, 0.95, 0.55)
const WORSE_COLOR := Color(1.0, 0.5, 0.45)
const EQUIPPED_COLOR := Color(0.5, 0.95, 0.55)
## A comparison tooltip's column width (px).
const TOOLTIP_WIDTH := 280.0
## How long the panel's own notice line stays (s), and a changed slot's flash.
const NOTICE_SECONDS := 5.0
const FLASH_SECONDS := 1.2
const SECTION_COLOR := Color(0.55, 0.75, 0.9)
const CARD_COLOR := Color(0.12, 0.13, 0.16)
## A slot card lit up: where the dragged item goes, and the flash of a change.
const DROP_COLOR := Color(0.2, 0.34, 0.24)
## The gear Salvage... menu's entries.
const MENU_SALVAGE := 0
const MENU_DISCARD := 1

## The bag's sections, in the order shown.
enum Section { RESOURCES, WEAPONS, ARMOR, OTHER }
const SECTION_NAMES := ["Resources", "Weapons", "Armor", "Other"]

enum Sort { NEWEST, TYPE, GEAR_SCORE, RARITY }
const SORT_NAMES := ["Newest", "Type", "Gear score", "Rarity"]

var _loot: LootSystem
var _hint: Label
var _db: ItemDatabase
var _panel: PanelContainer
var _title: Label
var _equipped: VBoxContainer
## The equipped column (its width set by _fit).
var _equipped_column: VBoxContainer
var _totals: Label
var _bag_header: Label
## The last notice ("Equipped X.", a refusal), beside the bag's header: the
## feed is behind this panel.
var _notice: Label
var _notice_left := 0.0
## The gear change under way: its slot ("" = none), text, length and time so far (s).
var _change_slot := ""
var _change_text := ""
var _change_seconds := 1.0
var _change_elapsed := 0.0
var _change_bar: ProgressBar
## Equip slot -> its card (refresh).
var _slot_cards: Dictionary[String, ItemCard] = {}
## A title and a grid of cards per section shown (refresh).
var _bag: VBoxContainer
var _columns := MAX_COLUMNS
## Every bag card's width (px): the bag's columns equal and fixed (_fit).
var _card_width := CARD_MIN_WIDTH
var _type_picker: OptionButton
var _class_picker: OptionButton
## Item slot (ItemDatabase.SLOTS) shown, "" = every type.
var _type_filter := ""
## Class id whose items are shown (armor + its weapons and Wing Enhancements), "" = all.
var _class_filter := ""
var _sort: int = Sort.NEWEST
## Class id -> its weapon ids, and -> its display name (every class with a data file).
var _class_weapons := {}
var _class_names := {}


func setup(loot: LootSystem, db: ItemDatabase) -> void:
	_loot = loot
	_db = db


func _ready() -> void:
	visible = false
	add_to_group(&"modal_ui")  # Player won't capture the mouse while it's open
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP  # clicks don't reach the game
	for class_id in ClassDef.all_ids():
		var class_def := ClassDef.for_id(class_id)
		if class_def:
			_class_weapons[class_id] = class_def.weapons
			_class_names[class_id] = class_def.display_name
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
	style.bg_color = Color(0.07, 0.08, 0.1)
	style.border_color = Color(0.55, 0.75, 0.9, 0.8)
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(PANEL_PADDING - 2.0)
	_panel.add_theme_stylebox_override(&"panel", style)
	add_child(_panel)

	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 6)
	_panel.add_child(column)
	column.add_child(_header_row())
	# Equipped on the left, the bag on the right; each scrolls on its own.
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override(&"separation", roundi(COLUMN_GAP))
	column.add_child(body)
	_equipped_column = VBoxContainer.new()
	_equipped_column.add_theme_constant_override(&"separation", 5)
	body.add_child(_equipped_column)
	_equipped_column.add_child(_label("Equipped", 15, SECTION_COLOR))
	var equipped_scroll := _scroll()
	for area: Control in [_equipped_column, equipped_scroll]:
		_drop_area(area, _can_drop_on_gear.bind(""), _drop_on_gear.bind(""))
	_equipped_column.add_child(equipped_scroll)
	var equipped_list := VBoxContainer.new()
	equipped_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	equipped_list.add_theme_constant_override(&"separation", 5)
	equipped_scroll.add_child(equipped_list)
	_equipped = VBoxContainer.new()
	_equipped.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_equipped.add_theme_constant_override(&"separation", GAP - 2)
	equipped_list.add_child(_equipped)
	_totals = _label("", 13, STAT_COLOR)
	_totals.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	equipped_list.add_child(_totals)
	var bag_column := VBoxContainer.new()
	bag_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bag_column.add_theme_constant_override(&"separation", 5)
	body.add_child(bag_column)
	_bag_header = _label("Bag", 15, SECTION_COLOR)
	_notice = _label("", 14, LootHud.NOTICE_COLOR)
	_notice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_notice.clip_text = true
	var bag_top := HBoxContainer.new()
	bag_top.add_child(_bag_header)
	bag_top.add_child(_notice)
	bag_column.add_child(bag_top)
	var bag_scroll := _scroll()
	for area: Control in [bag_column, bag_scroll]:
		_drop_area(area, _can_drop_on_bag, _drop_on_bag)
	bag_column.add_child(bag_scroll)
	_bag = VBoxContainer.new()
	_bag.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bag.add_theme_constant_override(&"separation", 5)
	bag_scroll.add_child(_bag)
	_hint = _label(_hint_text(), 12, HINT_COLOR)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_hint)
	resized.connect(_fit)
	_fit()


## Title, then the bag filters and sort (built once; they keep their choice).
func _header_row() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 8)
	_title = _label("", 20, Color.WHITE)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.clip_text = true
	row.add_child(_title)
	row.add_child(_label("Show", 13, HINT_COLOR))
	_type_picker = _picker("Show only one kind of item.")
	_type_picker.add_item("All types")
	_type_picker.set_item_metadata(0, "")
	for slot in ItemDatabase.ITEM_SLOTS:
		_type_picker.add_item(_slot_plural(slot))
		_type_picker.set_item_metadata(_type_picker.item_count - 1, slot)
	_type_picker.item_selected.connect(func(index: int) -> void:
		_type_filter = _type_picker.get_item_metadata(index)
		refresh())
	row.add_child(_type_picker)
	_class_picker = _picker("Show only what one class can use: its weapons and Wing Enhancements, and armor (any class wears it).")
	_class_picker.add_item("All classes")
	_class_picker.set_item_metadata(0, "")
	for class_id: String in _class_names:
		_class_picker.add_item(_class_names[class_id])
		_class_picker.set_item_metadata(_class_picker.item_count - 1, class_id)
	_class_picker.item_selected.connect(func(index: int) -> void:
		_class_filter = _class_picker.get_item_metadata(index)
		refresh())
	row.add_child(_class_picker)
	row.add_child(_label("Sort", 13, HINT_COLOR))
	var sort_picker := _picker("Order of the bag (equal items: newest first).")
	for sort_name: String in SORT_NAMES:
		sort_picker.add_item(sort_name)
	sort_picker.item_selected.connect(func(index: int) -> void:
		_sort = index
		refresh())
	row.add_child(sort_picker)
	return row


## Sizes the window to the viewport (up to MAX_PANEL_SIZE) and the grids to the window.
func _fit() -> void:
	if _panel == null:
		return
	var room := size - Vector2.ONE * SCREEN_MARGIN * 2.0
	var panel_size := room.min(MAX_PANEL_SIZE).max(MIN_PANEL_SIZE)
	_panel.offset_left = -panel_size.x / 2.0
	_panel.offset_right = panel_size.x / 2.0
	_panel.offset_top = -panel_size.y / 2.0
	_panel.offset_bottom = panel_size.y / 2.0
	var inner := panel_size.x - PANEL_PADDING * 2.0
	var left := equipped_width(inner)
	_equipped_column.custom_minimum_size.x = left
	var bag_inner := inner - left - COLUMN_GAP - SCROLL_BAR_ROOM
	_columns = bag_columns(bag_inner)
	_card_width = card_width(bag_inner, _columns, GAP)
	for grid in _bag.get_children():
		if grid is GridContainer:
			(grid as GridContainer).columns = _columns
			for card: Control in grid.get_children():
				card.custom_minimum_size.x = _card_width


## The equipped column's width (px) in a window `inner` px wide inside:
## EQUIPPED_SHARE of it, never under EQUIPPED_MIN_WIDTH (whole pixels).
static func equipped_width(inner: float) -> float:
	return maxf(EQUIPPED_MIN_WIDTH, floorf(inner * EQUIPPED_SHARE))


## How many bag columns fit `bag_inner` px: as many CARD_MIN_WIDTH cards as
## fit, 1 to MAX_COLUMNS.
static func bag_columns(bag_inner: float) -> int:
	return clampi(floori((bag_inner + GAP) / (CARD_MIN_WIDTH + GAP)), 1, MAX_COLUMNS)


## One bag card's width: `inner` px shared by `columns` equal columns with
## `gap` px between them (whole pixels), so the columns never change with
## what the cards say.
static func card_width(inner: float, columns: int, gap: float) -> float:
	var count := maxi(1, columns)
	return maxf(1.0, floorf((inner - gap * (count - 1)) / count))


## The keys as bound (InputActions).
static func _hint_text() -> String:
	return "Double-click or drag an item to equip it or take it off; hover for all its stats. Personal loot: only you see your drops; walk up and press %s. Changing gear takes a moment (you can walk, not fight). %s or Esc closes." % [
			InputActions.key_label(&"pickup"), InputActions.key_label(&"toggle_inventory")]


func toggle() -> void:
	visible = not visible
	if visible:
		_hint.text = _hint_text()
		hide_other_modals(self)
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		refresh()
	else:
		get_viewport().gui_cancel_drag()
	if not visible and not other_modal_open(self):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED  # back to the game


## True while a mouse panel (modal_ui group) other than `panel` is visible.
static func other_modal_open(panel: Node) -> bool:
	for node in panel.get_tree().get_nodes_in_group(&"modal_ui"):
		if node != panel and node is CanvasItem and (node as CanvasItem).visible:
			return true
	return false


## Closes every other mouse panel (I and K never show together). The mouse
## stays free, since `panel` is opening.
static func hide_other_modals(panel: Node) -> void:
	for node in panel.get_tree().get_nodes_in_group(&"modal_ui"):
		if node != panel and node is CanvasItem:
			(node as CanvasItem).visible = false


## Esc closes the panel like I (before Player's Esc handling frees the mouse).
func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed(&"ui_cancel"):
		toggle()
		get_viewport().set_input_as_handled()


func refresh() -> void:
	if _bag == null or not visible:
		return
	for grid in [_equipped, _bag]:
		for child in grid.get_children():
			grid.remove_child(child)
			child.queue_free()
	var curve := GearScore.current()
	var stats := _loot.equipment.stats(_db, curve.average_weights)
	_title.text = "Inventory   %d / %d        Gear score %d" % [
			_loot.inventory.size(), _loot.capacity, roundi(stats.average_gear_score)]
	var local_class := _loot.local_class()
	for i in _class_picker.item_count:
		var class_id: String = _class_picker.get_item_metadata(i)
		if not class_id.is_empty():
			_class_picker.set_item_text(i, _class_names[class_id] + (
					" (you)" if local_class and local_class.id == class_id else ""))

	_change_bar = null
	_slot_cards.clear()
	for equip_slot in Equipment.SLOTS:
		var card := _equipped_card(equip_slot)
		_slot_cards[equip_slot] = card
		_equipped.add_child(card)
	_mark_drop_slot()
	_totals.text = _totals_text(stats, curve)

	var items := _loot.inventory
	var shown := bag_view(items, _db, _type_filter, _class_filter, _class_weapons, _sort)
	_bag_header.text = "Bag" if shown.size() == items.size() else "Bag   (showing %d of %d)" % [
			shown.size(), items.size()]
	if items.is_empty():
		_bag.add_child(_label("Nothing yet. Defeat enemies to find gear.", 14, HINT_COLOR))
	elif shown.is_empty():
		_bag.add_child(_label("Nothing matches the filters.", 14, HINT_COLOR))
	var sections := by_section(shown, _db)
	for section in sections.size():
		if sections[section].is_empty():
			continue
		_bag.add_child(_label("%s   %d" % [SECTION_NAMES[section], sections[section].size()], 14,
				SECTION_COLOR))
		var grid := _grid(_columns)
		_bag.add_child(grid)
		for item: Item in sections[section]:
			grid.add_child(_item_card(item))


## The bag as the panel shows it: the items that match the filters, in `sort`
## order (Sort; ties and NEWEST: newest first, i.e. last in `items`).
## `slot` "" = any type; `class_id` "" = any class, else armor plus that
## class's weapons and Wing Enhancements (`class_weapons`: class id -> weapon ids).
static func bag_view(items: Array[Item], db: ItemDatabase, slot: String, class_id: String,
		class_weapons: Dictionary, sort: int) -> Array[Item]:
	var entries: Array = []  # [item, its index in items]
	for i in items.size():
		var def: ItemDatabase.ItemDef = db.items.get(items[i].item_id)
		if not slot.is_empty() and (def == null or def.slot != slot):
			continue
		if not class_id.is_empty() and not fits_class(def, class_id,
				class_weapons.get(class_id, PackedStringArray())):
			continue
		entries.append([items[i], i])
	entries.sort_custom(func(a: Array, b: Array) -> bool:
		var order := _order(a[0], b[0], db, sort)
		return order < 0 if order != 0 else a[1] > b[1])
	var shown: Array[Item] = []
	for entry in entries:
		shown.append(entry[0])
	return shown


## The bag section an item belongs in: quest items (and items this client
## doesn't know) under Other, every worn piece but weapons under Armor.
static func section_of(def: ItemDatabase.ItemDef) -> Section:
	if def == null or def.quest:
		return Section.OTHER
	if def.is_resource():
		return Section.RESOURCES
	return Section.WEAPONS if def.slot == "weapon" else Section.ARMOR


## `items` split by section (index = Section), each in the order given.
static func by_section(items: Array[Item], db: ItemDatabase) -> Array[Array]:
	var out: Array[Array] = []
	for section in SECTION_NAMES:
		out.append([])
	for item in items:
		out[section_of(db.items.get(item.item_id))].append(item)
	return out


## Whether a class (using `class_weapons`) can use the item: armor fits any
## class; weapons and Wing Enhancements are class-locked.
static func fits_class(def: ItemDatabase.ItemDef, class_id: String,
		class_weapons: PackedStringArray) -> bool:
	if def == null:
		return false
	if not def.weapon_type.is_empty():
		return def.weapon_type in class_weapons
	if not def.class_id.is_empty():
		return def.class_id == class_id
	return true


## Negative if a goes before b, positive if after, 0 if equal for this sort.
static func _order(a: Item, b: Item, db: ItemDatabase, sort: int) -> int:
	match sort:
		Sort.TYPE:
			var def_a: ItemDatabase.ItemDef = db.items.get(a.item_id)
			var def_b: ItemDatabase.ItemDef = db.items.get(b.item_id)
			var slot_a := ItemDatabase.ITEM_SLOTS.find(def_a.slot) if def_a else 99
			var slot_b := ItemDatabase.ITEM_SLOTS.find(def_b.slot) if def_b else 99
			if slot_a != slot_b:
				return slot_a - slot_b
			var kind_a := (def_a.weapon_type + def_a.class_id) if def_a else ""
			var kind_b := (def_b.weapon_type + def_b.class_id) if def_b else ""
			if kind_a != kind_b:
				return -1 if kind_a < kind_b else 1
			return b.gear_score - a.gear_score
		Sort.GEAR_SCORE:
			return b.gear_score - a.gear_score
		Sort.RARITY:
			var rank := db.rarity_order.find(b.rarity) - db.rarity_order.find(a.rarity)
			return rank if rank != 0 else b.gear_score - a.gear_score
	return 0


## "Armor 84: 20% less damage from gear score 120 hits.  +42 max health ..."
func _totals_text(stats: Equipment.Stats, curve: GearScore) -> String:
	var parts := PackedStringArray()
	parts.append("Armor %d: %d%% less damage from gear score %d hits" % [roundi(stats.armor),
			roundi(curve.mitigation(stats.armor, curve.ui_attacker_gear_score) * 100.0),
			curve.ui_attacker_gear_score])
	for stat: String in stats.bonuses:
		parts.append(Item.display_stat(stat, stats.bonuses[stat]))
	return ".   ".join(parts)


## A detailed card for one equip slot: the item's name in its rarity colour
## and Take off, "Chest · Rare · Tier 2 · GS 215 · Crafted", then its stat
## lines (primary stat, every affix, the perk in the perk colour), wrapping in
## the column. An empty slot: its name and "Empty" (hover: an empty weapon slot is the
## class's plain weapon at the base gear score). Hover: the full tooltip.
func _equipped_card(equip_slot: String) -> ItemCard:
	var item := _loot.equipment.get_item(equip_slot)
	var card := _card(item.rarity_color(_db) if item else Color(0.3, 0.3, 0.35))
	card.can_drop = _can_drop_on_gear.bind(equip_slot)
	card.drop = _drop_on_gear.bind(equip_slot)
	var line := HBoxContainer.new()
	line.add_theme_constant_override(&"separation", 8)
	card.add_child(line)
	var icon := ItemIcon.for_item(item, _db, EQUIPPED_ICON_SIZE,
			"sword" if equip_slot.begins_with("weapon") else equip_slot)
	icon.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	line.add_child(icon)
	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_theme_constant_override(&"separation", 1)
	line.add_child(text)
	if item == null:
		text.add_child(_label(Equipment.SLOT_NAMES[equip_slot], 12, HINT_COLOR))
		text.add_child(_label(_empty_name(equip_slot), 14, HINT_COLOR))
		_add_change_bar(text, equip_slot)
		card.tooltip_text = ("%s is empty. %s" % [Equipment.SLOT_NAMES[equip_slot],
				_empty_slot_text(equip_slot)]).strip_edges()
		return card
	var top := HBoxContainer.new()
	top.add_theme_constant_override(&"separation", 6)
	text.add_child(top)
	var name_label := _label(item.display_name(_db), 14, item.rarity_color(_db))
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	top.add_child(name_label)
	var take_off := _button("Take off")
	_drop_area(take_off, _can_drop_on_gear.bind(equip_slot), _drop_on_gear.bind(equip_slot))
	take_off.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	take_off.pressed.connect(_loot.request_unequip.bind(equip_slot))
	top.add_child(take_off)
	var rarity_def: ItemDatabase.RarityDef = _db.rarities.get(item.rarity)
	var meta: Array[String] = [
		_bb("✓ Equipped", EQUIPPED_COLOR),
		_bb(Equipment.SLOT_NAMES[equip_slot], HINT_COLOR),
		_bb(rarity_def.name if rarity_def else item.rarity.capitalize(), item.rarity_color(_db)),
		_bb(item.tier_text(_db), HINT_COLOR),
		_bb("GS %d" % item.gear_score, STAT_COLOR),
	]
	if item.crafted:
		meta.append(_bb("Crafted", ItemIcon.CRAFTED_COLOR))
	var separator := _bb(" · ", HINT_COLOR)
	text.add_child(_rich(separator.join(meta), true))
	var perk_text := item.perk_line(_db)
	for stat_line in item.stat_lines(_db):
		var is_perk := not perk_text.is_empty() and stat_line == perk_text
		var stat_label := _label(stat_line, 12, _db.perks.color if is_perk else STAT_COLOR)
		stat_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.add_child(stat_label)
	_add_change_bar(text, equip_slot)
	card.tooltip_text = "\n".join(_item_tooltip(item))
	card.tooltip = func() -> Control:
		return _tooltip_column(item, "✓ Equipped · %s" % Equipment.SLOT_NAMES[equip_slot], EQUIPPED_COLOR)
	card.double_clicked.connect(_loot.request_unequip.bind(equip_slot))
	card.drag_data = func() -> Variant: return {"gear_slot": equip_slot}
	card.drag_preview = _drag_preview.bind(item)
	return card


## "Empty", naming the plain weapon a weapon slot falls back to.
func _empty_name(equip_slot: String) -> String:
	var index := Equipment.weapon_index(equip_slot)
	var weapons := _loadout()
	return "Empty (plain %s)" % _weapon_name(weapons[index]) \
			if index >= 0 and index < weapons.size() else "Empty"


## An empty weapon slot is the class's plain weapon at the base gear score
## (a tooltip sentence; "" for any other slot).
func _empty_slot_text(equip_slot: String) -> String:
	var index := Equipment.weapon_index(equip_slot)
	var weapons := _loadout()
	if index >= 0 and index < weapons.size():
		return "You fight with your plain %s (GS %d)." % [_weapon_name(weapons[index]),
				GearScore.current().base]
	return ""


## Two lines: name, tier and gear score (or stack count); then Crafted, its
## perk and how it compares with what it would replace (or which class it's
## for); no weapon/armor type (the icon shows it, the tooltip names it). The
## card is _card_width wide whatever it says (the name ends in "...", the
## second line clips). Hover: every stat, and the comparison stat by stat.
func _item_card(item: Item) -> Control:
	var def: ItemDatabase.ItemDef = _db.items.get(item.item_id)
	var color := item.rarity_color(_db)
	var card := _card(color)
	# A fixed width, not filling the column: every column stays the same
	# whatever the cards say (their text clips inside).
	card.size_flags_horizontal = Control.SIZE_FILL
	card.custom_minimum_size.x = _card_width
	card.can_drop = _can_drop_on_bag
	card.drop = _drop_on_bag
	var line := HBoxContainer.new()
	line.add_theme_constant_override(&"separation", 8)
	card.add_child(line)
	line.add_child(ItemIcon.for_item(item, _db, BAG_ICON_SIZE))
	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.alignment = BoxContainer.ALIGNMENT_CENTER
	text.add_theme_constant_override(&"separation", 2)
	line.add_child(text)
	var top := HBoxContainer.new()
	top.add_theme_constant_override(&"separation", 8)
	text.add_child(top)
	var name_label := _label(item.display_name(_db), 16, color)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	top.add_child(name_label)
	var resource := def != null and def.is_resource()
	top.add_child(_label("T%d · ×%d" % [item.tier(_db), item.count] if resource
			else "T%d · GS %d" % [item.tier(_db), item.gear_score], 14, HINT_COLOR))
	# Second line, one clipped rich text (so it never widens the card):
	# "Crafted" (crafted gear), its perk in the perk colour (the tooltip says
	# what it does), then the comparison or why not.
	var detail: Array[String] = []
	if item.crafted:
		detail.append(_bb("Crafted", ItemIcon.CRAFTED_COLOR))
	var perk: PerkDefs.PerkDef = _db.perks.get_perk(item.perk)
	if perk:
		detail.append(_bb(perk.name, _db.perks.color))

	var tooltip := _item_tooltip(item)
	var buttons := HBoxContainer.new()
	buttons.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	buttons.add_theme_constant_override(&"separation", 4)
	line.add_child(buttons)
	var refusal := "" if resource else _refusal(item, def)
	if resource and def.quest:
		detail.append(_bb("Quest item", QuestSystem.QUEST_COLOR))
	elif resource and not def.eat_status.is_empty():
		detail.append(_bb(Meals.item_text(def), BETTER_COLOR))
		var eat := _button("Eat")
		eat.tooltip_text = "Eat one. A new meal takes the last one's place."
		eat.pressed.connect(func() -> void: _loot.request_eat(item.uid))
		buttons.add_child(eat)
	elif resource:
		detail.append(_bb("Resource · stacks to %d" % def.max_stack, HINT_COLOR))
	elif def and refusal.is_empty():
		var compare := _comparison(item, def)
		if compare.is_empty():
			detail.append(_bb(_replaces_text(), HINT_COLOR))
		else:
			detail.append(compare[0])
		card.tooltip = _comparison_tooltip.bind(item, def)
		card.double_clicked.connect(func() -> void:
			_loot.request_equip(item.uid, _slot_for(def, "")))
		card.drag_data = func() -> Variant: return {"bag_uid": item.uid}
		card.drag_preview = _drag_preview.bind(item)
		buttons.add_child(_equip_button(item, def))
	else:
		detail.append(_bb(refusal, WORSE_COLOR))
		tooltip.append("")
		tooltip.append(refusal)
	text.add_child(_rich("  ".join(detail), false, 13))

	if resource or def == null:
		var discard := _button("Discard")
		discard.tooltip_text = "Throw it away (click twice)."
		# Two clicks: the first arms it, so one stray click can't throw anything away.
		discard.pressed.connect(func() -> void:
			if discard.text == "Discard":
				discard.text = "Sure?"
			else:
				_loot.request_discard(item.uid))
		buttons.add_child(discard)
	else:
		buttons.add_child(_salvage_menu(item))
	card.tooltip_text = "\n".join(tooltip)
	return card


## Gear's way out of the bag: a menu (two clicks, so one stray click can't
## lose a Legendary) with Salvage, naming what it gives back
## (SalvageRules.yield_of, for display: the server decides), and Discard.
func _salvage_menu(item: Item) -> MenuButton:
	var gives := SalvageRules.yield_of(item, _db, RecipeDefs.current())
	var menu := MenuButton.new()
	menu.text = "Salvage..."
	menu.flat = false
	menu.focus_mode = Control.FOCUS_NONE
	menu.add_theme_font_size_override(&"font_size", 12)
	menu.tooltip_text = "Salvage it into materials, or discard it."
	var popup := menu.get_popup()
	if gives.is_empty():
		popup.add_item("Can't be salvaged", MENU_SALVAGE)
		popup.set_item_disabled(0, true)
	else:
		popup.add_item("Salvage into %s" % SalvageRules.yield_text(gives, _db), MENU_SALVAGE)
	popup.add_item("Discard (nothing back)", MENU_DISCARD)
	popup.id_pressed.connect(func(id: int) -> void:
		if id == MENU_SALVAGE:
			_loot.request_salvage(item.uid)
		else:
			_loot.request_discard(item.uid))
	return menu


## Name, kind and gear score, then each stat line (primary, then affixes).
func _item_tooltip(item: Item) -> PackedStringArray:
	var def: ItemDatabase.ItemDef = _db.items.get(item.item_id)
	if def and def.is_resource():
		var lines_of := PackedStringArray([item.display_name(_db),
				"%s  ·  %s   ×%d" % ["Quest item" if def.quest else "Resource",
						item.tier_text(_db), item.count]])
		if not def.eat_status.is_empty():
			lines_of.append(Meals.item_text(def))
		var use := _db.augments.item_text(def.id, _db)
		if not use.is_empty():
			lines_of.append(use)
		return lines_of
	var lines := PackedStringArray([item.display_name(_db),
			"%s   Gear score %d" % [item.kind_text(_db), item.gear_score]])
	lines.append_array(item.stat_lines(_db))
	return lines


## Why your class can't equip it, naming the class it's for; "" if it can.
func _refusal(item: Item, def: ItemDatabase.ItemDef) -> String:
	if def == null:
		return "Unknown item."
	var class_def := _loot.local_class()
	if class_def == null:
		return ""
	var first_slot := "weapon_1" if def.slot == "weapon" else def.slot
	var refusal := Equipment.check(item, first_slot, _db, class_def.id, class_def.weapons)
	if refusal.is_empty():
		return ""
	var owners := PackedStringArray()
	for class_id: String in _class_names:
		if fits_class(def, class_id, _class_weapons[class_id]):
			owners.append(_class_names[class_id])
	if owners.is_empty():
		return refusal
	return "For the %s class." % " or ".join(owners)


## The Equip button; a weapon type that isn't in the loadout gets a menu of
## which weapon it replaces.
func _equip_button(item: Item, def: ItemDatabase.ItemDef) -> Control:
	var targets := _equip_targets(def)
	if targets.size() == 1:
		var equip := _button("Equip")
		equip.tooltip_text = "Equip in %s." % Equipment.SLOT_NAMES[targets[0][1]]
		equip.pressed.connect(_loot.request_equip.bind(item.uid, targets[0][1]))
		return equip
	var menu := MenuButton.new()
	menu.text = "Equip..."
	menu.flat = false
	menu.focus_mode = Control.FOCUS_NONE
	menu.add_theme_font_size_override(&"font_size", 12)
	menu.tooltip_text = "Not in your loadout: pick the weapon it replaces."
	var popup := menu.get_popup()
	for i in targets.size():
		popup.add_item(targets[i][0], i)
	popup.id_pressed.connect(func(id: int) -> void:
		_loot.request_equip(item.uid, targets[id][1]))
	return menu


## [menu text, equip slot] per way to equip it. A weapon whose type is in
## the loadout replaces that slot's; another weapon type can go in either slot
## (replacing that weapon type).
func _equip_targets(def: ItemDatabase.ItemDef) -> Array:
	if def.slot != "weapon":
		return [["Equip", def.slot]]
	var weapons := _loadout()
	var index := weapons.find(def.weapon_type)
	if index >= 0 and index < 2:
		return [["Equip", Equipment.SLOTS[index]]]
	var targets := []
	for i in mini(weapons.size(), 2):
		targets.append(["Replace %s" % _weapon_name(weapons[i]), Equipment.SLOTS[i]])
	return targets


func _replaces_text() -> String:
	var weapons := _loadout()
	var names := PackedStringArray()
	for i in mini(weapons.size(), 2):
		names.append(_weapon_name(weapons[i]))
	return "Not in your loadout: replaces your %s" % " or ".join(names)


## [one-line BBCode summary, [text, color] per change for the tooltip]: every stat that changes
## (primary stat and affixes) vs. what it would replace. An empty weapon or
## Wing slot compares with the base (100) power. [] for a weapon type that
## isn't in the loadout (its menu says what it replaces).
func _comparison(item: Item, def: ItemDatabase.ItemDef) -> Array:
	var equip_slot := def.slot
	if def.slot == "weapon":
		var index := _loadout().find(def.weapon_type)
		if index < 0 or index >= 2:
			return []
		equip_slot = Equipment.SLOTS[index]
	var worn := _loot.equipment.get_item(equip_slot)
	var old_stats := worn.stat_totals(_db) if worn else {def.primary_stat:
			def.primary_base if def.slot in ["weapon", "wings"] else 0.0}
	var changes := Item.stat_changes(item.stat_totals(_db), old_stats)
	var against := "equipped"
	if worn == null:
		against = "empty slot"
		if def.slot == "weapon":
			against = "plain %s" % _weapon_name(def.weapon_type)
	var gains := false
	var losses := false
	var lines := []
	for stat: String in changes:
		lines.append([Item.display_change(stat, changes[stat]),
				BETTER_COLOR if changes[stat] > 0.0 else WORSE_COLOR])
		gains = gains or changes[stat] > 0.0
		losses = losses or changes[stat] < 0.0
	if not gains and not losses:
		lines.append(["Same stats.", STAT_COLOR])
	# The card only shows which way it goes (a trade-off shows both arrows); the
	# tooltip has every stat.
	var arrows := ""
	if gains:
		arrows += "[color=#%s]▲[/color]" % BETTER_COLOR.to_html(false)
	if losses:
		arrows += "[color=#%s]▼[/color]" % WORSE_COLOR.to_html(false)
	if arrows.is_empty():
		arrows = "="
	return ["%s [color=#%s]vs. %s[/color]" % [arrows, HINT_COLOR.to_html(false), against],
			lines]


# --- Tooltips ---

## A bag item beside what it would replace, then what changes. Every tooltip's
## background is solid (Main._ready).
func _comparison_tooltip(item: Item, def: ItemDatabase.ItemDef) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 4)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override(&"separation", 20)
	box.add_child(columns)
	columns.add_child(_tooltip_column(item, "In your bag, not equipped", HINT_COLOR))
	var compare := _comparison(item, def)
	if compare.is_empty():
		box.add_child(_tooltip_label(_replaces_text() + ".", HINT_COLOR))
		return box
	var equip_slot := _slot_for(def, "")
	var worn := _loot.equipment.get_item(equip_slot)
	if worn:
		columns.add_child(_tooltip_column(worn, "✓ Equipped now", EQUIPPED_COLOR))
	else:
		var empty := VBoxContainer.new()
		empty.add_child(_tooltip_label("Equipped now", EQUIPPED_COLOR))
		empty.add_child(_tooltip_label(_empty_name(equip_slot), HINT_COLOR, 15))
		columns.add_child(empty)
	box.add_child(HSeparator.new())
	box.add_child(_tooltip_label("If you equip it:", Color.WHITE))
	for change: Array in compare[1]:
		box.add_child(_label(change[0], 14, change[1]))
	return box


## One item in full: `state` (is it worn?), name, kind and gear score, stats.
func _tooltip_column(item: Item, state: String, state_color: Color) -> Control:
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 2)
	column.add_child(_tooltip_label(state, state_color))
	var lines := _item_tooltip(item)
	column.add_child(_tooltip_label(lines[0], item.rarity_color(_db), 15))
	column.add_child(_tooltip_label(lines[1], HINT_COLOR))
	var perk_text := item.perk_line(_db)
	for i in range(2, lines.size()):
		var is_perk := not perk_text.is_empty() and lines[i] == perk_text
		column.add_child(_tooltip_label(lines[i], _db.perks.color if is_perk else STAT_COLOR))
	return column


func _tooltip_label(text: String, color: Color, font_size := 13) -> Label:
	var label := _label(text, font_size, color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = TOOLTIP_WIDTH
	# The tooltip is sized before its first layout: without a width the label
	# would wrap every letter and make it as tall as the screen.
	label.size.x = TOOLTIP_WIDTH
	return label


# --- Double-click and drag ---

## The equip slot an item goes in when dropped on `wanted` ("" = nowhere in
## particular, or a double-click): its own slot; a weapon whose type is in the
## loadout that type's slot; another weapon the slot asked for, else a slot
## with no weapon item, else the one in your hand.
static func equip_slot_for(def: ItemDatabase.ItemDef, wanted: String, loadout: PackedStringArray,
		worn: Equipment, in_hand: int) -> String:
	if def.slot != "weapon":
		return def.slot
	var fallback := wanted
	if Equipment.weapon_index(wanted) < 0:
		fallback = Equipment.SLOTS[clampi(in_hand, 0, 1)]
		for equip_slot: String in ["weapon_1", "weapon_2"]:
			if worn.get_item(equip_slot) == null:
				fallback = equip_slot
				break
	return Equipment.weapon_target(def.weapon_type, fallback, loadout)


func _slot_for(def: ItemDatabase.ItemDef, wanted: String) -> String:
	var local := _loot.local_player()
	return equip_slot_for(def, wanted, _loadout(), _loot.equipment,
			local.state.equipped if local else 0)


## The bag item a drag carries, if your class can equip it; else null.
func _dragged_item(data: Variant) -> Item:
	if data is Dictionary and data.has("bag_uid"):
		for item in _loot.inventory:
			if item.uid == data["bag_uid"] and _refusal(item, _db.items.get(item.item_id)).is_empty():
				return item
	return null


func _can_drop_on_gear(data: Variant, wanted: String) -> bool:
	var item := _dragged_item(data)
	_mark_drop_slot(wanted if item else "")
	return item != null


func _drop_on_gear(data: Variant, wanted: String) -> void:
	var item := _dragged_item(data)
	if item:
		_loot.request_equip(item.uid, _slot_for(_db.items[item.item_id], wanted))


func _can_drop_on_bag(data: Variant) -> bool:
	return data is Dictionary and data.has("gear_slot")


func _drop_on_bag(data: Variant) -> void:
	if _can_drop_on_bag(data):
		_loot.request_unequip(data["gear_slot"])


## Makes a plain container take drops (ItemCard has its own).
func _drop_area(area: Control, can: Callable, drop: Callable) -> void:
	# (bind puts its arguments last, so the position goes first here.)
	area.set_drag_forwarding(Callable(),
			func(_at: Vector2, data: Variant) -> bool: return can.call(data),
			func(_at: Vector2, data: Variant) -> void: drop.call(data))


func _drag_preview(item: Item) -> Control:
	var preview := _card(item.rarity_color(_db))
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 8)
	row.add_child(ItemIcon.for_item(item, _db, 36.0))
	row.add_child(_label(item.display_name(_db), 15, item.rarity_color(_db)))
	preview.add_child(row)
	return preview


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_BEGIN or what == NOTIFICATION_DRAG_END:
		_mark_drop_slot()


## Lights up the slot the item being dragged goes in (`wanted`: the slot
## under the mouse); none without a drag.
func _mark_drop_slot(wanted := "") -> void:
	if not is_inside_tree():
		return
	var item := _dragged_item(get_viewport().gui_get_drag_data()) \
			if get_viewport().gui_is_dragging() else null
	var target := _slot_for(_db.items[item.item_id], wanted) if item else ""
	for equip_slot in _slot_cards:
		_card_style(_slot_cards[equip_slot]).bg_color = DROP_COLOR if equip_slot == target else CARD_COLOR


static func _card_style(card: ItemCard) -> StyleBoxFlat:
	return card.get_theme_stylebox(&"panel") as StyleBoxFlat


# --- The change under way ---

## The server started a gear change (`seconds` long): its slot shows it.
func show_change(equip_slot: String, text: String, seconds: float) -> void:
	_change_slot = equip_slot
	_change_text = text
	_change_seconds = maxf(seconds, 0.01)
	_change_elapsed = 0.0
	refresh()


## The bag or gear changed; `before`: the gear until now. A slot with another
## item in it flashes.
func gear_changed(before: Equipment) -> void:
	var changed := changed_slots(before, _loot.equipment)
	if _change_slot in changed:
		_change_slot = ""
	refresh()
	if not visible:
		return
	for equip_slot in changed:
		var style := _card_style(_slot_cards[equip_slot])
		style.bg_color = DROP_COLOR.lightened(0.2)
		_slot_cards[equip_slot].create_tween().tween_property(style, "bg_color", CARD_COLOR, FLASH_SECONDS)


## The equip slots whose item differs. Pure.
static func changed_slots(before: Equipment, after: Equipment) -> PackedStringArray:
	var changed := PackedStringArray()
	for equip_slot in Equipment.SLOTS:
		var old := before.get_item(equip_slot)
		var new := after.get_item(equip_slot)
		if (old == null) != (new == null) or (old and old.to_dict() != new.to_dict()):
			changed.append(equip_slot)
	return changed


## A notice while the panel is open: it covers the feed.
func show_notice(text: String) -> void:
	if visible:
		_notice.text = InputActions.fill_keys(text)
		_notice_left = NOTICE_SECONDS


func _add_change_bar(text: VBoxContainer, equip_slot: String) -> void:
	if equip_slot != _change_slot:
		return
	text.add_child(_label(_change_text + "...", 13, LootHud.NOTICE_COLOR))
	_change_bar = ProgressBar.new()
	_change_bar.max_value = 1.0
	_change_bar.step = 0.0
	_change_bar.show_percentage = false
	_change_bar.custom_minimum_size.y = 6
	_change_bar.value = _change_elapsed / _change_seconds
	text.add_child(_change_bar)


func _process(delta: float) -> void:
	if _notice_left > 0.0:
		_notice_left -= delta
		if _notice_left <= 0.0:
			_notice.text = ""
	if _change_slot.is_empty():
		return
	_change_elapsed += delta
	if _change_bar:
		_change_bar.value = _change_elapsed / _change_seconds
	# Interrupted (its notice says so): the gear never changes.
	if _change_elapsed > _change_seconds + 1.0:
		_change_slot = ""
		refresh()


static func _slot_plural(slot: String) -> String:
	match slot:
		"weapon":
			return "Weapons"
		"wings":
			return "Wing Enhancements"
		"resource":
			return "Resources"
	return slot.capitalize()


func _weapon_name(weapon_type: String) -> String:
	return Tuning.get_optional("weapon_" + weapon_type, "weapon", "name", weapon_type.capitalize())


func _loadout() -> PackedStringArray:
	var local := _loot.local_player()
	return local.state.weapons if local else PackedStringArray()


## A scroll box that scrolls down only and fills the height left.
func _scroll() -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return scroll


func _grid(columns: int) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = columns
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override(&"h_separation", GAP)
	grid.add_theme_constant_override(&"v_separation", GAP - 2)
	return grid


## A card with a rarity-coloured left edge. Its tooltip covers the whole card
## (labels and boxes inside pass the hover up to it).
func _card(color: Color) -> ItemCard:
	var card := ItemCard.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style := StyleBoxFlat.new()
	style.bg_color = CARD_COLOR
	style.border_color = color
	style.border_width_left = 4
	style.set_corner_radius_all(3)
	style.content_margin_left = 8
	style.content_margin_right = 6
	style.content_margin_top = 3
	style.content_margin_bottom = 3
	card.add_theme_stylebox_override(&"panel", style)
	return card


## `text` as BBCode in `color` (its brackets escaped).
static func _bb(text: String, color: Color) -> String:
	return "[color=#%s]%s[/color]" % [color.to_html(false), text.replace("[", "[lb]")]


## One line, clipped; `wrap`: as many lines as it needs at the width it's given.
func _rich(bbcode: String, wrap := false, font_size := 12) -> RichTextLabel:
	var rich := RichTextLabel.new()
	rich.bbcode_enabled = true
	rich.text = bbcode
	rich.scroll_active = false
	# fit_content only with wrapping: on one line it would widen the card to the text.
	rich.fit_content = wrap
	rich.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wrap else TextServer.AUTOWRAP_OFF
	rich.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rich.custom_minimum_size = Vector2(1, font_size + 6)
	rich.mouse_filter = Control.MOUSE_FILTER_IGNORE  # the card shows the tooltip
	rich.add_theme_font_size_override(&"normal_font_size", font_size)
	rich.add_theme_color_override(&"default_color", STAT_COLOR)
	return rich


func _picker(tooltip: String) -> OptionButton:
	var picker := OptionButton.new()
	picker.focus_mode = Control.FOCUS_NONE
	picker.tooltip_text = tooltip
	picker.add_theme_font_size_override(&"font_size", 13)
	return picker


func _label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override(&"font_size", size)
	label.add_theme_color_override(&"font_color", color)
	return label


func _button(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override(&"font_size", 12)
	return button
