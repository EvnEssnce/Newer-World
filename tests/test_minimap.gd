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


func test_clamp_to_square_pins_far_icons_to_the_square_edge() -> void:
	assert_almost_vec(MinimapMath.clamp_to_square(Vector2(90, -95), 100.0), Vector2(90, -95),
			"a corner-ish point inside: unchanged (outside the circle, inside the square)")
	assert_almost_vec(MinimapMath.clamp_to_square(Vector2(300, 150), 100.0), Vector2(100, 50),
			"past the right side: on it, same direction")
	assert_almost_vec(MinimapMath.clamp_to_square(Vector2(-50, -400), 100.0), Vector2(-12.5, -100),
			"past the top")
	assert_almost_vec(MinimapMath.clamp_to_square(Vector2(500, 500), 100.0), Vector2(100, 100),
			"diagonal: the corner")
	assert_almost_vec(MinimapMath.clamp_to_square(Vector2.ZERO, 100.0), Vector2.ZERO)
	assert_true(MinimapMath.inside_square(Vector2(100, -100), 100.0), "the corner counts as inside")
	assert_false(MinimapMath.inside_square(Vector2(100.5, 0), 100.0))
	assert_true(MinimapMath.inside_square(Vector2(90, 90), 100.0), "inside the square's corner")
	assert_false(MinimapMath.inside(Vector2(90, 90), 100.0), "but outside the round rim")


func test_square_pin_on_a_turned_map() -> void:
	# The frame stays square to the screen while the map turns: a party member
	# 200 m west, camera looking west (yaw +90 degrees), 1 px per m, half side
	# 100: straight up on the map, pinned to the middle of the top edge.
	var west := Vector2(-200, 0)
	var offset := MinimapMath.to_map(west, Vector2.ZERO, PI / 2.0, 1.0)
	assert_almost_vec(MinimapMath.clamp_to_frame(offset, 100.0, true), Vector2(0, -100), "top edge")
	# Looking north-west (yaw +45 degrees): a point due north lands up and to
	# the right at 45 degrees, so the square pins it to the top-right corner
	# while the round rim keeps it on the circle.
	var north := Vector2(0, -400)
	var turned := MinimapMath.to_map(north, Vector2.ZERO, PI / 4.0, 1.0)
	assert_almost_vec(MinimapMath.clamp_to_frame(turned, 100.0, true), Vector2(100, -100), "corner")
	assert_almost(MinimapMath.clamp_to_frame(turned, 100.0, false).length(), 100.0, 0.001, "round rim")
	assert_true(MinimapMath.inside_frame(Vector2(95, 95), 100.0, true))
	assert_false(MinimapMath.inside_frame(Vector2(95, 95), 100.0, false))


func test_frame_edge_and_square_points() -> void:
	var up := Vector2(0, -1)
	assert_almost_vec(MinimapMath.frame_edge(up, 50.0, true), Vector2(0, -50), "square: middle of the top")
	assert_almost_vec(MinimapMath.frame_edge(up, 50.0, false), Vector2(0, -50), "round: top of the rim")
	var diagonal := Vector2(1, -1).normalized()
	assert_almost_vec(MinimapMath.frame_edge(diagonal, 50.0, true), Vector2(50, -50), "square: the corner")
	assert_almost(MinimapMath.frame_edge(diagonal, 50.0, false).length(), 50.0, 0.001, "round: on the rim")
	var corners := MinimapMath.square_points(Vector2(10, 10), 5.0)
	assert_eq(corners.size(), 4)
	assert_almost_vec(corners[0], Vector2(5, 5), "top left first")
	assert_almost_vec(corners[2], Vector2(15, 15), "bottom right")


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


