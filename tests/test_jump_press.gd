extends TestCase
## A ground jump needs a fresh press of jump (the bit not held on the last
## simulated input), unless movement.cfg [jump] repeat_while_held. Runs
## PlayerMovement on a CharacterBody3D in empty space; "on the floor" is set on
## the synced PlayerState.on_floor before a step, as the last step would have.
## Fixed params, not the data files.

const JUMP := PlayerState.BUTTON_JUMP
const DELTA := 1.0 / 60.0

var params: PlayerParams
var state: PlayerState
var body: CharacterBody3D
## The last test's body, freed by the next before_each (no after_each hook).
static var _last_body: CharacterBody3D


func before_each() -> void:
	params = PlayerParams.new()
	params.move_speed = 6.0
	params.air_acceleration = 12.0
	params.gravity = 18.0
	params.jump_velocity = 5.5
	params.air_jump_velocity_multiplier = 1.0
	params.turn_speed = TAU
	params.max_stamina = 100.0
	params.statuses = StatusDefs.new()
	state = PlayerState.new()
	state.stamina = params.max_stamina
	if is_instance_valid(_last_body):
		_last_body.free()
	body = CharacterBody3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(body)
	_last_body = body


## One step standing on the floor; true if it jumped.
func _ground(buttons: int) -> bool:
	state.on_floor = true
	body.velocity = Vector3.ZERO
	PlayerMovement.step(body, state, Vector2.ZERO, buttons, 0.0, params, DELTA)
	return body.velocity.y > params.jump_velocity * 0.9


## One step in the air (moving up, so an air jump would show as a speed reset).
func _air(buttons: int) -> bool:
	state.on_floor = false
	body.velocity = Vector3(0.0, 1.0, 0.0)
	PlayerMovement.step(body, state, Vector2.ZERO, buttons, 0.0, params, DELTA)
	return body.velocity.y > params.jump_velocity * 0.9


## Jumps, flies `ticks` holding `held`, and returns whether the landing jumped.
func _jump_and_land(held: int, ticks: int) -> bool:
	assert_true(_ground(JUMP), "the first press jumps")
	for i in ticks:
		_air(held)
	return _ground(held)


func test_a_press_jumps() -> void:
	assert_true(_ground(JUMP))


func test_holding_across_landing_doesnt_jump_again() -> void:
	assert_false(_jump_and_land(JUMP, 40), "held since the last jump")
	for i in 30:
		assert_false(_ground(JUMP), "still held, tick %d" % i)


func test_release_and_press_jumps_again() -> void:
	assert_false(_jump_and_land(JUMP, 40))
	assert_false(_ground(0), "released")
	assert_true(_ground(JUMP), "pressed again")


func test_released_in_the_air_pressed_on_landing() -> void:
	_ground(JUMP)
	for i in 10:
		_air(JUMP)
	_air(0)
	assert_true(_ground(JUMP), "a fresh press on the landing tick")


func test_held_before_it_could_jump_needs_a_new_press() -> void:
	state.on_floor = true
	state.kill()
	assert_false(_ground(JUMP), "dead: no jump")
	state.revive(params)
	assert_false(_ground(JUMP), "held from before: no jump")
	_ground(0)
	assert_true(_ground(JUMP))


func test_repeat_while_held_restores_the_old_behaviour() -> void:
	params.jump_repeat_while_held = true
	assert_true(_jump_and_land(JUMP, 40), "held: jumps on landing")
	assert_true(_ground(JUMP), "and every time it lands")


func test_jump_held_tracks_the_bit_every_step() -> void:
	_ground(JUMP)
	assert_true(state.jump_held)
	_air(0)
	assert_false(state.jump_held)
	assert_eq(state.air_jumps, 0, "without the air-jump capstone")


func test_jump_held_is_compared_and_restored() -> void:
	_ground(JUMP)
	var copy := PlayerState.from_array(state.to_array())
	assert_true(copy.jump_held, "restored")
	assert_true(copy.matches(state))
	copy.jump_held = false
	assert_false(copy.matches(state), "a difference is a mismatch")


func test_double_jump_unchanged() -> void:
	state.set_air_jumps(1)
	assert_true(_ground(JUMP))
	assert_false(_air(JUMP), "held from the ground jump")
	assert_false(_air(0))
	assert_true(_air(JUMP), "a fresh press in the air")
	assert_false(_air(0))
	assert_false(_air(JUMP), "only one")
	assert_false(_ground(JUMP), "held from the air jump: no jump on landing")
	_ground(0)
	assert_true(_ground(JUMP))


func test_double_jump_unchanged_with_repeat_while_held() -> void:
	params.jump_repeat_while_held = true
	state.set_air_jumps(1)
	assert_true(_ground(JUMP))
	for i in 20:
		assert_false(_air(JUMP), "held never air-jumps, tick %d" % i)
	_air(0)
	assert_true(_air(JUMP))
