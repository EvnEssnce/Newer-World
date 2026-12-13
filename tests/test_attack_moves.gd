extends TestCase
## Playtest feedback moves (2026-12-13), drawing only: Lunge's running legs,
## Riposte's parry over its window, Rising Cut's bend, Diving Strike's
## head-first dive and the light's cross-body swing. Fixed timings, apart
## from the last tests, which check data/animations.cfg.

var timing: PlayerAnimation.Timing
var view: PlayerState


func before_each() -> void:
	timing = PlayerAnimation.Timing.new()
	timing.idle_below = 0.3
	timing.run_from = 2.0
	timing.walk_clip_speed = 1.5
	timing.run_clip_speed = 4.0
	timing.min_play_speed = 0.5
	timing.max_play_speed = 2.0
	timing.dash_max_play_speed = 4.5
	timing.attack_move_from = 0.8
	timing.attack_move_below = 0.5
	timing.jump_speed = 5.0
	timing.gravity = 18.0
	for clip in PlayerAnimation.CLIPS:
		timing.lengths[clip] = 3.0
	timing.moves[PlayerAnimation.HEAVY_MOVE] = PlayerAnimation.Move.create(PlayerAnimation.HEAVY,
			0.0, Vector2(1.0, 1.2), -1.0)
	view = PlayerState.new()
	view.attack_type = PlayerState.ATTACK_ABILITY


## Lunge's shape: windup 15 ticks (the dash 3..18 during it), hit 15..24,
## recovery to 48.
func _lunge() -> AbilityParams:
	var a := AbilityParams.new()
	a.id = "lunge"
	a.shape = AttackParams.SHAPE_BOX
	a.windup_ticks = 15
	a.active_ticks = 9
	a.recovery_ticks = 24
	a.dash_speed = 18.0
	a.dash_start_tick = 3
	a.dash_end_tick = 18
	return a


## Diving Strike's shape: windup 21, hit 21..36, recovery to 60; the dash
## 3..33, eased in; a 3.2 m leap peaking 0.45 of the way, then a dive.
func _diving_strike() -> AbilityParams:
	var a := AbilityParams.new()
	a.id = "diving_strike"
	a.shape = AttackParams.SHAPE_RADIAL
	a.windup_ticks = 21
	a.active_ticks = 15
	a.recovery_ticks = 24
	a.dash_speed = 10.0
	a.dash_start_tick = 3
	a.dash_end_tick = 33
	a.dash_ease_in = true
	a.leap_height = 3.2
	a.leap_peak = 0.45
	a.leap_dive = true
	return a


func _dive_move() -> PlayerAnimation.Move:
	var m := PlayerAnimation.Move.create(PlayerAnimation.LEAP, 0.3, Vector2(0.8, 1.3), 2.2)
	m.dive = true
	return m


func _pick(attack: AttackParams, tick: float, speed := 0.0, before := false) -> PlayerAnimation:
	return PlayerAnimation.pick(view, attack, tick, -1.0, Vector2(0.0, speed), 0.0, -1.0,
			0.0, 0.0, 0.0, timing, before)


func test_lunge_runs_its_dash_under_the_thrust() -> void:
	timing.moves["thrust"] = PlayerAnimation.Move.create(PlayerAnimation.THRUST, 0.2,
			Vector2(0.8, 1.15), 1.9)
	timing.ability_moves["lunge"] = "thrust"
	timing.dash_legs.append("lunge")
	var lunge := _lunge()
	var dashing := _pick(lunge, 8.0, 18.0)
	assert_eq(dashing.clip, PlayerAnimation.RUN, "the legs run with the dash")
	assert_almost(dashing.speed, 4.5, 0.001, "as fast as a dash may play them")
	assert_eq(dashing.upper, PlayerAnimation.THRUST, "the thrust on the upper body")
	assert_true(dashing.upper_seek)
	assert_almost(dashing.upper_time, 0.2 + 0.6 * 8.0 / 15.0, 0.001, "seeked as usual")
	var slower := _pick(lunge, 8.0, 9.0)
	assert_almost(slower.speed, 9.0 / 4.0, 0.001, "the feet at the body's speed")
	var standing := _pick(lunge, 1.0, 0.0)
	assert_eq(standing.clip, PlayerAnimation.THRUST, "before the dash: the whole body")
	assert_eq(standing.upper, "")
	var stopped := _pick(lunge, 20.0, 0.1, true)
	assert_eq(stopped.clip, PlayerAnimation.THRUST, "the dash over: the whole body thrusts")


