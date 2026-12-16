class_name HitDisplayQueue
extends RefCounted
## Client, drawing only: when the visible part of a hit event (World._receive_hit:
## the damage number, the hit flash, the result label) is shown.
##
## Other players and enemies are drawn [client] interpolation_delay s in the
## past on the render clock (World.render_tick), but a hit event is sent the
## tick it happens. Shown on arrival, its number pops before the remote
## attacker's swing (or projectile) visibly lands. So a hit whose attacker isn't
## the local player waits until the render clock reaches the server tick it
## happened on, at most `max_delay` s (data/network.cfg [client]
## hit_display_max_delay). The local player's own hits show at once: its swing
## is predicted and drawn at once. Counters, the respawn banner and the bots read
## the event on arrival (World._receive_hit); only the drawing waits.
## Pure: no nodes, no clock of its own (the caller passes the render tick and
## the frame's delta).

## One held hit: what World needs to show it later. `waited` = seconds held.
class Entry:
	var attacker_id := 0
	var target_id := 0
	var damage := 0.0
	var result := 0
	var tick := 0
	var waited := 0.0

	func _init(attacker: int, target: int, damage_: float, result_: int, tick_: int) -> void:
		attacker_id = attacker
		target_id = target
		damage = damage_
		result = result_
		tick = tick_


var _entries: Array[Entry] = []


## Whether a hit by `attacker_id` may wait at all: the sync is on and the
## attacker isn't the local player (a remote player, an enemy, a status's or
## zone's source that isn't us).
static func waits(attacker_id: int, local_id: int, enabled: bool) -> bool:
	return enabled and attacker_id != local_id


## Whether a hit from server tick `hit_tick` should show now: the render clock
## has reached it, it has waited `max_delay` s, or there's no render clock yet
## (render_tick < 0: before the first snapshot).
static func is_due(hit_tick: int, render_tick: float, waited: float, max_delay: float) -> bool:
	if render_tick < 0.0:
		return true
	return render_tick >= hit_tick or waited >= max_delay


## The one rule for a hit as it arrives: true = show it now, false = hold it
## (add() it, then take_due() each frame).
static func show_on_arrival(attacker_id: int, local_id: int, enabled: bool, hit_tick: int,
		render_tick: float, max_delay: float) -> bool:
	return not waits(attacker_id, local_id, enabled) \
			or is_due(hit_tick, render_tick, 0.0, max_delay)


func add(attacker_id: int, target_id: int, damage: float, result: int, tick: int) -> void:
	_entries.append(Entry.new(attacker_id, target_id, damage, result, tick))


func size() -> int:
	return _entries.size()


func clear() -> void:
	_entries.clear()


## Every held hit `delta` s older; returns (and removes) those now due, in the
## order they arrived.
func take_due(render_tick: float, delta: float, max_delay: float) -> Array[Entry]:
	var due: Array[Entry] = []
	var kept: Array[Entry] = []
	for entry in _entries:
		entry.waited += delta
		if is_due(entry.tick, render_tick, entry.waited, max_delay):
			due.append(entry)
		else:
			kept.append(entry)
	_entries = kept
	return due
