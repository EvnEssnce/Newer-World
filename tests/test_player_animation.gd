extends TestCase
## PlayerAnimation: which clip the player's model plays, and where in it, from
## the drawn state (client drawing only).

var timing: PlayerAnimation.Timing
var view: PlayerState
var swing: AttackParams


func before_each() -> void:
	timing = PlayerAnimation.Timing.new()
	timing.idle_below = 0.3
	timing.run_from = 2.0
	timing.walk_clip_speed = 1.5
	timing.run_clip_speed = 4.0
	timing.min_play_speed = 0.5
	timing.max_play_speed = 2.0
	timing.moves[PlayerAnimation.LIGHT_MOVE] = PlayerAnimation.Move.create(PlayerAnimation.LIGHT,
			0.0, Vector2(0.4, 0.6), -1.0)
	timing.moves[PlayerAnimation.HEAVY_MOVE] = PlayerAnimation.Move.create(PlayerAnimation.HEAVY,
			0.0, Vector2(1.0, 1.2), -1.0)
	timing.jump_speed = 5.0
	timing.air_delay = 0.15
	timing.jump_spans[PlayerAnimation.JUMP] = Vector2(0.2, 0.8)
	timing.jump_spans[PlayerAnimation.JUMP_RUNNING] = Vector2(0.1, 0.7)
	timing.roll_span = Vector2(0.5, 2.0)
	timing.stagger_speed = 1.0
	timing.pure_within = 10.0
	timing.attack_move_from = 0.8
	timing.attack_move_below = 0.5
	for clip in [PlayerAnimation.WALK_BACK, PlayerAnimation.WALK_LEFT, PlayerAnimation.WALK_RIGHT]:
		timing.guard_speeds[clip] = 1.0
	for clip in [PlayerAnimation.RUN_BACK, PlayerAnimation.RUN_LEFT, PlayerAnimation.RUN_RIGHT]:
		timing.guard_speeds[clip] = 3.0
	for clip in PlayerAnimation.CLIPS:
		timing.lengths[clip] = 1.0
	timing.lengths[PlayerAnimation.HEAVY] = 2.0
	timing.lengths[PlayerAnimation.DEATH] = 2.0
	view = PlayerState.new()
	# windup 10 ticks, hit window ticks 10..14, recovery 14..30.
	swing = AttackParams.new()
	swing.windup_ticks = 10
	swing.active_ticks = 4
	swing.recovery_ticks = 16


## Moving at `speed` straight ahead.
func _pick(attack: AttackParams = null, tick := -1.0, dodge := -1.0, speed := 0.0,
		dead_time := 0.0, stagger_time := 0.0, rise := 0.0) -> PlayerAnimation:
	return PlayerAnimation.pick(view, attack, tick, dodge, Vector2(0.0, speed), 0.0, -1.0,
			dead_time, stagger_time, rise, timing)


## Moving at `velocity` (x right, y ahead of the facing), nothing else going on.
func _moving(velocity: Vector2) -> PlayerAnimation:
	return PlayerAnimation.pick(view, null, -1.0, -1.0, velocity, 0.0, -1.0, 0.0, 0.0, 0.0, timing)


## In the air for `air_time` s, rising at `vertical_speed`, moving ahead at `speed`.
func _air(vertical_speed: float, air_time := 0.5, speed := 0.0, attack: AttackParams = null,
		tick := -1.0, dodge := -1.0) -> PlayerAnimation:
	return PlayerAnimation.pick(view, attack, tick, dodge, Vector2(0.0, speed), vertical_speed,
			air_time, 0.0, 0.0, 0.0, timing)


## An ability with `swing`'s timeline (windup 10, hit 10..14, recovery to 30).
func _ability(id: String) -> AbilityParams:
	var ability := AbilityParams.new()
	ability.id = id
	ability.windup_ticks = 10
	ability.active_ticks = 4
	ability.recovery_ticks = 16
	return ability


func test_standing_still_idles() -> void:
	var a := _pick(null, -1.0, -1.0, 0.1)
	assert_eq(a.clip, PlayerAnimation.IDLE)
	assert_false(a.seek)
	assert_almost(a.speed, 1.0)


func test_walk_and_run_play_at_the_ground_speed() -> void:
	var walk := _pick(null, -1.0, -1.0, 1.2)
	assert_eq(walk.clip, PlayerAnimation.WALK)
	assert_almost(walk.speed, 0.8, 0.001, "1.2 m/s on a 1.5 m/s clip")
	var run := _pick(null, -1.0, -1.0, 6.0)
	assert_eq(run.clip, PlayerAnimation.RUN)
	assert_almost(run.speed, 1.5, 0.001, "6 m/s on a 4 m/s clip")


func test_play_speed_is_clamped() -> void:
	assert_almost(_pick(null, -1.0, -1.0, 0.4).speed, 0.5, 0.001, "slowest walk")
	assert_almost(_pick(null, -1.0, -1.0, 20.0).speed, 2.0, 0.001, "a teleport's jump")


func test_block_standing_is_the_whole_body() -> void:
	view.blocking = true
	var a := _pick(null, -1.0, -1.0, 0.0)
	assert_eq(a.clip, PlayerAnimation.BLOCK)
	assert_eq(a.upper, "", "no overlay standing still")


func test_block_while_moving_walks_under_the_guard() -> void:
	view.blocking = true
	var walking := _pick(null, -1.0, -1.0, 1.0)
	assert_eq(walking.clip, PlayerAnimation.WALK, "the legs walk")
	assert_eq(walking.upper, PlayerAnimation.BLOCK, "the arms guard")
	var running := _pick(null, -1.0, -1.0, 6.0)
	assert_eq(running.clip, PlayerAnimation.RUN)
	assert_eq(running.upper, PlayerAnimation.BLOCK)


func test_no_overlay_without_block() -> void:
	assert_eq(_pick(null, -1.0, -1.0, 6.0).upper, "")
	view.blocking = true
	assert_true(_pick(swing, 3.0, -1.0, 6.0).upper != PlayerAnimation.BLOCK, "attacking drops it")
	assert_eq(_pick(null, -1.0, 0.5, 6.0).upper, "", "rolling drops it")


func test_roll_follows_the_dodge_progress() -> void:
	var a := _pick(null, -1.0, 0.5, 6.0)
	assert_eq(a.clip, PlayerAnimation.ROLL)
	assert_true(a.seek)
	assert_almost(a.time, 1.25, 0.001, "halfway through the 0.5..2.0 s span")
	assert_almost(_pick(null, -1.0, 0.0).time, 0.5)
	assert_almost(_pick(null, -1.0, 1.0).time, 2.0)


func test_light_attack_lines_its_hit_window_up_with_the_clip() -> void:
	view.attack_type = PlayerState.ATTACK_LIGHT
	var a := _pick(swing, 0.0)
	assert_eq(a.clip, PlayerAnimation.LIGHT)
	assert_true(a.seek)
	assert_almost(a.time, 0.0, 0.001, "the attack's first tick")
	assert_almost(_pick(swing, 5.0).time, 0.2, 0.001, "halfway through the windup")
	assert_almost(_pick(swing, 10.0).time, 0.4, 0.001, "hit window opens = the swing connects")
	assert_almost(_pick(swing, 12.0).time, 0.5, 0.001, "mid hit window")
	assert_almost(_pick(swing, 14.0).time, 0.6, 0.001, "recovery starts = the swing is through")
	assert_almost(_pick(swing, 22.0).time, 0.8, 0.001, "halfway through recovery")
	assert_almost(_pick(swing, 30.0).time, 1.0, 0.001, "the clip's end")


func test_a_light_combo_step_plays_its_own_move() -> void:
	timing.moves["light_2"] = PlayerAnimation.Move.create(PlayerAnimation.CROSS_SLASH,
			0.5, Vector2(0.7, 0.9), 1.5)
	view.attack_type = PlayerState.ATTACK_LIGHT
	view.light_step = 1
	assert_eq(PlayerAnimation.move_of(view, swing, timing), "light_2")
	var a := _pick(swing, 10.0)
	assert_eq(a.clip, PlayerAnimation.CROSS_SLASH)
	assert_almost(a.time, 0.7, 0.001, "its hit window opens as step 2 connects")
	view.light_step = 2
	assert_eq(PlayerAnimation.move_of(view, swing, timing), PlayerAnimation.LIGHT_MOVE,
			"a step without its own move plays the light")
	view.light_step = 0
	assert_eq(_pick(swing, 10.0).clip, PlayerAnimation.LIGHT)