func test_spawns_group_by_camp_name() -> void:
	var groups := MinimapMath.group_spawns([
		{"pos": Vector2(0, 0), "kind": "thorn", "camp": "west"},
		{"pos": Vector2(10, 0), "kind": "thorn", "camp": "west"},
		{"pos": Vector2(200, 0), "kind": "thorn", "camp": "east"},
		{"pos": Vector2(20, 30), "kind": "warden", "camp": "west"},
	], 30.0)
	assert_eq(groups.size(), 2, "two camps")
	assert_eq(groups[0]["count"], 3)
	assert_almost_vec(groups[0]["pos"], Vector2(10, 10), "the spawns' average")
	assert_almost(groups[0]["reach"], Vector2(10, 20).length(), 0.001, "to the farthest spawn")
	assert_almost(groups[1]["reach"], 0.0)


func test_spawns_without_a_camp_merge_by_kind_and_distance() -> void:
	var groups := MinimapMath.group_spawns([
		{"pos": Vector2(-55, 68), "kind": "husk"},
		{"pos": Vector2(-60, 74), "kind": "husk"},
		{"pos": Vector2(55, 62), "kind": "husk"},
		{"pos": Vector2(-50, 76), "kind": "husk"},
		{"pos": Vector2(-52, 70), "kind": "crag"},
		{"pos": Vector2(-58, 70), "kind": "husk", "camp": "named"},
	], 30.0)
	assert_eq(groups.size(), 4, "west husks, east husks, the crag, the named camp")
	assert_eq(groups[0]["kind"], "husk")
	assert_eq(groups[0]["count"], 3, "the west three together")
	assert_eq(groups[1]["count"], 1, "the east one apart (over 30 m away)")
	assert_eq(groups[2]["kind"], "crag", "another kind never joins")
	assert_eq(groups[3]["count"], 1, "a named camp never joins an unnamed group")


func assert_almost_vec(actual: Vector2, expected: Vector2, message: String = "") -> void:
	assert_true(actual.distance_to(expected) < 0.001, "%s: got %s, expected %s" % [message, actual, expected])


func test_zoom_steps_and_clamps() -> void:
	assert_almost(MinimapMath.step_zoom(1.0, 1.0, 1.25, 4.0), 1.25, 0.0001, "one step in")
	assert_almost(MinimapMath.step_zoom(2.0, -1.0, 2.0, 4.0), 1.0, 0.0001, "one step out")
	assert_almost(MinimapMath.step_zoom(3.5, 2.0, 1.25, 4.0), 4.0, 0.0001, "capped at the max")
	assert_almost(MinimapMath.step_zoom(1.0, -3.0, 1.25, 4.0), 1.0, 0.0001, "never below the whole map")
	assert_eq(MinimapMath.step_zoom(1.25, -1.0, 1.25, 4.0), 1.0, "back to exactly 1")
	assert_almost(MinimapMath.step_zoom(2.0, 1.0, 1.5, 0.5), 1.0, 0.0001, "a max under 1 means no zoom")


func test_zoomed_square_follows_the_focus_inside_the_map() -> void:
	var square := Rect2(-200, -200, 400, 400)
	var whole := MinimapMath.zoomed_square(square, 1.0, Vector2(50, -80))
	assert_almost_vec(whole.position, square.position, "1x is the whole map, wherever you are")
	assert_almost_vec(whole.size, square.size)
	var mid := MinimapMath.zoomed_square(square, 4.0, Vector2(30, -20))
	assert_almost_vec(mid.size, Vector2(100, 100), "4x shows a quarter of the side")
	assert_almost_vec(mid.get_center(), Vector2(30, -20), "centred on you")
	var corner := MinimapMath.zoomed_square(square, 4.0, Vector2(190, -195))
	assert_almost_vec(corner.position, Vector2(100, -200), "slid back inside at a corner")
	assert_true(square.encloses(corner), "never past the map's edge")
	var outside := MinimapMath.zoomed_square(square, 2.0, Vector2(-900, 900))
	assert_almost_vec(outside.position, Vector2(-200, 0), "a focus off the map clamps too")


