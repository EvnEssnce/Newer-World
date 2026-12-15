class_name TownHint
extends Label
## "<Town>: no PvP" just above the minimap while the local player stands in a
## town's safe area (data/towns.cfg [pvp], RecallSystem.safe_town_at; client
## only, drawing only: the server decides every hit). Added by
## Hud.setup_minimap.

const COLOR := Color(0.72, 0.92, 0.78)
const FONT_SIZE := 15

var _source: MapSource
var _recall: RecallSystem
var _town := -2


func setup(source: MapSource, recall: RecallSystem) -> void:
	_source = source
	_recall = recall


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_to_group(LootHud.KEEP_CLEAR_GROUP)  # the loot feed stays clear of it
	add_theme_color_override("font_color", COLOR)
	add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	add_theme_constant_override("outline_size", 5)
	add_theme_font_size_override("font_size", FONT_SIZE)
	horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var diameter := float(Tuning.get_value("minimap", "minimap", "size"))
	var right := float(Tuning.get_value("minimap", "minimap", "margin_right"))
	var bottom := float(Tuning.get_value("minimap", "minimap", "margin_bottom"))
	set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	offset_left = -right - diameter
	offset_right = -right
	offset_bottom = -bottom - diameter - 4.0
	offset_top = offset_bottom - 24.0
	visible = false


func _process(_delta: float) -> void:
	var local := _source.local_player() if _source else null
	var town := -1
	if local != null and _recall != null:
		town = _recall.safe_town_at(local.drawn_position())
	if town == _town:
		return
	_town = town
	visible = town >= 0
	if visible:
		text = "%s: no PvP" % _recall.town_names[town]
		print("[client] town safe area: %s" % _recall.town_names[town])
