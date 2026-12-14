extends RegionTestCase
## Sunfall Vale (build order F9), the tier 2 region north-east of Ashvale on
## the ashvale map (data/regions.cfg [region_sunfall_vale], x 100..400, z
## -200..-600; Emberwaste, tier 3, waits past today's map): its outpost
## Lanternford (a Towns marker, a spawn point and a Forge), camps of today's
## kinds at tier 2 gear scores rising to the north, tier 2 nodes, the Sunfall
## River and Goldmere, roads from the Sunfall pass and the divide pass, and
## the Harvest Sundial seen from both. The checks are RegionTestCase's.

const REGION := "sunfall_vale"
const TOWN_NAME := "Lanternford"


func test_sunfall_vale_is_tier_2_with_a_palette() -> void:
	var r := region(REGION)
	assert_true(r != null, "data/regions.cfg has Sunfall Vale")
	if r == null:
		return
	assert_eq(r.name, "Sunfall Vale")
	assert_eq(r.tier, 2)
	assert_eq([r.gs_min, r.gs_max], [200, 299])
	assert_true(r.default_gear_score >= r.gs_min and r.default_gear_score <= r.gs_max)
	assert_true(r.has_palette(), "its own colours")
	assert_true(r.pine_share >= 0.0 and r.pine_share < 0.5, "mostly broadleaf")
	assert_true(RegionRules.for_map("ashvale").by_id("emberwaste") == null, "Emberwaste waits for a bigger map")


func test_sunfall_vale_has_its_outpost() -> void:
	# Recall goes to Lanternford from anywhere in the vale (and from the divide
	# pass), and still to Ashvale Hold from Ashvale.
	check_outpost(REGION, TOWN_NAME, [Vector3(300, 0, -450), Vector3(200, 0, -350), Vector3(330, 0, -280),
			Vector3(250, 0, -560), Vector3(115, 0, -420)])


func test_sunfall_vale_markers_stand_on_level_open_ground() -> void:
	check_level_open_ground(REGION, 40)


func test_sunfall_vale_camps() -> void:
	check_camps(REGION, 7, 4, -420.0)


func test_sunfall_vale_has_tier_2_nodes() -> void:
	check_nodes(REGION, 2, 5)


## Roads from the Sunfall pass and the divide pass to Lanternford, a pond, and
## the Harvest Sundial (15 m) seen from both pass roads.
func test_sunfall_vale_roads_water_and_landmark() -> void:
	check_roads_water_landmark(REGION, TOWN_NAME, ["SunfallPass", "DividePass"], 1,
			[Vector2(290, -215), Vector2(118, -420)], 12.0)


func test_sunfall_vale_is_reachable_on_the_navmesh() -> void:
	check_reachable(REGION, TOWN_NAME)
