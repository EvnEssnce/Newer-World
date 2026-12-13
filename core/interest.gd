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
##
## Caps (a crowd in one spot): after the radius choice a viewer keeps at most
## max_players other players and max_enemies enemies, nearest first. Its party
## members (the other `always` players) are always kept and count first, so a
## party of 5 leaves max_players - 4 slots for strangers. One already in view
## ranks cap_margin m nearer than it is, so two near the cut-off don't swap
## places every snapshot. Then trim() is the byte guard: if the encoded
## snapshot is still over a budget, the farthest entries that aren't `always`
## go until it fits.

var enter_radius := 0.0
var exit_radius := 0.0
## Meters past enter_radius within which a client still gets events by place
## (network.cfg [interest] event_margin).
var event_margin := 0.0
## Most other players / enemies one viewer is sent (0 = no cap). Party members
## count first and are kept past it.
var max_players := 0
var max_enemies := 0
## Meters an entity already in view ranks nearer for the caps (hysteresis).
var cap_margin := 0.0
## Players / enemies the caps left out in the last update(), and entries the
## last trim() dropped (for SUMMARY net).
var last_capped_players := 0
var last_capped_enemies := 0
var last_trimmed := 0
## Viewer peer id -> {entity id: true} in view after the last update.
var _in_view: Dictionary[int, Dictionary] = {}


func _init(enter: float = 0.0, exit: float = 0.0, margin: float = 0.0) -> void:
	enter_radius = enter
	exit_radius = maxf(enter, exit)
	event_margin = maxf(0.0, margin)


## Sets the caps (see the top); 0 = no cap.
func set_caps(players: int, enemies: int, margin: float) -> void:
	max_players = maxi(0, players)
	max_enemies = maxi(0, enemies)
	cap_margin = maxf(0.0, margin)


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
## Then the caps (max_players, max_enemies; see the top).
func update(viewer: int, viewer_pos: Vector3, entities: Dictionary, always: Array = []) -> Array[int]:
	var before: Dictionary = _in_view.get(viewer, {})
	var players: Array[int] = []  # in range, not `always`
	var enemies: Array[int] = []
	var party := 0  # `always` players other than the viewer
	for id: int in entities:
		if id in always:
			if id > 0 and id != viewer:
				party += 1
		elif enter_radius <= 0.0 or _near(viewer_pos, entities[id],
				exit_radius if before.has(id) else enter_radius):
			if id > 0:
				players.append(id)
			else:
				enemies.append(id)
	var kept := {}
	last_capped_players = _keep_nearest(players, max_players > 0, max_players - party,
			viewer_pos, entities, before, kept)
	last_capped_enemies = _keep_nearest(enemies, max_enemies > 0, max_enemies,
			viewer_pos, entities, before, kept)
	var now := {}
	var result: Array[int] = []
	for id: int in entities:
		if id in always or kept.has(id):
			now[id] = true
			result.append(id)
	_in_view[viewer] = now
	return result


## Marks in `kept` the nearest `cap` of `ids` (all of them if not `capped`);
## returns how many were left out.
func _keep_nearest(ids: Array[int], capped: bool, cap: int, viewer_pos: Vector3,
		entities: Dictionary, before: Dictionary, kept: Dictionary) -> int:
	var limit := ids.size()
	var ranked := ids
	if capped and ids.size() > maxi(0, cap):
		limit = maxi(0, cap)
		ranked = ids.duplicate()
		ranked.sort_custom(func(a: int, b: int) -> bool:
			var ra := _rank(a, viewer_pos, entities, before)
			var rb := _rank(b, viewer_pos, entities, before)
			return ra < rb or (ra == rb and absi(a) < absi(b)))
	for i in limit:
		kept[ranked[i]] = true
	return ids.size() - limit


## Distance for the caps: horizontal, cap_margin less if already in view.
func _rank(id: int, viewer_pos: Vector3, entities: Dictionary, before: Dictionary) -> float:
	var d := _flat(viewer_pos, entities[id])
	return d - cap_margin if before.has(id) else d


## The byte guard: `ids` is what update() just gave `viewer`, `sizes` each
## one's encoded entry bytes, `total` the whole snapshot's. While total is over
## `budget` (0 or less = off), the farthest id that isn't in `always` goes (its
## size off the total; headers only shrink). Returns the ids kept, in order,
## and forgets the dropped ones as seen (so they must come back through the
## enter radius and the caps). last_trimmed = how many went.
func trim(viewer: int, viewer_pos: Vector3, ids: Array[int], positions: Dictionary,
		sizes: Dictionary, total: int, budget: int, always: Array = []) -> Array[int]:
	last_trimmed = 0
	if budget <= 0 or total <= budget:
		return ids
	var droppable: Array[int] = []
	for id in ids:
		if not id in always:
			droppable.append(id)
	droppable.sort_custom(func(a: int, b: int) -> bool:
		var da := _flat(viewer_pos, positions[a])
		var db := _flat(viewer_pos, positions[b])
		return da > db or (da == db and absi(a) > absi(b)))
	var dropped := {}
	for id in droppable:
		if total <= budget:
			break
		dropped[id] = true
		total -= int(sizes.get(id, 0))
	last_trimmed = dropped.size()
	var seen: Dictionary = _in_view.get(viewer, {})
	var result: Array[int] = []
	for id in ids:
		if dropped.has(id):
			seen.erase(id)
		else:
			result.append(id)
	return result


## True if `id` was in viewer's last update.
func sees(viewer: int, id: int) -> bool:
	return _in_view.get(viewer, {}).has(id)


## A viewer left: forget what it saw.
func forget(viewer: int) -> void:
	_in_view.erase(viewer)


static func _near(a: Vector3, b: Vector3, radius: float) -> bool:
	return _flat(a, b) <= radius


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
