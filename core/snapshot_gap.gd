class_name SnapshotGap
extends RefCounted
## Drawing a remote player or enemy whose newest snapshot sample is older than
## the render clock: a lost packet, or a crowd rotating (Interest.pick) so its
## entry rode an earlier snapshot. It carries on along its last two samples'
## velocity for at most `max_ahead` s past the newest, then holds there, so a
## skipped snapshot neither freezes it nor flips its walk to idle. Pure, unit
## tested (tests/test_snapshot_gap.gd). Drawing only.


## Velocity between two samples (`prev` at prev_time, `last` at last_time);
## zero when they're not in order.
static func velocity(prev_time: float, prev: Vector3, last_time: float, last: Vector3) -> Vector3:
	if last_time <= prev_time:
		return Vector3.ZERO
	return (last - prev) / (last_time - prev_time)


## Where to draw it at render_time (past last_time): `last` moved on by
## `velocity` for up to max_ahead s (0 or less: held at `last`). Faster than
## max_speed m/s (a respawn or teleport between the samples) it's held too.
static func position(last_time: float, last: Vector3, velocity: Vector3, render_time: float,
		max_ahead: float, max_speed: float) -> Vector3:
	if velocity.length() > max_speed:
		return last
	var ahead := clampf(render_time - last_time, 0.0, maxf(0.0, max_ahead))
	return last + velocity * ahead


## The attack tick to draw past the newest sample: a swing goes on for as long
## as the body does, so a gap doesn't freeze an enemy's wind-up. `tick`: at that
## sample (-1 = not attacking); never past the attack's last tick (`total` long).
static func attack_tick(last_time: float, tick: float, render_time: float, max_ahead: float,
		total: int, ticks_per_second: float) -> float:
	if tick < 0.0:
		return tick
	var ahead := clampf(render_time - last_time, 0.0, maxf(0.0, max_ahead))
	return maxf(tick, minf(tick + ahead * ticks_per_second, total - 1.0))