func test_other_dashes_still_swing_the_whole_body() -> void:
	timing.moves["thrust"] = PlayerAnimation.Move.create(PlayerAnimation.THRUST, 0.2,
			Vector2(0.8, 1.15), 1.9)
	timing.ability_moves["lunge"] = "thrust"
	var dashing := _pick(_lunge(), 8.0, 18.0)
	assert_eq(dashing.clip, PlayerAnimation.THRUST, "not in dash_legs")
	assert_eq(dashing.upper, "")


func test_a_parry_plays_its_window_as_the_strike() -> void:
	var riposte := AbilityParams.new()
	riposte.id = "riposte"
	riposte.shape = AttackParams.SHAPE_NONE
	riposte.parry_arc = 2.0
	riposte.windup_ticks = 0
	riposte.active_ticks = 36
	riposte.recovery_ticks = 21
	assert_eq(PlayerAnimation.strike_ticks(riposte), Vector2(0.0, 36.0), "the parry window")
	timing.moves["parry"] = PlayerAnimation.Move.create(PlayerAnimation.THRUST_SLASH, 1.0,
			Vector2(1.3, 1.85), 2.7)
	timing.ability_moves["riposte"] = "parry"
	var start := _pick(riposte, 0.0)
	assert_eq(start.clip, PlayerAnimation.THRUST_SLASH)
	assert_almost(start.time, 1.3, 0.001, "the window starts the sweep")
	assert_almost(_pick(riposte, 18.0).time, 1.575, 0.001, "halfway up")
	assert_almost(_pick(riposte, 36.0).time, 1.85, 0.001, "held up as the window ends")
	assert_almost(_pick(riposte, 57.0).time, 2.7, 0.001, "lowered by the end")
	var buff := AbilityParams.new()
	buff.shape = AttackParams.SHAPE_NONE
	buff.windup_ticks = 6
	buff.active_ticks = 10
	assert_eq(PlayerAnimation.strike_ticks(buff), Vector2(6.0, 6.0), "no parry: the windup's end")


func test_a_move_bends_low_then_leans_back() -> void:
	var m := PlayerAnimation.Move.create(PlayerAnimation.CROSS_SLASH, 0.6, Vector2(0.8, 1.0), 1.5)
	assert_almost(PlayerAnimation.move_bend(m, 0.9, 3.0), 0.0, 0.001, "no bend: none")
	m.bend = Vector2(20.0, -10.0)
	assert_almost(PlayerAnimation.move_bend(m, 0.6, 3.0), 0.0, 0.001, "upright at the start")
	assert_almost(PlayerAnimation.move_bend(m, 0.7, 3.0), 10.0, 0.001, "bending into the windup")
	assert_almost(PlayerAnimation.move_bend(m, 0.8, 3.0), 20.0, 0.001, "low as it strikes")
	assert_almost(PlayerAnimation.move_bend(m, 0.9, 3.0), 5.0, 0.001, "rising")
	assert_almost(PlayerAnimation.move_bend(m, 1.0, 3.0), -10.0, 0.001, "leaning back at the top")
	assert_almost(PlayerAnimation.move_bend(m, 1.25, 3.0), -5.0, 0.001, "straightening")
	assert_almost(PlayerAnimation.move_bend(m, 1.5, 3.0), 0.0, 0.001, "upright at the end")
	assert_almost(PlayerAnimation.move_bend(m, 0.3, 3.0), 0.0, 0.001, "before the move")
	m.end = -1.0
	assert_almost(PlayerAnimation.move_bend(m, 2.0, 3.0), -5.0, 0.001, "end -1: the clip's end")


func test_the_pick_carries_the_bend() -> void:
	var m := PlayerAnimation.Move.create(PlayerAnimation.CROSS_SLASH, 0.6, Vector2(0.8, 1.0), 1.5)
	m.bend = Vector2(20.0, -10.0)
	timing.moves["uppercut"] = m
	timing.ability_moves["rising_cut"] = "uppercut"
	var cut := AbilityParams.new()
	cut.id = "rising_cut"
	cut.shape = AttackParams.SHAPE_BOX
	cut.windup_ticks = 10
	cut.active_ticks = 10
	cut.recovery_ticks = 10
	assert_almost(_pick(cut, 10.0).bend, 20.0, 0.001, "low as the strike starts")
	assert_almost(_pick(cut, 20.0).bend, -10.0, 0.001, "back at its end")
	assert_almost(_pick(cut, 20.0, 3.0, true).bend, -10.0, 0.001, "over moving legs too")
	assert_almost(_pick(null, -1.0).bend, 0.0, 0.001, "no attack: none")


