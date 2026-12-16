extends TestCase
## PlayerMovement.match_floor_flag: a reconcile that restores an in-air state
## after the prediction has landed must replay exactly like the server, whose
## body never had a floor flag its state didn't (the join-time corrections at
## seq 7-10: a spawn 0.1 m up). Fixed params and a small physics scene.

const DELTA := 1.0 / 60.0
const STEPS := 14
const MOVE := Vector2(1.0, 0.0)

var params: PlayerParams
var _nodes: Array[Node] = []


func before_each() -> void:
	params = PlayerParams.new()
	params.move_speed = 6.0
	params.ground_acceleration = 60.0
	params.ground_deceleration = 50.0
	params.air_acceleration = 12.0
	params.gravity = 18.0
	params.jump_velocity = 6.0
	params.turn_speed = TAU
	params.max_stamina = 100.0


func _new_state() -> PlayerState:
	var state := PlayerState.new()
	state.stamina = params.max_stamina
	return state


## Frees this test's physics nodes (the runner has no after_each).
func _cleanup() -> void:
	for node in _nodes:
		if is_instance_valid(node):
			node.free()
	_nodes.clear()


func _floor() -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(60.0, 1.0, 60.0)
	shape.shape = box
	body.add_child(shape)
	body.position = Vector3(0.0, -0.5, 0.0)  # top at y = 0
	_add(body)


## A player capsule (centre at its origin) with its feet 0.1 m over the floor,
## like a joining player (World._client_ready).
func _player() -> CharacterBody3D:
	var body := CharacterBody3D.new()
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 1.8
	shape.shape = capsule
	body.add_child(shape)
	body.collision_layer = 2
	body.collision_mask = 1
	body.position = Vector3(0.0, 1.0, 0.0)
	_add(body)
	return body


func _add(node: Node) -> void:
	(Engine.get_main_loop() as SceneTree).root.add_child(node)
	_nodes.append(node)


## The client predicts every step (landing), then the server's ack for step
## `ack` (still falling) arrives with a changed state (a server event): the
## client restores it and replays the rest. Returns the largest distance
## between the replayed positions and the server's.
func _replay_gap(match_flag: bool, ack: int) -> float:
	_floor()
	var server := _player()
	var server_state := _new_state()
	var positions: Array[Vector3] = []
	var velocities: Array[Vector3] = []
	var states: Array[PlayerState] = []
	for i in STEPS:
		PlayerMovement.step(server, server_state, MOVE, 0, 0.0, params, DELTA)
		positions.append(server.global_position)
		velocities.append(server.velocity)
		states.append(server_state.copy())
	assert_false(states[ack].on_floor, "the server is still falling at the ack")
	assert_true(states[STEPS - 1].on_floor, "and has landed by the end")

	var client := _player()
	var client_state := _new_state()
	for i in STEPS:
		PlayerMovement.step(client, client_state, MOVE, 0, 0.0, params, DELTA)
	assert_true(client.is_on_floor(), "the prediction has landed")
	client.global_position = positions[ack]
	client.velocity = velocities[ack]
	client_state = states[ack].copy()
	if match_flag:
		PlayerMovement.match_floor_flag(client, client_state.on_floor)
	var gap := 0.0
	for i in range(ack + 1, STEPS):
		PlayerMovement.step(client, client_state, MOVE, 0, 0.0, params, DELTA)
		gap = maxf(gap, client.global_position.distance_to(positions[i]))
	_cleanup()
	return gap


func test_a_replay_from_the_air_matches_the_server() -> void:
	var gap := _replay_gap(true, 1)
	assert_true(gap < 0.00001, "replay = server: off by %s m" % gap)


func test_a_stale_floor_flag_snaps_the_replay_early() -> void:
	# What the reconcile did before: the landed body's flag snapped the
	# replay to the floor while the server was still falling.
	var gap := _replay_gap(false, 1)
	assert_true(gap > 0.01, "a stale flag disagrees: off by %s m" % gap)


func test_clearing_the_flag_keeps_position_and_velocity() -> void:
	_floor()
	var body := _player()
	var state := _new_state()
	for i in STEPS:
		PlayerMovement.step(body, state, MOVE, 0, 0.0, params, DELTA)
	assert_true(body.is_on_floor())
	var at := body.global_position
	var velocity := body.velocity
	PlayerMovement.match_floor_flag(body, false)
	assert_false(body.is_on_floor(), "cleared")
	assert_eq(body.global_position, at, "not moved")
	assert_eq(body.velocity, velocity, "same velocity")
	PlayerMovement.match_floor_flag(body, true)
	assert_true(body.is_on_floor(), "set again by a snap")
	assert_true(body.global_position.distance_to(at) < 0.002, "a standing body stays put")
	_cleanup()