func test_to_panel_maps_the_view_onto_the_box() -> void:
	var view := Rect2(100, -200, 100, 100)
	var box := Vector2(500, 500)
	assert_almost_vec(MinimapMath.to_panel(Vector2(100, -200), view, box), Vector2.ZERO, "top left")
	assert_almost_vec(MinimapMath.to_panel(Vector2(150, -150), view, box), Vector2(250, 250), "centre")
	assert_almost_vec(MinimapMath.to_panel(Vector2(200, -100), view, box), box, "bottom right")
	assert_almost_vec(MinimapMath.to_panel(Vector2(90, -150), view, box), Vector2(-50, 250),
			"past the view's edge is outside the box")


func test_icon_scale_grows_slower_than_the_zoom_and_is_capped() -> void:
	assert_almost(MinimapMath.icon_scale(1.0, 0.5, 2.0), 1.0, 0.0001, "1x: normal size")
	assert_almost(MinimapMath.icon_scale(4.0, 0.5, 3.0), 2.0, 0.0001, "4x at growth 0.5: twice")
	assert_almost(MinimapMath.icon_scale(4.0, 0.5, 1.5), 1.5, 0.0001, "capped")
	assert_almost(MinimapMath.icon_scale(4.0, 0.0, 2.0), 1.0, 0.0001, "growth 0: never grows")


func test_the_wood_icon_is_a_bushy_crown() -> void:
	var center := Vector2(10.0, 20.0)
	var crown := MapIcons.crown_points(center, 8.0)
	assert_eq(crown.size(), 48)
	var bottom := -INF
	var nearest := INF
	var farthest := 0.0
	for point in crown:
		bottom = maxf(bottom, point.y - center.y)
		nearest = minf(nearest, point.distance_to(center))
		farthest = maxf(farthest, point.distance_to(center))
	assert_almost(bottom, 4.8, 0.001, "a flat base where the trunk comes out")
	assert_true(farthest <= 8.0 + 0.001, "within its radius")
	assert_true(nearest >= 4.8 - 0.001 and nearest < 8.0 * 0.85, "scalloped: dips between the bumps")
	assert_false(Geometry2D.triangulate_polygon(crown).is_empty(), "a simple polygon that fills")


func test_stations_show_on_the_minimap_only_within_the_pin_range() -> void:
	var here := Vector2(100, -50)
	assert_true(MinimapMath.station_on_minimap(here + Vector2(30, 0), here, 150.0, 70.0), "inside the rim")
	assert_true(MinimapMath.station_on_minimap(here + Vector2(0, 120), here, 150.0, 70.0), "pinned to the rim")
	assert_true(MinimapMath.station_on_minimap(here + Vector2(150, 0), here, 150.0, 70.0), "exactly at the range")
	assert_false(MinimapMath.station_on_minimap(here + Vector2(120, 120), here, 150.0, 70.0),
			"past 150 m (170 m away): not drawn")
	assert_true(MinimapMath.station_on_minimap(here + Vector2(60, 0), here, 20.0, 70.0),
			"a range under the radius never hides what the minimap shows")
	assert_false(MinimapMath.station_on_minimap(here + Vector2(80, 0), here, 20.0, 70.0))


func test_tier_pips_one_per_tier_in_a_row_over_the_badge() -> void:
	var at := Vector2(50, 40)
	assert_eq(MapIcons.tier_pips(at, 14.0, 1).size(), 0, "tier 1: no pips")
	for tier in [2, 3]:
		var pips := MapIcons.tier_pips(at, 14.0, tier)
		assert_eq(pips.size(), tier)
		var mid := Vector2.ZERO
		for pip in pips:
			assert_almost(pip.y, pips[0].y, 0.001, "one row")
			assert_true(pip.y < at.y - 7.0, "above the badge")
			mid += pip
		assert_almost(mid.x / tier, at.x, 0.001, "centred over the icon")
		assert_true(pips[1].x - pips[0].x > 14.0 * MapIcons.TIER_PIP_RADIUS * 2.0, "pips don't touch")


func test_tier_nodes_draw_bigger() -> void:
	assert_almost(MapIcons.tier_size(14.0, 1), 14.0, 0.001)
	assert_true(MapIcons.tier_size(14.0, 2) > 14.0)
	assert_true(MapIcons.tier_size(14.0, 3) > MapIcons.tier_size(14.0, 2))


