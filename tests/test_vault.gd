extends TestCase
## Vault as a real launch (session 79): launch_height thrown from the ground
## (launch_from_ground), a dash timed to the flight, landing ends it
## (ends_on_landing). Flight maths, the landing rule in PlayerState, and the
## whole jump through PlayerMovement on a small physics scene: distance, peak,
## clearing a 3 m wall, not a 6 m one, root and the air. Ground only: a press
## in the air (or rooted) stays buffered and fires on landing. Fixed params,
## not the data files.

const Q := PlayerState.BUTTON_ABILITY_1
const DELTA := 1.0 / 60.0
const GRAVITY := 18.0
const HEIGHT := 3.6
const DISTANCE := 5.0

var params: PlayerParams
var state: PlayerState
var vault: AbilityParams
var _nodes: Array[Node] = []


func before_each() -> void:
	params = PlayerParams.new()
	params.move_speed = 6.0
	params.ground_acceleration = 60.0
	params.ground_deceleration = 50.0
	params.air_acceleration = 12.0
	params.gravity = GRAVITY
	params.jump_velocity = 6.0
	params.turn_speed = TAU
	params.max_stamina = 100.0
	params.ability_buffer_ticks = 4
	var weapon := params.default_weapon
	weapon.attack_turn_speed = TAU
	vault = AbilityParams.new()
	vault.id = "vault"
	vault.windup_ticks = 3
	vault.active_ticks = 120
	vault.recovery_ticks = 12
	vault.move_multiplier = 0.3
	vault.cooldown_ticks = 480
	vault.shape = AttackParams.SHAPE_NONE
	vault.dash_from_input = true
	vault.launch_height = HEIGHT
	vault.launch_tick = 3
	vault.launch_from_ground = true
	vault.ends_on_landing = true
	vault.dash_start_tick = 3
	vault.dash_end_tick = vault.recovery_start_tick()
	vault.dash_speed = DISTANCE / AbilityParams.flight_time(HEIGHT, GRAVITY)
	vault.iframe_start_tick = 3
	vault.iframe_end_tick = 27
	weapon.abilities = [vault]
	state = PlayerState.new()
	state.stamina = params.max_stamina
	state.set_loadout(PackedStringArray(), PackedInt32Array([0, -1, -1, -1, -1, -1]))


## Frees this test's physics nodes (the runner has no after_each).
func _cleanup() -> void:
	for node in _nodes:
		if is_instance_valid(node):
			node.free()
	_nodes.clear()


# --- Pure ---

func test_flight_time_and_launch_speed() -> void:
	assert_almost(AbilityParams.launch_speed_for(HEIGHT, GRAVITY), sqrt(2.0 * GRAVITY * HEIGHT))
	assert_almost(AbilityParams.flight_time(HEIGHT, GRAVITY), 1.2649, 0.001, "up and down")
	assert_almost(AbilityParams.flight_time(0.0, GRAVITY), 0.0)


func test_landing_skips_to_the_recovery() -> void:
	state.step(Vector2.ZERO, Q, 0.0, true, params, DELTA)  # tick 0
	for i in 3:
		state.step(Vector2.ZERO, 0, 0.0, true, params, DELTA)
	assert_eq(state.attack_tick, 3, "on the floor up to the launch: no skip")
	for i in 20:
		state.step(Vector2.ZERO, 0, 0.0, false, params, DELTA)
	assert_eq(state.attack_tick, 23, "in the air: the flight goes on")
	assert_true(state.is_dashing(params))
	state.step(Vector2.ZERO, 0, 0.0, true, params, DELTA)
	assert_eq(state.attack_tick, vault.recovery_start_tick(), "landed: recovery")
	assert_false(state.is_dashing(params), "the dash is over")
	for i in vault.recovery_ticks:
		state.step(Vector2.ZERO, 0, 0.0, true, params, DELTA)
	assert_false(state.is_attacking(), "and then it ends")


func test_without_ends_on_landing_the_floor_changes_nothing() -> void:
	vault.ends_on_landing = false
	state.step(Vector2.ZERO, Q, 0.0, true, params, DELTA)
	for i in 10:
		state.step(Vector2.ZERO, 0, 0.0, true, params, DELTA)
	assert_eq(state.attack_tick, 10)


