class_name CameraClamp
extends RefCounted
## Keeps the third-person camera out of the ground and out of the water
## (drawing only; the client's own camera). The camera sits on its arm, the
## line from the shoulder (AimRay's orbit point) back along the pitch; it is
## pulled in along that line, never lifted, so the screen centre stays on the
## aim ray. Works on the terrain's exact heights (TerrainShape), so it can't
## tunnel or touch the way a physics cast could (see Player._place_camera).
## Pure, unit tested.

## Meters between the points tested along the arm (the terrain's cells are
## 4 m, so nothing thinner than this sticks up out of it).
const STEP := 0.25
## Halvings between the last good point and the first bad one.
const REFINE := 8


## The lowest the camera may be over ground `ground` (m) and, where there is
## water there, its surface `water` (m; NAN = none): `ground_clearance` over
## the ground and `water_clearance` over the water.
static func min_height(ground: float, water: float, ground_clearance: float,
		water_clearance: float) -> float:
	var lowest := ground + ground_clearance
	if not is_nan(water):
		lowest = maxf(lowest, water + water_clearance)
	return lowest


## The lowest the camera may be at map (x, z) over terrain `shape` (its
## heights shifted by `height_offset`, the Terrain node's y): see min_height.
## The water is the nearest pond whose ground (bank and blend) reaches there,
## else a stream within its bank (TerrainShape.water_height_at): past the
## waterline the bank is higher than the surface anyway.
static func floor_on(shape: TerrainShape, height_offset: float, x: float, z: float,
		ground_clearance: float, water_clearance: float) -> float:
	var water := shape.water_height_at(x, z)
	if not is_nan(water):
		water += height_offset
	return min_height(shape.surface_height(x, z) + height_offset, water,
			ground_clearance, water_clearance)


## How far out along the arm the camera may go: from `origin` along the unit
## `direction`, at most `length` m, stopping before the first point below
## `floor_at.call(x, z)` (the lowest it may be there). 0 if the origin itself
## is below its floor.
static func arm_length(origin: Vector3, direction: Vector3, length: float,
		floor_at: Callable) -> float:
	if length <= 0.0:
		return 0.0
	if not _clear(origin, floor_at):
		return 0.0
	var good := 0.0
	var t := 0.0
	while t < length:
		t = minf(t + STEP, length)
		if not _clear(origin + direction * t, floor_at):
			var bad := t
			for n in REFINE:
				var mid := (good + bad) / 2.0
				if _clear(origin + direction * mid, floor_at):
					good = mid
				else:
					bad = mid
			return good
		good = t
	return length


static func _clear(point: Vector3, floor_at: Callable) -> bool:
	return point.y >= float(floor_at.call(point.x, point.z))