## Step 2 of a light combo with upper_only (and its own hips_follow).
func _upper_only_step_2() -> void:
	var step := PlayerAnimation.Move.create(PlayerAnimation.CROSS_SLASH, 0.5, Vector2(0.7, 0.9), 1.5)
	step.upper_only = true
	step.hips_follow = 0.0
	timing.moves["light_2"] = step
	timing.hips_follow = 0.4
	view.attack_type = PlayerState.ATTACK_LIGHT
	view.light_step = 1


func test_an_upper_only_step_swings_over_idle_legs_standing_still() -> void:
	_upper_only_step_2()
	var a := _attacking(Vector2.ZERO, 10.0)
	assert_eq(a.clip, PlayerAnimation.IDLE, "the legs stand in the idle")
	assert_false(a.seek, "the idle runs on")
	assert_eq(a.upper, PlayerAnimation.CROSS_SLASH, "the arms swing the step")
	assert_true(a.upper_seek, "anchored, seeked like a swing")
	assert_almost(a.upper_time, 0.7, 0.001, "its hit window opens as it connects")
	assert_eq(a.upper_span, Vector2(0.5, 1.5))
	assert_almost(a.upper_follow, 0.0, 0.0001, "the move's own hips_follow")
	assert_false(a.attack_on_move, "standing: no on-the-move hysteresis")


func test_an_upper_only_step_while_blocking_stands_in_the_guard() -> void:
	_upper_only_step_2()
	view.blocking = true
	var a := _attacking(Vector2.ZERO, 10.0)
	assert_eq(a.clip, PlayerAnimation.BLOCK)
	assert_eq(a.upper, PlayerAnimation.CROSS_SLASH)


func test_an_upper_only_step_on_the_move_walks_with_its_own_hips_follow() -> void:
	_upper_only_step_2()
	var a := _attacking(Vector2(0.0, 1.2), 10.0)
	assert_eq(a.clip, PlayerAnimation.WALK)
	assert_eq(a.upper, PlayerAnimation.CROSS_SLASH)
	assert_true(a.attack_on_move)
	assert_almost(a.upper_follow, 0.0, 0.0001)


func test_moves_without_upper_only_are_unchanged() -> void:
	_upper_only_step_2()
	view.light_step = 0
	var a := _attacking(Vector2.ZERO, 12.0)
	assert_eq(a.clip, PlayerAnimation.LIGHT, "step 1 standing: the whole body")
	assert_true(a.seek)
	assert_eq(a.upper, "")
	var moving := _attacking(Vector2(0.0, 1.2), 12.0)
	assert_eq(moving.upper, PlayerAnimation.LIGHT)
	assert_almost(moving.upper_follow, 0.4, 0.0001, "the global hips_follow")


func test_upper_only_never_applies_to_a_dash_or_a_whole_body_clip() -> void:
	var move := PlayerAnimation.Move.create(PlayerAnimation.HEAVY, 0.0, Vector2(1.0, 1.2), -1.0)
	move.upper_only = true
	assert_true(PlayerAnimation.upper_only(swing, move, timing))
	var dash := _ability("dash")
	dash.dash_speed = 8.0
	assert_false(PlayerAnimation.upper_only(dash, move, timing), "a dash moves its user")
	timing.whole_body.append(PlayerAnimation.HEAVY)
	assert_false(PlayerAnimation.upper_only(swing, move, timing), "a whole_body clip")


func test_a_retuned_windup_keeps_the_swing_on_the_hit_window() -> void:
	view.attack_type = PlayerState.ATTACK_LIGHT
	swing.windup_ticks = 20
	assert_almost(_pick(swing, 20.0).time, 0.4, 0.001)
	assert_almost(_pick(swing, 10.0).time, 0.2, 0.001)


func test_heavy_and_abilities_use_the_heavy_clip() -> void:
	for type in [PlayerState.ATTACK_HEAVY, PlayerState.ATTACK_ABILITY, PlayerState.ATTACK_WING]:
		view.attack_type = type
		var a := _pick(swing, 10.0)
		assert_eq(a.clip, PlayerAnimation.HEAVY, "attack type %d" % type)
		assert_almost(a.time, 1.0, 0.001, "the heavy clip's hit start")


func test_several_hit_windows_span_the_strike() -> void:
	view.attack_type = PlayerState.ATTACK_HEAVY
	swing.windows = 3
	swing.window_interval_ticks = 6  # windows at 10, 16, 22; recovery from 26
	assert_eq(PlayerAnimation.strike_ticks(swing), Vector2(10, 26))
	assert_almost(_pick(swing, 18.0).time, 1.1, 0.001, "halfway through the strike")


func test_a_throw_strikes_on_its_release_tick() -> void:
	swing.shape = AttackParams.SHAPE_NONE
	swing.projectile = "javelin"
	swing.projectile_tick = 8
	assert_eq(PlayerAnimation.strike_ticks(swing), Vector2(8, 8))
	view.attack_type = PlayerState.ATTACK_ABILITY
	assert_almost(_pick(swing, 8.0).time, 1.2, 0.001, "released = the swing is through")
	assert_almost(_pick(swing, 4.0).time, 0.5, 0.001)


func test_a_zone_strikes_on_its_placement_tick() -> void:
	swing.shape = AttackParams.SHAPE_NONE
	swing.zone = "smoke"
	swing.zone_tick = 12
	assert_eq(PlayerAnimation.strike_ticks(swing), Vector2(12, 12))


func test_no_windup_starts_at_the_hit() -> void:
	view.attack_type = PlayerState.ATTACK_LIGHT
	swing.windup_ticks = 0
	assert_almost(_pick(swing, 0.0).time, 0.4)


func test_stagger_plays_from_its_start_and_holds() -> void:
	view.stagger_ticks = 20
	var a := _pick(null, -1.0, -1.0, 0.0, 0.0, 0.25)
	assert_eq(a.clip, PlayerAnimation.STAGGER)
	assert_almost(a.time, 0.25)
	assert_almost(_pick(null, -1.0, -1.0, 0.0, 0.0, 5.0).time, 1.0, 0.001, "held at its end")


func test_stagger_beats_an_attack() -> void:
	view.stagger_ticks = 5
	view.attack_type = PlayerState.ATTACK_HEAVY
	assert_eq(_pick(swing, 3.0).clip, PlayerAnimation.STAGGER)


func test_death_falls_then_lies_and_a_rebirth_plays_it_backwards() -> void:
	view.dead = true
	var a := _pick(null, -1.0, -1.0, 0.0, 0.5)
	assert_eq(a.clip, PlayerAnimation.DEATH)
	assert_almost(a.time, 0.5)
	timing.death_speed = 2.0
	assert_almost(_pick(null, -1.0, -1.0, 0.0, 0.5).time, 1.0, 0.001, "played faster")
	assert_almost(_pick(null, -1.0, -1.0, 0.0, 9.0).time, 2.0, 0.001, "lying at the clip's end")
	assert_almost(_pick(null, -1.0, -1.0, 0.0, 9.0, 0.0, 0.25).time, 1.5, 0.001, "rising")
	assert_almost(_pick(null, -1.0, -1.0, 0.0, 9.0, 0.0, 1.0).time, 0.0, 0.001, "standing")


func test_death_beats_everything() -> void:
	view.dead = true
	view.stagger_ticks = 5
	view.blocking = true
	assert_eq(_pick(swing, 3.0, 0.5, 6.0).clip, PlayerAnimation.DEATH)


func test_every_clip_is_listed_once() -> void:
	var seen := {}
	for clip in PlayerAnimation.CLIPS:
		assert_false(seen.has(clip), clip)
		seen[clip] = true
	for clip in PlayerAnimation.LOOPED:
		assert_true(seen.has(clip), clip)


func test_every_clip_and_the_model_are_in_the_project() -> void:
	assert_true(ResourceLoader.exists(CharacterModel.MODEL_PATH), CharacterModel.MODEL_PATH)
	for clip in PlayerAnimation.CLIPS:
		var path: String = CharacterModel.CLIP_DIR + clip + ".fbx"
		assert_true(ResourceLoader.exists(path), path)


