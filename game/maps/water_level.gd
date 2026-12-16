class_name WaterLevel
extends RefCounted
## Where drawing-only things meet the ponds' and streams' surfaces (client
## only; nothing here touches positions the server sends or tests against):
## a loot drop or a zone's look placed on a bed is drawn at the surface over it
## (LootDropVisual, ZoneVisual via ZoneSystem), and wading bodies ripple the
## surface (WadingSplashes). The surface is TerrainShape.water_height_at, the
## one the camera clamp uses (ponds and streams), given only where
## WaterMeshes draws water (never over a dry hollow past a pond's bank).
## Pure, unit tested.


## The height a thing resting at `y` is drawn at: the water surface `water`
## when that is above it (on a bed, under water), else `y`. NAN = no water.
static func lifted(y: float, water: float) -> float:
	if is_nan(water) or water <= y:
		return y
	return water


## Meters of water over height `y` (0 when dry or with no water: NAN).
static func depth(y: float, water: float) -> float:
	if is_nan(water):
		return 0.0
	return maxf(0.0, water - y)


## The water surface over map (x, z) of terrain `shape` (its heights shifted
## by `height_offset`, the Terrain node's y), or NAN where there is none.
static func surface_on(shape: TerrainShape, height_offset: float, x: float, z: float) -> float:
	if shape == null:
		return NAN
	var water := shape.water_height_at(x, z)
	return water + height_offset if not is_nan(water) else NAN


## `point` (a drawn spot on the ground) lifted to the water surface over it
## when it lies under water (see lifted). Unchanged without a shape.
static func lift_point(shape: TerrainShape, height_offset: float, point: Vector3) -> Vector3:
	return Vector3(point.x, lifted(point.y, surface_on(shape, height_offset, point.x, point.z)),
			point.z)


## The map's terrain shape and its height offset ([shape, offset]) from
## World/Map, or [null, 0.0] (a map without terrain, the server's tests).
static func terrain_of(world: Node) -> Array:
	var map: GameMap = world.get("map") if world else null
	if map == null or map.terrain == null:
		return [null, 0.0]
	return [map.terrain.shape(), map.terrain.global_position.y]


## Wading: a body with its feet at `feet_y` over ground `ground` (m) where the
## water surface is `water` (NAN = none) wades when the water there is at
## least `min_depth` deep and its feet are no more than `max_above` m over
## the surface (a jump or Vault across a pond doesn't ripple it).
static func is_wading(feet_y: float, ground: float, water: float, min_depth: float,
		max_above: float) -> bool:
	if is_nan(water):
		return false
	return depth(ground, water) >= min_depth and feet_y <= water + max_above


## Seconds between ripple rings for a wading body moving at `speed` m/s
## (horizontal): `idle_interval` below `min_speed` (0 = none while standing),
## else `interval` at `reference_speed`, shorter when faster and longer when
## slower (at most twice as often or half as often). 0 = no rings.
static func ring_interval(speed: float, min_speed: float, interval: float,
		reference_speed: float, idle_interval: float) -> float:
	if speed < min_speed:
		return maxf(idle_interval, 0.0)
	if interval <= 0.0:
		return 0.0
	return interval * clampf(reference_speed / maxf(speed, 0.001), 0.5, 2.0)


## One frame of a spawn timer: `timer` (s until the next one) counted down by
## `delta` while `interval` > 0. A timer at 0 or below (just started wading)
## spawns at once. Returns [new timer, how many to spawn now] (at most
## `max_per_frame`, so a long frame doesn't burst). Interval 0 = stopped: the
## timer goes back to 0, so the next start spawns at once.
static func step_timer(timer: float, delta: float, interval: float, max_per_frame := 2) -> Array:
	if interval <= 0.0:
		return [0.0, 0]
	timer -= delta
	var count := 0
	while timer <= 0.0 and count < max_per_frame:
		count += 1
		timer += interval
	if timer <= 0.0:
		timer = interval
	return [timer, count]


## A ring `age` s into its `lifetime`: Vector2(radius m, alpha). It grows from
## `size_start` to `size_end` easing out (fast, then slowing like a ripple) and
## fades from `alpha` to 0. Alpha 0 once its time is up.
static func ring_at(age: float, lifetime: float, size_start: float, size_end: float,
		alpha: float) -> Vector2:
	var t := clampf(age / maxf(lifetime, 0.001), 0.0, 1.0)
	var grow := 1.0 - pow(1.0 - t, 2.0)
	return Vector2(lerpf(size_start, size_end, grow), alpha * (1.0 - t))
