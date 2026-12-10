extends TestCase
## MinimapMath: the minimap's and full map's transforms, rim pins, the map
## picture's square and camp marks.

const NORTH := Vector2(0, -10)  # 10 m north of the origin (x, z)
const EAST := Vector2(10, 0)


func test_north_up_puts_north_up_and_east_right() -> void:
	assert_almost_vec(MinimapMath.to_map(NORTH, Vector2.ZERO, 0.0, 2.0), Vector2(0, -20), "north is up")
	assert_almost_vec(MinimapMath.to_map(EAST, Vector2.ZERO, 0.0, 2.0), Vector2(20, 0), "east is right")


func test_offsets_are_from_the_centre() -> void:
	var centre := Vector2(100, 50)
	assert_almost_vec(MinimapMath.to_map(centre, centre, 0.7, 3.0), Vector2.ZERO, "the centre is the middle")
	assert_almost_vec(MinimapMath.to_map(centre + EAST, centre, 0.0, 1.0), Vector2(10, 0))


func test_turned_map_puts_the_camera_view_up() -> void:
	# A camera yaw of +90 degrees looks west (-X): west must be up.
	var west := Vector2(-10, 0)
	assert_almost_vec(MinimapMath.to_map(west, Vector2.ZERO, PI / 2.0, 1.0), Vector2(0, -10), "west up")
	assert_almost_vec(MinimapMath.to_map(NORTH, Vector2.ZERO, PI / 2.0, 1.0), Vector2(10, 0),
			"north is then to the right")
	# Looking east (-90 degrees): east is up.
	assert_almost_vec(MinimapMath.to_map(EAST, Vector2.ZERO, -PI / 2.0, 1.0), Vector2(0, -10), "east up")
	# Whatever the yaw, the camera's forward (-sin, -cos) is straight up.
	for yaw: float in [0.3, 1.9, -2.4, 3.1]:
		var forward := Vector2(-sin(yaw), -cos(yaw)) * 5.0
		assert_almost_vec(MinimapMath.to_map(forward, Vector2.ZERO, yaw, 1.0), Vector2(0, -5),
				"forward is up at yaw %.1f" % yaw)


func test_to_world_inverts_to_map() -> void:
	var centre := Vector2(-40, 75)
	for yaw: float in [0.0, 0.8, -2.2]:
		var p := Vector2(12.5, -33.0)
		var offset := MinimapMath.to_map(p, centre, yaw, 1.7)
		assert_almost_vec(MinimapMath.to_world(offset, centre, yaw, 1.7), p, "round trip at %.1f" % yaw)


func test_canvas_transform_matches_to_map() -> void:
	var centre := Vector2(30, -20)
	var origin := Vector2(115, 115)
	var t := MinimapMath.world_to_canvas(centre, 1.1, 2.5, origin)
	var p := Vector2(41, -7)
	assert_almost_vec(t * p, origin + MinimapMath.to_map(p, centre, 1.1, 2.5))


func test_heading_follows_facing_and_turn() -> void:
	assert_almost_vec(MinimapMath.heading(0.0, 0.0), Vector2(0, -1), "facing north on a north-up map: up")
	assert_almost_vec(MinimapMath.heading(-PI / 2.0, 0.0), Vector2(1, 0), "facing east: right")
	assert_almost_vec(MinimapMath.heading(1.3, 1.3), Vector2(0, -1), "facing where the camera looks: up")
	assert_almost_vec(MinimapMath.heading(0.0, -PI / 2.0), Vector2(-1, 0),
			"facing north while looking east: left")


func test_clamp_to_radius_pins_far_icons_to_the_rim() -> void:
	assert_almost_vec(MinimapMath.clamp_to_radius(Vector2(30, 40), 100.0), Vector2(30, 40), "inside: unchanged")
	assert_almost_vec(MinimapMath.clamp_to_radius(Vector2(300, 400), 100.0), Vector2(60, 80),
			"outside: on the rim, same direction")
	assert_almost_vec(MinimapMath.clamp_to_radius(Vector2.ZERO, 100.0), Vector2.ZERO)
	assert_true(MinimapMath.inside(Vector2(60, 80), 100.0), "on the rim counts as inside")
	assert_false(MinimapMath.inside(Vector2(61, 80), 100.0))


