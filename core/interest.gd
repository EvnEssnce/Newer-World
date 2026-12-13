class_name Interest
extends RefCounted
## Interest management: which players and enemies each client's snapshots
## carry. Only what's near the viewer (horizontal distance), so the snapshot
## stays one packet however many players and camps a map holds. Pure logic,
## unit tested (tests/test_interest.gd); World uses one on the server.
##
## Hysteresis: an entity comes into view within enter_radius and stays until
## it's past exit_radius, so nothing flickers at the edge. Entities in
## `always` (the viewer itself, its party members) are always in view.
##
## Ids are peer ids for players and enemy ids (< 0) for enemies: one id space.
##
## Reliable gameplay events (hits, projectiles, zones, shock rings) use the same
## views (event_recipients): a client gets an event about something it has in
## view (or about itself), or one that happens within event_radius() of it.
## Lasting things (zones) catch up a client that joins or comes within range
## later (late_recipients).

var enter_radius := 0.0
var exit_radius := 0.0
## Meters past enter_radius within which a client still gets events by place
## (network.cfg [interest] event_margin).
var event_margin := 0.0
## Viewer peer id -> {entity id: true} in view after the last update.
var _in_view: Dictionary[int, Dictionary] = {}


func _init(enter: float = 0.0, exit: float = 0.0, margin: float = 0.0) -> void:
	enter_radius = enter
	exit_radius = maxf(enter, exit)
	event_margin = maxf(0.0, margin)


## How far (horizontal) from a client an event's place may be and still reach it.
func event_radius() -> float:
	return enter_radius + event_margin


## The viewers (peer id -> its position, in the order given) that get an event
## about `ids` (attacker, target, owner...) happening at `at`: a viewer named in
## `ids`, one that had any of them in view at its last update (itself and its
## party always are), or one within event_radius() + `extra` m of `at`
## (horizontal; `extra`: how far the thing reaches from there, e.g. a
## projectile's flight). `use_place` false = by ids only. Off (enter_radius
## 0 or less): everyone.
func event_recipients(viewers: Dictionary, ids: Array, at: Vector3, extra := 0.0,
		use_place := true) -> Array[int]:
	var result: Array[int] = []
	for viewer: int in viewers:
		if enter_radius <= 0.0 or _cares(viewer, ids) or (use_place
				and _near(viewers[viewer], at, event_radius() + maxf(0.0, extra))):
			result.append(viewer)
	return result


## Catching up on something that lasts (a zone): the viewers that
## event_recipients would pick now (same arguments) but aren't in `known` (the
## clients already told about it), in the order given. A joiner or a client that
## has just come within range gets it once; one already told never twice.
func late_recipients(viewers: Dictionary, ids: Array, at: Vector3, extra: float,
		known: Array) -> Array[int]:
	var result: Array[int] = []
	for viewer in event_recipients(viewers, ids, at, extra):
		if not known.has(viewer):
			result.append(viewer)
	return result


## The ids of `known` still among `viewers` (peer id -> position), in order: a
## client that left drops out of a lasting thing's recipient list.
static func still_present(known: Array[int], viewers: Dictionary) -> Array[int]:
	var result: Array[int] = []
	for id in known:
		if viewers.has(id):
			result.append(id)
	return result


func _cares(viewer: int, ids: Array) -> bool:
	var seen: Dictionary = _in_view.get(viewer, {})
	for id: int in ids:
		if id == viewer or seen.has(id):
			return true
	return false


## The ids of `entities` (id -> position) that `viewer` (a peer id, standing at
## viewer_pos) sees this snapshot, in the order given; remembers them for the
## next call. An enter_radius of 0 or less means everything (off).
func update(viewer: int, viewer_pos: Vector3, entities: Dictionary, always: Array = []) -> Array[int]:
	var before: Dictionary = _in_view.get(viewer, {})
	var now := {}
	var result: Array[int] = []
	for id: int in entities:
		if enter_radius <= 0.0 or id in always or _near(viewer_pos, entities[id],
				exit_radius if before.has(id) else enter_radius):
			now[id] = true
			result.append(id)
	_in_view[viewer] = now
	return result


## True if `id` was in viewer's last update.
func sees(viewer: int, id: int) -> bool:
	return _in_view.get(viewer, {}).has(id)


## A viewer left: forget what it saw.
func forget(viewer: int) -> void:
	_in_view.erase(viewer)


static func _near(a: Vector3, b: Vector3, radius: float) -> bool:
	return Vector2(a.x - b.x, a.z - b.z).length() <= radius
