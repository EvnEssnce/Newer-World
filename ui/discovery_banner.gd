class_name DiscoveryBanner
extends Control
## "Discovered: <place>" under the region banner when the local player finds a
## place (JournalSystem.found; client only, built in code). Finds that come
## together wait their turn.

const NAME_COLOR := Color(0.9, 0.95, 1.0)
const NAME_SIZE := 28
const SMALL_SIZE := 14
## Its middle, as a fraction of the screen height (the region banner's is 0.2).
const HEIGHT_FRACTION := 0.31

var _journal: JournalSystem
## [name, xp] waiting; the first is showing while _age >= 0.
var _waiting: Array[Array] = []
var _age := -1.0


func setup(journal: JournalSystem) -> void:
	_journal = journal
	journal.found.connect(_on_found)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _on_found(category: String, id: String, xp: int) -> void:
	if category == JournalDefs.PLACES:
		_waiting.append([JournalSystem.entry_name(category, id), xp])


func _process(delta: float) -> void:
	if _waiting.is_empty():
		return
	_age = maxf(_age, 0.0) + delta
	if _age > _journal.defs.banner_hold + _journal.defs.banner_fade * 2.0:
		_waiting.pop_front()
		_age = -1.0
	queue_redraw()


func _draw() -> void:
	if _waiting.is_empty():
		return
	var a := RegionBanner.alpha_at(_age, _journal.defs.banner_hold, _journal.defs.banner_fade)
	if a <= 0.0:
		return
	var font := ThemeDB.fallback_font
	var y := size.y * HEIGHT_FRACTION
	var width := font.get_string_size(_waiting[0][0], HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_SIZE).x + 120.0
	draw_rect(Rect2((size.x - width) / 2.0, y - 36.0, width, 74.0), Color(0, 0, 0, 0.32 * a))
	_line(font, y - 16.0, "DISCOVERED", SMALL_SIZE, Color(JournalSystem.COLOR, a))
	_line(font, y + 12.0, _waiting[0][0], NAME_SIZE, Color(NAME_COLOR, a))
	_line(font, y + 31.0, "+%d XP" % _waiting[0][1], SMALL_SIZE, Color(ProgressionSystem.XP_COLOR, a))


func _line(font: Font, y: float, text: String, font_size: int, color: Color) -> void:
	draw_string_outline(font, Vector2(0, y), text, HORIZONTAL_ALIGNMENT_CENTER, size.x, font_size, 5,
			Color(0, 0, 0, 0.8 * color.a))
	draw_string(font, Vector2(0, y), text, HORIZONTAL_ALIGNMENT_CENTER, size.x, font_size, color)