func test_iframes_on_the_first_part_only() -> void:
	state.step(Vector2.ZERO, Q, 0.0, true, params, DELTA)
	for i in 10:
		state.step(Vector2.ZERO, 0, 0.0, false, params, DELTA)
	assert_true(state.is_invulnerable(params), "rising: evades")
	for i in 30:
		state.step(Vector2.ZERO, 0, 0.0, false, params, DELTA)
	assert_false(state.is_invulnerable(params), "later in the flight: can be hit")


func test_air_press_does_not_start_or_spend_the_cooldown() -> void:
	state.step(Vector2.ZERO, Q, 0.0, false, params, DELTA)
	assert_false(state.is_attacking(), "not started in the air")
	assert_eq(state.cooldown_left(0), 0, "no cooldown spent")
	assert_eq(state.queued_attack, PlayerState.ATTACK_ABILITY, "stays buffered")


func test_air_press_fires_on_landing_within_the_buffer() -> void:
	state.step(Vector2.ZERO, Q, 0.0, false, params, DELTA)
	for i in params.ability_buffer_ticks - 1:
		state.step(Vector2.ZERO, 0, 0.0, false, params, DELTA)
	assert_false(state.is_attacking())
	state.step(Vector2.ZERO, 0, 0.0, true, params, DELTA)  # landed
	assert_true(state.is_using_ability(), "fires on landing")
	assert_eq(state.attack_tick, 0)
	assert_eq(state.cooldown_left(0), vault.cooldown_ticks, "cooldown from the landing")


func test_air_press_expires_after_the_buffer() -> void:
	state.step(Vector2.ZERO, Q, 0.0, false, params, DELTA)
	for i in params.ability_buffer_ticks:
		state.step(Vector2.ZERO, 0, 0.0, false, params, DELTA)
	state.step(Vector2.ZERO, 0, 0.0, true, params, DELTA)  # landed too late
	assert_false(state.is_attacking(), "the press ran out")
	assert_eq(state.queued_attack, PlayerState.ATTACK_NONE)
	assert_eq(state.cooldown_left(0), 0)


func test_ground_press_starts_at_once() -> void:
	state.on_floor = true
	assert_true(state.ability_ready_for(vault, params))
	state.step(Vector2.ZERO, Q, 0.0, true, params, DELTA)
	assert_true(state.is_using_ability())
	assert_eq(state.cooldown_left(0), vault.cooldown_ticks)
	state.on_floor = false
	assert_false(state.ability_ready_for(vault, params), "the bot's and HUD's check")


func test_updraft_rule_starts_in_the_air() -> void:
	vault.launch_from_ground = false
	state.step(Vector2.ZERO, Q, 0.0, false, params, DELTA)
	assert_true(state.is_using_ability())


# --- Physics ---

