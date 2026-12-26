class_name RenderClock
extends RefCounted
## Client: the server time everyone else is drawn at (World.render_tick), a
## little in the past so there is always a newer snapshot to move toward. Pure
## (time is passed in), unit tested (tests/test_render_clock.gd).
##
## Each snapshot says how far the server's clock is behind ours as it arrives
## (our time - its server time): the trip, plus whatever held it up. The clock
## runs `delay` behind the middle of the last WINDOW of those, so one late
## snapshot (a Wi-Fi hiccup) doesn't move it. On a connection whose snapshots
## often come late it runs further behind (at most `extra_max`), just enough
## that nine in ten arrive in time; on a steady one it's `delay` exactly.
##
## It never runs backwards and never jumps for a small change: it runs up to
## MAX_SLEW faster or slower until it's right. Only a clock off by more than
## SNAP_DISTANCE (joining, the server stopped for a while) is set at once.

## Snapshots looked at (2 s at 20 a second).
const WINDOW := 40
## Which of them, sorted by lateness, must still be in time.
const LATE_SHARE := 0.9
## Seconds a snapshot in time is newer than the clock at least, over the gap
## between two snapshots.
const MARGIN := 0.02
const MAX_SLEW := 0.1
const SNAP_DISTANCE := 0.25

## Seconds behind the server on a steady connection (network.cfg [client]
## interpolation_delay).
var delay := 0.1
## Seconds more than that on an unsteady one, at most.
var extra_max := 0.0
## Seconds between two snapshots.
var interval := 0.05
## The server time drawn now, or -1 before the first snapshot.
var time := -1.0

var _offsets := PackedFloat64Array()
var _next := 0
## How far behind our own clock `time` should run.
var _target_offset := 0.0
var _last_now := 0.0


func _init(base_delay := 0.1, most_extra := 0.0, snapshot_interval := 0.05) -> void:
	delay = base_delay
	extra_max = most_extra
	interval = snapshot_interval


func has_started() -> bool:
	return time >= 0.0


## A snapshot stamped `server_time` arrived at `now` (our clock, seconds).
func note_snapshot(server_time: float, now: float) -> void:
	if _offsets.size() < WINDOW:
		_offsets.append(now - server_time)
	else:
		_offsets[_next] = now - server_time
	_next = (_next + 1) % WINDOW
	var sorted := _offsets.duplicate()
	sorted.sort()
	var middle := sorted[sorted.size() / 2]
	var late := sorted[mini(sorted.size() - 1, floori(sorted.size() * LATE_SHARE))]
	_target_offset = middle + clampf(late - middle + interval + MARGIN, delay, delay + extra_max)
	if not has_started():
		_last_now = now
		time = maxf(0.0, now - _target_offset)


## Our clock reads `now`: moves the drawn time on.
func step(now: float) -> void:
	if not has_started():
		return
	var passed := maxf(0.0, now - _last_now)
	_last_now = now
	var target := maxf(0.0, now - _target_offset)
	var off := target - (time + passed)
	if absf(off) > SNAP_DISTANCE:
		time = target
	else:
		time += passed + clampf(off, -MAX_SLEW * passed, MAX_SLEW * passed)


## Seconds it runs further behind than `delay` now.
func extra() -> float:
	if _offsets.is_empty():
		return 0.0
	var sorted := _offsets.duplicate()
	sorted.sort()
	return _target_offset - sorted[sorted.size() / 2] - delay
