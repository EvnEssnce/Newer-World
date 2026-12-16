class_name LandingDust
extends RefCounted
## A leap's landing kick-up (cosmetic, clients only; LandingDustVisual draws
## it, Player._landing_dust starts it): a ring of dust puffs blown outward
## along the ground and a few pebbles thrown up where a leaping slam lands
## (Diving Strike, Meteor Drop, Crashing Leap, Pole Vault, Guardian's Leap:
## the abilities listed in data/animations.cfg [landing_dust]).
## When it fires from the drawn state, its size from the hit radius, the puffs'
## and pebbles' directions (seeded by the player and the attack's serial, so
## every client draws the same), and their curves. Pure, unit tested
## (tests/test_landing_dust.gd). Never touches the sim, the server or snapshots.

const FILE := "animations"
const SECTION := "landing_dust"


## [landing_dust] in data/animations.cfg. Tests build their own.
class Settings:
	## Ability ids whose leap lands with dust.
	var abilities := PackedStringArray()
	## Seconds the burst lasts.
	var duration := 0.6
	## Seconds after the landing a burst may still start (a player drawn late).
	var late := 0.15
	## The hit radius (m) the sizes below are for; others scale with theirs.
	var reference_radius := 2.5
	var min_scale := 0.6
	var max_scale := 1.6
	## Ability id -> the burst's size multiplier, in place of its hit
	## radius's (a small hop with a long hitbox: Pounce).
	var sizes: Dictionary = {}
	var puff_count := 16
	## Meters from the landing point the puffs start and travel out to.
	var puff_start := 0.4
	var puff_reach := 2.8
	## Meters the puffs rise while blown out.
	var puff_rise := 0.35
	## Blob radius (m) at the start and the end.
	var puff_size_start := 0.4
	var puff_size_end := 0.95
	## Each puff's reach and size vary by up to this fraction (seeded).
	var puff_jitter := 0.25
	var pebble_count := 10
	## m/s a pebble is thrown at, and its elevation (radians) above the ground.
	var pebble_speed := 4.0
	var pebble_angle := deg_to_rad(55.0)
	var pebble_gravity := 14.0
	## Meters across a pebble.
	var pebble_size := 0.13
	var color := Color(0.78, 0.7, 0.57, 0.85)
	## How much of the ground's colour (lightened) the dust takes, 0..1.
	var ground_tint := 0.25
	var pebble_color := Color(0.32, 0.28, 0.23, 1.0)

	static func from_tuning() -> Settings:
		var s := Settings.new()
		s.abilities = PackedStringArray(Tuning.get_value(FILE, SECTION, "abilities"))
		var sizes: Dictionary = Tuning.get_value(FILE, SECTION, "sizes")
		for id in sizes:
			s.sizes[str(id)] = float(sizes[id])
		for key in ["duration", "late", "reference_radius", "min_scale", "max_scale",
				"puff_start", "puff_reach", "puff_rise", "puff_size_start", "puff_size_end",
				"puff_jitter", "pebble_speed", "pebble_gravity", "pebble_size", "ground_tint"]:
			s.set(key, float(Tuning.get_value(FILE, SECTION, key)))
		s.puff_count = int(Tuning.get_value(FILE, SECTION, "puff_count"))
		s.pebble_count = int(Tuning.get_value(FILE, SECTION, "pebble_count"))
		s.pebble_angle = deg_to_rad(float(Tuning.get_value(FILE, SECTION, "pebble_angle")))
		s.color = Tuning.get_value(FILE, SECTION, "color")
		s.pebble_color = Tuning.get_value(FILE, SECTION, "pebble_color")
		return s


static var _tuned: Settings
static var _tuned_version := -1


## The [landing_dust] settings, reloaded when Tuning.version moves.
static func tuned() -> Settings:
	if _tuned == null or _tuned_version != Tuning.version:
		_tuned_version = Tuning.version
		_tuned = Settings.from_tuning()
	return _tuned


## The ability tick its leap touches down (the dash's end, where leap_lift
## comes back to 0), or -1 for an ability with no leap.
static func landing_tick(a: AbilityParams) -> int:
	if a == null or a.leap_height <= 0.0 or a.dash_speed <= 0.0:
		return -1
	return a.dash_end_tick


## True when the drawn ability `a` at (fractional) ability tick `tick` has
## just landed and its burst isn't out yet: a listed ability, the tick at or
## past its landing, and attack `serial` not the one a burst was last fired
## for (`fired_serial`). Keyed on the serial, so a prediction replayed by a
## reconciliation (same serial) never fires twice. No more than s.late s past
## the landing (a player first drawn after it lands gets none), unless the
## frame before drew this same attack still in the air (`prev_tick`: that
## frame's tick for this serial, -1 = none), so a slow frame that jumps over
## the landing still shows it. `tps`: ticks per second.
static func fires(a: AbilityParams, tick: float, prev_tick: float, serial: int,
		fired_serial: int, s: Settings, tps: float) -> bool:
	if a == null or serial == fired_serial or not s.abilities.has(a.id):
		return false
	var landing := landing_tick(a)
	if landing < 0 or tick < landing:
		return false
	return tick <= landing + s.late * tps or (prev_tick >= 0.0 and prev_tick < landing)