const MAP := Rect2(-400, -600, 800, 800)  # the world square, x/z
const BOX := Vector2(400, 400)  # panel pixels


func test_pan_moves_the_view_with_the_drag_and_keeps_it_inside_the_map() -> void:
	# At 4x the view is 200 m across in 400 px: 2 px a metre.
	var focus := Vector2(0, -200)
	var panned := MinimapMath.pan_focus(MAP, 4.0, focus, Vector2(40, -20), BOX)
	assert_almost_vec(panned, Vector2(-20, -190), "dragging right/up shows what's west/south")
	var far := MinimapMath.pan_focus(MAP, 4.0, focus, Vector2(-5000, 5000), BOX)
	assert_almost_vec(far, Vector2(300, -500), "stops with the view at the map's north-east corner")
	assert_almost_vec(MinimapMath.pan_focus(MAP, 1.0, focus, Vector2(100, 100), BOX), MAP.get_center(),
			"at 1x the whole map shows: nothing to pan")


func test_pan_starts_from_where_the_view_really_is() -> void:
	# A focus past the edge (you near the map's corner) is slid inside first,
	# so the first drag moves the view at once.
	var corner := Vector2(390, 190)
	var view := MinimapMath.zoomed_square(MAP, 4.0, corner)
	var panned := MinimapMath.pan_focus(MAP, 4.0, corner, Vector2(20, 0), BOX)
	assert_almost_vec(panned, view.get_center() - Vector2(10, 0))


func test_zoom_keeps_the_point_under_the_cursor() -> void:
	var focus := Vector2(-100, -250)
	var point := Vector2(300, 100)  # panel pixels
	var view := MinimapMath.zoomed_square(MAP, 2.0, focus)
	var under := view.position + point / BOX * view.size
	var new_focus := MinimapMath.zoom_focus(MAP, 2.0, 3.0, focus, point, BOX)
	var new_view := MinimapMath.zoomed_square(MAP, 3.0, new_focus)
	assert_almost_vec(new_view.position + point / BOX * new_view.size, under, "the same world point")
	assert_almost(new_view.size.x, 800.0 / 3.0, 0.001)
	# Zooming about the middle keeps the focus.
	assert_almost_vec(MinimapMath.zoom_focus(MAP, 2.0, 3.0, focus, BOX / 2.0, BOX), focus)


func test_zoom_about_a_point_near_the_edge_stays_inside_the_map() -> void:
	var new_focus := MinimapMath.zoom_focus(MAP, 1.0, 1.25, MAP.get_center(), Vector2(0, 0), BOX)
	var view := MinimapMath.zoomed_square(MAP, 1.25, new_focus)
	assert_true(MAP.encloses(view), "inside the map")
	assert_almost_vec(view.position, MAP.position, "zoomed toward the north-west corner")
	assert_almost_vec(MinimapMath.zoom_focus(MAP, 3.0, 1.0, Vector2(250, 100), Vector2(10, 10), BOX),
			MAP.get_center(), "back to 1x: the whole map")


func test_enemies_in_a_fight_are_drawn_as_fighting() -> void:
	assert_true(MapIcons.enemy_fighting(EnemyBrain.Mode.CHASE), "chasing")
	assert_true(MapIcons.enemy_fighting(EnemyBrain.Mode.ATTACK), "attacking")
	assert_true(MapIcons.enemy_fighting(EnemyBrain.Mode.STAGGERED), "staggered")
	assert_false(MapIcons.enemy_fighting(EnemyBrain.Mode.IDLE), "idle at its camp")
	assert_false(MapIcons.enemy_fighting(EnemyBrain.Mode.RETURN), "walking home has given up")


func test_fighting_enemies_are_drawn_bigger() -> void:
	var style := MapIcons.EnemyStyle.new()
	style.fighting_scale = 1.5
	assert_almost(MapIcons.enemy_size(8.0, true, style), 12.0, 0.001, "fighting grows")
	assert_almost(MapIcons.enemy_size(8.0, false, style), 8.0, 0.001, "idle keeps its size")


