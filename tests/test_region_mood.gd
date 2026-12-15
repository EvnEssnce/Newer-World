extends TestCase
## RegionMood: parsing and checking mood keys, the blended mood at a point
## (border fades, regions without a mood, corners), easing over time, the
## change test, and RegionRules.validate on moods. Regions and values built by
## hand (the Ashvale/Coldmarch/Sunfall Vale layout: south, north-west,
## north-east).

const BOUNDS := Rect2(-400, -600, 800, 800)
const BLEND := 80.0

var base: Dictionary
var south: RegionRules.Region
var west: RegionRules.Region
var east: RegionRules.Region


func _region(id: String, min_x: float, max_x: float, min_z: float, max_z: float) -> RegionRules.Region:
	return RegionRules.Region.new(id, id.capitalize(), Rect2(min_x, min_z, max_x - min_x, max_z - min_z),
			100, 199, 120)


func before_each() -> void:
	base = RegionMood.base_of({"sun_color": Color(1, 1, 1), "sun_energy": 1.0, "fog_density": 0.4,
			"fog_begin": 90.0, "fog_end": 420.0, "fog_color": Color(0.6, 0.6, 0.6)})
	south = _region("south", -400, 400, -200, 200)
	west = _region("west", -400, 100, -600, -200)
	west.mood = RegionMood.parse({"sun_color": Color(0.8, 0.9, 1), "fog_density": 0.6, "sun_energy": 2})
	east = _region("east", 100, 400, -600, -200)
	east.mood = RegionMood.parse({"sun_color": Color(1, 0.8, 0.6), "fog_density": 0.5})


func _at(x: float, z: float) -> Dictionary:
	return RegionMood.target(base, [south, west, east], Vector2(x, z), BOUNDS, BLEND)


func _color_near(actual: Color, expected: Color, message: String) -> void:
	assert_true(actual.is_equal_approx(expected) or (absf(actual.r - expected.r) < 0.001
			and absf(actual.g - expected.g) < 0.001 and absf(actual.b - expected.b) < 0.001),
			"%s: %s vs %s" % [message, actual, expected])


func test_base_fills_every_key_from_values_then_fallback() -> void:
	assert_eq(base.size(), RegionMood.keys().size())
	assert_almost(base["fog_density"], 0.4, 0.0001, "from the values")
	assert_eq(base["sky_top_color"], GraphicsQuality.FALLBACK["sky_top_color"], "missing: the fallback")
	assert_true(base["sun_energy"] is float, "numbers as floats")


func test_parse_keeps_right_kinds_only() -> void:
	var mood := RegionMood.parse({"sun_color": Color.RED, "sun_energy": 2, "fog_color": 3.0,
			"fog_density": "thick", "pine_share": 0.5})
	assert_eq(mood.keys().size(), 2, "sun_color and sun_energy only")
	assert_true(mood["sun_energy"] is float, "an int becomes a float")


func test_check_reports_kinds_and_ranges() -> void:
	assert_eq(RegionMood.check("sun_color", Color.WHITE), "")
	assert_false(RegionMood.check("sun_color", 1.0).is_empty(), "a colour key needs a Color")
	assert_false(RegionMood.check("fog_density", 1.5).is_empty(), "density 0..1")
	assert_false(RegionMood.check("sun_energy", -1).is_empty(), "no negative energy")
	assert_false(RegionMood.check("fog_end", "far").is_empty())
	assert_false(RegionMood.check("tree_tint", Color.WHITE).is_empty(), "not a mood key")


func test_region_without_mood_shows_the_base_exactly() -> void:
	var v := _at(0, 105)
	assert_false(RegionMood.differs(v, base, 0.0), "deep in the south (no mood): the [look] values")


func test_inside_a_moody_region_shows_its_mood() -> void:
	var v := _at(-300, -450)
	_color_near(v["sun_color"], Color(0.8, 0.9, 1), "west's sun")
	assert_almost(v["fog_density"], 0.6, 0.0001)
	assert_almost(v["sun_energy"], 2.0, 0.0001)
	assert_almost(v["fog_begin"], 90.0, 0.0001, "a key the region leaves out stays the base")


