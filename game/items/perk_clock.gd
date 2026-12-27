class_name PerkClock
extends RefCounted
## What the server remembers between ticks for gear perks (PerkDefs), per
## player: when a perk with a cooldown last worked, when the guard went up
## (Second Breath), who a player keeps hitting (Stoked) and the health they
## had (Banked Fire). Never sent: what a perk does reaches the client as a
## status or a server event. Pure: the tick is passed in.

## What a hit does to a player's Stoked stacks (stoke).
enum Stoke { IGNORE, ADD, RESTART }

## peer id -> {perk id: first tick it can work again}.
var _ready_at := {}
## peer id -> the tick the guard went up; missing while it's down.
var _guard_up := {}
## peer id -> [target id, tick last hit].
var _stoked := {}
## peer id -> health fraction at the last check.
var _health := {}


## Whether perk `id` can work for `peer` now; if so it can't again for
## `cooldown_ticks`.
func use(peer: int, id: String, tick: int, cooldown_ticks: int) -> bool:
	var ready: Dictionary = _ready_at.get_or_add(peer, {})
	if tick < int(ready.get(id, tick)):
		return false
	ready[id] = tick + cooldown_ticks
	return true


## Every tick: whether the player's guard is up.
func note_guard(peer: int, blocking: bool, tick: int) -> void:
	if not blocking:
		_guard_up.erase(peer)
	elif not _guard_up.has(peer):
		_guard_up[peer] = tick


## Whether the guard went up no more than `within` ticks ago. A guard not
## noted yet went up this very tick.
func guard_is_fresh(peer: int, tick: int, within: int) -> bool:
	return tick - int(_guard_up.get(peer, tick)) <= within


## A damaging hit on `target_id`: another stack on the same target; a start
## over on a new one, but only once the old one hasn't been hit for
## `hold_ticks`, so a swing through a group doesn't keep starting over.
func stoke(peer: int, target_id: int, tick: int, hold_ticks: int) -> Stoke:
	var last: Array = _stoked.get(peer, [])
	if not last.is_empty() and last[0] != target_id and tick - int(last[1]) < hold_ticks:
		return Stoke.IGNORE
	_stoked[peer] = [target_id, tick]
	return Stoke.ADD if last.is_empty() or last[0] == target_id else Stoke.RESTART


## The target is gone: the next one hit takes its place at once.
func target_fell(target_id: int) -> void:
	for peer: int in _stoked:
		if _stoked[peer][0] == target_id:
			_stoked[peer][1] = -1000000


## Every tick: the player's health fraction. True on the tick it drops below
## `threshold` (not when it's first seen there, and not at 0).
func fell_below(peer: int, fraction: float, threshold: float) -> bool:
	var before: float = _health.get(peer, fraction)
	_health[peer] = fraction
	return fraction > 0.0 and before >= threshold and fraction < threshold


func forget(peer: int) -> void:
	for store: Dictionary in [_ready_at, _guard_up, _stoked, _health]:
		store.erase(peer)
