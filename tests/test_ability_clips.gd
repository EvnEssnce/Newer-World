extends TestCase
## The spin, stab and vault clips (2026-12-11): which abilities play them,
## one stab per hit window (PlayerAnimation.window_time) and Vault's dive
## seeked by the drawn vertical speed (flight_time). Drawing only. Fixed
## timings, apart from the last tests, which check data/animations.cfg.

var timing: PlayerAnimation.Timing
var view: PlayerState


func before_each() -> void:
	timing = PlayerAnimation.Timing.new()
	timing.jump_speed = 5.0
	timing.gravity = 18.0
	for clip in PlayerAnimation.CLIPS:
		timing.lengths[clip] = 4.0
	view = PlayerState.new()
	view.attack_type = PlayerState.ATTACK_ABILITY


## Windup 9 ticks, 5 windows 4 ticks long every 8, recovery 20 (Perforate's shape).
func _flurry() -> AbilityParams:
	var a := AbilityParams.new()
	a.id = "perforate"
	a.shape = AttackParams.SHAPE_BOX
	a.windup_ticks = 9
	a.active_ticks = 4
	a.windows = 5
	a.window_interval_ticks = 8
	a.recovery_ticks = 20
	return a


func _stab() -> PlayerAnimation.Move:
	var m := PlayerAnimation.Move.create(PlayerAnimation.STAB, 0.1, Vector2(0.3, 0.5), 1.5)
	m.per_window = true
	return m


## Windup 3 ticks (the launch), up to 120 ticks in the air, recovery 12 (Vault's shape).
func _vault() -> AbilityParams:
	var a := AbilityParams.new()
	a.id = "vault"
	a.shape = AttackParams.SHAPE_NONE
	a.windup_ticks = 3
	a.active_ticks = 120
	a.recovery_ticks = 12
	a.launch_height = 3.6
	a.launch_tick = 3
	a.ends_on_landing = true
	return a


func _dive() -> PlayerAnimation.Move:
	var m := PlayerAnimation.Move.create(PlayerAnimation.VAULT, 1.5, Vector2(1.8, 2.6), 3.0)
	m.air_top = 2.2
	return m


func _pick(attack: AttackParams, tick: float, vertical_speed := 0.0) -> PlayerAnimation:
	return PlayerAnimation.pick(view, attack, tick, -1.0, Vector2.ZERO, vertical_speed,
			-1.0 if vertical_speed == 0.0 else 0.5, 0.0, 0.0, 0.0, timing)


func test_each_window_stabs_once() -> void:
	var a := _flurry()
	var m := _stab()
	for window in 4:
		var start := 9.0 + window * 8.0
		assert_almost(PlayerAnimation.window_time(a, start, m), 0.3, 0.001, "window %d: drawn back" % window)
		assert_almost(PlayerAnimation.window_time(a, start + 2.0, m), 0.4, 0.001, "going out")
		assert_almost(PlayerAnimation.window_time(a, start + 4.0, m), 0.5, 0.001, "out at the window's end")
		assert_almost(PlayerAnimation.window_time(a, start + 6.0, m), 0.4, 0.001, "pulling back in the gap")
	assert_almost(PlayerAnimation.window_time(a, 41.0, m), 0.3, 0.001, "the last window starts back")
	assert_almost(PlayerAnimation.window_time(a, 44.9, m), 0.5, 0.01, "and ends out")


func test_windows_without_a_gap_stab_over_half_the_interval() -> void:
	var a := _flurry()
	a.active_ticks = 8
	var m := _stab()
	assert_almost(PlayerAnimation.window_time(a, 13.0, m), 0.5, 0.001, "out halfway")
	assert_almost(PlayerAnimation.window_time(a, 15.0, m), 0.4, 0.001, "back over the rest")


func test_a_per_window_move_keeps_windup_and_recovery() -> void:
	var a := _flurry()
	timing.moves["stab"] = _stab()
	timing.ability_moves["perforate"] = "stab"
	assert_eq(_pick(a, 0.0).clip, PlayerAnimation.STAB)
	assert_almost(_pick(a, 0.0).time, 0.1, 0.001, "the move's start")
	assert_almost(_pick(a, 13.0).time, 0.5, 0.001, "the first stab out")
	assert_almost(_pick(a, 17.0).time, 0.3, 0.001, "back for the second")
	assert_almost(_pick(a, 45.0).time, 0.5, 0.001, "recovery starts out")
	assert_almost(_pick(a, 65.0).time, 1.5, 0.001, "the move's end")


