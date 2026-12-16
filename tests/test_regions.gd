extends TestCase
## RegionRules: which region a point is in, the banner's border margin, the
## default gear score for markers, validate(); regions built by hand (the
## Ashvale/Coldmarch/Sunfall Vale layout: south, north-west, north-east), plus validate_file() on the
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


func test_recommended_level_text() -> void:
	var south := rules.by_id("south")
	assert_eq(south.level_text(), "", "no recommended level: no banner line")
	south.level_min = 15
	south.level_max = 30
	assert_eq(south.level_text(), "Recommended level 15+")
	south.level_min = 2
	assert_eq(south.level_text(), "Recommended level 2+")
	south.level_min = 1
	south.level_max = 15
	assert_eq(south.level_text(), "", "a region from level 1 (Ashvale): no banner line")
	assert_eq(rules.validate().size(), 0, ", ".join(rules.validate()))


func test_validate_catches_bad_recommended_levels() -> void:
	var one_only := rules.by_id("south")
	one_only.level_min = 5
	var upside_down := rules.by_id("north_west")
	upside_down.level_min = 30
	upside_down.level_max = 15
	var negative := rules.by_id("north_east")
	negative.level_min = -1
	negative.level_max = 10
	var text := "\n".join(rules.validate())
	assert_true(text.contains("'south': give both"), text)
	assert_true(text.contains("'north_west': recommended_level_max must be at least"), text)
	assert_true(text.contains("'north_east': recommended levels can't be negative"), text)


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


# Palettes (F8): a region's colours fade in over `blend` m across its border,
# never along the map's edge.

const BOUNDS := Rect2(-400, -600, 800, 800)


func test_palette_weight_fades_across_a_border() -> void:
	var north_west := rules.by_id("north_west")
	# Its south edge (z = -200) is inside the map: 0.5 on it, 1 at blend/2 in.
	assert_almost(RegionRules.palette_weight(north_west, Vector2(-100, -200), BOUNDS, 40.0), 0.5)
	assert_almost(RegionRules.palette_weight(north_west, Vector2(-100, -210), BOUNDS, 40.0), 0.75)
	assert_almost(RegionRules.palette_weight(north_west, Vector2(-100, -220), BOUNDS, 40.0), 1.0)
	assert_almost(RegionRules.palette_weight(north_west, Vector2(-100, -190), BOUNDS, 40.0), 0.25)
	assert_almost(RegionRules.palette_weight(north_west, Vector2(-100, -150), BOUNDS, 40.0), 0.0)
	# Its east edge (x = 100) too; past a corner, by the distance to it.
	assert_almost(RegionRules.palette_weight(north_west, Vector2(110, -400), BOUNDS, 40.0), 0.25)
	assert_almost(RegionRules.palette_weight(north_west, Vector2(106, -194), BOUNDS, 40.0),
			0.5 - Vector2(6, 6).length() / 40.0)
	# Its west and north edges are the map's: full colour right up to them.
	assert_almost(RegionRules.palette_weight(north_west, Vector2(-399, -400), BOUNDS, 40.0), 1.0)
	assert_almost(RegionRules.palette_weight(north_west, Vector2(-300, -599), BOUNDS, 40.0), 1.0)
	# No blend: a hard edge.
	assert_eq(RegionRules.palette_weight(north_west, Vector2(-100, -201), BOUNDS, 0.0), 1.0)
	assert_eq(RegionRules.palette_weight(north_west, Vector2(-100, -199), BOUNDS, 0.0), 0.0)


