extends RegionTestCase
## Drowsmere, the first Act 3 zone, a first layout in simple shapes on the
## ashvale map (data/regions.cfg [region_drowsmere], x -400..100, z
## -1000..-600, tier 3): its outpost Reedhollow, camps at tier 3 gear scores
## rising to the north, tier 3 nodes, the road through the thawed pass, and the
## Sunken Aerie seen from the causeway (RegionTestCase's checks); then what its
## quests and Act 3's wing abilities need of the Aerie: a level, open hall for
## the three drowned braziers, a stair up to the top room, and glide ledges a
## jump can't cross.

const REGION := "drowsmere"
const TOWN_NAME := "Reedhollow"
## The hall's middle (x, z) and how far around it stays level and clear (m).
const HALL := Vector2(-150, -850)
const HALL_RADIUS := 20.0
## Height of the mere's bed at the Aerie and of the tower's top floor (m).
const BED := 0.5
const TOP_FLOOR := 12.5


func test_drowsmere_is_tier_3_with_a_palette() -> void:
	var r := region(REGION)
	assert_true(r != null, "data/regions.cfg has Drowsmere")
	if r == null:
		return
	assert_eq(r.name, "Drowsmere")
	assert_eq(r.tier, 3)
	assert_eq([r.gs_min, r.gs_max], [300, 399])
	assert_eq(r.rect, Rect2(-400, -1000, 500, 400))
	assert_true(r.has_palette(), "its own colours")
	assert_true(r.cover != null, "its own trees and rocks")


func test_drowsmere_has_its_outpost() -> void:
	check_outpost(REGION, TOWN_NAME, [Vector3(-150, 0, -850), Vector3(-300, 0, -900), Vector3(-100, 0, -620),
			Vector3(50, 0, -800)])


func test_drowsmere_markers_stand_on_level_open_ground() -> void:
	check_level_open_ground(REGION, 45)


func test_drowsmere_camps() -> void:
	check_camps(REGION, 7, 4, -800.0)


func test_drowsmere_has_tier_3_nodes() -> void:
	check_nodes(REGION, 3, 8)


## The Aerie is seen from the causeway's last marker pole (quest 3.1).
func test_drowsmere_roads_water_and_landmark() -> void:
	check_roads_water_landmark(REGION, TOWN_NAME, ["ThawPass"], 5, [Vector2(-146, -757)], 15.0,
			["aerie_courtyard", "aerie_top"])


func test_drowsmere_is_reachable_on_the_navmesh() -> void:
	check_reachable(REGION, TOWN_NAME)


## The older regions keep their ground now the world is longer: the ground up
## to the old north edge is the old 800 x 800 m map's to the 1/64 m, away from
## the new pass.
func test_the_older_regions_keep_their_ground() -> void:
	var map := GameMap.instantiate_map("ashvale")
	var terrain := map.get_node("Terrain") as Terrain
	var now := terrain.shape()
	var old := terrain.make_shape()
	old.size_z = 0.0
	old.center = Vector2(0, -200)
	old.ridges = old.ridges.slice(0, 4)
	old.build()
	assert_eq(old.bounds(), Rect2(-400, -600, 800, 800))
	for x in range(-398, 399, 13):
		for z in range(-598, 199, 13):
			if Vector2(x + 100, z + 600).length() > 52.0:
				assert_eq(now.surface_height(x, z), old.surface_height(x, z), "(%d, %d)" % [x, z])
	map.free()


## Its ends rise into the same mountains as its sides, and the land kept for
## Emberwaste is walled off with nothing in it.
func test_the_empty_land_is_closed_off() -> void:
	var map := GameMap.instantiate_map("ashvale")
	var s := (map.get_node("Terrain") as Terrain).shape()
	for z in range(-960, -640, 4):
		assert_true(s.ridge_height(100, z) >= 30.0, "the Ember divide at z %d" % z)
	for x in range(110, 390, 4):
		assert_true(s.ridge_height(x, -600) >= 30.0, "the thaw ridge at x %d" % x)
	for group in GameMap.MARKER_GROUPS:
		for marker in map.markers(group):
			assert_false(marker.position.x > 100.0 and marker.position.z < -600.0, "%s in the closed land" % marker.name)
	map.free()


## The drowned hall: level, waist deep, open, with nothing standing in it but
## the three braziers' spots, far enough apart that a Wing ability lights one.
func test_the_hall_is_level_and_clear() -> void:
	var map := GameMap.instantiate_map("ashvale")
	var s := (map.get_node("Terrain") as Terrain).shape()
	for x in range(-20, 21, 2):
		for z in range(-20, 21, 2):
			if Vector2(x, z).length() <= HALL_RADIUS:
				assert_almost(s.surface_height(HALL.x + x, HALL.y + z), BED, 0.13, "(%d, %d)" % [x, z])
	assert_almost(s.water_height_at(HALL.x, HALL.y) - BED, 1.0, 0.13, "waist deep")
	for prop: Node in map.get_node(GameMap.PROPS).get_children():
		var body := prop as MapProp
		if body == null or body.position.distance_to(Vector3(HALL.x, 0, HALL.y)) > 60.0:
			continue
		for box in MapProp.colliders(body.kind, body.size, body.style_seed()):
			var b := body.transform * box
			var nearest := Vector2(clampf(HALL.x, b.position.x, b.end.x), clampf(HALL.y, b.position.z, b.end.z))
			assert_true(nearest.distance_to(HALL) >= HALL_RADIUS, "%s stands clear of the hall" % body.name)
	var spots: Array[Vector2] = []
	for spot: Node3D in map.get_node("WingLights").get_children():
		spots.append(Vector2(spot.position.x, spot.position.z))
		assert_true(spots[-1].distance_to(HALL) <= HALL_RADIUS - 5.0, "%s is well inside" % spot.name)
	assert_eq(spots.size(), 3)
	for i in 3:
		assert_true(spots[i].distance_to(spots[(i + 1) % 3]) >= 14.0, "braziers apart")
	map.free()


## The glide course (planned glide: 8 m/s forward, 1.2 m/s down, 2 s a jump;
## a plain jump from these ledges carries about 7 m): each gap 12 to 15 m and
## each ledge at least 2.5 m lower, from the top floor down.
func test_the_glide_ledges_need_a_glide() -> void:
	var map := GameMap.instantiate_map("ashvale")
	var props := map.get_node(GameMap.PROPS)
	var from := props.get_node("GlideLedge0") as MapProp
	assert_almost(from.position.y + from.size.y, TOP_FLOOR, 0.001, "it starts at the top floor")
	for id in ["GlideLedge1", "GlideLedge2", "GlideLanding"]:
		var to := props.get_node(id) as MapProp
		var gap := to.position.x - to.size.x / 2.0 - (from.position.x + from.size.x / 2.0)
		assert_true(gap >= 12.0 and gap <= 15.0, "%s: %.1f m away" % [id, gap])
		assert_true(from.position.y + from.size.y - to.position.y - to.size.y >= 2.4, "%s is lower" % id)
		from = to
	map.free()
