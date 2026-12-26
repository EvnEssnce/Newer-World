class_name ActionFeed
extends VBoxContainer
## What you just did, beside the crosshair (client, built in code; LootHud
## makes and fills it): "+3 Rustvein Ore", "+25 Mining XP", "Needs Mining 40."
## Newest at the bottom; each line fades out on its own. It sits right of the
## crosshair, or left of it where a box on the right (minimap, quest tracker)
## is in the way. Tuning: data/hud.cfg [action_feed].

var _seconds := 2.5
var _fade := 0.5
var _max_lines := 4
var _offset := Vector2(56.0, 0.0)
var _margin := 8.0
var _expires: Dictionary[Control, float] = {}  # line -> seconds left


func _ready() -> void:
	_seconds = Tuning.get_value("hud", "action_feed", "seconds")
	_fade = Tuning.get_value("hud", "action_feed", "fade")
	_max_lines = Tuning.get_value("hud", "action_feed", "max_lines")
	_offset = Vector2(Tuning.get_value("hud", "action_feed", "beside"),
			Tuning.get_value("hud", "action_feed", "below"))
	_margin = Tuning.get_value("hud", "action_feed", "margin")
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override(&"separation", 2)


func add_line(line: Control) -> void:
	add_child(line)
	_expires[line] = _seconds
	while _expires.size() > maxi(_max_lines, 1):
		_drop(_expires.keys()[0])


func _drop(line: Control) -> void:
	_expires.erase(line)
	line.visible = false  # out of the layout now, not at the end of the frame
	line.queue_free()


## obstacles: the boxes it keeps clear of (UI pixels).
func step(delta: float, obstacles: Array[Rect2]) -> void:
	for line: Control in _expires.keys():
		_expires[line] -= delta
		if _expires[line] <= 0.0:
			_drop(line)
		else:
			line.modulate.a = clampf(_expires[line] / maxf(_fade, 0.001), 0.0, 1.0)
	size = get_combined_minimum_size()
	position = place(size, get_parent_area_size(), _offset, obstacles, _margin)


## Where a feed `box` pixels big goes: its left edge `offset.x` right of the
## screen's middle, centred `offset.y` below it; mirrored to the left when that
## spot comes within `margin` of an obstacle or the screen's edge and the left
## one doesn't. Pure, unit tested (tests/test_action_feed.gd).
static func place(box: Vector2, screen: Vector2, offset: Vector2, obstacles: Array[Rect2],
		margin: float) -> Vector2:
	var top := screen.y * 0.5 + offset.y - box.y * 0.5
	var right := Vector2(screen.x * 0.5 + offset.x, top)
	var left := Vector2(screen.x * 0.5 - offset.x - box.x, top)
	var fits := func(at: Vector2) -> bool:
		var rect := Rect2(at, box).grow(margin)
		return rect.position.x >= 0.0 and rect.end.x <= screen.x \
				and not obstacles.any(func(other: Rect2) -> bool: return rect.intersects(other))
	return left if not fits.call(right) and fits.call(left) else right