func test_blending_out_of_a_roll_is_slower() -> void:
	timing.blend = 0.1
	timing.roll_blend_out = 0.3
	var standing := _pick(null, -1.0, -1.0, 0.0)
	assert_almost(standing.blend_from(PlayerAnimation.ROLL, timing), 0.3, 0.0001, "out of a roll")
	assert_almost(standing.blend_from(PlayerAnimation.RUN, timing), 0.1, 0.0001, "anything else")
	var rolling := _pick(null, -1.0, 0.5, 6.0)
	assert_almost(rolling.blend_from(PlayerAnimation.ROLL, timing), 0.1, 0.0001, "still rolling")


func test_guarding_backward_or_sideways_moves_the_legs_that_way() -> void:
	view.blocking = true
	var cases := {
		Vector2(0.0, -1.0): PlayerAnimation.WALK_BACK,
		Vector2(-1.0, 0.0): PlayerAnimation.WALK_LEFT,
		Vector2(1.0, 0.0): PlayerAnimation.WALK_RIGHT,
		Vector2(0.0, -3.0): PlayerAnimation.RUN_BACK,
		Vector2(-3.0, 0.0): PlayerAnimation.RUN_LEFT,
		Vector2(3.0, 0.0): PlayerAnimation.RUN_RIGHT,
	}
	for velocity: Vector2 in cases:
		var a := _moving(velocity)
		assert_eq(a.clip, cases[velocity], str(velocity))
		assert_eq(a.upper, PlayerAnimation.BLOCK, "the guard stays up")
		assert_false(a.seek)


func test_guard_clips_play_at_their_own_foot_speed() -> void:
	view.blocking = true
	assert_almost(_moving(Vector2(0.0, -1.5)).speed, 1.5, 0.001, "1.5 m/s on a 1 m/s clip")
	assert_almost(_moving(Vector2(2.4, 0.0)).speed, 0.8, 0.001, "2.4 m/s on a 3 m/s clip")
	assert_almost(_moving(Vector2(-9.0, 0.0)).speed, 2.0, 0.001, "clamped")


func test_guarding_diagonals_blend_the_two_ways_half_each() -> void:
	view.blocking = true
	var cases := {
		Vector2(1.0, 1.0): [PlayerAnimation.WALK, PlayerAnimation.WALK_RIGHT],
		Vector2(-1.0, 1.0): [PlayerAnimation.WALK_LEFT, PlayerAnimation.WALK],
		Vector2(1.0, -1.0): [PlayerAnimation.WALK_RIGHT, PlayerAnimation.WALK_BACK],
		Vector2(-1.0, -1.0): [PlayerAnimation.WALK_BACK, PlayerAnimation.WALK_LEFT],
	}
	for velocity: Vector2 in cases:
		var a := _moving(velocity)
		var both := [a.clip, a.legs_blend]
		both.sort()
		var expected: Array = cases[velocity].duplicate()
		expected.sort()
		assert_eq(both, expected, str(velocity))
		assert_almost(a.legs_weight, 0.5, 0.001, "half each at 45 degrees")


func test_guard_blend_follows_the_angle() -> void:
	view.blocking = true
	# 73.3 degrees right of ahead: 63.3 of the 70 blending degrees toward the side.
	var mostly_side := _moving(Vector2(1.0, 0.3))
	assert_eq(mostly_side.clip, PlayerAnimation.WALK_RIGHT, "the nearer way leads")
	assert_eq(mostly_side.legs_blend, PlayerAnimation.WALK)
	assert_almost(mostly_side.legs_weight, (80.0 - 73.30076) / 70.0, 0.001)
	var near_ahead := _moving(Vector2(0.1, 1.0))
	assert_eq(near_ahead.clip, PlayerAnimation.WALK, "within pure_within of ahead")
	assert_eq(near_ahead.legs_weight, 0.0)
	var running := _moving(Vector2(-3.0, -3.0))
	assert_true(running.clip in [PlayerAnimation.RUN_BACK, PlayerAnimation.RUN_LEFT], "runs blend too")
	# Both ways' feet move at 3 m/s.
	assert_almost(running.speed, sqrt(18.0) / 3.0, 0.001, "4.24 m/s over 3 m/s feet")
	var diag := _moving(Vector2(0.75, 0.75))
	# Walk 1.5 m/s and strafe 1 m/s feet, half each: 1.25 m/s; moving 1.06 m/s.
	assert_almost(diag.speed, Vector2(0.75, 0.75).length() / 1.25, 0.001)


func test_guard_mix_is_continuous_round_the_circle() -> void:
	# Each way's share changes smoothly: no jump anywhere round the circle.
	var share := func(angle: float) -> Dictionary:
		var mix := PlayerAnimation.guard_mix(Vector2.from_angle(deg_to_rad(90.0 - angle)), timing)
		var d := {"": 0.0, "right": 0.0, "back": 0.0, "left": 0.0}
		d[mix[0]] += 1.0 - mix[2]
		d[mix[1]] += mix[2]
		return d
	var previous: Dictionary = share.call(0.0)
	for step in range(1, 721):
		var now: Dictionary = share.call(step * 0.5)
		for way: String in now:
			assert_true(absf(now[way] - previous[way]) < 0.02, "%s at %.1f" % [way, step * 0.5])
		previous = now


func test_in_step_keeps_the_stride() -> void:
	timing.foot_phases[PlayerAnimation.WALK] = 0.9
	timing.foot_phases[PlayerAnimation.WALK_RIGHT] = 0.2
	# Walk at 0.9 of its cycle (left foot mid-swing) -> strafe at 0.2 of its 2 s.
	assert_almost(PlayerAnimation.in_step(PlayerAnimation.WALK, 0.99, 1.1,
			PlayerAnimation.WALK_RIGHT, 2.0, timing), 0.4, 0.001)
	# A quarter cycle later on both.
	assert_almost(PlayerAnimation.in_step(PlayerAnimation.WALK, 0.99 + 0.275, 1.1,
			PlayerAnimation.WALK_RIGHT, 2.0, timing), 0.9, 0.001)
	assert_true(PlayerAnimation.is_stride(PlayerAnimation.WALK, timing))
	assert_false(PlayerAnimation.is_stride(PlayerAnimation.BLOCK, timing))


func test_spinning_clips_play_on_the_whole_body_while_moving() -> void:
	timing.whole_body.append(PlayerAnimation.HEAVY)
	view.attack_type = PlayerState.ATTACK_HEAVY
	var heavy := _pick(swing, 12.0, -1.0, 3.0)
	assert_eq(heavy.clip, PlayerAnimation.HEAVY, "the heavy spins the whole body")
	assert_eq(heavy.upper, "")
	assert_false(heavy.attack_on_move)
	view.attack_type = PlayerState.ATTACK_LIGHT
	var light := _pick(swing, 12.0, -1.0, 3.0)
	assert_eq(light.upper, PlayerAnimation.LIGHT, "the light stays on the upper body")
	assert_eq(light.upper_span, Vector2(0.0, 1.0), "its span: the whole 1 s clip")


func test_a_dashing_guard_runs_at_the_dash_speed() -> void:
	timing.ability_moves["shield_charge"] = PlayerAnimation.GUARD_MOVE
	timing.dash_max_play_speed = 4.5
	view.attack_type = PlayerState.ATTACK_ABILITY
	var charging := _pick(_ability("shield_charge"), 15.0, -1.0, 16.0)
	assert_eq(charging.clip, PlayerAnimation.RUN)
	assert_almost(charging.speed, 4.0, 0.001, "16 m/s on 4 m/s feet: 4x, past max_play_speed")
	view.attack_type = PlayerState.ATTACK_NONE
	view.blocking = true
	assert_almost(_pick(null, -1.0, -1.0, 16.0).speed, 2.0, 0.001, "a plain guard keeps the limit")


func test_swing_turn_counts_the_swing_less_whole_turns() -> void:
	# A curve every 1/60 s: the hips turn steadily -420 degrees over 1 s.
	var curve := PackedFloat32Array()
	for i in 61:
		curve.append(-420.0 * i / 60.0)
	var span := Vector2(0.0, 1.0)
	assert_almost(CharacterModel.swing_turn(curve, span, 0.0), 0.0, 0.01, "nothing at the start")
	# The whole turn (-360) spread evenly: at the end only -60 is left.
	assert_almost(CharacterModel.swing_turn(curve, span, 1.0), -60.0, 0.01)
	assert_almost(CharacterModel.swing_turn(curve, span, 0.5), -30.0, 0.01)
	# A swing that comes back (out 90 and back) has no whole turn.
	var back := PackedFloat32Array()
	for i in 61:
		back.append(90.0 * sin(PI * i / 60.0))
	assert_almost(CharacterModel.swing_turn(back, span, 0.5), 90.0, 0.01)
	assert_almost(CharacterModel.swing_turn(back, Vector2(0.25, 1.0), 0.25), 0.0, 0.01,
			"measured from the move's start")