## The burst's size multiplier for a hit radius of `hit_radius` m (or the
## size [landing_dust] sizes gives `ability_id`).
static func scale_for(hit_radius: float, s: Settings, ability_id := "") -> float:
	if s.sizes.has(ability_id):
		return s.sizes[ability_id]
	if s.reference_radius <= 0.0:
		return 1.0
	return clampf(hit_radius / s.reference_radius, s.min_scale, s.max_scale)


## A seed for one landing: the player and the attack's serial, the same on
## every client.
static func seed_for(peer_id: int, serial: int) -> int:
	return hash([peer_id, serial, "landing_dust"])


## `count` horizontal unit directions, evenly round with a seeded wobble.
static func puff_directions(seed: int, count: int) -> Array[Vector3]:
	return ProjectileImpact.dust_directions(seed, count)


## Per puff: x = its reach factor, y = its size factor, each within
## 1 +- jitter (seeded).
static func puff_factors(seed: int, count: int, jitter: float) -> Array[Vector2]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed + 3
	var out: Array[Vector2] = []
	for i in count:
		out.append(Vector2(1.0 + rng.randf_range(-jitter, jitter),
				1.0 + rng.randf_range(-jitter, jitter)))
	return out


## Where a puff's centre is at `t` (0..1 of the burst), from the landing
## point: blown out along `dir` fast, then slowing, rising a little.
static func puff_center(dir: Vector3, t: float, reach_factor: float, scale: float,
		s: Settings) -> Vector3:
	var travel := ProjectileImpact.dust_travel(t)
	var out := lerpf(s.puff_start, s.puff_reach * reach_factor, travel) * scale
	return dir * out + Vector3.UP * (s.puff_rise * travel * scale)


## A puff's radius (m) at `t`: growing as it spreads.
static func puff_radius(t: float, size_factor: float, scale: float, s: Settings) -> float:
	return lerpf(s.puff_size_start, s.puff_size_end, clampf(t, 0.0, 1.0)) * size_factor * scale


## `count` unit directions for pebbles: evenly round with a seeded wobble,
## each `elevation` radians (+- a quarter) above the ground.
static func pebble_directions(seed: int, count: int, elevation: float) -> Array[Vector3]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed + 2
	var start := rng.randf() * TAU
	var dirs: Array[Vector3] = []
	for i in count:
		var a := start + TAU * (i + rng.randf_range(-0.35, 0.35)) / maxi(count, 1)
		var up := clampf(elevation * rng.randf_range(0.75, 1.25), 0.05, PI / 2.0 - 0.05)
		dirs.append(Vector3(sin(a) * cos(up), sin(up), cos(a) * cos(up)))
	return dirs


## Where a pebble thrown along `dir` at `speed` m/s is `time` s after the
## landing: a ballistic arc that stops where it comes back down to the ground.
static func pebble_offset(dir: Vector3, speed: float, gravity: float, time: float) -> Vector3:
	var down_at := 2.0 * dir.y * speed / gravity if gravity > 0.0 and dir.y > 0.0 else 0.0
	var t := clampf(time, 0.0, down_at) if down_at > 0.0 else maxf(time, 0.0)
	var at := ProjectileImpact.spark_offset(dir, speed, gravity, t)
	at.y = maxf(at.y, 0.0)
	return at


## Opacity over the burst (t = 0..1): full, then fading faster; 0 from 1.
static func fade(t: float) -> float:
	return ProjectileImpact.fade(t)


## The dust's colour on ground coloured `ground` (alpha 0 = unknown: the plain
## colour): s.color with s.ground_tint of the ground, lightened, mixed in; the
## alpha stays s.color's.
static func dust_color(ground: Color, s: Settings) -> Color:
	if ground.a <= 0.0:
		return s.color
	var mixed := s.color.lerp(ground.lightened(0.2), clampf(s.ground_tint, 0.0, 1.0))
	return Color(mixed, s.color.a)


## The ground's colour (linear, as the terrain draws it) under `p` on `map`,
## its region palette mixed in; alpha 0 where there's no terrain (the test
## map). Client drawing only.
static func ground_color_at(map: GameMap, p: Vector3) -> Color:
	if map == null or map.terrain == null:
		return Color(0, 0, 0, 0)
	var shape := map.terrain.shape()
	if shape == null:
		return Color(0, 0, 0, 0)
	var ground := Vector3(p.x, shape.surface_height(p.x, p.z), p.z)
	var color := shape.triangle_color(ground, Vector3.UP)
	if not map.map_id.is_empty():
		color = map.regions().ground_color(Vector2(p.x, p.z), color, shape.bounds())
	return Color(color, 1.0)
