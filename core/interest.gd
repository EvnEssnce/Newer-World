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
## Rotation (a crowd in one spot): visibility is by distance only, so nothing
## in range is ever hidden. When everything in view doesn't fit one packet
## (pick(): the byte budget), each snapshot carries the viewer itself and its
## party (every snapshot), then whatever is new in view, then whatever has
## waited max_skipped snapshots, then the nearest_players other players and
## nearest_enemies enemies, then the rest, the longest-waiting first, while it
## fits. What doesn't ride this snapshot is listed as still in view (its id),
## so the client keeps drawing it (interpolation covers the gap) and removes
## only what the server no longer lists: departures need no message of their
## own and survive a lost snapshot.

var enter_radius := 0.0
var exit_radius := 0.0
## Meters past enter_radius within which a client still gets events by place
## (network.cfg [interest] event_margin).
var event_margin := 0.0
## Rotating: the nearest other players / enemies that ride every snapshot
## (after the new and overdue ones, while they fit).
var nearest_players := 0
var nearest_enemies := 0
## Rotating: an entry skipped this many snapshots in a row goes before the
## nearest ones (0 = no such rule: plain longest-waiting order).
var max_skipped := 0
## The last pick(): entries skipped (in view, not carried). Over the run: the
## longest any entry waited (snapshots in a row skipped).
var last_skipped := 0
var longest_wait := 0
## Viewer peer id -> {entity id: true} in view after the last update.
var _in_view: Dictionary[int, Dictionary] = {}
## Viewer peer id -> {entity id: snapshots in a row it was skipped} for every
## id in view at the last pick(); _sent: the ids it has carried at least once.
var _waits: Dictionary[int, Dictionary] = {}
var _sent: Dictionary[int, Dictionary] = {}


## What one snapshot carries (pick()): `carried` (entries in it) and `skipped`
## (in view, entry left out this time: listed by id only), each in the order
## given to pick().
class Pick:
	var carried: Array[int] = []
	var skipped: Array[int] = []


func _init(enter: float = 0.0, exit: float = 0.0, margin: float = 0.0) -> void:
	enter_radius = enter
	exit_radius = maxf(enter, exit)
	event_margin = maxf(0.0, margin)


## Sets the rotation (see the top).
func set_rotation(players: int, enemies: int, skipped: int) -> void:
	nearest_players = maxi(0, players)
	nearest_enemies = maxi(0, enemies)
	max_skipped = maxi(0, skipped)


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
## viewer_pos) has in view (within enter_radius, or exit_radius if it already
## had it; plus `always`: itself and its party), in the order given; remembers
## them for the next call and for events. An enter_radius of 0 or less means
## everything (off). Nothing in range is ever left out: pick() decides which
## of them ride a snapshot.
func update(viewer: int, viewer_pos: Vector3, entities: Dictionary, always: Array = []) -> Array[int]:
	var before: Dictionary = _in_view.get(viewer, {})
	var now := {}
	var result: Array[int] = []
	for id: int in entities:
		if id in always or enter_radius <= 0.0 or _near(viewer_pos, entities[id],
				exit_radius if before.has(id) else enter_radius):
			now[id] = true
			result.append(id)
	_in_view[viewer] = now
	return result