func test_without_a_guard_the_legs_always_walk_forward() -> void:
	# The body turns toward where it moves; while it turns it shouldn't strafe.
	assert_eq(_moving(Vector2(1.0, 0.0)).clip, PlayerAnimation.WALK)
	assert_eq(_moving(Vector2(0.0, -3.0)).clip, PlayerAnimation.RUN)
	assert_eq(_moving(Vector2(1.0, 1.0)).legs_blend, "", "no diagonal blend")


func test_standing_guard_ignores_the_direction() -> void:
	view.blocking = true
	assert_eq(_moving(Vector2(-0.1, -0.1)).clip, PlayerAnimation.BLOCK)


func test_facing_velocity_turns_world_velocity_into_the_facing() -> void:
	# yaw 0 faces -Z, its right is +X.
	assert_almost(PlayerAnimation.facing_velocity(Vector2(0.0, -2.0), 0.0).y, 2.0, 0.0001, "ahead")
	assert_almost(PlayerAnimation.facing_velocity(Vector2(2.0, 0.0), 0.0).x, 2.0, 0.0001, "right")
	# Facing -X (yaw 90 degrees): moving -X is ahead, -Z is to its right.
	var ahead := PlayerAnimation.facing_velocity(Vector2(-1.0, 0.0), PI / 2.0)
	assert_almost(ahead.y, 1.0, 0.0001)
	assert_almost(ahead.x, 0.0, 0.0001)
	var right := PlayerAnimation.facing_velocity(Vector2(0.0, -1.0), PI / 2.0)
	assert_almost(right.x, 1.0, 0.0001)
	assert_almost(right.y, 0.0, 0.0001)


## Attacking on `velocity` (x right, y ahead of the facing); `air_time` s off
## the ground (-1 on it), not rising or falling.
func _attacking(velocity: Vector2, tick: float, before := false, air_time := -1.0,
		attack: AttackParams = swing) -> PlayerAnimation:
	return PlayerAnimation.pick(view, attack, tick, -1.0, velocity, 0.0, air_time, 0.0, 0.0, 0.0,
			timing, before)


func test_attacking_standing_still_swings_the_whole_body() -> void:
	view.attack_type = PlayerState.ATTACK_LIGHT
	var a := _attacking(Vector2(0.0, 0.3), 12.0)
	assert_eq(a.clip, PlayerAnimation.LIGHT)
	assert_true(a.seek)
	assert_almost(a.time, 0.5, 0.001)
	assert_eq(a.upper, "", "no overlay")
	assert_false(a.attack_on_move)


func test_attacking_on_the_move_swings_over_walking_legs() -> void:
	view.attack_type = PlayerState.ATTACK_LIGHT
	var a := _attacking(Vector2(0.0, 1.2), 12.0)
	assert_eq(a.clip, PlayerAnimation.WALK, "the legs walk")
	assert_false(a.seek, "the legs' clip runs on")
	assert_almost(a.speed, 0.8, 0.001, "at the ground speed")
	assert_eq(a.upper, PlayerAnimation.LIGHT, "the arms swing")
	assert_true(a.upper_seek)
	assert_almost(a.upper_time, 0.5, 0.001, "seeked like the whole-body swing: mid hit window")
	assert_true(a.attack_on_move)
	assert_eq(_attacking(Vector2(0.0, 3.0), 12.0).clip, PlayerAnimation.RUN, "or run")


func test_a_moving_heavy_keeps_the_seeking_rule() -> void:
	view.attack_type = PlayerState.ATTACK_HEAVY
	assert_almost(_attacking(Vector2(0.0, 1.0), 5.0).upper_time, 0.5, 0.001, "mid windup")
	assert_almost(_attacking(Vector2(0.0, 1.0), 10.0).upper_time, 1.0, 0.001, "hit start")
	assert_almost(_attacking(Vector2(0.0, 1.0), 14.0).upper_time, 1.2, 0.001, "hit end")
	assert_almost(_attacking(Vector2(0.0, 1.0), 30.0).upper_time, 2.0, 0.001, "the end")
	assert_eq(_attacking(Vector2(0.0, 1.0), 5.0).upper, PlayerAnimation.HEAVY)


func test_a_moving_ability_plays_its_own_move_on_the_upper_body() -> void:
	timing.moves["thrust"] = PlayerAnimation.Move.create(PlayerAnimation.THRUST, 0.2,
			Vector2(0.8, 1.0), 1.5)
	timing.ability_moves["javelin_cast"] = "thrust"
	view.attack_type = PlayerState.ATTACK_ABILITY
	var a := _attacking(Vector2(0.0, 1.2), 10.0, false, -1.0, _ability("javelin_cast"))
	assert_eq(a.clip, PlayerAnimation.WALK)
	assert_eq(a.upper, PlayerAnimation.THRUST)
	assert_almost(a.upper_time, 0.8, 0.001, "the move's strike")


func test_moving_attacks_step_the_legs_the_way_they_go() -> void:
	# The body faces the aim while attacking, like a guard.
	view.attack_type = PlayerState.ATTACK_LIGHT
	assert_eq(_attacking(Vector2(0.0, -1.0), 3.0).clip, PlayerAnimation.WALK_BACK)
	assert_eq(_attacking(Vector2(-1.0, 0.0), 3.0).clip, PlayerAnimation.WALK_LEFT)
	assert_eq(_attacking(Vector2(3.0, 0.0), 3.0).clip, PlayerAnimation.RUN_RIGHT)
	assert_almost(_attacking(Vector2(0.0, -1.5), 3.0).speed, 1.5, 0.001, "its own foot speed")


func test_the_switch_back_to_the_whole_body_has_hysteresis() -> void:
	view.attack_type = PlayerState.ATTACK_LIGHT
	var speed := Vector2(0.0, 0.6)  # between move_below and move_from
	assert_eq(_attacking(speed, 3.0).clip, PlayerAnimation.LIGHT, "not yet on the legs")
	assert_eq(_attacking(speed, 3.0, true).clip, PlayerAnimation.WALK, "stays on the legs")
	assert_eq(_attacking(Vector2(0.0, 0.4), 3.0, true).clip, PlayerAnimation.LIGHT,
			"back to the whole body below move_below")
	assert_eq(_attacking(Vector2(0.0, 0.8), 3.0).clip, PlayerAnimation.WALK, "from move_from")


func test_abilities_that_move_their_user_swing_the_whole_body() -> void:
	view.attack_type = PlayerState.ATTACK_ABILITY
	var dash := _ability("dash")
	dash.dash_speed = 8.0
	var a := _attacking(Vector2(0.0, 8.0), 12.0, true, -1.0, dash)
	assert_eq(a.clip, PlayerAnimation.HEAVY)
	assert_eq(a.upper, "")
	assert_false(a.attack_on_move)
	dash.dash_speed = 0.0
	dash.teleport_distance = 6.0
	assert_eq(_attacking(Vector2(0.0, 2.0), 12.0, false, -1.0, dash).clip, PlayerAnimation.HEAVY,
			"a teleport")
	dash.teleport_distance = 0.0
	assert_eq(_attacking(Vector2(0.0, 2.0), 12.0, false, -1.0, dash).upper, PlayerAnimation.HEAVY,
			"an ability that stays put moves like any swing")


func test_airborne_guard_and_swing_go_over_the_jump() -> void:
	view.blocking = true
	var guard := _jumping(Vector2.ZERO, 0.3)
	assert_eq(guard.clip, PlayerAnimation.JUMP)
	assert_eq(guard.upper, PlayerAnimation.BLOCK)
	view.blocking = false
	view.attack_type = PlayerState.ATTACK_HEAVY
	var swing_pick := _attacking(Vector2.ZERO, 10.0, false, 0.3)
	assert_eq(swing_pick.clip, PlayerAnimation.JUMP, "even without moving")
	assert_eq(swing_pick.upper, PlayerAnimation.HEAVY)
	assert_almost(swing_pick.upper_time, 1.0, 0.001)
	assert_eq(_attacking(Vector2(0.0, 6.0), 10.0, false, 0.3).clip, PlayerAnimation.JUMP_RUNNING,
			"running: the running jump")


