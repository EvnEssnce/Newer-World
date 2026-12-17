class_name QuestTick
extends Control
## A small box beside a quest objective, ticked when it's done (the quest log
## and the tracker; drawn in code).

const SIDE := 11.0
const BOX_COLOR := Color(0.8, 0.8, 0.8, 0.85)
const TICK_COLOR := Color(0.55, 0.9, 0.5)

var done := false


func _init() -> void:
	custom_minimum_size = Vector2(SIDE, SIDE)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var box := Rect2(Vector2(0.5, 0.5), Vector2(SIDE - 1.0, SIDE - 1.0))
	draw_rect(box, BOX_COLOR if not done else TICK_COLOR.darkened(0.3), false, 1.0)
	if done:
		draw_polyline(PackedVector2Array([Vector2(2.0, SIDE * 0.5), Vector2(SIDE * 0.42, SIDE - 2.5),
				Vector2(SIDE - 1.5, 1.5)]), TICK_COLOR, 2.0, true)
