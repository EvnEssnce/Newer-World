class_name ForgeResources
extends PanelContainer
## The station panel's side window (client only, built in code): every
## resource in the local bag with its icon, name and total count over all its
## stacks, raw materials first, then refined ones (a refining recipe's output),
## then seals and cinders (AugmentDefs), each group in tier order (rows, pure, unit tested). CraftingPanel puts it
## beside itself and calls show_bag on every refresh (the bag the server last
## sent, so a finished craft shows at once); nothing is sent.

const WIDTH := 230.0
const GROUP_NAMES: PackedStringArray = ["Raw", "Refined", "Seals and cinders"]
const ICON_SIZE := 22.0
const HEADER_COLOR := Color(0.95, 0.65, 0.35)
const NAME_COLOR := Color(0.88, 0.88, 0.9)
const COUNT_COLOR := Color.WHITE
const EMPTY_COLOR := Color(0.7, 0.72, 0.78)

var _list: VBoxContainer
var _scroll: ScrollContainer
## What the list shows now (rows' ids and counts), so an unchanged bag
## rebuilds nothing.
var _shown: Array = []


## The bag's resources as rows {id, name, count, refined, tier, def}: one per
## item id (count = Inventory.count_of), raw before refined (`refined_ids`:
## item id -> true for every refining recipe's output), seals and cinders last
## (group 0, 1, 2 = GROUP_NAMES), then by tier, then
## name. Gear is left out.
static func rows(bag: Inventory, db: ItemDatabase, refined_ids: Dictionary) -> Array:
	var result: Array = []
	var seen := {}
	for item in bag.items:
		if seen.has(item.item_id):
			continue
		var def: ItemDatabase.ItemDef = db.items.get(item.item_id)
		if def == null or not def.is_resource() or def.quest:
			continue
		seen[item.item_id] = true
		result.append({"id": item.item_id, "name": def.name, "count": bag.count_of(item.item_id),
				"refined": refined_ids.has(item.item_id), "group": 2 if def.icon in ["seal", "cinder"]
				else 1 if refined_ids.has(item.item_id) else 0, "tier": def.tier, "def": def})
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a["group"] != b["group"]:
			return a["group"] < b["group"]
		if a["tier"] != b["tier"]:
			return a["tier"] < b["tier"]
		return a["name"] < b["name"])
	return result


## Item ids a refining recipe makes (output_kind "item").
static func refined_ids_of(defs: RecipeDefs) -> Dictionary:
	var ids := {}
	for recipe: RecipeDefs.Recipe in defs.recipes.values():
		if recipe.output_kind == RecipeDefs.OUTPUT_ITEM and not recipe.output.is_empty():
			ids[recipe.output] = true
	return ids


func _ready() -> void:
	custom_minimum_size.x = WIDTH
	size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.07, 0.07, 0.95)
	style.border_color = Color(0.95, 0.6, 0.3, 0.55)
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(12)
	add_theme_stylebox_override(&"panel", style)
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 6)
	add_child(column)
	column.add_child(_label("Your materials", 16, Color.WHITE))
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(_scroll)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override(&"separation", 3)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_list)


## Shows `bag`'s resources (rows), rebuilding only when they changed; the list
## scrolls past `max_height` px.
func show_bag(bag: Inventory, db: ItemDatabase, refined_ids: Dictionary, max_height: float) -> void:
	var shown := rows(bag, db, refined_ids)
	var key := shown.map(func(row: Dictionary) -> Array: return [row["id"], row["count"]])
	if key != _shown or _list.get_child_count() == 0:
		_shown = key
		_rebuild(shown)
	_scroll.custom_minimum_size.y = minf(_list.get_combined_minimum_size().y, max_height)


func _rebuild(shown: Array) -> void:
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	if shown.is_empty():
		var empty := _label("No materials in your bag.", 13, EMPTY_COLOR)
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty.custom_minimum_size.x = WIDTH - 24.0
		_list.add_child(empty)
		return
	var group := -1
	for row: Dictionary in shown:
		if row["group"] != group:
			group = row["group"]
			var header := _label(GROUP_NAMES[group], 13, HEADER_COLOR)
			header.custom_minimum_size.y = 20
			header.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
			_list.add_child(header)
		_list.add_child(_row(row))


func _row(row: Dictionary) -> Control:
	var line := HBoxContainer.new()
	line.add_theme_constant_override(&"separation", 6)
	var def: ItemDatabase.ItemDef = row["def"]
	var icon := ItemIcon.new()
	icon.custom_minimum_size = Vector2(ICON_SIZE, ICON_SIZE)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.icon = def.icon_id()
	icon.color = ItemIcon.resource_color(def)
	icon.art = ItemIcon.art_for(def.id)
	line.add_child(icon)
	var name_label := _label(row["name"], 13, NAME_COLOR)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	line.add_child(name_label)
	var count := _label(str(row["count"]), 13, COUNT_COLOR)
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	line.add_child(count)
	return line


func _label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override(&"font_size", size)
	label.add_theme_color_override(&"font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label
