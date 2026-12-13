class_name DropSpot
extends RefCounted
## Where a drop lands around a dead enemy (server): candidate points on a ring
## `scatter` m out (then a ring at half that), the first one that isn't blocked
## wins, else the body's own spot. Pure: LootSystem supplies the "blocked"
## test (a probe for colliders there and a line of sight from the body).
## Unit tested (tests/test_drop_spot.gd).


## `attempts` evenly spaced directions starting at `first_angle` (radians, from
## the server RNG), each at `distance` m from `center` horizontally, then the
## same directions at half the distance. y is `center`'s.
static func candidates(center: Vector3, first_angle: float, distance: float,
		attempts: int) -> Array[Vector3]:
	var points: Array[Vector3] = []
	var count := maxi(attempts, 1)
	for ring: float in [distance, distance * 0.5]:
		for i in count:
			var angle := first_angle + TAU * i / count
			points.append(center + Vector3(cos(angle), 0.0, sin(angle)) * ring)
	return points


## Index of the first point `is_blocked.call(point)` says is free, or -1 when
## every one is blocked (the caller then uses the body's position).
static func choose(points: Array[Vector3], is_blocked: Callable) -> int:
	for i in points.size():
		if not is_blocked.call(points[i]):
			return i
	return -1
