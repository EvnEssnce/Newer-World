class_name ProjectileImpact
extends RefCounted
## What a projectile's impact burst looks like (cosmetic, clients only; drawn
## by ProjectileImpactVisual where the server said it stopped): which style an
## end gives, its size from the kind, the sparks' directions (seeded by the
## projectile's id, so the same on every look), and the fade and flash curves.
## Pure, unit tested (tests/test_projectile_impact.gd). Tuning:
## data/projectiles.cfg [impact]; per kind `impact` / `impact_color`.

const NONE := "none"
## A hit: a flash and sparks in the kind's colour.
const SPARK := "spark"
## A wall or the ground: a dust puff with a few sparks.
const DUST := "dust"
## A bounce (Ricochet): a small spark.
const BOUNCE := "bounce"
## The event type style_for takes for a bounce (the others are Projectile.END_*).
const EVENT_BOUNCE := -1
## How far up the sparks lean from straight back along the flight (wall and
## hit both), so they read against the ground.
const SPARK_LIFT := 0.35


## [impact] in data/projectiles.cfg. Tests build their own.
class Settings:
	var size_per_hit_radius := 2.0
	var size_per_length := 0.3
	var min_size := 0.4
	var max_size := 1.6
	var spark_duration := 0.28
	var flash_scale := 1.4
	var spark_count := 8
	var spark_speed := 6.0
	## Radians.
	var spark_spread := deg_to_rad(75.0)
	var spark_gravity := 9.0
	var spark_streak := 0.06
	var dust_duration := 0.55
	var dust_count := 6
	var dust_speed := 1.6
	var dust_rise := 0.9
	var dust_color := Color(0.55, 0.5, 0.42, 0.75)
	var dust_tint := 0.2
	var bounce_scale := 0.5

	static func from_tuning() -> Settings:
		var s := Settings.new()
		for key in ["size_per_hit_radius", "size_per_length", "min_size", "max_size",
				"spark_duration", "flash_scale", "spark_speed", "spark_gravity", "spark_streak",
				"dust_duration", "dust_speed", "dust_rise", "dust_tint", "bounce_scale"]:
			s.set(key, float(Tuning.get_value(ProjectileParams.FILE, "impact", key)))
		s.spark_count = int(Tuning.get_value(ProjectileParams.FILE, "impact", "spark_count"))
		s.dust_count = int(Tuning.get_value(ProjectileParams.FILE, "impact", "dust_count"))
		s.spark_spread = deg_to_rad(float(Tuning.get_value(ProjectileParams.FILE, "impact",
				"spark_spread")))
		s.dust_color = Tuning.get_value(ProjectileParams.FILE, "impact", "dust_color")
		return s


static var _tuned: Settings
static var _tuned_version := -1


## The [impact] settings, reloaded when Tuning.version moves.
static func tuned() -> Settings:
	if _tuned == null or _tuned_version != Tuning.version:
		_tuned_version = Tuning.version
		_tuned = Settings.from_tuning()
	return _tuned


## The style for `event_type` (a Projectile.END_* reason, or EVENT_BOUNCE) of
## kind `p`: cosmetic kinds (hits=false) and impact "none" never get one; a hit
## sparks, a wall or the ground puffs dust (impact "spark"/"dust" forces one for
## both); a bounce sparks small; expiry and catching show nothing.
static func style_for(p: ProjectileParams, event_type: int) -> String:
	if not p.hits or p.impact == NONE:
		return NONE
	match event_type:
		EVENT_BOUNCE:
			return BOUNCE
		Projectile.END_HIT:
			return DUST if p.impact == DUST else SPARK
		Projectile.END_WALL:
			return SPARK if p.impact == SPARK else DUST
	return NONE


## The burst's size in meters, from the kind's hit radius and length.
static func size_for(p: ProjectileParams, s: Settings) -> float:
	return clampf(p.hit_radius * s.size_per_hit_radius + p.length * s.size_per_length,
			s.min_size, s.max_size)