func test_zoom_steps_are_sorted_positive_and_unique() -> void:
	assert_eq(MinimapMath.zoom_steps([110.0, 40, 70.0, 40.0, -3.0, "x", 0.0], 70.0), [40.0, 70.0, 110.0])
	assert_eq(MinimapMath.zoom_steps(null, 70.0), [70.0], "no steps: the radius alone")
	assert_eq(MinimapMath.zoom_steps([], 55.0), [55.0])


func test_nearest_zoom_step() -> void:
	var steps: Array[float] = [40.0, 70.0, 110.0, 160.0]
	assert_eq(MinimapMath.nearest_zoom_step(70.0, steps), 1)
	assert_eq(MinimapMath.nearest_zoom_step(5.0, steps), 0)
	assert_eq(MinimapMath.nearest_zoom_step(500.0, steps), 3)
	assert_eq(MinimapMath.nearest_zoom_step(55.0, steps), 0, "a tie goes closer")
	assert_eq(MinimapMath.nearest_zoom_step(60.0, steps), 1)


func test_minimap_radius_from_a_setting() -> void:
	var steps: Array[float] = [40.0, 70.0, 110.0, 160.0]
	assert_eq(MinimapMath.minimap_radius(null, 70.0, steps), 70.0)
	assert_eq(MinimapMath.minimap_radius(150, 70.0, steps), 160.0, "ints work, snapped")
	assert_eq(MinimapMath.minimap_radius("far", 70.0, steps), 70.0, "not a number: the default")
	var none: Array[float] = []
	assert_eq(MinimapMath.minimap_radius(40.0, 70.0, none), 70.0)


func test_step_minimap_radius() -> void:
	var steps: Array[float] = [40.0, 70.0, 110.0, 160.0]
	assert_eq(MinimapMath.step_minimap_radius(70.0, steps, true), 40.0)
	assert_eq(MinimapMath.step_minimap_radius(70.0, steps, false), 110.0)
	assert_eq(MinimapMath.step_minimap_radius(40.0, steps, true), 40.0, "closest stays")
	assert_eq(MinimapMath.step_minimap_radius(160.0, steps, false), 160.0, "farthest stays")
	assert_eq(MinimapMath.step_minimap_radius(90.0, steps, true), 70.0, "between steps: the next one in")
	assert_eq(MinimapMath.step_minimap_radius(90.0, steps, false), 110.0)
	assert_eq(MinimapMath.step_minimap_radius(10.0, steps, true), 40.0, "below every step: the closest")


func test_view_ring_only_when_zoomed_out_past_it() -> void:
	assert_false(MinimapMath.show_view_ring(70.0, 60.0, 100.0), "the default zoom: no ring")
	assert_true(MinimapMath.show_view_ring(110.0, 60.0, 100.0))
	assert_true(MinimapMath.show_view_ring(160.0, 60.0, 100.0))
	assert_false(MinimapMath.show_view_ring(110.0, 120.0, 100.0), "the view reaches past the rim")
	assert_false(MinimapMath.show_view_ring(160.0, 60.0, 0.0), "0 = never")


func test_stations_and_pins_follow_the_zoom() -> void:
	var here := Vector2.ZERO
	var forge := Vector2(130.0, 0.0)
	# 40 m: within the 150 m pin range, so pinned to the rim.
	assert_true(MinimapMath.station_on_minimap(forge, here, 150.0, 40.0))
	assert_false(MinimapMath.station_on_minimap(Vector2(155.0, 0.0), here, 150.0, 40.0))
	# 160 m: past the pin range, the station inside the rim is still drawn.
	assert_true(MinimapMath.station_on_minimap(Vector2(155.0, 0.0), here, 150.0, 160.0))
	# The pixel offset of a point 30 m east on a 112 px minimap at each zoom.
	for radius_m: float in [40.0, 160.0]:
		var scale := 112.0 / radius_m
		var p := MinimapMath.to_map(Vector2(30.0, 0.0), here, 0.0, scale)
		assert_almost(p.x, 30.0 * scale, 0.001)
		var pinned := MinimapMath.clamp_to_frame(MinimapMath.to_map(forge, here, 0.0, scale), 100.0, false)
		assert_almost(pinned.length(), minf(130.0 * scale, 100.0), 0.001, "pinned at the rim or inside")