func test_a_dive_leap_comes_down_in_a_straight_line() -> void:
	var a := _diving_strike()
	assert_almost(a.leap_lift(3.0), 0.0, 0.001, "takes off")
	assert_almost(a.leap_lift(16.5), 3.2, 0.001, "the peak")
	assert_almost(a.leap_lift(33.0), 0.0, 0.001, "lands as the dash ends")
	# Eased in: covered = p^2. Halfway along the ground left after the peak,
	# halfway down.
	var at_peak := 0.45 * 0.45
	var half := sqrt((at_peak + 1.0) / 2.0)
	assert_almost(a.leap_lift(3.0 + 30.0 * half), 1.6, 0.001, "a straight line")
	a.leap_dive = false
	assert_almost(a.leap_lift(16.5), 3.2, 0.001, "an arc peaks the same")
	assert_almost(a.leap_lift(3.0 + 30.0 * 0.725), 3.2 * 0.75, 0.001, "an arc: a parabola")


func test_a_dive_tips_over_and_rights_itself() -> void:
	timing.dive_pitch = 110.0
	timing.dive_tip = Vector2(0.3, 0.5)
	timing.dive_upright = 0.8
	var a := _diving_strike()
	assert_almost(PlayerAnimation.dive_pitch(3.0, a, timing), 0.0, 0.001, "taking off upright")
	assert_almost(PlayerAnimation.dive_pitch(3.0 + 30.0 * 0.3, a, timing), 0.0, 0.001, "still")
	assert_almost(PlayerAnimation.dive_pitch(3.0 + 30.0 * 0.4, a, timing), 55.0, 0.001,
			"tipping over the top")
	assert_almost(PlayerAnimation.dive_pitch(3.0 + 30.0 * 0.6, a, timing), 110.0, 0.001,
			"head first down the dive")
	assert_almost(PlayerAnimation.dive_pitch(3.0 + 30.0 * 0.9, a, timing), 55.0, 0.001,
			"righting itself")
	assert_almost(PlayerAnimation.dive_pitch(33.0, a, timing), 0.0, 0.001, "lands upright")
	assert_almost(PlayerAnimation.dive_pitch(50.0, a, timing), 0.0, 0.001, "the recovery")


func test_a_dive_seeks_its_clip_by_the_dash() -> void:
	timing.dive_tip = Vector2(0.3, 0.5)
	timing.dive_upright = 0.8
	var a := _diving_strike()
	var m := _dive_move()
	assert_almost(PlayerAnimation.dive_time(a, 0.0, m, 3.0, timing), 0.3, 0.001, "before the dash")
	assert_almost(PlayerAnimation.dive_time(a, 3.0 + 30.0 * 0.25, m, 3.0, timing), 0.55, 0.001,
			"the arms going up")
	assert_almost(PlayerAnimation.dive_time(a, 3.0 + 30.0 * 0.6, m, 3.0, timing), 0.8, 0.001,
			"held up in the dive")
	assert_almost(PlayerAnimation.dive_time(a, 3.0 + 30.0 * 0.9, m, 3.0, timing), 1.05, 0.001,
			"the slam")
	assert_almost(PlayerAnimation.dive_time(a, 33.0, m, 3.0, timing), 1.3, 0.001,
			"touching down as the dash ends")
	assert_almost(PlayerAnimation.dive_time(a, 46.5, m, 3.0, timing), 1.75, 0.001, "recovering")
	assert_almost(PlayerAnimation.dive_time(a, 60.0, m, 3.0, timing), 2.2, 0.001, "the move's end")


func test_a_dive_pick_pitches_the_whole_body() -> void:
	timing.dive_pitch = 110.0
	timing.dive_tip = Vector2(0.3, 0.5)
	timing.dive_upright = 0.8
	timing.moves["dive"] = _dive_move()
	timing.ability_moves["diving_strike"] = "dive"
	view.attack_type = PlayerState.ATTACK_WING
	var a := _diving_strike()
	var diving := _pick(a, 3.0 + 30.0 * 0.6, 15.0, true)
	assert_eq(diving.clip, PlayerAnimation.LEAP, "the whole body, moving fast")
	assert_eq(diving.upper, "")
	assert_almost(diving.time, 0.8, 0.001)
	assert_almost(diving.pitch, 110.0, 0.001)
	assert_almost(_pick(a, 0.0).pitch, 0.0, 0.001)
	timing.moves["leap"] = PlayerAnimation.Move.create(PlayerAnimation.LEAP, 0.3,
			Vector2(0.8, 1.3), 2.2)
	timing.ability_moves["diving_strike"] = "leap"
	assert_almost(_pick(a, 3.0 + 30.0 * 0.6).pitch, 0.0, 0.001, "not a dive: no pitch")


