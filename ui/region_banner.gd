class_name RegionBanner
extends Control
## "Entering <region>" across the upper middle of the screen when the local
## player crosses into another region (client only, built in code; nothing
## sent). Reads the local player's drawn position each frame and
## RegionRules.region_with_margin, so a border has a few metres of give
## (data/regions.cfg [banner] border_margin). Also shows once where you are
## when your character first appears ([banner] show_on_join). Leaving every
## region shows nothing. Under the name: "Recommended level N+" (regions.cfg
## recommended_level_min; no line without one or where it is 1); the tier and gear score band
## stay on the full map (M).

const NAME_COLOR := Color(0.98, 0.93, 0.8)
const SUB_COLOR := Color(0.82, 0.82, 0.86)
const LINE_WIDTH := 1.5
## The banner's middle, as a fraction of the screen height.
const HEIGHT_FRACTION := 0.2
const KICKER_SIZE := 15
const NAME_SIZE := 38
const SUB_SIZE := 15

var _source: MapSource
var _rules: RegionRules
var _current: RegionRules.Region
var _started := false
var _hold := 3.0
var _fade := 0.6
var _margin := 6.0
var _show_on_join := true
## The region the banner is showing and seconds since it started (-1 = none).
var _shown: RegionRules.Region
var _age := -1.0


func setup(source: MapSource) -> void:
	_source = source
	_rules = source.regions


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hold = float(Tuning.get_optional("regions", "banner", "hold", 3.0))
	_fade = maxf(float(Tuning.get_optional("regions", "banner", "fade", 0.6)), 0.01)
	_margin = float(Tuning.get_optional("regions", "banner", "border_margin", 6.0))
	_show_on_join = bool(Tuning.get_optional("regions", "banner", "show_on_join", true))


func _process(delta: float) -> void:
	if _source == null or _rules == null or _rules.regions.is_empty():
		return
	var local := _source.local_player()
	if local != null:
		var region := _rules.region_with_margin(local.drawn_position(), _current, _margin)
		if not _started:
			_started = true
			_current = region
			if _show_on_join and region != null:
				_show(region)
		elif region != _current:
			_current = region
			if region != null:
				_show(region)
	if _age >= 0.0:
		_age += delta
		if _age > _hold + _fade * 2.0:
			_age = -1.0
			_shown = null
		queue_redraw()


func _show(region: RegionRules.Region) -> void:
	_shown = region
	_age = 0.0
	Sfx.sting("region_" + region.id)
	print("[client] region: %s (%s, %s)" % [region.name, region.band_text(), region.level_text()])


## The banner's opacity `age` seconds after it started (fade in, hold, fade out).
static func alpha_at(age: float, hold: float, fade: float) -> float:
	if age < 0.0:
		return 0.0
	if age < fade:
		return age / fade
	if age < fade + hold:
		return 1.0
	return clampf(1.0 - (age - fade - hold) / fade, 0.0, 1.0)


func _draw() -> void:
	if _shown == null or _age < 0.0:
		return
	var a := alpha_at(_age, _hold, _fade)
	if a <= 0.0:
		return
	var font := ThemeDB.fallback_font
	var mid := Vector2(size.x / 2.0, size.y * HEIGHT_FRACTION)
	var width := size.x
	var name_width := font.get_string_size(_shown.name, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_SIZE).x
	var accent := Color(_shown.color, a)
	# A soft dark band behind the text so it reads over bright ground.
	var band := Rect2(Vector2(mid.x - name_width / 2.0 - 140.0, mid.y - 46.0),
			Vector2(name_width + 280.0, 86.0))
	draw_rect(band, Color(0.0, 0.0, 0.0, 0.32 * a))
	_text(font, Vector2(0.0, mid.y - 22.0), "ENTERING", KICKER_SIZE, Color(SUB_COLOR, a), width)
	_text(font, Vector2(0.0, mid.y + 16.0), _shown.name, NAME_SIZE, Color(NAME_COLOR, a), width)
	var levels := _shown.level_text()
	if not levels.is_empty():
		_text(font, Vector2(0.0, mid.y + 38.0), levels, SUB_SIZE, Color(accent, a), width)
	# A rule either side of the name, with a small diamond at each inner end.
	var gap := name_width / 2.0 + 18.0
	for side in [-1.0, 1.0]:
		var inner := Vector2(mid.x + side * gap, mid.y + 4.0)
		var outer := Vector2(mid.x + side * (gap + 90.0), mid.y + 4.0)
		draw_line(inner, outer, accent, LINE_WIDTH, true)
		var d := 4.0
		draw_colored_polygon(PackedVector2Array([inner + Vector2(-d, 0), inner + Vector2(0, -d),
				inner + Vector2(d, 0), inner + Vector2(0, d)]), accent)


func _text(font: Font, at: Vector2, text: String, font_size: int, color: Color, width: float) -> void:
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, width, font_size, 5,
			Color(0, 0, 0, 0.8 * color.a))
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, width, font_size, color)