func test_a_roll_or_stagger_in_the_air_beats_the_jump() -> void:
	assert_eq(PlayerAnimation.pick(view, null, -1.0, 0.5, Vector2.ZERO, 0.0, 1.0, 0.0, 0.0, 0.0,
			timing).clip, PlayerAnimation.ROLL)
	view.stagger_ticks = 5
	assert_eq(_jumping(Vector2.ZERO, 1.0).clip, PlayerAnimation.STAGGER)


func test_landing_blends_out_of_a_jump() -> void:
	timing.blend = 0.1
	timing.land_blend = 0.25
	for clip in [PlayerAnimation.JUMP, PlayerAnimation.JUMP_RUNNING]:
		assert_almost(_jumping(Vector2.ZERO, -1.0).blend_from(clip, timing), 0.25, 0.0001, clip)
		assert_almost(_jumping(Vector2.ZERO, 1.0).blend_from(clip, timing), 0.1, 0.0001,
				"still in the air")


## Moving at `velocity` with nothing else going on, `air_time` s off the ground
## (-1 on it), not rising or falling.
func _jumping(velocity: Vector2, air_time: float) -> PlayerAnimation:
	return PlayerAnimation.pick(view, null, -1.0, -1.0, velocity, 0.0, air_time, 0.0, 0.0, 0.0,
			timing)


func test_a_listed_ability_plays_its_own_move() -> void:
	timing.moves["thrust"] = PlayerAnimation.Move.create(PlayerAnimation.THRUST, 0.2,
			Vector2(0.8, 1.0), 1.5)
	timing.ability_moves["lunge"] = "thrust"
	timing.lengths[PlayerAnimation.THRUST] = 2.0
	view.attack_type = PlayerState.ATTACK_ABILITY
	var lunge := _ability("lunge")
	var a := _pick(lunge, 0.0)
	assert_eq(a.clip, PlayerAnimation.THRUST)
	assert_true(a.seek)
	assert_almost(a.time, 0.2, 0.001, "the move's start")
	assert_almost(_pick(lunge, 5.0).time, 0.5, 0.001, "halfway through the windup")
	assert_almost(_pick(lunge, 10.0).time, 0.8, 0.001, "the strike connects")
	assert_almost(_pick(lunge, 12.0).time, 0.9, 0.001, "mid strike")
	assert_almost(_pick(lunge, 22.0).time, 1.25, 0.001, "halfway through recovery")
	assert_almost(_pick(lunge, 30.0).time, 1.5, 0.001, "the move's end, not the clip's")


func test_wing_abilities_use_the_same_list() -> void:
	timing.moves["leap"] = PlayerAnimation.Move.create(PlayerAnimation.LEAP, 0.0,
			Vector2(0.5, 0.6), -1.0)
	timing.ability_moves["diving_strike"] = "leap"
	view.attack_type = PlayerState.ATTACK_WING
	assert_eq(_pick(_ability("diving_strike"), 3.0).clip, PlayerAnimation.LEAP)


func test_an_unlisted_ability_plays_the_heavy_swing() -> void:
	timing.ability_moves["lunge"] = "thrust"
	view.attack_type = PlayerState.ATTACK_ABILITY
	var a := _pick(_ability("whirlwind_edge"), 10.0)
	assert_eq(a.clip, PlayerAnimation.HEAVY)
	assert_almost(a.time, 1.0, 0.001)


func test_a_guard_ability_shows_the_guard() -> void:
	timing.ability_moves["riposte"] = PlayerAnimation.GUARD_MOVE
	view.attack_type = PlayerState.ATTACK_ABILITY
	var riposte := _ability("riposte")
	assert_eq(_pick(riposte, 3.0).clip, PlayerAnimation.BLOCK, "standing: the block")
	var charging := _pick(riposte, 3.0, -1.0, 6.0)
	assert_eq(charging.clip, PlayerAnimation.RUN, "dashing (Shield Charge): running legs")
	assert_eq(charging.upper, PlayerAnimation.BLOCK, "with the guard up")


func test_a_none_move_plays_the_jump_or_the_ground() -> void:
	timing.ability_moves["hop"] = PlayerAnimation.NO_MOVE
	view.attack_type = PlayerState.ATTACK_ABILITY
	var vault := _ability("hop")
	assert_eq(_pick(vault, 3.0).clip, PlayerAnimation.IDLE, "on the ground: no swing")
	var flying := _air(5.0, 0.0, 4.0, vault, 12.0)
	assert_eq(flying.clip, PlayerAnimation.JUMP_RUNNING, "launched: the jump")
	assert_eq(flying.upper, "", "nothing on the upper body")


func test_a_jump_follows_the_vertical_speed() -> void:
	var a := _air(5.0, 0.0)
	assert_eq(a.clip, PlayerAnimation.JUMP, "a jump shows at once")
	assert_true(a.seek)
	assert_almost(a.time, 0.2, 0.001, "take-off")
	assert_almost(_air(0.0).time, 0.5, 0.001, "the top")
	assert_almost(_air(-5.0).time, 0.8, 0.001, "coming down as fast")
	assert_almost(_air(-20.0).time, 0.8, 0.001, "a long fall holds the landing pose")
	assert_almost(PlayerAnimation.jump_time(2.5, Vector2(0.0, 1.0), 5.0), 0.25, 0.001)


func test_a_running_jump_uses_its_own_clip() -> void:
	var a := _air(0.0, 0.5, 6.0)
	assert_eq(a.clip, PlayerAnimation.JUMP_RUNNING)
	assert_almost(a.time, 0.4, 0.001)
	assert_eq(_air(0.0, 0.5, 1.0).clip, PlayerAnimation.JUMP, "walking: the standing jump")


func test_a_short_fall_keeps_the_legs_walking() -> void:
	assert_eq(_air(-1.0, 0.05).clip, PlayerAnimation.IDLE, "off a step")
	assert_eq(_air(-1.0, 0.05, 6.0).clip, PlayerAnimation.RUN)
	assert_eq(_air(-1.0, 0.2).clip, PlayerAnimation.JUMP, "a real fall")
	assert_eq(_pick(null).clip, PlayerAnimation.IDLE, "on the floor")


func test_attacks_and_guards_go_over_a_jump_and_rolls_beat_it() -> void:
	view.attack_type = PlayerState.ATTACK_LIGHT
	var attacking := _air(0.0, 0.5, 0.0, swing, 3.0)
	assert_eq(attacking.clip, PlayerAnimation.JUMP, "the legs jump")
	assert_eq(attacking.upper, PlayerAnimation.LIGHT, "the arms swing")
	view.attack_type = PlayerState.ATTACK_NONE
	assert_eq(_air(0.0, 0.5, 0.0, null, -1.0, 0.5).clip, PlayerAnimation.ROLL)
	view.blocking = true
	var guarding := _air(0.0)
	assert_eq(guarding.clip, PlayerAnimation.JUMP, "the legs jump")
	assert_eq(guarding.upper, PlayerAnimation.BLOCK, "the guard stays up")


func test_a_weapon_with_its_own_guard_holds_it_still() -> void:
	timing.weapon_blocks["spear"] = PlayerAnimation.BLOCK_SPEAR
	timing.block_holds[PlayerAnimation.BLOCK_SPEAR] = 0.45
	view.weapons = PackedStringArray(["spear", "broadsword"])
	view.equipped = 0
	view.blocking = true
	var a := _pick(null)
	assert_eq(a.clip, PlayerAnimation.BLOCK_SPEAR)
	assert_true(a.seek)
	assert_almost(a.time, 0.45, 0.001)
	var backing := _moving(Vector2(0.0, -1.0))
	assert_eq(backing.clip, PlayerAnimation.WALK_BACK)
	assert_eq(backing.upper, PlayerAnimation.BLOCK_SPEAR)
	assert_almost(backing.upper_time, 0.45, 0.001, "held, not looped")
	view.equipped = 1
	var shield := _pick(null)
	assert_eq(shield.clip, PlayerAnimation.BLOCK, "the broadsword: the shield block")
	assert_false(shield.seek)
	assert_almost(_moving(Vector2(0.0, -1.0)).upper_time, -1.0, 0.001, "looped")


