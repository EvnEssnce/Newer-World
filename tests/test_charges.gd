extends TestCase
## Second charges (Second Step: a Wing ability): a spare lets the thing be used
## again while its cooldown runs, and comes back when the cooldown is over.
## Built on the real tuning (data/), like the sim tests. (Rolls had one too,
## Second Wind, until it became a double jump: tests/test_air_jump.gd.)

const DT := 1.0 / 60.0

var p: PlayerParams
var state: PlayerState


func before_each() -> void:
	p = PlayerParams.current()
	state = PlayerState.new()
	state.stamina = p.max_stamina
	state.on_floor = true


func _step(buttons := 0, move := Vector2.ZERO) -> void:
	state.step(move, buttons, 0.0, true, p, DT)


func _finish_roll() -> void:
	for i in p.dodge_ticks + 1:
		_step()


func test_rolls_have_no_second_charge() -> void:
	state.set_charge_mask(1)  # bit 0 was the roll's
	_step()
	_step(PlayerState.BUTTON_DODGE)
	assert_true(state.is_dodging(), "first roll")
	_finish_roll()
	assert_true(state.dodge_cooldown > 0, "cooling down")
	_step(PlayerState.BUTTON_DODGE)
	assert_false(state.is_dodging(), "the cooldown holds")


func test_charge_mask_is_a_server_event_and_drops_spares() -> void:
	var events := state.server_events
	state.set_charge_mask(2 | 4)
	assert_eq(state.server_events, events + 1)
	state.spare_charges = 2 | 4
	state.set_charge_mask(4)
	assert_eq(state.spare_charges, 4, "the dropped charge's spare went with it")


func test_charges_survive_the_snapshot_round_trip() -> void:
	state.charge_mask = 6
	state.spare_charges = 4
	var copy := PlayerState.from_array(state.to_array())
	assert_eq(copy.charge_mask, 6)
	assert_eq(copy.spare_charges, 4)
	assert_true(copy.matches(state))


func test_wing_charges_for_the_hud() -> void:
	state.wing_cooldowns = PackedInt32Array([0, 0])
	assert_eq(state.wing_charges(1), Vector2i.ZERO, "no second charge: no pips")
	state.charge_mask = 1 << 2  # pool index 1
	state.spare_charges = 1 << 2
	assert_eq(state.wing_charges(1), Vector2i(2, 2), "both ready")
	state.wing_cooldowns[1] = 30
	assert_eq(state.wing_charges(1), Vector2i(2, 1), "the spare, while the cooldown runs")
	state.spare_charges = 0
	assert_eq(state.wing_charges(1), Vector2i(2, 0), "both used")
	assert_eq(state.wing_charges(0), Vector2i.ZERO, "index 0 has none")
	assert_eq(state.wing_charges(-1), Vector2i.ZERO, "an empty slot")