## Which of `ids` (what update() just gave `viewer`) ride this snapshot.
## `sizes`: each id's encoded entry bytes; `skip_sizes`: the bytes its id takes
## in the skipped list (missing = 5); `fixed`: the rest of the snapshot
## (headers); `budget`: the most bytes (0 or less = off: everything rides).
## `always` (itself, its party) ride every time, past the budget if need be.
## The rest, if everything doesn't fit, in this order while it fits (one that
## doesn't is skipped, smaller ones after it may still fit): new in view
## (never carried to this viewer yet; nearest first: the client can't draw it
## before its first entry), waited max_skipped snapshots or more (longest
## first), the nearest nearest_players players and nearest_enemies enemies,
## then the rest (longest waiting first, then nearest). Remembers the waits.
func pick(viewer: int, viewer_pos: Vector3, ids: Array[int], positions: Dictionary,
		sizes: Dictionary, skip_sizes: Dictionary, fixed: int, budget: int,
		always: Array = []) -> Pick:
	var waits_before: Dictionary = _waits.get(viewer, {})
	var sent: Dictionary = _sent.get(viewer, {})
	var all_bytes := fixed
	for id in ids:
		all_bytes += int(sizes.get(id, 0))
	var chosen := {}
	if budget <= 0 or all_bytes <= budget:
		for id in ids:
			chosen[id] = true
	else:
		var total := fixed
		var others: Array[int] = []
		for id in ids:
			if id in always:
				chosen[id] = true
				total += int(sizes.get(id, 0))
			else:
				others.append(id)
				total += int(skip_sizes.get(id, 5))
		var near := _nearest_others(others, viewer_pos, positions)
		var keys := {}
		for id in others:
			var wait: int = waits_before.get(id, 0)
			var rank := 3
			if not sent.has(id):
				rank = 0
			elif max_skipped > 0 and wait >= max_skipped:
				rank = 1
			elif near.has(id):
				rank = 2
			keys[id] = [rank, 0 if rank == 0 or rank == 2 else -wait,
					_flat(viewer_pos, positions[id]), absi(id)]
		var order := others.duplicate()
		order.sort_custom(func(a: int, b: int) -> bool:
			return _before(keys[a], keys[b]))
		for id: int in order:
			var grown := total + int(sizes.get(id, 0)) - int(skip_sizes.get(id, 5))
			if grown <= budget:
				chosen[id] = true
				total = grown
	var result := Pick.new()
	var waits := {}
	for id in ids:
		if chosen.has(id):
			result.carried.append(id)
			waits[id] = 0
			sent[id] = true
		else:
			result.skipped.append(id)
			waits[id] = int(waits_before.get(id, 0)) + 1
			longest_wait = maxi(longest_wait, waits[id])
	for id: int in sent.keys():
		if not waits.has(id):
			sent.erase(id)  # left view: new again if it comes back
	_waits[viewer] = waits
	_sent[viewer] = sent
	last_skipped = result.skipped.size()
	return result


## The snapshots in a row `id` was skipped for `viewer` at the last pick() (0:
## carried, or not in view).
func wait_of(viewer: int, id: int) -> int:
	return _waits.get(viewer, {}).get(id, 0)


## The nearest_players players and nearest_enemies enemies of `ids` (a set).
func _nearest_others(ids: Array[int], viewer_pos: Vector3, positions: Dictionary) -> Dictionary:
	var by_distance := ids.duplicate()
	by_distance.sort_custom(func(a: int, b: int) -> bool:
		var da := _flat(viewer_pos, positions[a])
		var db := _flat(viewer_pos, positions[b])
		return da < db or (da == db and absi(a) < absi(b)))
	var result := {}
	var players := 0
	var enemies := 0
	for id: int in by_distance:
		if id > 0 and players < nearest_players:
			players += 1
			result[id] = true
		elif id <= 0 and enemies < nearest_enemies:
			enemies += 1
			result[id] = true
	return result


## Lexicographic order of two sort keys (arrays of numbers), smaller first.
static func _before(a: Array, b: Array) -> bool:
	for i in a.size():
		if a[i] != b[i]:
			return a[i] < b[i]
	return false


## True if `id` was in viewer's last update.
func sees(viewer: int, id: int) -> bool:
	return _in_view.get(viewer, {}).has(id)


## A viewer left: forget what it saw.
func forget(viewer: int) -> void:
	_in_view.erase(viewer)
	_waits.erase(viewer)
	_sent.erase(viewer)


static func _near(a: Vector3, b: Vector3, radius: float) -> bool:
	return _flat(a, b) <= radius


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