func test_the_real_moves_are_consistent() -> void:
	var t := PlayerAnimation.tuned()
	for ability_id in t.ability_moves:
		var move_id := t.ability_moves[ability_id]
		assert_true(move_id in [PlayerAnimation.GUARD_MOVE, PlayerAnimation.NO_MOVE] or t.moves.has(move_id),
				"%s -> %s" % [ability_id, move_id])
	for move_id in t.moves:
		var move := t.moves[move_id]
		assert_true(move.clip in PlayerAnimation.CLIPS, move_id)
		assert_true(move.start <= move.hit.x and move.hit.x <= move.hit.y, move_id)
		assert_true(move.end < 0.0 or move.hit.y <= move.end, move_id)
	for weapon_id in t.weapon_blocks:
		assert_true(t.block_holds.has(t.weapon_blocks[weapon_id]), weapon_id)
	for clip in [PlayerAnimation.JUMP, PlayerAnimation.JUMP_RUNNING]:
		assert_true(t.jump_spans[clip].x < t.jump_spans[clip].y, clip)


# --- Gathering (PlayerState.gather_anim) ---

func _gathering(anim: int, gather_time: float, speed := 0.0, air_time := -1.0) -> PlayerAnimation:
	view.gather_anim = anim
	timing.gather_loops[PlayerAnimation.GATHER_CHOP] = Vector3(0.0, 2.4, 1.2)
	timing.gather_loops[PlayerAnimation.GATHER_MINE] = Vector3(0.0, 2.0, 1.0)
	timing.gather_loops[PlayerAnimation.GATHER_PICK] = Vector3(0.3, 4.5, 2.0)
	return PlayerAnimation.pick(view, null, -1.0, -1.0, Vector2(0.0, speed), 0.0, air_time,
			0.0, 0.0, 0.0, timing, false, gather_time)


func test_each_gather_kind_plays_its_clip() -> void:
	assert_eq(_gathering(1, 0.5).clip, PlayerAnimation.GATHER_CHOP)
	assert_eq(_gathering(2, 0.5).clip, PlayerAnimation.GATHER_MINE)
	assert_eq(_gathering(3, 0.5).clip, PlayerAnimation.GATHER_PICK)
	assert_eq(_gathering(0, 0.5).clip, PlayerAnimation.IDLE, "not gathering")
	assert_true(_gathering(1, 0.5).gathering, "weapons away")
	assert_false(_gathering(0, 0.5).gathering)
	var t := PlayerAnimation.tuned()
	for anim_name in PlayerState.GATHER_ANIMS:
		if not anim_name.is_empty():
			assert_true(t.gather_loops.has("gather_" + anim_name), anim_name)
			assert_true(t.gather_clips["gather_" + anim_name] in PlayerAnimation.CLIPS, anim_name)


func _recall_timing() -> int:
	timing.gather_loops["gather_recall"] = Vector3(0.0, 2.0, 1.0)
	timing.gather_clips["gather_recall"] = PlayerAnimation.RECALL_LOOP
	timing.gather_in["gather_recall"] = PlayerAnimation.Part.create(PlayerAnimation.RECALL_DOWN,
			0.6, 2.0, 1.4)
	timing.gather_out["gather_recall"] = PlayerAnimation.Part.create(PlayerAnimation.RECALL_UP,
			2.3, 6.3, 2.5)
	return PlayerState.gather_anim_index("recall")


func test_the_recall_cast_kneels_down_then_loops() -> void:
	var recall := _recall_timing()
	var a := _gathering(recall, 0.5)
	assert_eq(a.clip, PlayerAnimation.RECALL_DOWN, "going down on the knees")
	assert_true(a.gathering, "weapons away")
	assert_almost(a.time, 1.3, 0.0001, "0.7 s of clip in")
	assert_eq(_gathering(recall, 0.99).clip, PlayerAnimation.RECALL_DOWN)
	var kneeling := _gathering(recall, 1.5)
	assert_eq(kneeling.clip, PlayerAnimation.RECALL_LOOP, "down (1 s): the kneel loops")
	assert_almost(kneeling.time, 0.5, 0.0001)
	assert_almost(_gathering(recall, 3.5).time, 0.5, 0.0001, "a loop (2 s) later, the same")
	assert_eq(PlayerAnimation.gather_clip(view, timing), PlayerAnimation.RECALL_LOOP)
	assert_eq(PlayerAnimation.gather_section(view, timing), "gather_recall")
	var pose := PlayerAnimation.gather_pose("gather_recall", 0.0, 8.0, timing)
	assert_eq(pose, [PlayerAnimation.RECALL_DOWN, 0.6], "starts standing")
	var real := PlayerAnimation.tuned()
	assert_true(real.gather_loops.has("gather_recall"), "tuned in animations.cfg")
	assert_eq(real.gather_clips["gather_recall"], PlayerAnimation.RECALL_LOOP)
	assert_eq(real.gather_in["gather_recall"].clip, PlayerAnimation.RECALL_DOWN)
	assert_eq(real.gather_out["gather_recall"].clip, PlayerAnimation.RECALL_UP)
	assert_true(PlayerAnimation.RECALL_LOOP in PlayerAnimation.LOOPED)
	for clip in [PlayerAnimation.RECALL_DOWN, PlayerAnimation.RECALL_LOOP, PlayerAnimation.RECALL_UP]:
		assert_true(clip in PlayerAnimation.HIPS_CENTRED, clip)


## A stand-up pick: `anim` ended `elapsed` s ago, moving at `speed` (m/s).
func _standing(anim: int, elapsed: float, speed := 0.0) -> PlayerAnimation:
	view.gather_anim = 0
	return PlayerAnimation.pick(view, null, -1.0, -1.0, Vector2(0.0, speed), 0.0, -1.0,
			0.0, 0.0, 0.0, timing, false, 0.0, -1.0, anim, elapsed)


func test_the_recall_kneel_stands_up_after_the_cast() -> void:
	var recall := _recall_timing()
	var a := _standing(recall, 0.0)
	assert_eq(a.clip, PlayerAnimation.RECALL_UP, "getting up as the cast ends")
	assert_true(a.standing_up)
	assert_true(a.gathering, "weapons still away")
	assert_almost(a.time, 2.3, 0.0001)
	assert_almost(_standing(recall, 0.8).time, 4.3, 0.0001, "rising")
	assert_false(_standing(recall, 1.6).standing_up, "up (4 s of clip at 2.5): over")
	assert_eq(_standing(recall, 1.6).clip, PlayerAnimation.IDLE)
	assert_eq(_standing(recall, -1.0).clip, PlayerAnimation.IDLE, "none")
	assert_eq(_standing(0, 0.2).clip, PlayerAnimation.IDLE, "nothing to get up from")
	assert_eq(_standing(1, 0.2).clip, PlayerAnimation.IDLE, "a chop has no way out")
	assert_eq(_standing(recall, 0.2, 1.0).clip, PlayerAnimation.WALK, "walking off cuts it short")
	view.blocking = true
	assert_false(_standing(recall, 0.2).standing_up, "the guard wins")
	view.blocking = false
	view.dead = true
	assert_eq(_standing(recall, 0.2).clip, PlayerAnimation.DEATH)
	view.dead = false
	var rising := PlayerAnimation.stand_up(recall, 0.4, timing)
	assert_eq(rising[0], PlayerAnimation.RECALL_UP)
	assert_almost(rising[1], 3.3, 0.0001)
	assert_eq(PlayerAnimation.stand_up(recall, 2.0, timing), [], "over")
	timing.blend = 0.1
	timing.gather_blend = 0.3
	assert_almost(_standing(recall, 1.6).blend_from(PlayerAnimation.RECALL_UP, timing), 0.3,
			0.0001, "out of the stand-up slowly")
	var part := PlayerAnimation.Part.create(PlayerAnimation.RECALL_UP, 2.0, 4.0, 2.0)
	assert_almost(part.duration(), 1.0, 0.0001)
	assert_almost(part.time_at(5.0), 4.0, 0.0001, "held at its end")


func test_a_gather_clip_loops_its_span_at_its_speed() -> void:
	var a := _gathering(1, 0.5)
	assert_true(a.seek)
	assert_almost(a.time, 0.6)
	assert_almost(_gathering(1, 2.5).time, 0.6, 0.0001, "one loop (2 s) later, the same pose")
	assert_almost(_gathering(3, 0.0).time, 0.3, 0.0001, "starts at the span's start")
	assert_almost(_gathering(3, 1.5).time, 3.3, 0.0001)
	assert_almost(PlayerAnimation.gather_loop_time(9.0, Vector3(1.0, 1.0, 1.0)), 1.0, 0.0001,
			"an empty span holds")


