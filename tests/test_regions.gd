extends TestCase
## RegionRules: which region a point is in, the banner's border margin, the
## default gear score for markers, validate(); regions built by hand (the
## decided Ashvale/Coldmarch/Emberwaste layout), plus validate_file() on the
## real data/regions.cfg.

var rules: RegionRules


func _region(id: String, min_x: float, max_x: float, min_z: float, max_z: float,
		band_min: int, band_max: int, default_gs: int) -> RegionRules.Region:
	return RegionRules.Region.new(id, id.capitalize(), Rect2(min_x, min_z, max_x - min_x, max_z - min_z),
			band_min, band_max, default_gs)


func before_each() -> void:
	rules = RegionRules.new()
	rules.regions.append(_region("south", -400, 400, -200, 200, 100, 185, 120))
	rules.regions.append(_region("north_west", -400, 100, -600, -200, 190, 300, 200))
	rules.regions.append(_region("north_east", 100, 400, -600, -200, 300, 450, 310))


func _id(region: RegionRules.Region) -> String:
	return region.id if region else ""


func test_region_at_points() -> void:
	assert_eq(_id(rules.region_at(Vector3(0, 5, 105))), "south", "the town")
	assert_eq(_id(rules.region_at(Vector3(-300, 0, -400))), "north_west")
	assert_eq(_id(rules.region_at(Vector3(300, 0, -400))), "north_east")
	assert_eq(_id(rules.region_at(Vector2(0, -300))), "north_west", "a Vector2 x/z works too")


func test_outside_every_region_is_null() -> void:
	assert_eq(rules.region_at(Vector3(500, 0, 0)), null, "past the east edge")
	assert_eq(rules.region_at(Vector3(0, 0, 250)), null, "past the south edge")


func test_shared_border_belongs_to_one_region() -> void:
	# z = -200 is the south region's min edge: in it, not the north's max edge.
	assert_eq(_id(rules.region_at(Vector3(0, 0, -200))), "south")
	assert_eq(_id(rules.region_at(Vector3(0, 0, -200.01))), "north_west")
	# x = 100 is the north-east's min edge.
	assert_eq(_id(rules.region_at(Vector3(100, 0, -300))), "north_east")
	assert_eq(_id(rules.region_at(Vector3(99.99, 0, -300))), "north_west")


func test_first_match_wins_on_overlap() -> void:
	rules.regions.append(_region("late", -10, 10, -10, 10, 100, 110, 100))
	assert_eq(_id(rules.region_at(Vector3.ZERO)), "south")


func test_margin_keeps_the_current_region_near_its_edge() -> void:
	var south := rules.by_id("south")
	var just_north := Vector3(0, 0, -203)
	assert_eq(_id(rules.region_with_margin(just_north, south, 6.0)), "south", "3 m past: still south")
	assert_eq(_id(rules.region_with_margin(Vector3(0, 0, -207), south, 6.0)), "north_west", "7 m past")
	assert_eq(_id(rules.region_with_margin(just_north, null, 6.0)), "north_west", "no current: plain lookup")
	assert_eq(_id(rules.region_with_margin(just_north, south, 0.0)), "north_west", "no margin")


func test_default_gear_score_for_markers() -> void:
	assert_eq(rules.default_gear_score_at(Vector3(-55, 0, 68)), 120)
	assert_eq(rules.default_gear_score_at(Vector3(-55, 0, -300)), 200)
	assert_eq(rules.default_gear_score_at(Vector3(300, 0, -300)), 310)
	assert_eq(rules.default_gear_score_at(Vector3(1000, 0, 0)), -1, "outside: the kind's own")


func test_band_text() -> void:
	assert_eq(rules.by_id("south").band_text(), "GS 100-185")


func test_validate_accepts_touching_regions() -> void:
	assert_eq(rules.validate().size(), 0, ", ".join(rules.validate()))


func test_validate_catches_problems() -> void:
	rules.regions.append(_region("overlapping", 0, 50, 0, 50, 100, 120, 110))
	rules.regions.append(_region("empty", 500, 500, 0, 10, 100, 120, 110))
	rules.regions.append(_region("bad_default", 600, 700, 0, 10, 100, 120, 130))
	rules.regions.append(_region("bad_band", 800, 900, 0, 10, 150, 120, 130))
	var nameless := _region("nameless", 1000, 1100, 0, 10, 100, 120, 110)
	nameless.name = ""
	rules.regions.append(nameless)
	var text := "\n".join(rules.validate())
	assert_true(text.contains("'south' and 'overlapping' overlap"), text)
	assert_true(text.contains("'empty': max_x"), text)
	assert_true(text.contains("'bad_default': default_gear_score 130"), text)
	assert_true(text.contains("'bad_band': gs_min"), text)
	assert_true(text.contains("'nameless' has no name"), text)


func test_real_regions_file_is_valid() -> void:
	var errors := RegionRules.validate_file()
	assert_eq(errors.size(), 0, "\n".join(errors))
	var ashvale := RegionRules.for_map("ashvale")
	assert_true(ashvale.regions.size() >= 1, "Ashvale has regions")
	assert_true(ashvale.region_at(Vector3(0, 0, 105)) != null, "the town is in a region")
