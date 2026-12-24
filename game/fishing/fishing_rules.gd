class_name FishingRules
extends RefCounted
## Fishing's rules (data/fishing.cfg), used by World/Fishing (FishingSystem):
## where a line lands, which fish bites, whether a pull was in time, and what
## ends a cast. No nodes, no randomness of its own (the RNG is passed in).
## Pure, unit tested (tests/test_fishing.gd).

## What pulling the line in means (hook).
enum Pull {EARLY, CAUGHT, LATE}

const FISH_PREFIX := "fish_"
## Meters between the points tried along the line, far to near.
const CAST_STEP := 0.5
## No water where the line would land.
const NOWHERE := Vector3.INF


class Fish:
	extends RefCounted
	## Its item (data/items.cfg), also its kind for XP and first catches.
	var id := ""
	## The fishing level it starts biting at.
	var level := 1
	## Region id -> relative weight there.
	var regions := {}


static var _current: FishingRules
static var _current_version := -1

var cast_max := 6.5
var cast_min := 1.5
var min_depth := 0.3
var max_height := 3.0
var bite_min := 5.0
var bite_max := 11.0
var hook_window := 1.4
var hook_grace := 0.35
var recast_guard := 0.7
var cast_time := 0.55
var fish: Array[Fish] = []


## The game's rules, loaded once (again when Tuning.version moves).
static func current() -> FishingRules:
	if _current == null or _current_version != Tuning.version:
		_current_version = Tuning.version
		_current = from_tuning()
	return _current


static func from_tuning() -> FishingRules:
	var r := FishingRules.new()
	if not Tuning.has_file("fishing"):
		return r
	for key in ["cast_max", "cast_min", "min_depth", "max_height", "bite_min", "bite_max",
			"hook_window", "hook_grace", "recast_guard", "cast_time"]:
		r.set(key, float(Tuning.get_value("fishing", "rules", key)))
	for section in Tuning.get_sections("fishing"):
		if section.begins_with(FISH_PREFIX):
			r.add_fish(section.trim_prefix(FISH_PREFIX), int(Tuning.get_value("fishing", section, "level")),
					Tuning.get_value("fishing", section, "regions"))
	return r


## Adds a fish (data loading and tests).
func add_fish(id: String, level: int, regions: Dictionary) -> Fish:
	var f := Fish.new()
	f.id = id
	f.level = level
	f.regions = regions
	fish.append(f)
	return f


func has_fish(id: String) -> bool:
	return fish.any(func(f: Fish) -> bool: return f.id == id)


## Where a line cast from `from` (the feet) facing `yaw` lands on the water of
## `shape` (its heights shifted by `offset`): the farthest point within reach
## with at least min_depth of water, or NOWHERE.
func cast_point(shape: TerrainShape, offset: float, from: Vector3, yaw: float) -> Vector3:
	if shape == null:
		return NOWHERE
	var ahead := PlayerState.forward(yaw)
	var distance := cast_max
	while distance >= cast_min:
		var x := from.x + ahead.x * distance
		var z := from.z + ahead.y * distance
		var water := WaterLevel.surface_on(shape, offset, x, z)
		if not is_nan(water) and absf(water - from.y) <= max_height \
				and WaterLevel.depth(shape.surface_height(x, z) + offset, water) >= min_depth:
			return Vector3(x, water, z)
		distance -= CAST_STEP
	return NOWHERE


## The fish that bite in `region_id` for an angler of `level`.
func biting(region_id: String, level: int) -> Array[Fish]:
	return fish.filter(func(f: Fish) -> bool:
		return level >= f.level and float(f.regions.get(region_id, 0)) > 0.0)


## One of the fish biting there, by weight ("" = none do).
func pick_fish(region_id: String, level: int, rng: RandomNumberGenerator) -> String:
	var choices := biting(region_id, level)
	var total := 0.0
	for f in choices:
		total += float(f.regions[region_id])
	var roll := rng.randf() * total
	for f in choices:
		roll -= float(f.regions[region_id])
		if roll < 0.0:
			return f.id
	return choices[-1].id if not choices.is_empty() else ""


## Ticks from the cast to the bite: random, shortened by `time_multiplier`
## (the fishing level).
func roll_bite_ticks(rng: RandomNumberGenerator, time_multiplier: float, tps: float) -> int:
	return maxi(1, roundi(rng.randf_range(bite_min, bite_max) * maxf(0.0, time_multiplier) * tps))


## Ticks from the bite until the fish is gone (`tps`: ticks per second).
func hook_ticks(tps: float) -> int:
	return maxi(1, roundi((hook_window + hook_grace) * tps))


## What pulling the line in `elapsed` ticks after the cast does, the bite being
## `bite` ticks after it.
func pull(elapsed: int, bite: int, tps: float) -> Pull:
	if elapsed < bite:
		return Pull.EARLY
	return Pull.CAUGHT if elapsed <= bite + hook_ticks(tps) else Pull.LATE


## Why a cast can't start, or "". `point`: cast_point's answer; `can_bite`:
## something lives there; `room`: the bag can take another fish.
static func start_error(dead: bool, busy: bool, point: Vector3, can_bite: bool, room: bool) -> String:
	if dead:
		return "You can't fish while defeated."
	if busy:
		return "Finish what you're doing first."
	if point == NOWHERE:
		return "Face deeper water to fish."
	if not can_bite:
		return "Nothing is biting here."
	if not room:
		return "Your inventory is full."
	return ""


## "" while the cast can go on, else why it ended.
static func interruption(dead: bool, held: bool, hurt: bool, moving: bool) -> String:
	if hurt:
		return "You were hit and dropped your line."
	if dead or not held:
		return "Fishing interrupted."
	if moving:
		return "You reel your line in."
	return ""


## What's wrong with the values ([] = fine), against the items, the tradeskills
## and the region ids.
func validate(db: ItemDatabase, skills: TradeskillDefs, region_ids: PackedStringArray) -> PackedStringArray:
	var problems := PackedStringArray()
	if cast_min <= 0.0 or cast_max < cast_min or min_depth <= 0.0 or max_height <= 0.0:
		problems.append("[rules] cast_min, cast_max, min_depth and max_height must be above 0, cast_max the larger")
	if bite_min <= 0.0 or bite_max < bite_min or hook_window <= 0.0 or hook_grace < 0.0:
		problems.append("[rules] bite and hook times must be above 0, bite_max the larger")
	if not skills.has_skill("fishing") or not skills.is_gathering("fishing"):
		problems.append("tradeskills.cfg needs a gathering skill 'fishing'")
	for f in fish:
		var item: ItemDatabase.ItemDef = db.items.get(f.id)
		if item == null or not item.is_resource():
			problems.append("fish '%s' needs a resource of that id in items.cfg" % f.id)
		if f.level < 1 or f.level > skills.level_cap:
			problems.append("fish '%s': level must be 1..%d" % [f.id, skills.level_cap])
		if f.regions.is_empty():
			problems.append("fish '%s' lives nowhere" % f.id)
		for region: Variant in f.regions:
			if not region_ids.has(str(region)):
				problems.append("fish '%s': no region '%s'" % [f.id, region])
			if float(f.regions[region]) <= 0.0:
				problems.append("fish '%s': its weight in '%s' must be above 0" % [f.id, region])
	return problems