func _box(center: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = center
	_add(body)
	return body


func _player(at: Vector3) -> CharacterBody3D:
	var body := CharacterBody3D.new()
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 1.8
	shape.shape = capsule
	body.add_child(shape)
	body.collision_layer = 2
	body.collision_mask = 1
	body.position = at
	_add(body)
	return body


func _add(node: Node) -> void:
	(Engine.get_main_loop() as SceneTree).root.add_child(node)
	_nodes.append(node)


func _standing_player() -> CharacterBody3D:
	_box(Vector3(0.0, -0.5, 0.0), Vector3(60.0, 1.0, 60.0))
	var body := _player(Vector3(0.0, 0.95, 0.0))
	for i in 5:
		PlayerMovement.step(body, state, Vector2.ZERO, 0, 0.0, params, DELTA)
	assert_true(state.on_floor, "settled on the floor first")
	return body


## Presses Vault (no movement input: backward, +Z at yaw 0) and steps until it
## ends or `max_ticks` pass. Returns the highest the body got above its start.
func _vault(body: CharacterBody3D, max_ticks := 200) -> float:
	var start_y := body.global_position.y
	var peak := 0.0
	PlayerMovement.step(body, state, Vector2.ZERO, Q, 0.0, params, DELTA)
	for i in max_ticks:
		if not state.is_attacking():
			break
		PlayerMovement.step(body, state, Vector2.ZERO, 0, 0.0, params, DELTA)
		peak = maxf(peak, body.global_position.y - start_y)
	return peak


func test_vault_over_flat_ground() -> void:
	var body := _standing_player()
	var start := body.global_position
	var peak := _vault(body)
	assert_false(state.is_attacking(), "over within its time")
	var moved := body.global_position - start
	assert_almost(peak, HEIGHT, 0.2, "peak")
	assert_almost(moved.z, DISTANCE, 0.4, "5 m backward: %s" % moved)
	assert_almost(moved.x, 0.0, 0.01)
	assert_almost(moved.y, 0.0, 0.05, "back on the ground")
	assert_true(state.on_floor)
	_cleanup()


func test_vault_ends_soon_after_landing() -> void:
	var body := _standing_player()
	PlayerMovement.step(body, state, Vector2.ZERO, Q, 0.0, params, DELTA)
	var ticks := 1
	while state.is_attacking() and ticks < 200:
		PlayerMovement.step(body, state, Vector2.ZERO, 0, 0.0, params, DELTA)
		ticks += 1
	var flight := roundi(AbilityParams.flight_time(HEIGHT, GRAVITY) / DELTA)
	assert_true(ticks < vault.windup_ticks + flight + vault.recovery_ticks + 6,
			"the flight, then the recovery: %d ticks" % ticks)
	_cleanup()


func test_vault_clears_a_3_m_wall() -> void:
	var body := _standing_player()
	# Behind the player (+Z): 3 m tall, 0.5 m thick, near face at z = 1.75.
	_box(Vector3(0.0, 1.5, 2.0), Vector3(10.0, 3.0, 0.5))
	_vault(body)
	assert_true(body.global_position.z > 2.25 + 0.4, "landed past it: %s" % body.global_position)
	assert_true(state.on_floor)
	_cleanup()


func test_vault_does_not_clear_a_6_m_wall() -> void:
	var body := _standing_player()
	_box(Vector3(0.0, 3.0, 2.0), Vector3(10.0, 6.0, 0.5))
	_vault(body)
	assert_true(body.global_position.z < 1.75, "still on this side: %s" % body.global_position)
	_cleanup()


func test_rooted_vault_does_not_launch() -> void:
	var body := _standing_player()
	var defs := StatusDefs.new()
	var root := StatusDef.new()
	root.id = "root"
	root.stops_movement = true
	root.affects = StatusDef.AFFECTS_SIM
	root.duration_ticks = 600
	root.max_stacks = 1
	defs.add(root)
	params.statuses = defs
	state.statuses.apply(defs, defs.index_of("root"), 1)
	var start := body.global_position
	var peak := _vault(body)
	assert_true(peak < 0.05, "no launch: %s" % peak)
	assert_true(body.global_position.distance_to(start) < 0.1, "and no dash")
	assert_false(state.is_attacking(), "held back while rooted")
	assert_eq(state.cooldown_left(0), 0, "no cooldown spent")
	_cleanup()


func test_vault_pressed_in_the_air_launches_on_landing() -> void:
	params.ability_buffer_ticks = 18  # 0.3 s, as in the data
	_box(Vector3(0.0, -0.5, 0.0), Vector3(60.0, 1.0, 60.0))
	var body := _player(Vector3(0.0, 1.25, 0.0))  # 0.3 m up: ~11 ticks of fall
	state.on_floor = false
	PlayerMovement.step(body, state, Vector2.ZERO, Q, 0.0, params, DELTA)
	assert_false(state.is_attacking(), "not in the air")
	var peak := 0.0
	for i in 80:
		PlayerMovement.step(body, state, Vector2.ZERO, 0, 0.0, params, DELTA)
		peak = maxf(peak, body.global_position.y - 0.95)
	assert_almost(peak, HEIGHT, 0.2, "launched from the landing: %s" % peak)
	assert_true(body.global_position.z > 2.0, "and dashed backward: %s" % body.global_position)
	_cleanup()


func test_a_launch_not_from_the_ground_still_works_in_the_air() -> void:
	vault.launch_from_ground = false  # Updraft's rule
	var body := _player(Vector3(0.0, 20.0, 0.0))
	state.on_floor = false
	PlayerMovement.step(body, state, Vector2.ZERO, Q, 0.0, params, DELTA)
	for i in 3:
		PlayerMovement.step(body, state, Vector2.ZERO, 0, 0.0, params, DELTA)
	assert_true(body.velocity.y > 10.0, "launched: %s" % body.velocity)
	_cleanup()
