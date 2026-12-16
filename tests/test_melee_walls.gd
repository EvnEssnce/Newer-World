extends TestCase
## MeleeWalls: which points a touched target is tested at, the decision from the
## ray results (a fake ray: a wall at x = 1, `wall_top` m tall), and the real
## ray against a box between two bodies. Hand-built params, not data/.

const HEIGHT := 1.8

var params: MeleeWalls.Params
var wall_top := 3.0
var wall_bottom := 0.0
var rays: Array[PackedVector3Array] = []
var _nodes: Array[Node] = []


func before_each() -> void:
	params = MeleeWalls.Params.new()
	params.attacker_height = 0.7
	params.target_heights = PackedFloat32Array([0.7, 0.95, 0.4])
	wall_top = 3.0
	wall_bottom = 0.0
	rays.clear()


## A fake world: a thin wall in the plane x = 1, from wall_bottom to wall_top.
## Blocked when the segment crosses x = 1 between them.
func _ray(from: Vector3, to: Vector3) -> bool:
	rays.append(PackedVector3Array([from, to]))
	if (from.x - 1.0) * (to.x - 1.0) > 0.0 or is_equal_approx(from.x, to.x):
		return false
	var t := (1.0 - from.x) / (to.x - from.x)
	var y := from.lerp(to, t).y
	return y >= wall_bottom and y < wall_top


func _clear(attacker: Vector3, target: Vector3, beam_start := Vector3.INF) -> MeleeWalls.Check:
	var chest := MeleeWalls.origin(attacker, HEIGHT, params)
	var start := chest if beam_start == Vector3.INF else beam_start
	return MeleeWalls.check(chest, start, MeleeWalls.target_points(target, HEIGHT, params), _ray)


func test_origin_is_the_chest() -> void:
	assert_true(MeleeWalls.origin(Vector3(2, 1, 3), HEIGHT, params).is_equal_approx(
			Vector3(2, 1 + 1.26, 3)))


func test_target_points_go_up_the_capsule_in_order() -> void:
	var points := MeleeWalls.target_points(Vector3(0, 2, 0), 2.0, params)
	assert_eq(points.size(), 3)
	assert_almost(points[0].y, 3.4)
	assert_almost(points[1].y, 3.9)
	assert_almost(points[2].y, 2.8)


func test_target_heights_are_kept_inside_the_body() -> void:
	params.target_heights = PackedFloat32Array([-1.0, 2.0])
	var points := MeleeWalls.target_points(Vector3.ZERO, HEIGHT, params)
	assert_almost(points[0].y, 0.0)
	assert_almost(points[1].y, HEIGHT)


func test_open_ground_is_clear_with_one_ray() -> void:
	var check := _clear(Vector3(2, 0, 0), Vector3(3.5, 0, 0))  # both on one side
	assert_true(check.clear)
	assert_eq(check.rays, 1, "stops at the first clear point")


func test_a_tall_wall_between_blocks_every_point() -> void:
	var check := _clear(Vector3(0, 0, 0), Vector3(2, 0, 0))
	assert_false(check.clear)
	assert_eq(check.rays, 3, "every point tried")


func test_a_low_crate_is_swung_over() -> void:
	wall_top = 0.9  # under the chest line (1.26 m)
	var check := _clear(Vector3(0, 0, 0), Vector3(2, 0, 0))
	assert_true(check.clear)
	assert_eq(check.rays, 1)


func test_a_waist_high_wall_lets_the_head_be_hit() -> void:
	wall_top = 1.4  # over the chest line (1.26 m), under the head line (1.49 m there)
	var check := _clear(Vector3(0, 0, 0), Vector3(2, 0, 0))
	assert_true(check.clear, "the second point (head) is clear")
	assert_eq(check.rays, 2)


