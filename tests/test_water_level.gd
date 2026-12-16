extends TestCase
## WaterLevel: drops and zone looks drawn at the water surface over a bed,
## and when wading bodies ripple it (drawing only).


func _shape_with_pond() -> TerrainShape:
	var s := TerrainShape.new()
	s.size = 120.0
	s.noise_amplitude = 0.5
	s.edge_start = 55.0
	s.waters.append([Vector2(0, 0), 12.0, 1.2, 4.0, 8.0, NAN, 0.0])
	s.build()
	return s


func test_lifted_takes_the_surface_only_over_a_bed() -> void:
	assert_eq(WaterLevel.lifted(-1.0, 0.0), 0.0, "on a bed: at the surface")
	assert_eq(WaterLevel.lifted(0.5, 0.0), 0.5, "a bank over the surface stays")
	assert_eq(WaterLevel.lifted(2.0, NAN), 2.0, "no water")


func test_depth() -> void:
	assert_almost(WaterLevel.depth(-0.75, 0.25), 1.0, 0.0001)
	assert_eq(WaterLevel.depth(1.0, 0.25), 0.0, "dry")
	assert_eq(WaterLevel.depth(1.0, NAN), 0.0, "no water")


func test_a_drop_on_the_pond_bed_floats_at_the_surface() -> void:
	var s := _shape_with_pond()
	var surface := s.water_surface(0)
	var bed := s.surface_height(0.0, 0.0)
	assert_true(bed < surface - 0.5, "the middle is under water")
	var lifted := WaterLevel.lift_point(s, 0.0, Vector3(0.0, bed, 0.0))
	assert_almost(lifted.y, surface, 0.0001)
	assert_eq(Vector2(lifted.x, lifted.z), Vector2.ZERO, "only its height changes")


func test_the_terrain_offset_moves_the_surface_too() -> void:
	var s := _shape_with_pond()
	var bed := s.surface_height(0.0, 0.0) + 10.0
	var lifted := WaterLevel.lift_point(s, 10.0, Vector3(0.0, bed, 0.0))
	assert_almost(lifted.y, s.water_surface(0) + 10.0, 0.0001)


func test_dry_ground_and_a_bank_stay_where_they_are() -> void:
	var s := _shape_with_pond()
	# Far from the pond: no water at all.
	var far := Vector3(40.0, s.surface_height(40.0, 0.0), 0.0)
	assert_eq(WaterLevel.lift_point(s, 0.0, far), far)
	assert_true(is_nan(WaterLevel.surface_on(s, 0.0, 40.0, 0.0)))
	# On the bank, inside the pond's reach but over the waterline: unchanged.
	var x := 12.0 * 1.0 + 2.5
	var bank := Vector3(x, s.surface_height(x, 0.0), 0.0)
	assert_true(not is_nan(WaterLevel.surface_on(s, 0.0, x, 0.0)), "within the pond's reach")
	assert_true(bank.y >= s.water_surface(0), "the bank is over the water")
	assert_eq(WaterLevel.lift_point(s, 0.0, bank), bank)


func test_no_shape_changes_nothing() -> void:
	var p := Vector3(1, 2, 3)
	assert_eq(WaterLevel.lift_point(null, 0.0, p), p)


func test_wading_needs_depth_and_feet_near_the_surface() -> void:
	assert_true(WaterLevel.is_wading(-0.5, -0.5, 0.0, 0.15, 0.25), "standing on the bed")
	assert_true(WaterLevel.is_wading(0.2, -0.5, 0.0, 0.15, 0.25), "a hop, still at the surface")
	assert_false(WaterLevel.is_wading(1.5, -0.5, 0.0, 0.15, 0.25), "jumping over it")
	assert_false(WaterLevel.is_wading(-0.1, -0.1, 0.0, 0.15, 0.25), "the wet shallows")
	assert_false(WaterLevel.is_wading(0.0, 0.0, NAN, 0.15, 0.25), "no water")


func test_ring_interval_follows_speed() -> void:
	assert_eq(WaterLevel.ring_interval(0.0, 0.8, 0.35, 6.0, 1.6), 1.6, "standing")
	assert_eq(WaterLevel.ring_interval(0.0, 0.8, 0.35, 6.0, 0.0), 0.0, "no idle rings")
	assert_almost(WaterLevel.ring_interval(6.0, 0.8, 0.35, 6.0, 1.6), 0.35, 0.0001)
	assert_almost(WaterLevel.ring_interval(3.0, 0.8, 0.35, 6.0, 1.6), 0.7, 0.0001, "slower")
	assert_almost(WaterLevel.ring_interval(30.0, 0.8, 0.35, 6.0, 1.6), 0.175, 0.0001,
			"a roll: at most twice as often")
	assert_almost(WaterLevel.ring_interval(1.0, 0.8, 0.35, 6.0, 1.6), 0.7, 0.0001,
			"at most half as often")


