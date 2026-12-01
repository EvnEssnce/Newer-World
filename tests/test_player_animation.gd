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
	timing.light_hit = Vector2(0.4, 0.6)
	timing.heavy_hit = Vector2(1.0, 1.2)
	timing.roll_span = Vector2(0.5, 2.0)
	timing.stagger_speed = 1.0
	timing.forward_within = 50.0
	timing.back_beyond = 130.0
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
	return PlayerAnimation.pick(view, attack, tick, dodge, Vector2(0.0, speed), dead_time,
			stagger_time, rise, timing)


## Moving at `velocity` (x right, y ahead of the facing), nothing else going on.
func _moving(velocity: Vector2) -> PlayerAnimation:
	return PlayerAnimation.pick(view, null, -1.0, -1.0, velocity, 0.0, 0.0, 0.0, timing)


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
	assert_eq(_pick(swing, 3.0, -1.0, 6.0).upper, "", "attacking drops it")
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
		var path := CharacterModel.CLIP_DIR + clip + ".fbx"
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


func test_guarding_diagonals_keep_the_forward_and_back_clips() -> void:
	view.blocking = true
	assert_eq(_moving(Vector2(1.0, 1.0)).clip, PlayerAnimation.WALK, "W+D")
	assert_eq(_moving(Vector2(-1.0, 1.0)).clip, PlayerAnimation.WALK, "W+A")
	assert_eq(_moving(Vector2(1.0, -1.0)).clip, PlayerAnimation.WALK_BACK, "S+D")
	assert_eq(_moving(Vector2(-1.0, -1.0)).clip, PlayerAnimation.WALK_BACK, "S+A")
	assert_eq(_moving(Vector2(1.0, 0.3)).clip, PlayerAnimation.WALK_RIGHT, "mostly sideways")


func test_without_a_guard_the_legs_always_walk_forward() -> void:
	# The body turns toward where it moves; while it turns it shouldn't strafe.
	assert_eq(_moving(Vector2(1.0, 0.0)).clip, PlayerAnimation.WALK)
	assert_eq(_moving(Vector2(0.0, -3.0)).clip, PlayerAnimation.RUN)
	assert_eq(PlayerAnimation.guard_direction(Vector2(0.0, 1.0), timing), "")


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
