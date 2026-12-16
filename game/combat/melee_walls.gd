class_name MeleeWalls
## Server: melee hits don't go through walls. A hitbox that touches a target
## (MeleeHitbox) only counts when a line through the world (collision layer 1:
## ground, walls, houses, the palisade, crates, trunks, rocks, gather nodes)
## runs clear from the attacker to one of a few points up the target's capsule
## (so a low crate doesn't stop a swing over it). data/combat.cfg [melee_walls].
##
## Pure: the ray itself is a Callable(from: Vector3, to: Vector3) -> bool (true =
## something on layer 1 is in the way), so tests fake it; World passes one that
## runs PhysicsDirectSpaceState3D.intersect_ray during the physics step.
## Projectiles, zones and shock rings handle walls their own way.


class Params:
	var enabled := true
	## Fraction of the attacker's body height its line starts at (the chest).
	var attacker_height := 0.7
	## Fractions of the target's body height tried, in order (first clear wins).
	var target_heights := PackedFloat32Array([0.7, 0.95, 0.4])


## One check's outcome: whether a line was clear and how many rays it cast.
class Check:
	var clear := false
	var rays := 0


static var _tuned: Params
static var _tuned_version := -1


## The real tuning (read once, again when Tuning.version moves).
static func tuned() -> Params:
	if _tuned == null or _tuned_version != Tuning.version:
		_tuned_version = Tuning.version
		_tuned = Params.new()
		_tuned.enabled = Tuning.get_value("combat", "melee_walls", "enabled")
		_tuned.attacker_height = Tuning.get_value("combat", "melee_walls", "attacker_height")
		var heights: Variant = Tuning.get_value("combat", "melee_walls", "target_heights")
		_tuned.target_heights = PackedFloat32Array(heights if heights is Array else [])
	return _tuned


## Where an attacker standing at `feet`, `body_height` tall, starts its line.
static func origin(feet: Vector3, body_height: float, params: Params) -> Vector3:
	return feet + Vector3.UP * body_height * params.attacker_height


## The points tried on a target standing at `feet`, `body_height` tall.
static func target_points(feet: Vector3, body_height: float, params: Params) -> PackedVector3Array:
	var points := PackedVector3Array()
	for fraction in params.target_heights:
		points.append(feet + Vector3.UP * body_height * clampf(fraction, 0.0, 1.0))
	return points


## Whether a line runs clear from `origin_point` (where the attack's line starts:
## the chest, or a beam's start at the hands) to any of `points` (in order,
## stopping at the first clear one). When `origin_point` isn't `chest` (a beam
## starts half a metre ahead), the chest must first see it, so a beam started
## past a wall the attacker hugs doesn't count. No points = clear.
static func check(chest: Vector3, origin_point: Vector3, points: PackedVector3Array,
		ray: Callable) -> Check:
	var result := Check.new()
	if points.is_empty():
		result.clear = true
		return result
	if chest != origin_point:
		result.rays += 1
		if ray.call(chest, origin_point):
			return result
	for point in points:
		result.rays += 1
		if not ray.call(origin_point, point):
			result.clear = true
			return result
	return result


## The ray World uses: true when something on layer 1 (the world) lies between
## `from` and `to` in `space`, skipping `exclude`. Physics step only.
static func world_ray(space: PhysicsDirectSpaceState3D, exclude: Array[RID]) -> Callable:
	return func(from: Vector3, to: Vector3) -> bool:
		return not space.intersect_ray(
				PhysicsRayQueryParameters3D.create(from, to, 1, exclude)).is_empty()
