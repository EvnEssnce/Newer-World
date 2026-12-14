class_name RegionRules
extends RefCounted
## The regions of one map (data/regions.cfg [region_<id>] with that `map`):
## named rectangles on the ground with a tier and a gear score band. Pure: which
## region a point is in, the banner's stay-until-past-the-margin rule, the
## default gear score for an enemy marker, and validate(). Read-only map data,
## the same on every machine (a client has the server's tuning). "Region", not
## "zone": a zone is an area ability here (World/Zones).


## One region.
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
	var color := Color.WHITE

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


static var _cache: Dictionary = {}
static var _cache_version := -1

## In file order (the first that contains a point wins).
var regions: Array[Region] = []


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
		var color: Variant = value.call("color", Color.WHITE)
		region.color = color if color is Color else Color.WHITE
		rules.regions.append(region)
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


## The region with id `id`, or null.
func by_id(id: String) -> Region:
	for region in regions:
		if region.id == id:
			return region
	return null


## Problems with these regions (empty = fine): a missing name, an empty
## rectangle, a bad band or default, duplicate names, overlaps.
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
		if section == "banner":
			continue
		if not section.begins_with("region_"):
			errors.append("regions.cfg: unknown section [%s]" % section)
			continue
		var map_id := String(Tuning.get_optional("regions", section, "map", ""))
		if map_id.is_empty():
			errors.append("regions.cfg: [%s] has no map" % section)
			continue
		if not (Tuning.get_optional("regions", section, "color", null) is Color):
			errors.append("regions.cfg: [%s] color must be a Color(...)" % section)
		maps[map_id] = true
	for map_id: String in maps:
		for error in _load(map_id).validate():
			errors.append("%s: %s" % [map_id, error])
	return errors


static func _xz(position: Variant) -> Vector2:
	if position is Vector3:
		return Vector2(position.x, position.z)
	return position as Vector2
