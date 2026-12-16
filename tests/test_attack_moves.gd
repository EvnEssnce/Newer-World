extends TestCase
## Playtest feedback moves (2026-12-13), drawing only: Lunge's stepping
## clip, Riposte's parry over its window, Diving Strike's head-first dive,
## Tripwire's kneel (two clips) and the light's cross-body swing. Fixed
## timings, apart from the last tests, which check data/animations.cfg.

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


## Lunge's shape (2026-12-16): windup 24 ticks (its first half the
## anticipation, the dash 12..27 from its second half into the hit window),
## hit 24..33, recovery to 57.
func _lunge() -> AbilityParams:
	var a := AbilityParams.new()
	a.id = "lunge"
	a.shape = AttackParams.SHAPE_BOX
	a.windup_ticks = 24
	a.active_ticks = 9
	a.recovery_ticks = 24
	a.dash_speed = 18.0
	a.dash_start_tick = 12
	a.dash_end_tick = 27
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
	var m := PlayerAnimation.Move.create(PlayerAnimation.DIVE_STRIKE, 0.3, Vector2(0.8, 1.3), 2.2)
	m.dive = true
	return m


func _pick(attack: AttackParams, tick: float, speed := 0.0, before := false) -> PlayerAnimation:
	return PlayerAnimation.pick(view, attack, tick, -1.0, Vector2(0.0, speed), 0.0, -1.0,
			0.0, 0.0, 0.0, timing, before)


func test_lunge_steps_in_with_its_whole_body() -> void:
	timing.moves["lunge"] = PlayerAnimation.Move.create(PlayerAnimation.LUNGE, 0.25,
			Vector2(1.0, 1.3), 2.0)
	timing.ability_moves["lunge"] = "lunge"
	var lunge := _lunge()
	var dashing := _pick(lunge, 18.0, 18.0)
	assert_eq(dashing.clip, PlayerAnimation.LUNGE, "its own feet step in, even dashing")
	assert_eq(dashing.upper, "", "no running legs under it")
	assert_almost(dashing.time, 0.25 + 0.75 * 18.0 / 24.0, 0.001, "seeked as usual")
	assert_true(_pick(lunge, float(lunge.dash_start_tick)).time >= 0.55,
			"the spear is drawn back (0.25..0.55 s of the clip) before the dash starts")
	assert_almost(_pick(lunge, 24.0).time, 1.0, 0.001, "full reach as the hit window opens")
	assert_almost(_pick(lunge, 57.0).time, 2.0, 0.001, "back in its stance")
	assert_true(PlayerAnimation.LUNGE in PlayerAnimation.TWO_HANDED, "the spear in both hands")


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


## Tripwire: a 0.3 s windup up to the zone going out (18 ticks), then a 0.3 s
## recovery (18 more) in another clip.
func _tripwire() -> AbilityParams:
	var a := AbilityParams.new()
	a.id = "tripwire"
	a.shape = AttackParams.SHAPE_NONE
	a.windup_ticks = 18
	a.active_ticks = 3
	a.recovery_ticks = 18
	a.zone = "tripwire"
	a.zone_tick = 18
	return a


func test_a_recovery_clip_follows_the_strike() -> void:
	var m := PlayerAnimation.Move.create(PlayerAnimation.KNEEL_DOWN, 0.8, Vector2(1.9, 1.9), -1.0)
	m.recovery_clip = PlayerAnimation.KNEEL_UP
	m.recovery = Vector2(0.3, 1.5)
	timing.moves["kneel"] = m
	timing.ability_moves["tripwire"] = "kneel"
	var a := _tripwire()
	assert_eq(PlayerAnimation.strike_ticks(a), Vector2(18.0, 18.0), "the zone's tick")
	var down := _pick(a, 9.0)
	assert_eq(down.clip, PlayerAnimation.KNEEL_DOWN, "kneeling down in the windup")
	assert_almost(down.time, 1.35, 0.001, "halfway down")
	assert_eq(PlayerAnimation.move_clip(a, 17.0, m), PlayerAnimation.KNEEL_DOWN)
	var up := _pick(a, 18.0)
	assert_eq(up.clip, PlayerAnimation.KNEEL_UP, "the wire set: getting up")
	assert_almost(up.time, 0.3, 0.001, "from its kneel")
	assert_almost(_pick(a, 28.5).time, 0.9, 0.001, "rising (the recovery: ticks 18..39)")
	assert_almost(_pick(a, 39.0).time, 1.5, 0.001, "standing as the recovery ends")
	var plain := PlayerAnimation.Move.create(PlayerAnimation.HEAVY, 0.0, Vector2(1.0, 1.2), 2.0)
	assert_eq(PlayerAnimation.move_clip(a, 30.0, plain), PlayerAnimation.HEAVY, "no recovery clip")
	timing.whole_body.append(PlayerAnimation.KNEEL_DOWN)
	timing.whole_body.append(PlayerAnimation.KNEEL_UP)
	assert_eq(_pick(a, 9.0, 1.0, true).clip, PlayerAnimation.KNEEL_DOWN, "whole body while moving")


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
	assert_eq(diving.clip, PlayerAnimation.DIVE_STRIKE, "the whole body, moving fast")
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
	var lunge := t.moves[t.ability_moves["lunge"]]
	assert_eq(lunge.clip, PlayerAnimation.LUNGE, "Lunge steps in with its own clip")
	assert_true(lunge.start < lunge.hit.x and lunge.hit.x < lunge.hit.y and lunge.hit.y < lunge.end)
	assert_eq(t.moves[t.ability_moves["riposte"]].clip, PlayerAnimation.THRUST_SLASH,
			"the old Rising Cut clip is the parry")
	var cut := t.moves[t.ability_moves["rising_cut"]]
	assert_eq(cut.clip, PlayerAnimation.RISING_CUT, "Rising Cut's backhanded upward slash")
	assert_true(cut.clip in t.whole_body, "its turn never twists over walking legs")
	var dive := t.moves[t.ability_moves["diving_strike"]]
	assert_true(dive.dive, "Diving Strike dives")
	assert_eq(dive.clip, PlayerAnimation.DIVE_STRIKE)
	assert_true(PlayerAnimation.DIVE_STRIKE in PlayerAnimation.HIPS_CAPPED, "the leap lifts it")
	var kneel := t.moves[t.ability_moves["tripwire"]]
	assert_eq(kneel.clip, PlayerAnimation.KNEEL_DOWN, "Tripwire kneels")
	assert_eq(kneel.recovery_clip, PlayerAnimation.KNEEL_UP, "and gets up")
	assert_true(kneel.start < kneel.hit.x and kneel.recovery.x < kneel.recovery.y)
	assert_true(kneel.clip in t.whole_body and kneel.recovery_clip in t.whole_body)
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
