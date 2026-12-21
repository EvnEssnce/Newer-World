class_name RegionRules
extends RefCounted
## The regions of one map (data/regions.cfg [region_<id>] with that `map`):
## named rectangles on the ground with a tier and a gear score band. Pure: which
## region a point is in, the banner's stay-until-past-the-margin rule, the
## default gear score for an enemy marker, moods (RegionMood), palettes (a region's own colours,
## faded across its border: palette_weight) and validate(). Read-only map data,
## the same on every machine (a client has the server's tuning). "Region", not
## "zone": a zone is an area ability here (World/Zones).


## One region.
## data/regions.cfg keys of a region's ground cover (GroundCover).
const COVER_KEYS: Array[String] = ["forest_share", "grove_share", "open_trees", "grove_trees",
		"forest_trees", "open_rocks", "grove_rocks", "forest_rocks", "open_plants", "grove_plants",
		"forest_plants"]


class Region:
	extends RefCounted
	var id := ""
	var name := ""
	var tier := 1
	## Meters on the ground: x along x, y along z (north = -Z).
	var rect := Rect2()
	var gs_min := 0
	var gs_max := 0
	var default_gear_score := 0
	## The character levels this region is meant for (regions.cfg
	## recommended_level_min/max; 0 = not given): the banner's line.
	var level_min := 0
	var level_max := 0
	var color := Color.WHITE
	## Palette (visual only): the ground's colours lerp toward ground_tint
	## (linear) by ground_tint_amount (0 = none); trees' leaves, their trunks
	## and branches, and rocks are multiplied by tree_tint / trunk_tint /
	## rock_tint; pine_share = the chance a tree is a pine (-1 = the map's own
	## rule). See RegionRules.palette_weight.
	var ground_tint := Color.WHITE
	var ground_tint_amount := 0.0
	var tree_tint := Color.WHITE
	var trunk_tint := Color.WHITE
	var rock_tint := Color.WHITE
	var pine_share := -1.0
	## Mood (G1f, visual only): sun, sky and fog values by GraphicsQuality key
	## (RegionMood.keys(); only those the file sets). Empty = the [look] values.
	var mood := {}
	## How much of the ground's grass (and half as much of its rock) shows
	## the frost texture layer, 0..1 (TerrainWeights; drawing only).
	var frost := 0.0
	## Open grassland, groves and forest (GroundCover), or null: the region
	## keeps the map's own tree scatter.
	var cover: GroundCover

	## True if it changes any colour or the tree mix.
	func has_palette() -> bool:
		return ground_tint_amount > 0.0 or tree_tint != Color.WHITE or trunk_tint != Color.WHITE \
				or rock_tint != Color.WHITE or pine_share >= 0.0

	func _init(region_id: String = "", region_name: String = "", region_rect: Rect2 = Rect2(),
			band_min: int = 0, band_max: int = 0, default_gs: int = 0, region_tier: int = 1) -> void:
		id = region_id
		name = region_name
		rect = region_rect
		gs_min = band_min
		gs_max = band_max
		default_gear_score = default_gs
		tier = region_tier

	## True if (x, z) is inside (min edges in, max edges out, so a shared border
	## belongs to one region only).
	func contains(xz: Vector2) -> bool:
		return xz.x >= rect.position.x and xz.x < rect.end.x \
				and xz.y >= rect.position.y and xz.y < rect.end.y

	## "GS 100-185".
	func band_text() -> String:
		return "GS %d-%d" % [gs_min, gs_max]

	## "Recommended level 15+" (the region banner's line), or "" with no
	## recommended level or one starting at level 1 (Ashvale: anyone may go
	## there, so the line says nothing; Evan, 2026-12-16).
	func level_text() -> String:
		return "Recommended level %d+" % level_min if level_min > 1 else ""


static var _cache: Dictionary = {}
static var _cache_version := -1

## In file order (the first that contains a point wins).
var regions: Array[Region] = []
## Meters over which a region's palette fades in across its border (half
## outside, half inside; [palette] blend).
var palette_blend := 40.0
## Meters over which a region's mood (sun, sky, fog) fades in across its
## border ([mood] blend; RegionMood.target).
var mood_blend := 80.0