func test_full_map_layout_puts_the_legend_right_of_the_map() -> void:
	var legend := Vector2(170, 380)
	var parts := MinimapMath.full_map_layout(Vector2(1920, 1080), 0.86, 34.0, 10.0, 12.0, legend)
	var map: Rect2 = parts["map"]
	var frame: Rect2 = parts["frame"]
	var box: Rect2 = parts["legend"]
	assert_almost(map.size.x, map.size.y, 0.001, "the map is a square")
	assert_true(frame.encloses(map), "the map's window holds the map")
	assert_almost(box.position.x, frame.end.x + 12.0, 0.001, "the legend sits the gap to the right")
	assert_almost(box.position.y, frame.position.y, 0.001, "tops aligned")
	assert_eq(box.size, legend, "the legend keeps its size")
	assert_almost(frame.size.y, 1080.0 * 0.86, 1.0, "the height decides the map at 1080p")
	# Centred together.
	assert_almost(frame.position.x, 1920.0 - box.end.x, 1.0, "centred across the screen")


func test_full_map_layout_fits_small_screens_by_shrinking_the_map() -> void:
	var legend := Vector2(170, 380)
	# 1280x720 and 1920x1080 at UI scale 1.5 (the canvas is the window / 1.5).
	for screen: Vector2 in [Vector2(1280, 720) / 1.5, Vector2(1920, 1080) / 1.5, Vector2(1280, 720)]:
		var parts := MinimapMath.full_map_layout(screen, 0.86, 34.0, 10.0, 12.0, legend)
		var everything: Rect2 = (parts["frame"] as Rect2).merge(parts["legend"])
		assert_true(Rect2(Vector2.ZERO, screen).encloses(everything), "fits %s" % screen)
		assert_eq((parts["legend"] as Rect2).size.x, legend.x, "legend width kept at %s" % screen)
	# A narrow screen: the width decides, the map shrinks, the legend doesn't.
	var narrow := MinimapMath.full_map_layout(Vector2(600, 800), 0.86, 34.0, 10.0, 12.0, legend)
	var map: Rect2 = narrow["map"]
	assert_almost(map.size.x, floorf(600.0 * 0.86 - 20.0 - 12.0 - 170.0), 0.001, "map shrinks to fit")
	assert_true((narrow["legend"] as Rect2).end.x <= 600.0, "legend on screen")


func test_full_map_layout_keeps_a_legend_no_taller_than_the_map_window() -> void:
	var parts := MinimapMath.full_map_layout(Vector2(853, 300), 0.86, 34.0, 10.0, 12.0, Vector2(170, 500))
	assert_almost((parts["legend"] as Rect2).size.y, (parts["frame"] as Rect2).size.y, 0.001)


func test_minimap_pan_follows_the_drag() -> void:
	# 2 px a metre, north up: dragging right shows what's west (the ground follows the cursor).
	var focus := Vector2(0, -200)
	assert_almost_vec(MinimapMath.pan_minimap(MAP, 50.0, focus, Vector2(20, -10), 0.0, 2.0), Vector2(-10, -195))


func test_minimap_pan_respects_the_turn() -> void:
	# Turned to look west (+90 degrees): west is up, so dragging down shows
	# what's further west... the ground under the cursor stays under it.
	var focus := Vector2(0, -200)
	for yaw: float in [0.0, PI / 2.0, -1.1, 2.7]:
		var cursor := Vector2(30, -15)
		var under := MinimapMath.to_world(cursor, focus, yaw, 2.0)
		var drag := Vector2(14, 22)
		var moved := MinimapMath.pan_minimap(MAP, 50.0, focus, drag, yaw, 2.0)
		assert_almost_vec(MinimapMath.to_world(cursor + drag, moved, yaw, 2.0), under,
				"the ground follows the cursor at yaw %.1f" % yaw)