func test_palette_colours_and_pines() -> void:
	var north_west := rules.by_id("north_west")
	assert_false(north_west.has_palette())
	north_west.ground_tint = Color(0.0, 0.0, 1.0)
	north_west.ground_tint_amount = 0.5
	north_west.tree_tint = Color(0.5, 1.0, 1.0)
	north_west.pine_share = 1.0
	assert_true(north_west.has_palette())
	assert_eq(rules.palettes().size(), 1)
	rules.palette_blend = 40.0
	var base := Color(1.0, 0.0, 0.0)
	var inside := Vector2(-200, -400)
	assert_eq(rules.ground_color(inside, base, BOUNDS), Color(0.5, 0.0, 0.5))
	assert_eq(rules.ground_color(Vector2(0, 100), base, BOUNDS), base, "outside: unchanged")
	assert_eq(rules.ground_color(Vector2(-100, -200), base, BOUNDS), Color(0.75, 0.0, 0.25), "half on the border")
	assert_eq(rules.decor_tint(inside, BOUNDS), Color(0.5, 1.0, 1.0))
	assert_eq(rules.decor_tint(inside, BOUNDS, true), Color.WHITE, "rocks keep their colour")
	assert_eq(rules.decor_tint(Vector2(-100, -200), BOUNDS), Color(0.75, 1.0, 1.0))
	assert_eq(rules.trunk_tint(inside, BOUNDS), Color.WHITE, "G1b2: tree_tint is on the leaves only")
	north_west.trunk_tint = Color(1.0, 0.5, 1.0)
	assert_eq(rules.trunk_tint(inside, BOUNDS), Color(1.0, 0.5, 1.0), "its own trunk_tint")
	assert_eq(rules.decor_tint(inside, BOUNDS), Color(0.5, 1.0, 1.0), "the leaves don't take the trunk's")
	assert_eq(rules.trunk_tint(Vector2(-100, -200), BOUNDS), Color(1.0, 0.75, 1.0), "half on the border")
	# The leaves' extra tint over the trunk's instance colour: leaves / trunk.
	var extra := MapDecor.leaf_extra(Color(0.5, 1.0, 1.0), Color(1.0, 0.5, 1.0))
	assert_almost(extra.r, 0.5)
	assert_almost(extra.g, 2.0)
	assert_almost(extra.b, 1.0)
	assert_eq(MapDecor.leaf_extra(Color(1.6, 1.0, 0.55), Color.WHITE), Color(1.6, 1.0, 0.55, 1.0),
			"bark-coloured trunks: the leaves take the whole tint")
	north_west.trunk_tint = Color.WHITE
	assert_almost(rules.pine_chance(inside, BOUNDS, 0.5), 1.0)
	assert_almost(rules.pine_chance(Vector2(0, 100), BOUNDS, 0.5), 0.5)
	assert_almost(rules.pine_chance(Vector2(-100, -200), BOUNDS, 0.5), 0.75)
	north_west.pine_share = 1.5
	assert_true("\n".join(rules.validate()).contains("pine_share"))


## A given pine share picks pines that often, the same tree for the same place.
func test_tree_variant_follows_a_pine_share() -> void:
	var pines := 0
	for i in 400:
		var x := -300.0 + i * 1.37
		assert_eq(DecorMeshes.tree_variant(x, -400.0, 0.0), DecorMeshes.tree_variant(x, -400.0, 0.0))
		assert_false(DecorMeshes.is_pine(DecorMeshes.tree_variant(x, -400.0, 0.0)), "share 0: no pines")
		assert_true(DecorMeshes.is_pine(DecorMeshes.tree_variant(x, -400.0, 1.0)), "share 1: all pines")
		pines += 1 if DecorMeshes.is_pine(DecorMeshes.tree_variant(x, -400.0, 0.5)) else 0
	assert_true(pines > 140 and pines < 260, "%d of 400 pines at 0.5" % pines)
	assert_eq(DecorMeshes.tree_variant(10.0, -150.0), DecorMeshes.tree_variant(10.0, -150.0, DecorMeshes.pine_chance(-150.0)))


func test_coldmarch_has_a_palette_and_ashvale_none() -> void:
	var real := RegionRules.for_map("ashvale")
	assert_true(real.by_id("coldmarch").has_palette(), "Coldmarch's own colours")
	assert_false(real.by_id("ashvale").has_palette(), "Ashvale keeps its colours")
	var p := real.by_id("coldmarch").pine_share
	assert_true(p >= 0.0 and p <= 1.0)