## The regions of map `map_id` from data/regions.cfg (cached; rebuilt when
## Tuning.version moves). Empty for a map with none (or no file).
static func for_map(map_id: String) -> RegionRules:
	if _cache_version != Tuning.version:
		_cache.clear()
		_cache_version = Tuning.version
	if not _cache.has(map_id):
		_cache[map_id] = _load(map_id)
	return _cache[map_id]


## The current map's (data/world.cfg [map] id).
static func current() -> RegionRules:
	return for_map(GameMap.current_id())


static func _load(map_id: String) -> RegionRules:
	var rules := RegionRules.new()
	if not Tuning.has_file("regions"):
		return rules
	for section in Tuning.get_sections("regions"):
		if not section.begins_with("region_"):
			continue
		if String(Tuning.get_optional("regions", section, "map", "")) != map_id:
			continue
		var value := func(key: String, default: Variant) -> Variant:
			return Tuning.get_optional("regions", section, key, default)
		var min_x := float(value.call("min_x", 0.0))
		var min_z := float(value.call("min_z", 0.0))
		var rect := Rect2(min_x, min_z, float(value.call("max_x", 0.0)) - min_x,
				float(value.call("max_z", 0.0)) - min_z)
		var region := Region.new(section.trim_prefix("region_"), String(value.call("name", "")), rect,
				int(value.call("gs_min", 0)), int(value.call("gs_max", 0)),
				int(value.call("default_gear_score", 0)), int(value.call("tier", 1)))
		region.level_min = int(value.call("recommended_level_min", 0))
		region.level_max = int(value.call("recommended_level_max", 0))
		var color: Variant = value.call("color", Color.WHITE)
		region.color = color if color is Color else Color.WHITE
		var tint: Variant = value.call("ground_tint", Color.WHITE)
		region.ground_tint = (tint as Color).srgb_to_linear() if tint is Color else Color.WHITE
		region.ground_tint_amount = clampf(float(value.call("ground_tint_amount", 0.0)), 0.0, 1.0)
		var trees: Variant = value.call("tree_tint", Color.WHITE)
		region.tree_tint = trees if trees is Color else Color.WHITE
		var trunks: Variant = value.call("trunk_tint", Color.WHITE)
		region.trunk_tint = trunks if trunks is Color else Color.WHITE
		var rocks: Variant = value.call("rock_tint", Color.WHITE)
		region.rock_tint = rocks if rocks is Color else Color.WHITE
		region.pine_share = float(value.call("pine_share", -1.0))
		var raw := {}
		for key in RegionMood.keys():
			var v: Variant = value.call(key, null)
			if v != null:
				raw[key] = v
		region.mood = RegionMood.parse(raw)
		region.frost = clampf(float(value.call("frost", 0.0)), 0.0, 1.0)
		var cover_keys := {}
		for key in COVER_KEYS:
			var v: Variant = value.call(key, null)
			if v != null:
				cover_keys[key] = v
		region.cover = GroundCover.from_config(cover_keys, rect, int(value.call("cover_seed", 1)))
		rules.regions.append(region)
	rules.palette_blend = float(Tuning.get_optional("regions", "palette", "blend", 40.0))
	rules.mood_blend = float(Tuning.get_optional("regions", "mood", "blend", 80.0))
	return rules


## The region at `position` (a Vector3 on the ground, or a Vector2 x/z), or null.
func region_at(position: Variant) -> Region:
	var xz := _xz(position)
	for region in regions:
		if region.contains(xz):
			return region
	return null


## The region the banner should count you in: `current` while you're inside
## it or within `margin` m past its edge, else region_at. So walking along a
## border doesn't flip back and forth.
func region_with_margin(position: Variant, current: Region, margin: float) -> Region:
	var xz := _xz(position)
	if current != null and current.rect.grow(maxf(margin, 0.0)).has_point(xz):
		return current
	return region_at(xz)


## The gear score an enemy marker at `position` with no metadata/gear_score
## takes: its region's default_gear_score, or -1 (its kind's own) outside every
## region.
func default_gear_score_at(position: Variant) -> int:
	var region := region_at(position)
	return region.default_gear_score if region else -1