func test_minimap_pan_stays_inside_the_map() -> void:
	var far := MinimapMath.pan_minimap(MAP, 50.0, Vector2(0, -200), Vector2(-5000, 5000), 0.0, 2.0)
	assert_almost_vec(far, Vector2(350, -550), "stops with the minimap's square at the north-east corner")
	# Reach wider than the map: only its centre.
	var small := Rect2(-30, -30, 60, 60)
	assert_almost_vec(MinimapMath.pan_minimap(small, 70.0, Vector2.ZERO, Vector2(40, 40), 0.0, 1.0), Vector2.ZERO)


func test_minimap_pan_from_past_the_edge_doesnt_jump() -> void:
	# You stand near the map's west edge: the minimap shows past it. A drag
	# along the edge moves only along it, and a drag outward goes no farther.
	var focus := Vector2(-390, -200)
	assert_almost_vec(MinimapMath.pan_minimap(MAP, 50.0, focus, Vector2(0, 10), 0.0, 2.0), Vector2(-390, -205),
			"no jump inward on the first pixel")
	assert_almost_vec(MinimapMath.pan_minimap(MAP, 50.0, focus, Vector2(20, 0), 0.0, 2.0), Vector2(-390, -200),
			"can't go farther out")
	assert_almost_vec(MinimapMath.pan_minimap(MAP, 50.0, focus, Vector2(-20, 0), 0.0, 2.0), Vector2(-380, -200),
			"moving inward is free")


func test_recentre_mark_sits_on_the_rim_bottom_left() -> void:
	var round_mark := MinimapMath.recentre_mark(Vector2(100, 100), 50.0, false)
	assert_almost(round_mark.distance_to(Vector2(100, 100)), 50.0, 0.001, "on the circle")
	assert_true(round_mark.x < 100.0 and round_mark.y > 100.0, "bottom left")
	assert_almost_vec(MinimapMath.recentre_mark(Vector2(100, 100), 50.0, true), Vector2(50, 150), "the square's corner")


func test_a_name_goes_where_no_other_name_is() -> void:
	var text := Vector2(80.0, 14.0)
	var none: Array[Rect2] = []
	var under := MinimapMath.free_label(Vector2(100.0, 100.0), 10.0, text, none)
	assert_eq(under, Rect2(60.0, 110.0, 80.0, 14.0), "centred under its mark")
	var one: Array[Rect2] = [under]
	var over := MinimapMath.free_label(Vector2(100.0, 100.0), 10.0, text, one)
	assert_eq(over, Rect2(60.0, 76.0, 80.0, 14.0), "else over it")
	var two: Array[Rect2] = [under, over]
	var lower := MinimapMath.free_label(Vector2(100.0, 100.0), 10.0, text, two)
	assert_eq(lower, Rect2(60.0, 124.0, 80.0, 14.0), "else a row further down")


func test_nodes_above_your_level_are_off_the_maps() -> void:
	var levels := {"mining": 19}
	var source := MapSource.new()
	source.node_tiers = PackedInt32Array([1, 2])
	assert_true(source.node_shown(1), "nothing locked without a rule")
	source.locked_level = func(i: int) -> int: return 20 if i == 1 and levels["mining"] < 20 else 0
	assert_true(source.node_shown(0))
	assert_false(source.node_shown(1), "needs Mining 20")
	assert_false(source.shows_tiered_nodes(), "so no legend entry either")
	levels["mining"] = 20
	assert_true(source.node_shown(1), "shown as soon as you reach it")
	assert_true(source.shows_tiered_nodes())


func test_the_legend_names_tier_2_nodes_once_one_is_shown() -> void:
	var panel := MapPanel.new()
	panel._source = MapSource.new()
	panel._source.node_tiers = PackedInt32Array([2])
	panel._source.locked_level = func(_i: int) -> int: return 20
	assert_false("Tier 2 node" in panel.legend_entries())
	panel._source.locked_level = Callable()
	assert_true("Tier 2 node" in panel.legend_entries())
	panel.free()
