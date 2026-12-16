class_name CraftingStation
extends RefCounted
## One placed crafting station (a Marker3D under World/Map/Stations; its kind is a
## [station_<kind>] of data/stations.cfg). Stations have no state: every machine
## builds the same list from the level, so a station's id (its marker index) is
## all the network sends. Also which station F means (`pick`), the shapes it
## collides as (`hulls`: its kind's boxes turned with the marker, every corner
## on a 1/4096 m grid so every machine builds the same collision) and where a
## bot stands to use it (`stand_spot`). Pure logic, unit tested
## (tests/test_crafting.gd).

## Collider corners are rounded to this (m), like the palisade's: the same
## shapes on every machine, whatever its float maths does in the last bits.
const GRID := 1.0 / 4096.0
## A bot's stand spot is this far (m) past a player against the collider.
const STAND_GAP := 0.25

## Its index under World/Map/Stations.
var id := 0
## Its RecipeDefs.StationDef kind id.
var kind := ""
var position := Vector3.ZERO
## Its marker's +X on the ground, unit length (x, z). Its front, the marker's
## +Z, is (-facing.y, facing.x).
var facing := Vector2(1.0, 0.0)


func _init(station_id: int = 0, station_kind: String = "", at: Vector3 = Vector3.ZERO,
		x_axis: Vector2 = Vector2(1.0, 0.0)) -> void:
	id = station_id
	kind = station_kind
	position = at
	facing = x_axis


## A marker's +X on the ground as a unit vector (x, z), from its basis: a square
## root and divisions only (no trig), so every machine gets the same numbers.
static func facing_of(basis: Basis) -> Vector2:
	var x := basis.x.x
	var z := basis.x.z
	var length := sqrt(x * x + z * z)
	return Vector2(1.0, 0.0) if length < 0.000001 else Vector2(x / length, z / length)


static func snap(value: float) -> float:
	return roundf(value / GRID) * GRID


## Where its collider shapes go: its position rounded to the grid.
func origin() -> Vector3:
	return Vector3(snap(position.x), snap(position.y), snap(position.z))


## A point in the station's own space (x along the marker's +X, z its front),
## turned with the marker, relative to `origin()` (x, z), rounded to the grid.
func turned(local: Vector2) -> Vector2:
	var front := Vector2(-facing.y, facing.x)
	var v := facing * local.x + front * local.y
	return Vector2(snap(v.x), snap(v.y))


## The convex hulls it collides as, one per box of `boxes` (its kind's
## StationDef.colliders: the station's own space, origin on the ground at the
## marker, +Z its front), relative to `origin()`: each box's four corners
## turned with the marker, at its bottom and top, all on the grid.
func hulls(boxes: Array[AABB]) -> Array[PackedVector3Array]:
	var out: Array[PackedVector3Array] = []
	for box in boxes:
		var lo := snap(box.position.y)
		var hi := snap(box.end.y)
		var points := PackedVector3Array()
		for corner: Vector2 in [Vector2(box.position.x, box.position.z), Vector2(box.end.x, box.position.z),
				Vector2(box.end.x, box.end.z), Vector2(box.position.x, box.end.z)]:
			var at := turned(corner)
			points.append(Vector3(at.x, lo, at.y))
			points.append(Vector3(at.x, hi, at.y))
		out.append(points)
	return out


## The farthest (m, horizontal) from the marker a body of `body_radius` can
## stand while touching any of `boxes` (station space): the farthest corner
## plus the radius. Within a station's range, F works from every side.
static func farthest_touch(boxes: Array[AABB], body_radius: float) -> float:
	var most := 0.0
	for box in boxes:
		for x: float in [box.position.x, box.end.x]:
			for z: float in [box.position.z, box.end.z]:
				most = maxf(most, Vector2(x, z).length())
	return most + body_radius if not boxes.is_empty() else 0.0


## The ground the boxes cover (station space, x/z): their bounding rectangle.
static func footprint(boxes: Array[AABB]) -> Rect2:
	if boxes.is_empty():
		return Rect2()
	var area := Rect2(boxes[0].position.x, boxes[0].position.z, boxes[0].size.x, boxes[0].size.z)
	for box in boxes:
		area = area.merge(Rect2(box.position.x, box.position.z, box.size.x, box.size.z))
	return area


## The spots a bot can stand at to use it (station space, x/z): in the middle
## of each side of the boxes' footprint, STAND_GAP past a body of
## `body_radius` touching it; just the marker with no boxes.
static func stand_spots(boxes: Array[AABB], body_radius: float) -> Array[Vector2]:
	var spots: Array[Vector2] = []
	if boxes.is_empty():
		spots.append(Vector2.ZERO)
		return spots
	var area := footprint(boxes)
	var lo := area.position
	var hi := area.end
	var mid := area.get_center()
	var gap := body_radius + STAND_GAP
	spots.assign([Vector2(mid.x, hi.y + gap), Vector2(mid.x, lo.y - gap), Vector2(lo.x - gap, mid.y),
			Vector2(hi.x + gap, mid.y)])
	return spots


## Bot: the stand spot (world x/z) nearest `from` (feet).
func stand_spot(boxes: Array[AABB], body_radius: float, from: Vector3) -> Vector2:
	var best := Vector2(position.x, position.z)
	var best_distance := INF
	for spot in stand_spots(boxes, body_radius):
		var at := Vector2(position.x, position.z) + turned(spot)
		var distance := at.distance_to(Vector2(from.x, from.z))
		if distance < best_distance:
			best_distance = distance
			best = at
	return best


## Whether `from` (feet) is within `reach` m of it, horizontally.
func in_reach(from: Vector3, reach: float) -> bool:
	return Vector2(from.x - position.x, from.z - position.z).length() <= reach


## Which station F means: of the stations whose kind's reach covers `feet`, the
## one nearest the crosshair (smallest angle between `aim_direction` from
## `aim_origin` and the station's middle, ~0.8 m up). -1 if none. `reach_of`:
## kind id -> reach (m).
static func pick(stations: Array[CraftingStation], reach_of: Dictionary, feet: Vector3,
		aim_origin: Vector3, aim_direction: Vector3) -> int:
	var best := -1
	var best_angle := INF
	for station in stations:
		if not station.in_reach(feet, reach_of.get(station.kind, 0.0)):
			continue
		var to := station.position + Vector3.UP * 0.8 - aim_origin
		var angle := aim_direction.angle_to(to) if to.length() > 0.001 else 0.0
		if angle < best_angle:
			best_angle = angle
			best = station.id
	return best