## How much of `region`'s palette shows at `xz` (0..1): 1 inside it, 0
## outside, fading over `blend` m centred on its border (0.5 on the border).
## Edges on or past the map's `bounds` don't fade (nothing is beyond them), so
## a region reaching the map's edge is fully coloured there. Pure.
static func palette_weight(region: Region, xz: Vector2, bounds: Rect2, blend: float) -> float:
	var rect := region.rect
	var open_left := rect.position.x <= bounds.position.x
	var open_right := rect.end.x >= bounds.end.x
	var open_top := rect.position.y <= bounds.position.y
	var open_bottom := rect.end.y >= bounds.end.y
	var out := Vector2.ZERO
	if xz.x < rect.position.x and not open_left:
		out.x = rect.position.x - xz.x
	elif xz.x > rect.end.x and not open_right:
		out.x = xz.x - rect.end.x
	if xz.y < rect.position.y and not open_top:
		out.y = rect.position.y - xz.y
	elif xz.y > rect.end.y and not open_bottom:
		out.y = xz.y - rect.end.y
	var signed: float
	if out != Vector2.ZERO:
		signed = -out.length()
	else:
		signed = INF
		if not open_left:
			signed = minf(signed, xz.x - rect.position.x)
		if not open_right:
			signed = minf(signed, rect.end.x - xz.x)
		if not open_top:
			signed = minf(signed, xz.y - rect.position.y)
		if not open_bottom:
			signed = minf(signed, rect.end.y - xz.y)
	if blend <= 0.0:
		return 1.0 if signed >= 0.0 else 0.0
	return clampf(0.5 + signed / blend, 0.0, 1.0)


## The regions with a palette (in file order).
func palettes() -> Array[Region]:
	var out: Array[Region] = []
	for region in regions:
		if region.has_palette():
			out.append(region)
	return out


## `base` (a terrain colour, linear) with the palettes at `xz` mixed in.
func ground_color(xz: Vector2, base: Color, bounds: Rect2) -> Color:
	var color := base
	for region in regions:
		if region.ground_tint_amount <= 0.0:
			continue
		var w := palette_weight(region, xz, bounds, palette_blend)
		if w > 0.0:
			color = color.lerp(region.ground_tint, region.ground_tint_amount * w)
	return color


## The frost share at `xz` (0..1, TerrainWeights): the strongest region's
## frost by its palette weight.
func frost_at(xz: Vector2, bounds: Rect2) -> float:
	var out := 0.0
	for region in regions:
		if region.frost > 0.0:
			out = maxf(out, region.frost * palette_weight(region, xz, bounds, palette_blend))
	return out


## The multiplier for a tree's leaves (rocks: `rocks` true) at `xz`: white,
## or the palettes' tints mixed in by their weight.
func decor_tint(xz: Vector2, bounds: Rect2, rocks := false) -> Color:
	return _tint_at(xz, bounds, "rock_tint" if rocks else "tree_tint")


## The multiplier for a tree's trunk and branches at `xz` (trunk_tint; G1b2:
## Sunfall Vale's gold is on the leaves only).
func trunk_tint(xz: Vector2, bounds: Rect2) -> Color:
	return _tint_at(xz, bounds, "trunk_tint")


func _tint_at(xz: Vector2, bounds: Rect2, key: String) -> Color:
	var tint := Color.WHITE
	for region in regions:
		var own: Color = region.get(key)
		if own == Color.WHITE:
			continue
		var w := palette_weight(region, xz, bounds, palette_blend)
		if w > 0.0:
			tint *= Color.WHITE.lerp(own, w)
	return tint


## The chance a tree at `xz` is a pine: `default` (the map's own rule), moved
## toward each palette's pine_share by its weight.
func pine_chance(xz: Vector2, bounds: Rect2, default: float) -> float:
	var chance := default
	for region in regions:
		if region.pine_share < 0.0:
			continue
		var w := palette_weight(region, xz, bounds, palette_blend)
		if w > 0.0:
			chance = lerpf(chance, clampf(region.pine_share, 0.0, 1.0), w)
	return chance