func test_the_timer_spawns_at_once_then_every_interval() -> void:
	var step := WaterLevel.step_timer(0.0, 0.016, 0.35)
	assert_eq(step[1], 1, "starting to wade spawns at once")
	var timer: float = step[0]
	var spawned := 0
	for i in 60:  # one second at 60 fps
		step = WaterLevel.step_timer(timer, 1.0 / 60.0, 0.35)
		timer = step[0]
		spawned += int(step[1])
	assert_eq(spawned, 2, "then one every 0.35 s: two more in the next second")


func test_the_timer_stops_and_caps_a_long_frame() -> void:
	assert_eq(WaterLevel.step_timer(0.2, 0.1, 0.0), [0.0, 0], "out of the water")
	var step := WaterLevel.step_timer(0.1, 5.0, 0.35)
	assert_eq(step[1], 2, "at most two after a hitch")
	assert_true(float(step[0]) > 0.0, "and waits a whole interval")


func test_a_ring_grows_and_fades() -> void:
	var start := WaterLevel.ring_at(0.0, 1.0, 0.3, 1.5, 0.6)
	assert_almost(start.x, 0.3, 0.0001)
	assert_almost(start.y, 0.6, 0.0001)
	var half := WaterLevel.ring_at(0.5, 1.0, 0.3, 1.5, 0.6)
	assert_true(half.x > 0.3 + 0.6 * 1.2, "grows fast first (eases out)")
	assert_almost(half.y, 0.3, 0.0001)
	var done := WaterLevel.ring_at(2.0, 1.0, 0.3, 1.5, 0.6)
	assert_almost(done.x, 1.5, 0.0001)
	assert_eq(done.y, 0.0)


## A pond whose blend back to the land dips into a hollow past its bank: the
## hollow's ground is below the pond's level but no water is drawn there.
func _shape_with_hollow() -> TerrainShape:
	var s := TerrainShape.new()
	s.size = 120.0
	s.noise_amplitude = 0.5
	s.edge_start = 55.0
	s.waters.append([Vector2(0, 0), 12.0, 1.2, 4.0, 12.0, NAN, 0.0])
	s.hills.append([Vector2(24, 0), 6.0, -3.0])  # a hollow
	s.build()
	return s


func test_a_dry_hollow_past_the_bank_has_no_water_and_no_wading() -> void:
	var s := _shape_with_hollow()
	var surface := s.water_surface(0)
	var ground := s.surface_height(24.0, 0.0)
	assert_true(ground < surface - 1.0, "the hollow is below the pond's level")
	assert_eq(s.water_index(24.0, 0.0), 0, "inside the ground the pond shapes")
	assert_true(s.shore_offset(0, 24.0, 0.0) > float(s.waters[0][3]), "past the bank")
	assert_eq(s.drawn_pond_at(24.0, 0.0), -1)
	assert_true(is_nan(s.water_height_at(24.0, 0.0)), "no water surface there")
	assert_false(WaterLevel.is_wading(ground, ground, WaterLevel.surface_on(s, 0.0, 24.0, 0.0),
			0.15, 0.25), "no splashes on dry ground")
	# And no surface triangle is drawn over it.
	var tris := WaterMeshes.surface_triangles(s, 0)
	assert_true(tris.size() > 0)
	for k in range(0, tris.size(), 3):
		assert_false(Geometry2D.point_is_inside_triangle(Vector2(24.1, 0.3),
				Vector2(tris[k].x, tris[k].z), Vector2(tris[k + 1].x, tris[k + 1].z),
				Vector2(tris[k + 2].x, tris[k + 2].z)), "no water drawn over the hollow")
	# In the pond itself, both agree: water drawn, wading.
	var bed := s.surface_height(2.0, 1.0)
	assert_eq(s.drawn_pond_at(2.0, 1.0), 0)
	assert_true(WaterLevel.is_wading(bed, bed, WaterLevel.surface_on(s, 0.0, 2.0, 1.0), 0.15, 0.25))


func test_wading_only_where_water_is_drawn() -> void:
	# Every point the wading test finds water deep enough is under a drawn
	# surface triangle, and the other way round past the shallow edge.
	var s := _shape_with_hollow()
	var tris := WaterMeshes.surface_triangles(s, 0)
	var wading := 0
	for ix in range(-40, 41):
		for iz in range(-40, 41):
			var x := ix * 0.75 + 0.13
			var z := iz * 0.75 + 0.29
			var ground := s.surface_height(x, z)
			if not WaterLevel.is_wading(ground, ground, WaterLevel.surface_on(s, 0.0, x, z), 0.15, 0.25):
				continue
			wading += 1
			var drawn := false
			for k in range(0, tris.size(), 3):
				if Geometry2D.point_is_inside_triangle(Vector2(x, z), Vector2(tris[k].x, tris[k].z),
						Vector2(tris[k + 1].x, tris[k + 1].z), Vector2(tris[k + 2].x, tris[k + 2].z)):
					drawn = true
					break
			assert_true(drawn, "water drawn where wading at (%.2f, %.2f)" % [x, z])
	assert_true(wading > 100, "a real pond to wade in")