func test_one_window_plays_the_stab_once() -> void:
	var a := _flurry()
	a.windows = 1
	timing.moves["stab"] = _stab()
	timing.ability_moves["perforate"] = "stab"
	assert_almost(_pick(a, 11.0).time, 0.4, 0.001, "halfway through its one window")
	assert_almost(_pick(a, 23.0).time, 1.0, 0.001, "halfway through recovery")


func test_a_vault_dives_by_the_vertical_speed() -> void:
	var m := _dive()
	assert_almost(PlayerAnimation.flight_time(8.0, 8.0, m), 1.8, 0.001, "take-off")
	assert_almost(PlayerAnimation.flight_time(4.0, 8.0, m), 2.0, 0.001, "rising")
	assert_almost(PlayerAnimation.flight_time(0.0, 8.0, m), 2.2, 0.001, "the top")
	assert_almost(PlayerAnimation.flight_time(-4.0, 8.0, m), 2.4, 0.001, "coming down")
	assert_almost(PlayerAnimation.flight_time(-8.0, 8.0, m), 2.6, 0.001, "touching down")
	assert_almost(PlayerAnimation.flight_time(-20.0, 8.0, m), 2.6, 0.001, "a long fall holds it")
	assert_almost(PlayerAnimation.flight_time(20.0, 8.0, m), 1.8, 0.001, "faster: still the take-off")


func test_vault_windup_flight_and_landing() -> void:
	var a := _vault()
	timing.moves["vault"] = _dive()
	timing.ability_moves["vault"] = "vault"
	var takeoff := AbilityParams.launch_speed_for(3.6, 18.0)
	var start := _pick(a, 0.0)
	assert_eq(start.clip, PlayerAnimation.VAULT)
	assert_true(start.seek)
	assert_almost(start.time, 1.5, 0.001, "the crouch")
	assert_almost(_pick(a, 1.5).time, 1.65, 0.001, "springing")
	assert_almost(_pick(a, 4.0, takeoff).time, 1.8, 0.001, "launched")
	assert_almost(_pick(a, 40.0, 0.0001).time, 2.2, 0.001, "the top, whatever the tick")
	assert_almost(_pick(a, 20.0, -takeoff * 0.5).time, 2.4, 0.001, "coming down")
	assert_almost(_pick(a, 123.0).time, 2.6, 0.001, "landed: the recovery starts touching down")
	assert_almost(_pick(a, 129.0).time, 2.8, 0.001, "the landing crouch")
	assert_almost(_pick(a, 135.0).time, 3.0, 0.001, "the move's end")
	assert_eq(_pick(a, 60.0, -takeoff).upper, "", "the whole body, never over the legs")


func test_a_vault_without_a_launch_uses_the_jump_speed() -> void:
	var a := _vault()
	a.launch_height = 0.0
	timing.moves["vault"] = _dive()
	timing.ability_moves["vault"] = "vault"
	assert_almost(_pick(a, 10.0, -5.0).time, 2.6, 0.001, "falling at the jump speed: touching down")


func test_the_real_clips_play_for_their_abilities() -> void:
	var t := PlayerAnimation.tuned()
	for id in ["whirlwind_edge", "spinning_staves"]:
		assert_eq(t.moves[t.ability_moves[id]].clip, PlayerAnimation.SPIN, id)
		assert_eq(t.moves[t.ability_moves[id]].spin_turns, 0.0, "the clip's own slow turn: " + id)
	for id in ["vortex", "talon_spin"]:
		var fast := t.moves[t.ability_moves[id]]
		assert_true(fast.spin_turns >= 1.0, "the fast code-made spin: " + id)
		assert_true(fast.clip in t.whole_body, "spins the whole body, never over legs: " + id)
	for id in ["riposte_counter", "perforate"]:
		assert_eq(t.moves[t.ability_moves[id]].clip, PlayerAnimation.STAB, id)
	assert_eq(t.moves[t.ability_moves["vault"]].clip, PlayerAnimation.VAULT)
	assert_true(PlayerAnimation.SPIN in t.whole_body, "the spin never plays over walking legs")
	assert_true(t.moves[t.ability_moves["perforate"]].per_window, "one stab per window")
	assert_true(PlayerAnimation.VAULT in PlayerAnimation.HIPS_CAPPED, "the launch lifts the body")
	var dive := t.moves[t.ability_moves["vault"]]
	assert_true(dive.hit.x < dive.air_top and dive.air_top < dive.hit.y, "take-off, top, touch-down")
	assert_true(dive.start < dive.hit.x and dive.hit.y < dive.end, "a crouch before, a landing after")
	assert_true(PlayerAnimation.STAB in PlayerAnimation.LEVEL_THRUSTS, "the spear stabs level")


