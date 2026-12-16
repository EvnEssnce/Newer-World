class_name MinimapPan
extends RefCounted
## The minimap dragged off you (client only, drawing only; pure, unit tested):
## with the mouse free, a left-drag on the minimap pans it at its zoom
## (MinimapMath.pan_minimap); it goes back to centring on you when the mouse
## is captured again, on reset() (a click on the re-centre mark) or after
## `pan_return` seconds (data/minimap.cfg [minimap] pan_return) without a drag.

## True while the minimap is centred on `focus` instead of on you.
var panned := false
## The world point (x, z) the minimap is centred on while panned.
var focus := Vector2.ZERO
## True between a press on the minimap and its release.
var dragging := false
## Seconds since the last drag (or its release) while panned.
var idle := 0.0


## The minimap's centre (world x, z): `here` (you) unless panned.
func centre(here: Vector2) -> Vector2:
	return focus if panned else here


func press() -> void:
	dragging = true
	idle = 0.0


func release() -> void:
	dragging = false
	idle = 0.0


## A drag of `drag` screen pixels while pressed: the first one starts the
## pan from `here` (you). The rest as MinimapMath.pan_minimap.
func drag_by(drag: Vector2, here: Vector2, square: Rect2, radius_m: float, yaw: float, scale: float) -> void:
	if not dragging or drag == Vector2.ZERO:
		return
	if not panned:
		panned = true
		focus = here
	focus = MinimapMath.pan_minimap(square, radius_m, focus, drag, yaw, scale)
	idle = 0.0


## Back to centring on you.
func reset() -> void:
	panned = false
	dragging = false
	idle = 0.0


## Once a frame: `captured` = the mouse is captured (back in the game), which
## ends a pan at once; otherwise a pan left alone for `pan_return` seconds
## ends (0 or less = never by time).
func step(delta: float, captured: bool, pan_return: float) -> void:
	if captured:
		reset()
		return
	if not panned or dragging:
		return
	idle += delta
	if pan_return > 0.0 and idle >= pan_return:
		reset()