## The region with id `id`, or null.
func by_id(id: String) -> Region:
	for region in regions:
		if region.id == id:
			return region
	return null


## Problems with these regions (empty = fine): a missing name, an empty
## rectangle, a bad band or default, bad recommended levels, duplicate names,
## overlaps.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	for i in regions.size():
		var region := regions[i]
		var label := "region '%s'" % region.id
		if region.name.strip_edges().is_empty():
			errors.append("%s has no name" % label)
		if region.rect.size.x <= 0.0 or region.rect.size.y <= 0.0:
			errors.append("%s: max_x/max_z must be above min_x/min_z" % label)
		if region.tier < 1:
			errors.append("%s: tier must be 1 or more" % label)
		if region.gs_min <= 0 or region.gs_max < region.gs_min:
			errors.append("%s: gs_min must be above 0 and gs_max at least gs_min" % label)
		if region.default_gear_score < region.gs_min or region.default_gear_score > region.gs_max:
			errors.append("%s: default_gear_score %d is outside its band %d-%d" % [label,
					region.default_gear_score, region.gs_min, region.gs_max])
		if region.level_min < 0 or region.level_max < 0:
			errors.append("%s: recommended levels can't be negative" % label)
		elif (region.level_min > 0) != (region.level_max > 0):
			errors.append("%s: give both recommended_level_min and recommended_level_max" % label)
		elif region.level_max < region.level_min:
			errors.append("%s: recommended_level_max must be at least recommended_level_min" % label)
		if region.pine_share > 1.0:
			errors.append("%s: pine_share must be 0..1 (or -1 for the map's own)" % label)
		for key: String in region.mood:
			var problem := RegionMood.check(key, region.mood[key])
			if not problem.is_empty():
				errors.append("%s: %s" % [label, problem])
		if region.mood.has("fog_begin") and region.mood.has("fog_end") \
				and float(region.mood["fog_end"]) <= float(region.mood["fog_begin"]):
			errors.append("%s: fog_end must be past fog_begin" % label)
		for j in range(i + 1, regions.size()):
			var other := regions[j]
			if other.id == region.id:
				errors.append("%s is listed twice" % label)
			if other.name.to_lower() == region.name.to_lower():
				errors.append("regions '%s' and '%s' share a name" % [region.id, other.id])
			if region.rect.intersects(other.rect, false):
				errors.append("regions '%s' and '%s' overlap" % [region.id, other.id])
	return errors


## Every map's regions in data/regions.cfg, checked (a unit test runs it on the
## real file): each region names a map, and validate() per map.
static func validate_file() -> PackedStringArray:
	var errors := PackedStringArray()
	if not Tuning.has_file("regions"):
		return errors
	var maps := {}
	for section in Tuning.get_sections("regions"):
		if section == "banner" or section == "palette" or section == "mood":
			continue
		if not section.begins_with("region_"):
			errors.append("regions.cfg: unknown section [%s]" % section)
			continue
		var map_id := String(Tuning.get_optional("regions", section, "map", ""))
		if map_id.is_empty():
			errors.append("regions.cfg: [%s] has no map" % section)
			continue
		if int(Tuning.get_optional("regions", section, "recommended_level_min", 0)) < 1:
			errors.append("regions.cfg: [%s] needs recommended_level_min (1 or more)" % section)
		if not (Tuning.get_optional("regions", section, "color", null) is Color):
			errors.append("regions.cfg: [%s] color must be a Color(...)" % section)
		for key in RegionMood.keys():
			var raw: Variant = Tuning.get_optional("regions", section, key, null)
			if raw != null and not RegionMood.check(key, raw).is_empty():
				errors.append("regions.cfg: [%s] %s" % [section, RegionMood.check(key, raw)])
		maps[map_id] = true
	for map_id: String in maps:
		for error in _load(map_id).validate():
			errors.append("%s: %s" % [map_id, error])
	return errors


static func _xz(position: Variant) -> Vector2:
	if position is Vector3:
		return Vector2(position.x, position.z)
	return position as Vector2