func test_the_real_moves_for_the_playtest_feedback() -> void:
	var t := PlayerAnimation.tuned()
	var light := t.moves[PlayerAnimation.LIGHT_MOVE]
	assert_true(light.clip != PlayerAnimation.LIGHT, "no more pirouette")
	assert_true(light.clip not in t.whole_body, "the light can swing over moving legs")
	assert_true(light.start < light.hit.x and light.hit.y < light.end, "a windup and a recovery")
	assert_true("lunge" in t.dash_legs, "Lunge runs its dash")
	assert_eq(t.moves[t.ability_moves["lunge"]].clip, PlayerAnimation.THRUST)
	assert_eq(t.moves[t.ability_moves["riposte"]].clip, PlayerAnimation.THRUST_SLASH,
			"the old Rising Cut clip is the parry")
	var cut := t.moves[t.ability_moves["rising_cut"]]
	assert_true(cut.clip != PlayerAnimation.THRUST_SLASH, "Rising Cut has a new clip")
	assert_true(cut.bend.x > 0.0 and cut.bend.y < 0.0, "low into the windup, back at the top")
	var dive := t.moves[t.ability_moves["diving_strike"]]
	assert_true(dive.dive, "Diving Strike dives")
	assert_true(dive.start <= dive.hit.x and dive.hit.x < dive.hit.y, "arms up, then the slam")
	assert_true(t.dive_pitch > 0.0)
	assert_true(0.0 <= t.dive_tip.x and t.dive_tip.x < t.dive_tip.y
			and t.dive_tip.y <= t.dive_upright and t.dive_upright < 1.0, "tip, dive, right itself")


func test_the_real_abilities_fit_their_moves() -> void:
	var found := {}
	var params := PlayerParams.current()
	for weapon: WeaponParams in params.weapons.values():
		for ability in weapon.abilities:
			found[ability.id] = ability
	for wings: WingParams in params.wings.values():
		for ability in wings.abilities:
			found[ability.id] = ability
	var lunge: AbilityParams = found["lunge"]
	assert_true(lunge.dash_speed > 0.0 and not lunge.is_teleport(), "Lunge dashes")
	assert_true((found["riposte"] as AbilityParams).is_parry(), "Riposte parries")
	var diving: AbilityParams = found["diving_strike"]
	assert_true(diving.leap_dive and diving.leap_height > 0.0, "Diving Strike dives")
	var t := PlayerAnimation.tuned()
	assert_true(diving.leap_peak < t.dive_upright, "it rights itself after the top")


## The light swings the chop's clip: it is no gathering (weapons stay out,
## the usual quick crossfade), but a real chop still blends slowly.
func test_a_light_on_a_gathering_clip_is_no_gathering() -> void:
	timing.blend = 0.1
	timing.gather_blend = 0.3
	timing.gather_loops[PlayerAnimation.GATHER_CHOP] = Vector3(0.0, 2.4, 1.2)
	timing.moves[PlayerAnimation.LIGHT_MOVE] = PlayerAnimation.Move.create(
			PlayerAnimation.GATHER_CHOP, 0.5, Vector2(0.82, 1.0), 2.0)
	var light := AttackParams.new()
	light.windup_ticks = 6
	light.active_ticks = 6
	light.recovery_ticks = 12
	view.attack_type = PlayerState.ATTACK_LIGHT
	var swing := _pick(light, 8.0)
	assert_eq(swing.clip, PlayerAnimation.GATHER_CHOP)
	assert_false(swing.gathering, "a swing, not a chop")
	assert_almost(swing.blend_from(PlayerAnimation.IDLE, timing), 0.1, 0.0001, "into the swing")
	view.attack_type = PlayerState.ATTACK_NONE
	var standing := _pick(null, -1.0)
	assert_almost(standing.blend_from(PlayerAnimation.GATHER_CHOP, timing, false), 0.1, 0.0001,
			"out of the swing")
	assert_almost(standing.blend_from(PlayerAnimation.GATHER_CHOP, timing, true), 0.3, 0.0001,
			"out of a chop")
	view.gather_anim = 1
	var chop := PlayerAnimation.pick(view, null, -1.0, -1.0, Vector2.ZERO, 0.0, -1.0,
			0.0, 0.0, 0.0, timing, false, 0.5)
	assert_true(chop.gathering, "a real chop")
	assert_almost(chop.blend_from(PlayerAnimation.IDLE, timing), 0.3, 0.0001, "into a chop")
