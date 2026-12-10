extends TestCase
## CameraClamp: the third-person camera pulled in along its arm to stay over
## the ground and the water.

const PRECISION := CameraClamp.STEP / 128.0


## Down and back along a camera arm pitched `degrees` up (the arm points
## away from where the camera looks, so looking up puts the camera low).
func _arm(degrees: float) -> Vector3:
	var pitch := deg_to_rad(degrees)
	return Vector3(0.0, -sin(pitch), cos(pitch))


func _flat(height: float) -> Callable:
	return func(_x: float, _z: float) -> float: return height


func _shape_with_pond() -> TerrainShape:
	var s := TerrainShape.new()
	s.size = 120.0
	s.noise_amplitude = 0.5
	s.edge_start = 55.0
	s.waters.append([Vector2(0, 0), 12.0, 1.2, 4.0, 8.0, NAN, 0.0])
	s.build()
	return s


func test_min_height_takes_the_higher_of_ground_and_water() -> void:
	assert_eq(CameraClamp.min_height(1.0, NAN, 0.3, 0.2), 1.3, "no water")
	assert_eq(CameraClamp.min_height(-1.0, 0.0, 0.3, 0.2), 0.2, "over deep water")
	assert_eq(CameraClamp.min_height(1.0, 0.5, 0.3, 0.2), 1.3, "a bank over the water")


func test_a_clear_arm_keeps_its_length() -> void:
	var length := CameraClamp.arm_length(Vector3(0, 5, 0), _arm(-20.0), 5.5, _flat(0.0))
	assert_eq(length, 5.5)


func test_the_camera_stops_at_the_floor() -> void:
	# From 2 m up, 35 degrees up: the arm reaches the floor after 2 / sin(35).
	var direction := _arm(35.0)
	var length := CameraClamp.arm_length(Vector3(0, 2, 0), direction, 5.5, _flat(0.0))
	assert_almost(length, 2.0 / sin(deg_to_rad(35.0)), PRECISION)
	assert_true((Vector3(0, 2, 0) + direction * length).y >= 0.0, "never under it")


func test_it_stops_before_a_ridge_even_if_the_far_end_is_clear() -> void:
	# A wall of ground between 1 and 2 m back: the end of the arm, past it,
	# is over the floor, but the camera must not jump through.
	var ridge := func(_x: float, z: float) -> float: return 10.0 if z > 1.0 and z < 2.0 else 0.0
	var length := CameraClamp.arm_length(Vector3(0, 2, 0), _arm(0.0), 5.5, ridge)
	assert_almost(length, 1.0, PRECISION)


func test_an_origin_under_its_floor_gives_zero() -> void:
	assert_eq(CameraClamp.arm_length(Vector3(0, -1, 0), _arm(0.0), 5.5, _flat(0.0)), 0.0)
	assert_eq(CameraClamp.arm_length(Vector3(0, 1, 0), _arm(0.0), 0.0, _flat(0.0)), 0.0)


func test_a_pond_floors_the_camera_at_its_surface() -> void:
	var s := _shape_with_pond()
	var surface := s.water_surface(0)
	assert_true(s.surface_height(0, 0) < surface - 1.0, "the bed is under the water")
	assert_almost(CameraClamp.floor_on(s, 0.0, 0, 0, 0.3, 0.2), surface + 0.2)
	# Far from the pond: only the ground counts.
	assert_almost(CameraClamp.floor_on(s, 0.0, 45, 0, 0.3, 0.2), s.surface_height(45, 0) + 0.3)
	# Shifted terrain (Terrain.position.y).
	assert_almost(CameraClamp.floor_on(s, 0.0, 0, 0, 0.3, 0.2) + 5.0,
			CameraClamp.floor_on(s, 5.0, 0, 0, 0.3, 0.2))


func test_wading_and_looking_up_keeps_the_camera_over_the_water() -> void:
	var s := _shape_with_pond()
	var surface := s.water_surface(0)
	var floor_at := func(x: float, z: float) -> float:
		return CameraClamp.floor_on(s, 0.0, x, z, 0.3, 0.2)
	var shoulder := Vector3(0.7, s.surface_height(0, 0) + 2.0, 0)
	var direction := _arm(35.0)
	var length := CameraClamp.arm_length(shoulder, direction, 5.5, floor_at)
	assert_true(length < 5.5, "pulled in")
	var camera := shoulder + direction * length
	assert_true(camera.y >= surface + 0.2 - 0.001, "over the surface: %.3f vs %.3f" % [camera.y, surface])
	assert_almost(camera.y, surface + 0.2, PRECISION)


func test_ashvale_mirror_lake_never_puts_the_camera_under() -> void:
	var map := GameMap.instantiate_map("ashvale")
	var shape := (map.get_node("Terrain") as Terrain).shape()
	var lake := shape.water_index(-32, -16)
	assert_true(lake >= 0, "Mirror Lake at (-32, -16)")
	var surface := shape.water_surface(lake)
	var floor_at := func(x: float, z: float) -> float:
		return CameraClamp.floor_on(shape, 0.0, x, z, 0.3, 0.2)
	var pulled := 0
	for spot: Vector2 in [Vector2(-32, -16), Vector2(-40, -10), Vector2(-20, -18), Vector2(-32, -2)]:
		for yaw_step in 8:
			var yaw := yaw_step * TAU / 8.0
			for pitch: float in [-70.0, 0.0, 20.0, 35.0]:
				var shoulder := Vector3(spot.x, shape.surface_height(spot.x, spot.y) + 2.0, spot.y)
				var direction := _arm(pitch).rotated(Vector3.UP, yaw)
				var length := CameraClamp.arm_length(shoulder, direction, 5.5, floor_at)
				if length < 5.5:
					pulled += 1
				var camera := shoulder + direction * length
				var ground := shape.surface_height(camera.x, camera.z)
				assert_true(camera.y >= ground + 0.3 - 0.001, "over the ground at %s" % camera)
				if shape.water_index(camera.x, camera.z) == lake:
					assert_true(camera.y >= surface + 0.2 - 0.001, "over the lake at %s" % camera)
	assert_true(pulled > 0, "looking up from the lake pulls the camera in")
	map.free()