func test_the_real_abilities_exist() -> void:
	var params := PlayerParams.current()
	var found := {}
	for weapon: WeaponParams in params.weapons.values():
		for ability in weapon.abilities:
			found[ability.id] = ability
	for id in ["whirlwind_edge", "vortex", "talon_spin", "spinning_staves", "riposte_counter",
			"perforate", "vault"]:
		assert_true(found.has(id), id)
	assert_true(found["perforate"].windows > 1, "Perforate has several windows")
	for id in ["whirlwind_edge", "spinning_staves"]:
		assert_eq(found[id].windows, 1, "one high-damage hit: " + id)
	for id in ["vortex", "talon_spin"]:
		assert_true(found[id].windows >= 3, "several hits over a short span: " + id)
	var staves: AbilityParams = found["spinning_staves"]
	assert_true(staves.deflects, "Spinning Staves deflects projectiles")
	assert_true(staves.recovery_start_tick() >= 30, "its deflection (windup to the hit window's"
			+ " end) still lasts the spin: %d ticks" % staves.recovery_start_tick())
	assert_true(found["vault"].launch_height > 0.0, "Vault launches")


## A fast spin ([move_fast_spin]) shape: Vortex's (windup 15, 3 windows 6 long every 12).
func _vortex() -> AbilityParams:
	var a := AbilityParams.new()
	a.id = "vortex"
	a.shape = AttackParams.SHAPE_RADIAL
	a.windup_ticks = 15
	a.active_ticks = 6
	a.windows = 3
	a.window_interval_ticks = 12
	a.recovery_ticks = 27
	return a


func _fast_spin(turns: float, windback: float) -> PlayerAnimation.Move:
	var m := PlayerAnimation.Move.create(PlayerAnimation.HEAVY, 0.0, Vector2(1.2, 1.4), -1.0)
	m.spin_turns = turns
	m.spin_windback = windback
	return m


func test_a_fast_spin_winds_back_then_turns_over_the_hit_windows() -> void:
	var a := _vortex()
	var m := _fast_spin(1.0, 0.6)
	var strike := PlayerAnimation.strike_ticks(a)
	assert_eq(strike, Vector2(15, 45), "first window to the last's end")
	assert_almost(PlayerAnimation.model_spin(a, 0.0, m), 0.0, 0.0001, "starts facing ahead")
	assert_almost(PlayerAnimation.model_spin(a, 15.0, m), 0.6, 0.0001, "wound back")
	assert_almost(PlayerAnimation.model_spin(a, 7.5, m), 0.3, 0.0001, "half wound")
	assert_almost(PlayerAnimation.model_spin(a, 30.0, m), 0.6 - (0.6 + TAU) * 0.5, 0.0001,
			"halfway round")
	assert_almost(PlayerAnimation.model_spin(a, 45.0, m), -TAU, 0.0001, "one whole turn")
	assert_almost(PlayerAnimation.model_spin(a, 60.0, m), -TAU, 0.0001,
			"held through the recovery: facing ahead again")


func test_more_turns_spin_faster() -> void:
	var a := _vortex()
	assert_almost(PlayerAnimation.model_spin(a, 45.0, _fast_spin(3.0, 0.0)), -3.0 * TAU, 0.0001)
	assert_almost(PlayerAnimation.model_spin(a, 20.0, _fast_spin(3.0, 0.0)), -0.5 * TAU, 0.0001)


func test_moves_without_spin_turns_dont_spin_the_model() -> void:
	var a := _vortex()
	assert_eq(PlayerAnimation.model_spin(a, 30.0, _fast_spin(0.0, 0.6)), 0.0)
	assert_eq(PlayerAnimation.model_spin(a, 30.0, null), 0.0)
	assert_eq(PlayerAnimation.model_spin(a, -1.0, _fast_spin(1.0, 0.6)), 0.0, "not attacking")


func test_spin_for_follows_the_ability_move() -> void:
	timing.moves["fast_spin"] = _fast_spin(1.0, 0.0)
	timing.moves["spin"] = PlayerAnimation.Move.create(PlayerAnimation.SPIN, 0.1,
			Vector2(0.45, 1.1), 2.0)
	timing.ability_moves["vortex"] = "fast_spin"
	timing.ability_moves["whirlwind_edge"] = "spin"
	var vortex := _vortex()
	assert_almost(PlayerAnimation.spin_for(view, vortex, 45.0, timing), -TAU, 0.0001)
	var whirlwind := _vortex()
	whirlwind.id = "whirlwind_edge"
	assert_eq(PlayerAnimation.spin_for(view, whirlwind, 30.0, timing), 0.0, "the clip turns it")
	assert_eq(PlayerAnimation.spin_for(view, null, 30.0, timing), 0.0, "no attack")
