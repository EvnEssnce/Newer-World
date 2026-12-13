extends TestCase
## The light attack combo (WeaponParams.light_chain, PlayerState.light_step /
## combo_ticks): lights chain through the steps, and everything else starts
## the combo over. Fixed params, not the weapon file.

const ATTACK := PlayerState.BUTTON_ATTACK
const DODGE := PlayerState.BUTTON_DODGE
const BLOCK := PlayerState.BUTTON_BLOCK
const SWAP := PlayerState.BUTTON_SWAP
const ABILITY := PlayerState.BUTTON_ABILITY_1
const DELTA := 1.0 / 60.0
const WINDOW := 6

var params: PlayerParams
var state: PlayerState
var sword: WeaponParams  # three steps
var plain: WeaponParams  # no combo


func before_each() -> void:
	params = PlayerParams.new()
	params.turn_speed = TAU
	params.max_stamina = 100.0
	params.dodge_stamina_cost = 30.0
	params.dodge_ticks = 20
	params.dodge_buffer_ticks = 5
	params.ability_buffer_ticks = 4
	params.swap_ticks = 10
	params.swap_buffer_ticks = 5
	sword = _weapon("sword")
	# Steps told apart by their windups: 3, 4 and 5 ticks.
	sword.light_chain = [_attack(4, 2, 4), _attack(5, 2, 4)]
	sword.combo_window_ticks = WINDOW
	plain = _weapon("plain")
	params.weapons = {"sword": sword, "plain": plain}
	state = PlayerState.new()
	state.stamina = params.max_stamina
	state.set_loadout(PackedStringArray(["sword", "plain"]), PackedInt32Array([0, -1, -1, 0, -1, -1]))


func _weapon(id: String) -> WeaponParams:
	var w := WeaponParams.new()
	w.id = id
	w.heavy_hold_ticks = 5
	w.attack_buffer_ticks = 4
	w.attack_turn_speed = TAU
	w.light_attack = _attack(3, 2, 4)
	w.heavy_attack = _attack(6, 2, 5)
	var strike := AbilityParams.new()
	strike.id = "strike"
	strike.windup_ticks = 2
	strike.active_ticks = 2
	strike.recovery_ticks = 3
	strike.cooldown_ticks = 30
	strike.turn_speed = TAU
	w.abilities = [strike]
	return w


func _attack(windup: int, active: int, recovery: int) -> AttackParams:
	var a := AttackParams.new()
	a.windup_ticks = windup
	a.active_ticks = active
	a.recovery_ticks = recovery
	return a


func _step(buttons: int = 0) -> void:
	state.step(Vector2.ZERO, buttons, 0.0, true, params, DELTA)


func _steps(count: int, buttons: int = 0) -> void:
	for i in count:
		_step(buttons)


## Press and release: a light starts on the release tick.
func _tap() -> void:
	_step(ATTACK)
	_step()


## Steps until the current attack has ended (at most 60).
func _finish() -> void:
	for i in 60:
		if state.attack_tick < 0:
			return
		_step()


## Taps in the current light's recovery, then steps until the next attack
## starts (the buffered press).
func _tap_in_recovery() -> void:
	var serial := state.attack_serial
	while not state.is_attack_recovering(params):
		_step()
	_tap()
	for i in 60:
		if state.attack_serial != serial:
			return
		_step()


## Step 1 done with nothing pressed: the combo is open on step 2.
func _open_after_first() -> void:
	_tap()
	_finish()
	assert_eq(state.light_step, 1, "the combo is open")
	assert_true(state.combo_ticks > 0)


func test_lights_in_the_recovery_chain_through_every_step_then_start_over() -> void:
	_tap()
	assert_eq(state.light_step, 0)
	assert_eq(state.current_attack(params), sword.light_attack)
	_tap_in_recovery()
	assert_eq(state.attack_type, PlayerState.ATTACK_LIGHT)
	assert_eq(state.attack_tick, 0, "starts as soon as step 1 ends")
	assert_eq(state.light_step, 1)
	assert_eq(state.current_attack(params), sword.light_chain[0], "step 2's params")
	_tap_in_recovery()
	assert_eq(state.light_step, 2)
	assert_eq(state.current_attack(params), sword.light_chain[1], "step 3's params")
	assert_eq(state.attack_window(params), -1)
	_steps(5)
	assert_eq(state.attack_window(params), 0, "step 3's own windup (5 ticks)")
	_tap_in_recovery()
	assert_eq(state.light_step, 0, "after the last step, the first again")
	assert_eq(state.current_attack(params), sword.light_attack)


func test_a_light_within_the_window_after_a_step_continues_the_combo() -> void:
	_open_after_first()
	_steps(WINDOW - 2)
	_tap()  # released on the WINDOW-th tick after the end
	assert_eq(state.light_step, 1)
	assert_eq(state.current_attack(params), sword.light_chain[0])


func test_once_the_window_passes_the_next_light_is_the_first_step() -> void:
	_open_after_first()
	_steps(WINDOW - 1)
	_tap()  # released one tick too late
	assert_eq(state.attack_type, PlayerState.ATTACK_LIGHT)
	assert_eq(state.light_step, 0)
	assert_eq(state.current_attack(params), sword.light_attack)


func test_the_window_closes_by_itself() -> void:
	_open_after_first()
	_steps(WINDOW + 1)
	assert_eq(state.light_step, 0)
	assert_eq(state.combo_ticks, 0)