func test_two_whole_swings_fill_the_gather_whatever_its_length() -> void:
	timing.tick_seconds = 1.0 / 60.0
	timing.gather_swings[PlayerAnimation.GATHER_CHOP] = 2
	timing.gather_swings[PlayerAnimation.GATHER_MINE] = 2
	timing.gather_swings[PlayerAnimation.GATHER_PICK] = 0
	for ticks in [180, 108, 30]:
		view.gather_ticks = ticks
		var length: float = ticks / 60.0
		# Halfway through the gather: one whole swing done, back at the start.
		assert_almost(_gathering(1, length * 0.5 + 0.01).time, 0.048 / length, 0.0001,
				"chop, one swing in: the second starts")
		assert_almost(_gathering(1, length * 0.25).time, 1.2, 0.0001, "chop, mid first swing")
		assert_almost(_gathering(2, length * 0.75).time, 1.0, 0.0001, "mine, mid second swing")
		# Just before the end the second swing is nearly over.
		assert_true(_gathering(1, length - 0.001).time > 2.39, "chop, the second swing ends")
	view.gather_ticks = 90
	assert_almost(_gathering(3, 1.5).time, 3.3, 0.0001, "the pick keeps its own speed")
	assert_almost(PlayerAnimation.gather_speed(Vector3(0.0, 2.4, 1.2), 2, 3.0), 1.6, 0.0001)
	assert_almost(PlayerAnimation.gather_speed(Vector3(0.0, 2.4, 1.2), 2, 0.0), 1.2, 0.0001,
			"no length known: its own speed")
	assert_almost(PlayerAnimation.gather_speed(Vector3(0.0, 2.4, 1.2), 0, 3.0), 1.2, 0.0001)


func test_the_owner_starts_its_gather_clip_where_the_server_is() -> void:
	var state := PlayerState.new()
	state.start_gather(180, 1)
	assert_almost(PlayerAnimation.gather_started_ago(state, 1.0 / 60.0), 0.0, 0.0001)
	state.equip_left = 168
	assert_almost(PlayerAnimation.gather_started_ago(state, 1.0 / 60.0), 0.2, 0.0001,
			"a round trip late: 12 ticks in")
	var other := PlayerState.from_array(state.view_array())
	assert_almost(PlayerAnimation.gather_started_ago(other, 1.0 / 60.0), 0.0, 0.0001,
			"others start it as drawn")
	state.cancel_equip()
	state.start_equip(30)
	assert_almost(PlayerAnimation.gather_started_ago(state, 1.0 / 60.0), 0.0, 0.0001, "no gather")


func test_gathering_yields_to_death_stagger_moving_and_the_air() -> void:
	view.stagger_ticks = 5
	assert_eq(_gathering(1, 0.5).clip, PlayerAnimation.STAGGER)
	view.stagger_ticks = 0
	view.dead = true
	assert_eq(_gathering(1, 0.5).clip, PlayerAnimation.DEATH)
	view.dead = false
	assert_eq(_gathering(1, 0.5, 1.0).clip, PlayerAnimation.WALK, "walking within range")
	assert_eq(_gathering(1, 0.5, 0.0, 0.5).clip, PlayerAnimation.JUMP, "in the air")
	timing.gather_loops.clear()
	view.gather_anim = 1
	assert_eq(PlayerAnimation.gather_clip(view, timing), "", "no tuning: nothing to play")


func test_gather_clips_blend_in_and_out_slower() -> void:
	timing.blend = 0.1
	timing.gather_blend = 0.3
	var gathering := _gathering(3, 0.5)
	assert_almost(gathering.blend_from(PlayerAnimation.IDLE, timing), 0.3, 0.0001, "into it")
	assert_almost(gathering.blend_from(PlayerAnimation.GATHER_PICK, timing), 0.1, 0.0001, "on it")
	var standing := _gathering(0, 0.0)
	assert_almost(standing.blend_from(PlayerAnimation.GATHER_PICK, timing), 0.3, 0.0001, "out")
	timing.gather_loops["gather_recall"] = Vector3(0.1, 0.6, 0.25)
	timing.gather_clips["gather_recall"] = PlayerAnimation.VAULT
	var kneel := _gathering(PlayerState.gather_anim_index("recall"), 0.5)
	assert_eq(kneel.clip, PlayerAnimation.VAULT)
	assert_almost(kneel.blend_from(PlayerAnimation.IDLE, timing), 0.3, 0.0001, "into another clip")
	assert_almost(standing.blend_from(PlayerAnimation.VAULT, timing), 0.3, 0.0001, "out of it")


## A Hold the Line poke `elapsed` s ago, the spear guard up, moving at
## `velocity` (x right, y ahead), in the air for `air_time` s (-1: on the floor).
func _poked(elapsed: float, velocity := Vector2.ZERO, attack: AttackParams = null, tick := -1.0,
		dodge := -1.0, air_time := -1.0) -> PlayerAnimation:
	timing.weapon_blocks["spear"] = PlayerAnimation.BLOCK_SPEAR
	timing.block_holds[PlayerAnimation.BLOCK_SPEAR] = 0.45
	timing.poke_clip = Vector4(0.2, 0.5, 0.9, 1.1)
	timing.poke_times = Vector3(0.1, 0.05, 0.2)
	timing.poke_blend = 0.04
	view.weapons = PackedStringArray(["spear", "broadsword"])
	view.equipped = 0
	view.blocking = true
	return PlayerAnimation.pick(view, attack, tick, dodge, velocity, 0.0, air_time, 0.0, 0.0,
			0.0, timing, false, 0.0, elapsed)


func test_poke_time_thrusts_holds_and_comes_back() -> void:
	_poked(-1.0)
	assert_almost(PlayerAnimation.poke_time(-0.01, timing), -1.0, 0.001, "not yet")
	assert_almost(PlayerAnimation.poke_time(0.0, timing), 0.2, 0.001, "drawn back")
	assert_almost(PlayerAnimation.poke_time(0.05, timing), 0.35, 0.001, "half way out")
	assert_almost(PlayerAnimation.poke_time(0.12, timing), 0.5, 0.001, "held at reach")
	assert_almost(PlayerAnimation.poke_time(0.25, timing), 1.0, 0.001, "half way back")
	assert_almost(PlayerAnimation.poke_time(0.36, timing), -1.0, 0.001, "over")


func test_a_poke_stabs_over_the_standing_spear_guard() -> void:
	var a := _poked(0.05)
	assert_eq(a.clip, PlayerAnimation.BLOCK_SPEAR, "the legs keep the guard")
	assert_almost(a.time, 0.45, 0.001)
	assert_eq(a.upper, PlayerAnimation.STAB)
	assert_true(a.upper_seek)
	assert_almost(a.upper_time, 0.35, 0.001)
	assert_almost(a.upper_ease, 0.04, 0.001, "eases in fast")
	var after := _poked(0.4)
	assert_eq(after.upper, "", "the guard again")
	assert_almost(after.upper_ease, -1.0, 0.001)


func test_a_poke_stabs_over_a_moving_or_airborne_guard() -> void:
	var walking := _poked(0.12, Vector2(0.0, -1.0))
	assert_eq(walking.clip, PlayerAnimation.WALK_BACK, "the legs walk the guard's way")
	assert_eq(walking.upper, PlayerAnimation.STAB)
	assert_almost(walking.upper_time, 0.5, 0.001)
	var walking_after := _poked(0.5, Vector2(0.0, -1.0))
	assert_eq(walking_after.upper, PlayerAnimation.BLOCK_SPEAR, "back to the guard")
	assert_false(walking_after.upper_seek)
	var airborne := _poked(0.0, Vector2.ZERO, null, -1.0, -1.0, 0.5)
	assert_eq(airborne.clip, PlayerAnimation.JUMP)
	assert_eq(airborne.upper, PlayerAnimation.STAB)


