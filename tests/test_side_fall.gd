extends TestCase
## A four-legged body's death (SideFall: the Emberhart, the Thornling): it tips
## over with its lowest point on the ground all the way, in one piece, with its
## head above the ground; and a dead enemy's label goes out after a while.

const SideFall := preload("res://game/enemy/looks/side_fall.gd")
## [model, chest height, leg parts, neck, skull, how far it sinks]
const BODIES := [
	["emberhart", 1.05, ["Upper", "Shin", "Hoof"], "Neck", "Crown", 0.03],
	["thornling", 0.45, ["Upper", "Lower", "Paw"], "Mask", "", 0.1],
]

var _visual: Node3D


func test_it_never_hovers_or_comes_apart() -> void:
	for body: Array in BODIES:
		for pose: Array in [[-1.0, 0.0, 0.0], [-1.0, 0.4, 5.0], [0.3, 0.0, 0.0]]:
			var side := _dying(body, pose)
			var joints := _joints(body[2])
			for step in 21:
				var fall := step / 20.0
				var slack := smoothstep(0.6, 1.0, fall)
				var place := side.apply(fall, slack)
				var low := side.lowest(place)
				var what := "%s %s at %.2f" % [body[0], pose, fall]
				assert_true(low < 0.02, what + ": it doesn't hover (%.3f)" % low)
				assert_true(low > -0.35, what + ": it isn't buried (%.3f)" % low)
				var now := _joints(body[2])
				for i in joints.size():
					assert_true((now[i] as Transform3D).is_equal_approx(joints[i]),
							what + ": the legs stay in one piece")
			_visual.free()


func test_it_ends_on_its_side_with_its_head_out_of_the_ground() -> void:
	for body: Array in BODIES:
		var side := _dying(body, [-1.0, 0.0, 0.0])
		var place := side.apply(1.0, 1.0)
		assert_true(place.basis.y.is_equal_approx(Vector3.LEFT), body[0] + ": on its side")
		var head: Node3D = _visual.find_child(body[4] if body[4] != "" else body[3], true, false)
		var low := INF
		for mesh: MeshInstance3D in [head] + head.find_children("*", "MeshInstance3D", true, false):
			for point in SideFall.hull(mesh.mesh):
				low = minf(low, (place * side._to_visual(mesh) * point).y)
		assert_almost(low, 0.0, 0.03, body[0] + ": its head rests on the ground")
		for i in 4:
			var foot: MeshInstance3D = _visual.find_child(body[2][2] + str(i), true, false)
			var foot_low := side._lowest([[foot, SideFall.hull(foot.mesh)]], place)
			assert_true(foot_low > -0.02 and foot_low < 0.35, body[0] + ": its legs lie low")
		_visual.free()


func test_a_respawn_puts_every_part_back() -> void:
	for body: Array in BODIES:
		var side := _dying(body, [-1.0, 0.4, 5.0])
		var before := {}
		for mesh: Node3D in _visual.find_children("*", "MeshInstance3D", true, false):
			before[mesh] = mesh.transform
		side.apply(1.0, 1.0)
		side.end()
		for mesh: Node3D in before:
			assert_eq(mesh.transform, before[mesh], body[0] + ": as it was")
		_visual.free()


func test_defeated_label_goes_out() -> void:
	assert_eq(Enemy.defeated_label_alpha(0.0, 3.0, 0.4), 1.0, "shown as it falls")
	assert_eq(Enemy.defeated_label_alpha(2.5, 3.0, 0.4), 1.0, "still shown")
	assert_almost(Enemy.defeated_label_alpha(2.8, 3.0, 0.4), 0.5, 0.001, "fading")
	assert_eq(Enemy.defeated_label_alpha(3.0, 3.0, 0.4), 0.0, "gone")
	assert_eq(Enemy.defeated_label_alpha(60.0, 3.0, 0.4), 0.0, "stays gone")
	assert_eq(Enemy.defeated_label_alpha(2.9, 3.0, 0.0), 1.0, "no fade: it just goes")


func test_label_only_shows_close_by() -> void:
	assert_eq(Enemy.near_label_alpha(2.0, 10.0, 1.0), 1.0, "close by")
	assert_eq(Enemy.near_label_alpha(9.0, 10.0, 1.0), 1.0, "all of it at 9 m")
	assert_almost(Enemy.near_label_alpha(9.5, 10.0, 1.0), 0.5, 0.001, "fading in")
	assert_eq(Enemy.near_label_alpha(10.0, 10.0, 1.0), 0.0, "none at 10 m")
	assert_eq(Enemy.near_label_alpha(INF, 10.0, 1.0), 0.0, "no player yet")
	assert_eq(Enemy.near_label_alpha(9.9, 10.0, 0.0), 1.0, "no fade: it pops in")


func test_label_of_a_live_a_dying_and_an_old_body() -> void:
	var enemy: Enemy = load("res://game/enemy/enemy.tscn").instantiate()
	enemy.dead = true
	assert_eq(enemy._label_alpha(5.0), 0.0, "already lying there as it came into view")
	enemy.dead = false
	assert_eq(enemy._label_alpha(6.0), 1.0, "respawned")
	enemy.dead = true
	assert_eq(enemy._label_alpha(7.0), 1.0, "just killed")
	assert_eq(enemy._label_alpha(60.0), 0.0, "an old body")
	enemy.dead = false
	assert_eq(enemy._label_alpha(61.0), 1.0, "back again")
	enemy.free()


## Astra's model posed at [attack seconds, clock, speed] as it dies.
func _dying(body: Array, pose: Array) -> SideFall:
	_visual = load("res://assets/enemies/%s/%s_visual.tscn" % [body[0], body[0]]).instantiate()
	(Engine.get_main_loop() as SceneTree).root.add_child(_visual)
	_visual.call("pose_seconds", pose[0], pose[1], pose[2])
	var legs: Array[String] = []
	legs.assign(body[2])
	var side := SideFall.new(_visual, body[1], body[5], legs, body[3], body[4])
	side.begin()
	return side


## Each lower leg piece as its thigh sees it.
func _joints(leg_parts: Array) -> Array:
	var out: Array = []
	for i in 4:
		var thigh: Node3D = _visual.find_child(leg_parts[0] + str(i), true, false)
		for part in [leg_parts[1], leg_parts[2]]:
			var node: Node3D = _visual.find_child(part + str(i), true, false)
			out.append(thigh.transform.affine_inverse() * node.transform)
	return out