## Where it's drawn: the stop point, but a ground wave's (whose position is
## release_height up) on the ground.
static func impact_point(p: ProjectileParams, at: Vector3) -> Vector3:
	if p.visual == ProjectileParams.VISUAL_WAVE:
		return at - Vector3.UP * p.release_height
	return at


## Seconds the style lasts (0 = none).
static func duration_for(style: String, s: Settings) -> float:
	match style:
		SPARK:
			return s.spark_duration
		DUST:
			return s.dust_duration
		BOUNCE:
			return s.spark_duration * s.bounce_scale
	return 0.0


## Sparks the style throws.
static func spark_count_for(style: String, s: Settings) -> int:
	match style:
		SPARK:
			return s.spark_count
		DUST:
			return s.spark_count / 2
		BOUNCE:
			return maxi(1, roundi(s.spark_count * s.bounce_scale))
	return 0


## The size multiplier of the style (a bounce is smaller).
static func scale_for(style: String, s: Settings) -> float:
	return s.bounce_scale if style == BOUNCE else 1.0


## A seed for one burst: the projectile's server id and which of its bursts
## (0 = its end, 1.. = its bounces), so every client draws the same sparks.
static func seed_for(projectile_id: int, burst: int) -> int:
	return hash([projectile_id, burst])


## The way sparks fly out: back along the flight, leaning up a little. Straight
## up for a projectile with no velocity.
static func away_from(velocity: Vector3) -> Vector3:
	if velocity.is_zero_approx():
		return Vector3.UP
	var away := -velocity.normalized() + Vector3.UP * SPARK_LIFT
	return away.normalized() if not away.is_zero_approx() else Vector3.UP


## `count` unit directions within `spread` radians of `axis`, spread evenly
## over the cone's solid angle, from `seed` (the same seed gives the same ones).
static func spark_directions(seed: int, count: int, axis: Vector3, spread: float) -> Array[Vector3]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var w := axis.normalized() if not axis.is_zero_approx() else Vector3.UP
	var u := w.cross(Vector3.UP if absf(w.y) < 0.9 else Vector3.RIGHT).normalized()
	var v := w.cross(u)
	var min_cos := cos(clampf(spread, 0.0, PI))
	var dirs: Array[Vector3] = []
	for i in count:
		var c := lerpf(1.0, min_cos, rng.randf())
		var sine := sqrt(maxf(0.0, 1.0 - c * c))
		var around := rng.randf() * TAU
		dirs.append((w * c + (u * cos(around) + v * sin(around)) * sine).normalized())
	return dirs


## `count` horizontal unit directions for dust blobs, evenly round with a
## seeded wobble.
static func dust_directions(seed: int, count: int) -> Array[Vector3]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed + 1
	var start := rng.randf() * TAU
	var dirs: Array[Vector3] = []
	for i in count:
		var a := start + TAU * (i + rng.randf_range(-0.3, 0.3)) / maxi(count, 1)
		dirs.append(Vector3(sin(a), 0.0, cos(a)))
	return dirs


## Where a spark is `time` s after the impact, from the impact point.
static func spark_offset(dir: Vector3, speed: float, gravity: float, time: float) -> Vector3:
	return dir * speed * time + Vector3.DOWN * 0.5 * gravity * time * time


## Opacity over the burst (t = 0..1 of its duration): full, then fading out
## faster toward the end; 0 from t = 1.
static func fade(t: float) -> float:
	if t >= 1.0:
		return 0.0
	var c := clampf(t, 0.0, 1.0)
	return 1.0 - c * c


## The flash's size over the burst (0..1 of flash_scale x size): grows to full
## by FLASH_PEAK, then shrinks to nothing by FLASH_END.
const FLASH_PEAK := 0.12
const FLASH_END := 0.6


static func flash_size(t: float) -> float:
	if t <= 0.0 or t >= FLASH_END:
		return 0.0
	if t < FLASH_PEAK:
		return t / FLASH_PEAK
	return 1.0 - (t - FLASH_PEAK) / (FLASH_END - FLASH_PEAK)


## How far out a dust blob has gone (0..1 of its travel): fast, then slowing.
static func dust_travel(t: float) -> float:
	var c := clampf(t, 0.0, 1.0)
	return c * (2.0 - c)