func test_attacks_and_rolls_win_over_a_poke() -> void:
	var attacking := _poked(0.05, Vector2.ZERO, swing, 5.0)
	assert_eq(attacking.clip, PlayerAnimation.HEAVY, "the attack's own move")
	assert_eq(attacking.upper, "")
	var rolling := _poked(0.05, Vector2.ZERO, null, -1.0, 0.5)
	assert_eq(rolling.clip, PlayerAnimation.ROLL)
	assert_eq(rolling.upper, "")
	view.blocking = false
	var unguarded := PlayerAnimation.pick(view, null, -1.0, -1.0, Vector2.ZERO, 0.0, -1.0, 0.0,
			0.0, 0.0, timing, false, 0.0, 0.05)
	assert_eq(unguarded.clip, PlayerAnimation.IDLE, "no guard: no poke")
	assert_eq(unguarded.upper, "")


func test_the_real_line_poke_tuning_is_inside_the_stab_move() -> void:
	var t := PlayerAnimation.tuned()
	var stab: PlayerAnimation.Move = t.moves["stab"]
	assert_eq(stab.clip, PlayerAnimation.STAB)
	assert_true(t.poke_clip.x <= t.poke_clip.y and t.poke_clip.y <= t.poke_clip.z
			and t.poke_clip.z <= t.poke_clip.w, "start <= reach <= back_from <= end")
	assert_true(t.poke_times.x > 0.0 and t.poke_times.y >= 0.0 and t.poke_times.z > 0.0)


func test_a_whole_body_swing_is_marked_and_nothing_else_is() -> void:
	assert_true(_pick(swing, 3.0).swing, "a light standing still")
	assert_false(_pick(swing, 3.0, -1.0, 6.0).swing, "on the move: the upper body's (upper_seek)")
	assert_false(_pick(null, -1.0, -1.0, 6.0).swing, "running")
	assert_false(_pick(null, -1.0, 0.5).swing, "a roll")
	view.dead = true
	assert_false(_pick(swing, 3.0, -1.0, 0.0, 1.0).swing, "death")


func test_a_swing_restarts_when_the_same_clip_jumps_back() -> void:
	var heavy := PlayerAnimation.HEAVY
	assert_true(PlayerAnimation.restarted(heavy, 1.9, heavy, 0.1, 0.15), "end to start")
	assert_false(PlayerAnimation.restarted(heavy, 0.5, heavy, 0.52, 0.15), "running on")
	assert_false(PlayerAnimation.restarted(heavy, 0.5, heavy, 0.4, 0.15), "a small step back")
	assert_false(PlayerAnimation.restarted(PlayerAnimation.LIGHT, 1.9, heavy, 0.1, 0.15),
			"another clip: the clips' own crossfade")
	assert_false(PlayerAnimation.restarted("", 1.9, heavy, 0.1, 0.15), "no swing before")
	assert_false(PlayerAnimation.restarted(heavy, 1.9, "", 0.1, 0.15), "no swing now")


func test_back_to_back_heavies_restart_but_one_heavy_never_does() -> void:
	var last := _pick(swing, 0.0)
	for tick in range(1, 31):
		var now := _pick(swing, float(tick))
		assert_false(PlayerAnimation.restarted(last.clip, last.time, now.clip, now.time, 0.15),
				"tick %d of one swing" % tick)
		last = now
	var next := _pick(swing, 0.0)
	assert_true(PlayerAnimation.restarted(last.clip, last.time, next.clip, next.time, 0.15),
			"the next heavy")


func test_restart_weight_eases_in_over_the_blend() -> void:
	assert_almost(PlayerAnimation.restart_weight(0.0, 0.12), 0.0)
	assert_almost(PlayerAnimation.restart_weight(0.06, 0.12), 0.5)
	assert_almost(PlayerAnimation.restart_weight(0.5, 0.12), 1.0)
	assert_almost(PlayerAnimation.restart_weight(0.0, 0.0), 1.0, 0.0001, "no blend")


## A Frenzy-like flurry: windup 6, 4 windows of 5 live ticks every 10 (at 6,
## 16, 26, 36), recovery from 41 to 59, cycling a chop and a backhand.
func _flurry() -> AbilityParams:
	var chop := PlayerAnimation.Move.create(PlayerAnimation.LIGHT, 0.2, Vector2(0.4, 0.6), 1.0)
	var back := PlayerAnimation.Move.create(PlayerAnimation.CROSS_SLASH, 0.5, Vector2(0.7, 0.9), 1.5)
	var flurry := PlayerAnimation.Move.create(chop.clip, chop.start, chop.hit, chop.end)
	flurry.window_cycle = [chop, back]
	flurry.upper_only = true
	flurry.hips_follow = 0.0
	timing.moves["frenzy"] = flurry
	timing.ability_moves["frenzy"] = "frenzy"
	timing.lengths[PlayerAnimation.CROSS_SLASH] = 2.0
	var ability := _ability("frenzy")
	ability.windup_ticks = 6
	ability.active_ticks = 5
	ability.windows = 4
	ability.window_interval_ticks = 10
	ability.recovery_ticks = 18
	view.attack_type = PlayerState.ATTACK_ABILITY
	return ability


func test_a_flurry_shows_each_window_in_turn() -> void:
	var a := _flurry()
	assert_eq(PlayerAnimation.window_index(a, 0.0), 0, "the windup: the first window's")
	assert_eq(PlayerAnimation.window_index(a, 8.0), 0, "the first window")
	assert_eq(PlayerAnimation.window_index(a, 11.0), 1, "the gap: the next window winding up")
	assert_eq(PlayerAnimation.window_index(a, 16.0), 1)
	assert_eq(PlayerAnimation.window_index(a, 36.0), 3, "the last window")
	assert_eq(PlayerAnimation.window_index(a, 50.0), 3, "the recovery: the last window's")
	var flurry: PlayerAnimation.Move = timing.moves["frenzy"]
	assert_eq(PlayerAnimation.window_move(a, 8.0, flurry).clip, PlayerAnimation.LIGHT)
	assert_eq(PlayerAnimation.window_move(a, 16.0, flurry).clip, PlayerAnimation.CROSS_SLASH)
	assert_eq(PlayerAnimation.window_move(a, 26.0, flurry).clip, PlayerAnimation.LIGHT,
			"round again")
	assert_eq(PlayerAnimation.window_move(a, 36.0, flurry).clip, PlayerAnimation.CROSS_SLASH)
	var plain := PlayerAnimation.Move.create(PlayerAnimation.HEAVY, 0.0, Vector2(1.0, 1.2), -1.0)
	assert_eq(PlayerAnimation.window_move(a, 16.0, plain), plain, "not a flurry: itself")


func test_each_flurry_swing_lands_on_its_hit_window() -> void:
	var a := _flurry()
	var up := _attacking(Vector2.ZERO, 3.0, false, -1.0, a)
	assert_eq(up.clip, PlayerAnimation.IDLE, "upper_only: the legs stand")
	assert_eq(up.upper, PlayerAnimation.LIGHT)
	assert_almost(up.upper_time, 0.3, 0.001, "the windup plays the chop's windup")
	for window in 4:
		var opens := 6.0 + window * 10.0
		var shown := _attacking(Vector2.ZERO, opens, false, -1.0, a)
		var clip := PlayerAnimation.LIGHT if window % 2 == 0 else PlayerAnimation.CROSS_SLASH
		var hit := Vector2(0.4, 0.6) if window % 2 == 0 else Vector2(0.7, 0.9)
		assert_eq(shown.upper, clip, "window %d" % window)
		assert_almost(shown.upper_time, hit.x, 0.001, "window %d opens as its swing connects" % window)
		assert_almost(_attacking(Vector2.ZERO, opens + 2.5, false, -1.0, a).upper_time,
				(hit.x + hit.y) * 0.5, 0.001, "window %d halfway" % window)
	var backhand := _attacking(Vector2.ZERO, 13.5, false, -1.0, a)
	assert_eq(backhand.upper, PlayerAnimation.CROSS_SLASH, "the gap winds the backhand up")
	assert_almost(backhand.upper_time, 0.6, 0.001, "halfway from its start to its hit")
	assert_eq(backhand.upper_span, Vector2(0.5, 1.5), "the shown swing's span")
	assert_almost(_attacking(Vector2.ZERO, 41.0, false, -1.0, a).upper_time, 0.9, 0.001,
			"the last window ends at its hit end")
	assert_almost(_attacking(Vector2.ZERO, 59.0, false, -1.0, a).upper_time, 1.5, 0.001,
			"the recovery plays the last swing out")
	assert_almost(_attacking(Vector2.ZERO, 8.0, false, -1.0, a).upper_follow, 0.0, 0.0001)