func test_border_with_a_plain_region_is_half_each() -> void:
	var v := _at(-300, -200)  # on the west region's south edge (its max z)
	assert_almost(v["fog_density"], 0.5, 0.0001, "halfway between 0.4 and 0.6")
	_color_near(v["sun_color"], Color(0.9, 0.95, 1), "halfway sun")


func test_fade_runs_over_the_blend_distance() -> void:
	assert_almost(_at(-300, -200 + BLEND / 2.0 + 1.0)["fog_density"], 0.4, 0.0001,
			"past half the blend outside: the base")
	assert_almost(_at(-300, -200 - BLEND / 2.0 - 1.0)["fog_density"], 0.6, 0.0001,
			"past half the blend inside: the mood")
	var quarter: float = _at(-300, -200 - BLEND / 4.0)["fog_density"]
	assert_almost(quarter, 0.55, 0.0001, "a quarter in: 75% mood")
	var prev := 0.0
	for i in 9:
		var d: float = _at(-300, -200 + 40.0 - i * 10.0)["fog_density"]
		assert_true(d >= prev - 0.00001, "rises steadily walking in")
		prev = d


func test_two_moody_regions_meet_evenly() -> void:
	var v := _at(100, -450)  # the west/east border, far from the south
	assert_almost(v["fog_density"], 0.55, 0.0001, "half west, half east, no base")
	_color_near(v["sun_color"], Color(0.9, 0.85, 0.8), "the suns mixed evenly")


func test_map_edge_does_not_fade() -> void:
	assert_almost(_at(-399, -599)["fog_density"], 0.6, 0.0001, "the corner on the map's edge")


func test_target_clamps() -> void:
	west.mood = {"fog_begin": 500.0, "fog_end": 100.0, "fog_density": 3.0}
	var v := _at(-300, -450)
	assert_almost(v["fog_end"], 501.0, 0.0001, "fog_end at least 1 m past fog_begin")
	assert_almost(v["fog_density"], 1.0, 0.0001)


func test_ease_moves_part_way_and_snaps_when_empty() -> void:
	var goal := _at(-300, -450)
	assert_false(RegionMood.differs(RegionMood.ease_toward({}, goal, 0.1, 2.0), goal, 0.0),
			"nothing shown yet: straight to the goal")
	assert_false(RegionMood.differs(RegionMood.ease_toward(base, goal, 0.1, 0.0), goal, 0.0),
			"ease 0 snaps")
	var one := RegionMood.ease_toward(base, goal, 2.0, 2.0)
	assert_almost(one["fog_density"], 0.4 + 0.2 * (1.0 - exp(-1.0)), 0.0001, "63% after one ease time")
	var cur := base
	for i in 200:
		cur = RegionMood.ease_toward(cur, goal, 0.1, 2.0)
	assert_false(RegionMood.differs(cur, goal, 0.002), "there after 20 s")
	var split := RegionMood.ease_toward(RegionMood.ease_toward(base, goal, 0.5, 2.0), goal, 0.5, 2.0)
	var whole := RegionMood.ease_toward(base, goal, 1.0, 2.0)
	assert_almost(split["fog_density"], whole["fog_density"], 0.0001, "frame rate doesn't matter")


func test_differs_uses_epsilon() -> void:
	var a := base.duplicate()
	assert_false(RegionMood.differs(a, base, 0.002))
	a["sun_color"] = Color(1, 1, 0.999)
	assert_false(RegionMood.differs(a, base, 0.002), "a colour change under epsilon")
	a["sun_color"] = Color(1, 1, 0.99)
	assert_true(RegionMood.differs(a, base, 0.002))
	a = base.duplicate()
	a["fog_end"] = 420.5
	assert_false(RegionMood.differs(a, base, 0.002), "relative for big numbers")
	a["fog_end"] = 425.0
	assert_true(RegionMood.differs(a, base, 0.002))
	assert_true(RegionMood.differs({}, base, 0.002), "missing keys")


func test_validate_reports_bad_moods() -> void:
	var rules := RegionRules.new()
	rules.regions.append(south)
	rules.regions.append(west)
	assert_eq(rules.validate().size(), 0, "good moods")
	west.mood = {"fog_begin": 200.0, "fog_end": 100.0, "fog_density": 2.0}
	var errors := rules.validate()
	assert_eq(errors.size(), 2, "density out of range and fog_end before fog_begin: %s" % [errors])
