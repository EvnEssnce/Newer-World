class_name BotUnstick
## A --bot's errand walks (to the Forge, to a gather node) go in a straight
## line, and gather nodes, crates and walls collide: a bot that has just
## gathered a tree can stand with its next goal right behind the trunk and
## push into it for the rest of the run. While the bot is told to walk
## (`wanted` not zero) and hasn't got STUCK_DISTANCE m from where it was
## STUCK_MS ago, it sidesteps (`wanted` turned 90 degrees, the side
## alternating) for SIDESTEP_MS, then walks on. Pure: times and positions are
## passed in.

const STUCK_DISTANCE := 0.25
const STUCK_MS := 600
const SIDESTEP_MS := 400
## A call this long after the last one starts a new walk (the bot did
## something else meanwhile).
const GAP_MS := 200

var _anchor := Vector2.INF
var _anchor_msec := 0
var _sidestep_until := -1
var _side := 1.0
var _last_msec := -1
## Sidesteps taken (the client's verbose log).
var sidesteps := 0


## The move to use this tick: `wanted`, or a sidestep past what blocks it.
## `position`: the bot's x/z now.
func step(now_msec: int, position: Vector2, wanted: Vector2) -> Vector2:
	var gap := _last_msec >= 0 and now_msec - _last_msec > GAP_MS
	_last_msec = now_msec
	if wanted == Vector2.ZERO or gap:
		_anchor = Vector2.INF
		_sidestep_until = -1
	if wanted == Vector2.ZERO:
		return wanted
	if now_msec < _sidestep_until:
		return wanted.rotated(_side * PI / 2.0)
	if _anchor == Vector2.INF or position.distance_to(_anchor) >= STUCK_DISTANCE:
		_anchor = position
		_anchor_msec = now_msec
		return wanted
	if now_msec - _anchor_msec < STUCK_MS:
		return wanted
	_side = -_side
	sidesteps += 1
	_sidestep_until = now_msec + SIDESTEP_MS
	_anchor = Vector2.INF
	return wanted.rotated(_side * PI / 2.0)