func test_clamp_to_rect() -> void:
	var rect := Rect2(10, 10, 100, 100)
	assert_almost_vec(MinimapMath.clamp_to_rect(Vector2(50, 50), rect), Vector2(50, 50))
	assert_almost_vec(MinimapMath.clamp_to_rect(Vector2(-5, 300), rect), Vector2(10, 110))


func test_image_square_is_square_and_centred() -> void:
	var square := MinimapMath.image_square(Rect2(-200, -200, 400, 400), 4.0)
	assert_almost_vec(square.position, Vector2(-204, -204))
	assert_almost_vec(square.size, Vector2(408, 408))
	var wide := MinimapMath.image_square(Rect2(0, 10, 60, 20), 0.0)
	assert_almost_vec(wide.size, Vector2(60, 60), "the longer side")
	assert_almost_vec(wide.get_center(), Vector2(30, 20), "same centre")


func test_uv_and_fit() -> void:
	var square := Rect2(-30, -30, 60, 60)
	assert_almost_vec(MinimapMath.uv(Vector2(-30, -30), square), Vector2.ZERO, "north-west corner")
	assert_almost_vec(MinimapMath.uv(Vector2(30, 30), square), Vector2.ONE, "south-east corner")
	assert_almost_vec(MinimapMath.uv(Vector2.ZERO, square), Vector2(0.5, 0.5))
	assert_almost(MinimapMath.fit_scale(square, Vector2(600, 900)), 10.0, 0.0001, "the smaller side fits")


func test_circle_points() -> void:
	var points := MinimapMath.circle_points(Vector2(5, 5), 10.0, 4)
	assert_eq(points.size(), 4)
	assert_almost_vec(points[0], Vector2(5, -5), "starts straight up")
	for p in points:
		assert_almost(p.distance_to(Vector2(5, 5)), 10.0)


func test_camps_group_by_camp_name() -> void:
	var marks := MinimapMath.group_camps([
		{"pos": Vector2(0, 0), "kind": "thorn", "camp": "west", "gear_score": 140},
		{"pos": Vector2(10, 0), "kind": "thorn", "camp": "west", "gear_score": 145},
		{"pos": Vector2(200, 0), "kind": "thorn", "camp": "east", "gear_score": 150},
		{"pos": Vector2(20, 30), "kind": "thorn", "camp": "west", "gear_score": 140},
	], 30.0)
	assert_eq(marks.size(), 2, "two camps")
	assert_eq(marks[0]["count"], 3)
	assert_almost_vec(marks[0]["pos"], Vector2(10, 10), "the markers' average")
	assert_eq(marks[0]["gs_min"], 140)
	assert_eq(marks[0]["gs_max"], 145)
	assert_eq(MinimapMath.gear_score_text(marks[0]), "GS 140-145")
	assert_eq(MinimapMath.gear_score_text(marks[1]), "GS 150")
	assert_false(marks[0].has("camp"), "camp names aren't drawn")


func test_camps_without_a_name_merge_by_kind_and_distance() -> void:
	var marks := MinimapMath.group_camps([
		{"pos": Vector2(-55, 68), "kind": "husk", "gear_score": 120},
		{"pos": Vector2(-60, 74), "kind": "husk", "gear_score": 120},
		{"pos": Vector2(55, 62), "kind": "husk", "gear_score": 120},
		{"pos": Vector2(-50, 76), "kind": "husk", "gear_score": 120},
		{"pos": Vector2(-52, 70), "kind": "crag", "gear_score": 180},
		{"pos": Vector2(-58, 70), "kind": "husk", "camp": "named", "gear_score": 120},
	], 30.0)
	assert_eq(marks.size(), 4, "west husks, east husks, the crag, the named camp")
	assert_eq(marks[0]["kind"], "husk")
	assert_eq(marks[0]["count"], 3, "the west three together")
	assert_eq(marks[1]["count"], 1, "the east one apart (over 30 m away)")
	assert_eq(marks[2]["kind"], "crag", "another kind never joins")
	assert_eq(marks[3]["count"], 1, "a named camp never joins an unnamed mark")


func assert_almost_vec(actual: Vector2, expected: Vector2, message: String = "") -> void:
	assert_true(actual.distance_to(expected) < 0.001, "%s: got %s, expected %s" % [message, actual, expected])
