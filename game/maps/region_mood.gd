class_name RegionMood
extends RefCounted
## Region moods (G1f): a region's own sun, sky and fog (data/regions.cfg
## [region_<id>] mood keys), blended across borders and eased over time. Pure,
## unit tested (tests/test_region_mood.gd). The keys are the GraphicsQuality
## value names they replace; a region without a key uses the [look] value
## (GraphicsQuality's resolved values: the "base"). RegionMoodDriver (client
## only) puts the result on the map's environment and sun.

## Colour keys (same convention as data/graphics.cfg [look]).
const COLOR_KEYS: Array[String] = ["sun_color", "sky_top_color", "sky_horizon_color",
		"ground_bottom_color", "ground_horizon_color", "fog_color"]
## Number keys.
const FLOAT_KEYS: Array[String] = ["sun_energy", "sky_energy", "fog_density", "fog_begin",
		"fog_end", "fog_sky_affect"]


static func keys() -> Array[String]:
	var out: Array[String] = []
	out.append_array(COLOR_KEYS)
	out.append_array(FLOAT_KEYS)
	return out


## "" if `value` is the right kind for mood key `key`, else what's wrong.
static func check(key: String, value: Variant) -> String:
	if COLOR_KEYS.has(key):
		return "" if value is Color else "%s must be a Color(...)" % key
	if FLOAT_KEYS.has(key):
		if not (value is float or value is int):
			return "%s must be a number" % key
		var x := float(value)
		if x < 0.0:
			return "%s must be 0 or more" % key
		if (key == "fog_density" or key == "fog_sky_affect") and x > 1.0:
			return "%s must be 0..1" % key
		return ""
	return "%s isn't a mood key" % key


## The mood keys of `raw` (key -> config value) that are of the right kind
## (numbers as floats); the rest is left out (validate reports it).
static func parse(raw: Dictionary) -> Dictionary:
	var out := {}
	for key: String in keys():
		if raw.has(key) and check(key, raw[key]).is_empty():
			out[key] = float(raw[key]) if FLOAT_KEYS.has(key) else raw[key]
	return out


## The mood keys of `base` (GraphicsQuality values), each missing one from
## GraphicsQuality.FALLBACK.
static func base_of(values: Dictionary) -> Dictionary:
	var out := {}
	for key: String in keys():
		var fallback: Variant = GraphicsQuality.FALLBACK[key]
		var v: Variant = values.get(key, fallback)
		out[key] = float(v) if FLOAT_KEYS.has(key) else v
	return out


## The mood at `xz`: `base` (mood keys, base_of) mixed with every region's
## mood by its RegionRules.palette_weight (over `blend` m centred on its
## border; edges on `bounds` don't fade). A weighted average: inside a region
## its mood alone, on a border with a region without a mood half each, where
## two moody regions meet half each. A region leaving a key out counts as the
## base for it.
static func target(base: Dictionary, regions: Array, xz: Vector2, bounds: Rect2,
		blend: float) -> Dictionary:
	var weights: Array[float] = []
	var moods: Array[Dictionary] = []
	var total := 0.0
	for region: RegionRules.Region in regions:
		if region.mood.is_empty():
			continue
		var w := RegionRules.palette_weight(region, xz, bounds, blend)
		if w <= 0.0:
			continue
		weights.append(w)
		moods.append(region.mood)
		total += w
	if moods.is_empty():
		return base.duplicate()
	var base_weight := maxf(1.0 - total, 0.0)
	var sum := base_weight + total
	var out := {}
	for key: String in keys():
		var b: Variant = base[key]
		if COLOR_KEYS.has(key):
			var c := (b as Color) * (base_weight / sum)
			for i in moods.size():
				c += (moods[i].get(key, b) as Color) * (weights[i] / sum)
			out[key] = c
		else:
			var x := float(b) * base_weight / sum
			for i in moods.size():
				x += float(moods[i].get(key, b)) * weights[i] / sum
			out[key] = x
	return clamped(out)


## `mood` with fog_density and fog_sky_affect in 0..1, energies and fog_begin
## at least 0 and fog_end at least 1 m past fog_begin (GraphicsQuality.resolve's
## rules).
static func clamped(mood: Dictionary) -> Dictionary:
	var out := mood.duplicate()
	for key in ["sun_energy", "sky_energy", "fog_begin"]:
		out[key] = maxf(float(out[key]), 0.0)
	out["fog_density"] = clampf(float(out["fog_density"]), 0.0, 1.0)
	out["fog_sky_affect"] = clampf(float(out["fog_sky_affect"]), 0.0, 1.0)
	out["fog_end"] = maxf(float(out["fog_end"]), float(out["fog_begin"]) + 1.0)
	return out


## `current` moved toward `goal` over `delta` s, closing 63% of the gap every
## `ease_time` s (exponential; 0 = jump there). An empty `current` jumps.
static func ease_toward(current: Dictionary, goal: Dictionary, delta: float,
		ease_time: float) -> Dictionary:
	if current.is_empty() or ease_time <= 0.0:
		return goal.duplicate()
	var t := 1.0 - exp(-maxf(delta, 0.0) / ease_time)
	var out := {}
	for key: String in goal:
		var a: Variant = current.get(key, goal[key])
		if goal[key] is Color:
			out[key] = (a as Color).lerp(goal[key], t)
		else:
			out[key] = lerpf(float(a), float(goal[key]), t)
	return out


## True if any value of `a` and `b` differs by more than `epsilon` (a colour
## channel, or a number relative to max(1, its size)), or a key is missing.
static func differs(a: Dictionary, b: Dictionary, epsilon: float) -> bool:
	if a.size() != b.size():
		return true
	for key: String in a:
		if not b.has(key):
			return true
		var x: Variant = a[key]
		var y: Variant = b[key]
		if x is Color:
			var p := x as Color
			var q := y as Color
			if absf(p.r - q.r) > epsilon or absf(p.g - q.g) > epsilon or absf(p.b - q.b) > epsilon \
					or absf(p.a - q.a) > epsilon:
				return true
		elif absf(float(x) - float(y)) > epsilon * maxf(1.0, absf(float(y))):
			return true
	return false