func test_the_low_point_gets_under_a_rail() -> void:
	# A rail from 1 m to 3 m up (an awning, a fence rail): the chest and head
	# lines hit it, the low one (0.72 m) passes under at about 0.99 m.
	wall_bottom = 1.0
	var check := _clear(Vector3(0, 0, 0), Vector3(2, 0, 0))
	assert_true(check.clear)
	assert_eq(check.rays, 3, "tried in order: chest, head, then low")


func test_no_points_is_clear_without_rays() -> void:
	params.target_heights = PackedFloat32Array()
	var check := _clear(Vector3(0, 0, 0), Vector3(2, 0, 0))
	assert_true(check.clear)
	assert_eq(check.rays, 0)


func test_a_beam_starts_at_its_origin_after_the_chest_sees_it() -> void:
	# The beam starts 0.5 m ahead, past nothing: one ray to it, one to the target.
	var check := _clear(Vector3(-2, 0, 0), Vector3(-0.5, 0, 0), Vector3(-1.5, 1.4, 0))
	assert_true(check.clear)
	assert_eq(check.rays, 2)
	assert_true(rays[0][1].is_equal_approx(Vector3(-1.5, 1.4, 0)), "chest to beam start first")
	assert_true(rays[1][0].is_equal_approx(Vector3(-1.5, 1.4, 0)), "then from the beam start")


func test_a_beam_started_through_a_hugged_wall_is_blocked() -> void:
	# Hugging the wall: the beam's start is already on the far side.
	var check := _clear(Vector3(0.6, 0, 0), Vector3(2.5, 0, 0), Vector3(1.1, 1.4, 0))
	assert_false(check.clear)
	assert_eq(check.rays, 1, "the chest can't see the beam's start")


# --- The real ray (World's), against a box between two bodies ---

func _box(center: Vector3, size: Vector3, layer := 1) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.collision_layer = layer
	body.position = center
	(Engine.get_main_loop() as SceneTree).root.add_child(body)
	_nodes.append(body)
	return body


func _cleanup() -> void:
	for node in _nodes:
		if is_instance_valid(node):
			node.free()
	_nodes.clear()


func _space() -> PhysicsDirectSpaceState3D:
	return (Engine.get_main_loop() as SceneTree).root.get_world_3d().direct_space_state


## A fighter at (0, 0, 0) and a target 2 m away at (0, 0, -2), with a box
## between them of the given height, 0.4 m thick, at z = -1 (far from anything
## else in the test scene: y offset 500).
func _real_check(box_height: float, layer := 1) -> bool:
	var base := Vector3(0, 500, 0)
	_box(base + Vector3(0, box_height / 2.0, -1), Vector3(3, box_height, 0.4), layer)
	var no_exclude: Array[RID] = []
	var chest := MeleeWalls.origin(base, HEIGHT, params)
	var check := MeleeWalls.check(chest, chest,
			MeleeWalls.target_points(base + Vector3(0, 0, -2), HEIGHT, params),
			MeleeWalls.world_ray(_space(), no_exclude))
	_cleanup()
	return check.clear


func test_real_ray_a_house_wall_blocks() -> void:
	assert_false(_real_check(4.0))


func test_real_ray_a_crate_is_swung_over() -> void:
	assert_true(_real_check(0.9))


func test_real_ray_open_ground_is_clear() -> void:
	assert_true(_real_check(0.0001))


func test_real_ray_ignores_other_layers() -> void:
	assert_true(_real_check(4.0, 16), "a zone wall (layer 16) is not the world")


func test_real_ray_skips_the_excluded_body() -> void:
	var base := Vector3(0, 600, 0)
	var wall := _box(base + Vector3(0, 2, -1), Vector3(3, 4, 0.4))
	var exclude: Array[RID] = [wall.get_rid()]
	var chest := MeleeWalls.origin(base, HEIGHT, params)
	var check := MeleeWalls.check(chest, chest,
			MeleeWalls.target_points(base + Vector3(0, 0, -2), HEIGHT, params),
			MeleeWalls.world_ray(_space(), exclude))
	_cleanup()
	assert_true(check.clear)
