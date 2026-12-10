extends TestCase
## Second Wind (the Ranger's Wing capstone): a double jump. PlayerState decides
## it (a fresh press in the air, once per time off the floor, a build flag the
## server sets) and PlayerMovement gives it the jump's speed. Fixed params, not
## the data files (except the last test, which reads the Ranger's Wing tree).

const JUMP := PlayerState.BUTTON_JUMP
const DELTA := 1.0 / 60.0

var params: PlayerParams
var state: PlayerState
var root: int
var stun: int


func before_each() -> void:
	params = PlayerParams.new()
	params.move_speed = 6.0
	params.air_acceleration = 12.0
	params.gravity = 18.0
	params.jump_velocity = 5.5
	params.air_jump_velocity_multiplier = 1.0
	params.turn_speed = TAU
	params.max_stamina = 100.0
	params.max_air_dodges = 1
	var defs := StatusDefs.new()
	root = defs.add(_def("root", 40))
	defs.get_def(root).stops_movement = true
	stun = defs.add(_def("stun", 30))
	defs.get_def(stun).stuns = true
	params.statuses = defs
	state = PlayerState.new()
	state.stamina = params.max_stamina
	state.set_air_jumps(1)


func _def(id: String, ticks: int) -> StatusDef:
	var d := StatusDef.new()
	d.id = id
	d.duration_ticks = ticks
	d.max_stacks = 1
	d.category = StatusDef.CATEGORY_DEBUFF
	d.affects = StatusDef.AFFECTS_SIM
	return d


func _step(buttons: int, on_floor: bool) -> void:
	state.step(Vector2.ZERO, buttons, 0.0, on_floor, params, DELTA)


## A step in the air, then the air jump PlayerMovement would try. True if it jumped.
func _air(buttons: int) -> bool:
	_step(buttons, false)
	return state.try_air_jump(false, params)


func test_one_air_jump_per_time_in_the_air() -> void:
	_step(JUMP, true)  # the jump from the ground
	assert_false(_air(0), "released: no press")
	assert_true(_air(JUMP), "a fresh press in the air")
	assert_eq(state.air_jumps_used, 1)
	assert_false(_air(0))
	assert_false(_air(JUMP), "only one")


func test_landing_gives_it_back() -> void:
	assert_true(_air(JUMP))
	_step(0, false)
	_step(0, true)  # landed
	assert_eq(state.air_jumps_used, 0)
	assert_true(_air(JUMP), "again after landing")


func test_walking_off_a_ledge_counts_as_the_air_jump() -> void:
	_step(0, true)
	assert_true(_air(JUMP), "first jump after walking off: the air jump")
	_step(0, false)
	assert_false(_air(JUMP), "no second one")


func test_holding_jump_from_the_ground_never_air_jumps() -> void:
	_step(JUMP, true)  # ground jump, still held
	for i in 60:  # up through the apex and down, Space held all along
		assert_false(_air(JUMP), "held, tick %d" % i)
	assert_false(_air(0), "released")
	assert_true(_air(JUMP), "then pressed again")


func test_not_without_the_node() -> void:
	state.set_air_jumps(0)
	_step(0, false)
	assert_false(_air(JUMP))


func test_not_while_rooted_or_stunned() -> void:
	state.apply_status(params, root)
	assert_false(_air(JUMP), "rooted")
	assert_eq(state.air_jumps_used, 0, "nothing spent")
	state.cleanse(params)
	_step(0, false)
	state.apply_status(params, stun)
	assert_false(_air(JUMP), "stunned")
	state.cleanse(params)
	_step(0, false)
	assert_true(_air(JUMP), "free again")


func test_not_while_dead_or_busy() -> void:
	state.kill()
	assert_false(_air(JUMP), "dead")
	state = PlayerState.new()
	state.set_air_jumps(1)
	state.equip_left = 30
	assert_false(_air(JUMP), "putting on gear")


func test_set_air_jumps_is_a_server_event() -> void:
	var events := state.server_events
	state.set_air_jumps(1)
	assert_eq(state.server_events, events, "unchanged: no event")
	state.set_air_jumps(0)
	assert_eq(state.server_events, events + 1)


func test_survives_the_snapshot_round_trip() -> void:
	_step(JUMP, false)
	state.try_air_jump(false, params)
	assert_true(state.jump_held)
	var copy := PlayerState.from_array(state.to_array())
	assert_eq(copy.air_jumps, 1)
	assert_eq(copy.air_jumps_used, 1)
	assert_true(copy.jump_held)
	assert_true(copy.matches(state))
	copy.jump_held = false
	assert_false(copy.matches(state), "a held jump is compared")
	var view := PlayerState.from_array(state.view_array())
	assert_eq(view.air_jumps, 0, "the build flag is the owner's")
	assert_false(view.jump_held, "so is the held button")
	assert_eq(view.air_jumps_used, 1, "drawing keeps the count (wing flap)")


# --- PlayerMovement ---

## Falls in empty space (no floor). Each tick's buttons from `presses`.
## Returns the vertical speed after each tick.
func _fall(presses: Array[int], air_jumps: int, held_at_start := false) -> Array[float]:
	var body := CharacterBody3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(body)
	body.velocity = Vector3(0.0, -2.0, 0.0)
	var s := PlayerState.new()
	s.stamina = params.max_stamina
	s.set_air_jumps(air_jumps)
	s.jump_held = held_at_start
	var result: Array[float] = []
	for buttons in presses:
		PlayerMovement.step(body, s, Vector2.ZERO, buttons, 0.0, params, DELTA)
		result.append(body.velocity.y)
	body.free()
	return result


func test_the_air_jump_goes_as_high_as_a_ground_jump() -> void:
	var v := _fall([JUMP, 0, JUMP] as Array[int], 1)
	assert_almost(v[0], params.jump_velocity, 0.0001, "jumped")
	assert_almost(v[1], params.jump_velocity - params.gravity * DELTA, 0.0001, "then gravity")
	assert_almost(v[2], v[1] - params.gravity * DELTA, 0.0001, "no second air jump")


func test_the_multiplier_scales_it() -> void:
	params.air_jump_velocity_multiplier = 0.5
	var v := _fall([JUMP] as Array[int], 1)
	assert_almost(v[0], params.jump_velocity * 0.5, 0.0001)


func test_held_jump_does_nothing_in_the_air_until_pressed_again() -> void:
	var v := _fall([JUMP, JUMP, 0, JUMP] as Array[int], 1, true)
	assert_true(v[0] < 0.0 and v[1] < 0.0, "still held from the ground: falling")
	assert_almost(v[3], params.jump_velocity, 0.0001, "a fresh press jumps")


func test_no_air_jump_without_the_node_in_movement() -> void:
	var v := _fall([JUMP] as Array[int], 0)
	assert_true(v[0] < 0.0)


func test_no_air_jump_during_an_attack() -> void:
	state.jump_pressed = true
	assert_true(state.can_air_jump(false, params), "free")
	state.attack_type = PlayerState.ATTACK_LIGHT
	state.attack_tick = 0
	assert_true(state.is_attacking())
	assert_false(state.can_air_jump(false, params), "like a ground jump: not mid-attack")
	assert_false(state.can_air_jump(true, params), "on the floor it's a ground jump")


# --- Data ---

func test_second_wind_gives_one_air_jump() -> void:
	var b := CharacterBuild.new()
	b.wing_tree = MasteryTree.for_wings("ranger")
	assert_eq(b.air_jumps(), 0, "not learned")
	b.wing_nodes = PackedStringArray(["second_wind"])
	assert_eq(b.air_jumps(), 1)