func test_a_dodge_starts_the_combo_over() -> void:
	_open_after_first()
	_step(DODGE)
	assert_true(state.is_dodging())
	assert_eq(state.light_step, 0)
	assert_eq(state.combo_ticks, 0)


func test_a_dodge_in_a_steps_recovery_starts_the_combo_over() -> void:
	_tap()
	_tap_in_recovery()  # step 2 running
	while not state.is_attack_recovering(params):
		_step()
	_step(DODGE)
	assert_true(state.is_dodging(), "the recovery is canceled")
	assert_eq(state.light_step, 0)
	_finish()
	_steps(params.dodge_ticks)
	_tap()
	assert_eq(state.light_step, 0, "the next light is step 1")


func test_a_heavy_starts_the_combo_over() -> void:
	_open_after_first()
	_steps(sword.heavy_hold_ticks + 1, ATTACK)
	assert_eq(state.attack_type, PlayerState.ATTACK_HEAVY)
	assert_eq(state.current_attack(params), sword.heavy_attack)
	assert_eq(state.light_step, 0)
	assert_eq(state.combo_ticks, 0)


func test_an_ability_starts_the_combo_over() -> void:
	_open_after_first()
	_step(ABILITY)
	assert_eq(state.attack_type, PlayerState.ATTACK_ABILITY)
	assert_eq(state.light_step, 0)
	assert_eq(state.combo_ticks, 0)


func test_blocking_starts_the_combo_over() -> void:
	_open_after_first()
	_step(BLOCK)
	assert_true(state.blocking)
	assert_eq(state.light_step, 0)
	_tap()
	assert_eq(state.light_step, 0)


func test_a_weapon_swap_starts_the_combo_over() -> void:
	_open_after_first()
	_step(SWAP)
	assert_true(state.is_swapping())
	assert_eq(state.light_step, 0)
	assert_eq(state.combo_ticks, 0)


func test_a_stagger_mid_step_starts_the_combo_over() -> void:
	_tap()
	_tap_in_recovery()
	assert_eq(state.light_step, 1)
	state.apply_stagger(5, params)
	assert_false(state.is_attacking())
	assert_eq(state.light_step, 0)
	_steps(5)
	_tap()
	assert_eq(state.light_step, 0)


func test_a_stagger_knockback_or_death_in_the_window_starts_it_over() -> void:
	_open_after_first()
	state.apply_stagger(5, params)
	assert_eq(state.light_step, 0, "stagger")
	before_each()
	_open_after_first()
	assert_true(state.start_force(params, Vector2(1.0, 0.0), 5, 0.0, DELTA))
	assert_eq(state.light_step, 0, "forced movement")
	assert_eq(state.combo_ticks, 0)
	before_each()
	_open_after_first()
	state.kill()
	assert_eq(state.light_step, 0, "death")
	assert_eq(state.combo_ticks, 0)


func test_a_weapon_without_a_combo_always_uses_its_one_light() -> void:
	state.set_loadout(PackedStringArray(["plain", "sword"]), PackedInt32Array([0, -1, -1, 0, -1, -1]))
	assert_eq(plain.light_steps(), 1)
	_tap()
	assert_eq(state.current_attack(params), plain.light_attack)
	for i in 3:
		_tap_in_recovery()
		assert_eq(state.light_step, 0)
		assert_eq(state.combo_ticks, 0)
		assert_eq(state.current_attack(params), plain.light_attack)
	_finish()
	assert_eq(state.light_step, 0)
	assert_eq(state.combo_ticks, 0, "no window opens")


func test_weapon_light_picks_the_step() -> void:
	assert_eq(sword.light_steps(), 3)
	assert_eq(sword.light(0), sword.light_attack)
	assert_eq(sword.light(1), sword.light_chain[0])
	assert_eq(sword.attack(PlayerState.ATTACK_LIGHT, 2), sword.light_chain[1])
	assert_eq(sword.light(7), sword.light_chain[1], "past the last: the last")
	assert_eq(plain.light(2), plain.light_attack)
	assert_eq(sword.attack(PlayerState.ATTACK_HEAVY, 1), sword.heavy_attack)


func test_the_combo_round_trips_and_is_compared() -> void:
	_open_after_first()
	_step()
	var copy := PlayerState.from_array(state.to_array())
	assert_eq(copy.light_step, 1)
	assert_eq(copy.combo_ticks, state.combo_ticks)
	assert_true(copy.matches(state))
	copy.light_step = 2
	assert_false(copy.matches(state), "the step is compared")
	copy = state.copy()
	copy.combo_ticks += 1
	assert_false(copy.matches(state), "the window is compared")
	var view := PlayerState.from_array(state.view_array())
	assert_eq(view.light_step, 1, "others see which swing it is")
	assert_eq(view.combo_ticks, 0, "the window is the owner's")


func test_a_replay_from_the_window_matches_the_original() -> void:
	_open_after_first()
	_steps(2)
	var replay := state.copy()
	var presses := [ATTACK, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, ATTACK, 0]
	for b: int in presses:
		_step(b)
		replay.step(Vector2.ZERO, b, 0.0, true, params, DELTA)
	assert_true(replay.matches(state))
	assert_eq(state.light_step, 2, "step 2, then step 3 within the window")
	assert_eq(state.attack_tick, 0)
