extends RegionTestCase
## Coldmarch (build order F8), the tier 2 region north of Ashvale on the
## ashvale map (data/regions.cfg [region_coldmarch]): its outpost (Coldmarch
## Watch: a Towns marker, a spawn point and a Forge), camps of today's kinds at
## tier 2 gear scores, tier 2 nodes, water, roads and a landmark. The checks
## are RegionTestCase's (shared with Sunfall Vale).

const REGION := "coldmarch"
const TOWN_NAME := "Coldmarch Watch"


func test_coldmarch_has_its_outpost() -> void:
	# Recall goes to the Watch from anywhere in Coldmarch's south, and still to
	# Ashvale Hold from Ashvale.
	check_outpost(REGION, TOWN_NAME, [Vector3(-200, 0, -450), Vector3(40, 0, -300), Vector3(-110, 0, -260)])


func test_coldmarch_markers_stand_on_level_open_ground() -> void:
	check_level_open_ground(REGION, 40)


func test_coldmarch_camps() -> void:
	check_camps(REGION, 6, 4, -420.0)


func test_coldmarch_has_tier_2_nodes() -> void:
	check_nodes(REGION, 2, 5)


## Roads from both northern passes to the Watch and on to every camp, a pond,
## and a landmark (the Frostfang Stones) tall enough to see from the North Pass.
func test_coldmarch_roads_water_and_landmark() -> void:
	check_roads_water_landmark(REGION, TOWN_NAME, ["NorthPass", "NorthWestPass"], 1, [Vector2(20, -215)], 8.0)


func test_coldmarch_is_reachable_on_the_navmesh() -> void:
	check_reachable(REGION, TOWN_NAME)
