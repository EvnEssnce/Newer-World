class_name NavHeight
extends RefCounted
## The walkable area's surface straight above or below a point (server, for
## EnemyNavigation.find_path). Pure: a navigation mesh's vertices and polygons
## as plain arrays, no scene, unit tested in tests/test_nav_height.gd.
##
## Why: the navmesh is baked without Recast's detail mesh (data/navigation.cfg
## [navmesh] detail_heights), so its surface can sit a metre or more off the
## ground in hollows and stream channels. Godot's path query snaps its ends to
## the nearest point in 3D, which then slides sideways down a bank; snapping
## them vertically first keeps a path's ends where the enemy and its target
## stand.

## Slack for points on a triangle's edge (barycentric units).
const EDGE_SLACK := 0.0001


## The y of the surface at (x, z) nearest `near_y`, among the polygons
## (convex, fan-triangulated) of `vertices`; only within `max_dy` of near_y.
## NAN when no polygon covers (x, z) there.
static func height_at(vertices: PackedVector3Array, polygons: Array[PackedInt32Array],
		x: float, z: float, near_y: float, max_dy: float) -> float:
	var best := NAN
	var best_dy := max_dy
	for polygon in polygons:
		if polygon.size() < 3:
			continue
		var a := vertices[polygon[0]]
		for i in range(2, polygon.size()):
			var y := triangle_height(a, vertices[polygon[i - 1]], vertices[polygon[i]], x, z)
			if is_nan(y):
				continue
			var dy := absf(y - near_y)
			if dy <= best_dy:
				best = y
				best_dy = dy
	return best


## The y of triangle a-b-c at (x, z), NAN when (x, z) is outside it (seen
## from above) or the triangle is vertical.
static func triangle_height(a: Vector3, b: Vector3, c: Vector3, x: float, z: float) -> float:
	var den := (b.z - c.z) * (a.x - c.x) + (c.x - b.x) * (a.z - c.z)
	if absf(den) < 0.000001:
		return NAN
	var u := ((b.z - c.z) * (x - c.x) + (c.x - b.x) * (z - c.z)) / den
	var v := ((c.z - a.z) * (x - c.x) + (a.x - c.x) * (z - c.z)) / den
	var w := 1.0 - u - v
	if u < -EDGE_SLACK or v < -EDGE_SLACK or w < -EDGE_SLACK:
		return NAN
	return u * a.y + v * b.y + w * c.y
