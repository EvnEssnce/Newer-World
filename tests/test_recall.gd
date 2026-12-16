extends TestCase
## RecallRules: the nearest town, when a recall may start, what stops one
## under way, the cooldown and its text, where it lands.

const TPS := 60


func _ready_state() -> PlayerState:
	return PlayerState.new()


func test_nearest_town_by_horizontal_distance() -> void:
	var towns := PackedVector3Array([Vector3(0, 0, 105), Vector3(-100, 0, -50), Vector3(80, 0, 0)])
	assert_eq(RecallRules.nearest_town(towns, Vector3(10, 0, 90)), 0)
	assert_eq(RecallRules.nearest_town(towns, Vector3(-90, 0, -30)), 1)
	assert_eq(RecallRules.nearest_town(towns, Vector3(70, 0, 10)), 2)
	assert_eq(RecallRules.nearest_town(towns, Vector3(70, 500, 10)), 2, "height doesn't count")


func test_nearest_town_with_one_or_none() -> void:
	assert_eq(RecallRules.nearest_town(PackedVector3Array([Vector3(0, 0, 105)]), Vector3(120, 0, -130)), 0)
	assert_eq(RecallRules.nearest_town(PackedVector3Array(), Vector3.ZERO), -1)


func test_nearest_town_tie_goes_to_the_first() -> void:
	var towns := PackedVector3Array([Vector3(10, 0, 0), Vector3(-10, 0, 0)])
	assert_eq(RecallRules.nearest_town(towns, Vector3.ZERO), 0)


func test_a_ready_player_may_start() -> void:
	assert_eq(RecallRules.start_error(_ready_state(), true, 0, TPS, false, true), "")


func test_no_town_refuses_first() -> void:
	var state := _ready_state()
	state.dead = true
	assert_eq(RecallRules.start_error(state, false, 0, TPS, false, true), RecallRules.NO_TOWN)


func test_defeated_refuses() -> void:
	var state := _ready_state()
	state.dead = true
	assert_eq(RecallRules.start_error(state, true, 0, TPS, false, true), RecallRules.DEFEATED)


func test_cooldown_refuses_with_the_time_left() -> void:
	assert_eq(RecallRules.start_error(_ready_state(), true, 192 * TPS, TPS, false, true),
			"Recall ready in 3:12.")


func test_combat_refuses_only_when_the_rule_is_on() -> void:
	var state := _ready_state()
	state.combat_ticks = 30
	assert_eq(RecallRules.start_error(state, true, 0, TPS, false, true), RecallRules.IN_COMBAT)
	assert_eq(RecallRules.start_error(state, true, 0, TPS, false, false), "", "out_of_combat=false")


func test_busy_or_acting_refuses() -> void:
	assert_eq(RecallRules.start_error(_ready_state(), true, 0, TPS, true, true), RecallRules.BUSY, "busy")
	var gathering := _ready_state()
	gathering.equip_left = 30
	assert_eq(RecallRules.start_error(gathering, true, 0, TPS, false, true), RecallRules.BUSY, "lock")
	var attacking := _ready_state()
	attacking.attack_tick = 3
	assert_eq(RecallRules.start_error(attacking, true, 0, TPS, false, true), RecallRules.BUSY, "attack")
	var rolling := _ready_state()
	rolling.dodge_tick = 2
	assert_eq(RecallRules.start_error(rolling, true, 0, TPS, false, true), RecallRules.BUSY, "roll")
	var swapping := _ready_state()
	swapping.swap_tick = 1
	assert_eq(RecallRules.start_error(swapping, true, 0, TPS, false, true), RecallRules.BUSY, "swap")
	var staggered := _ready_state()
	staggered.stagger_ticks = 10
	assert_eq(RecallRules.start_error(staggered, true, 0, TPS, false, true), RecallRules.BUSY, "stagger")


func _casting() -> PlayerState:
	var state := _ready_state()
	state.equip_left = 100
	return state


func test_standing_still_keeps_casting() -> void:
	assert_eq(RecallRules.interruption(_casting(), 500.0, 500.0, Vector2.ZERO, 0, true), "")
	assert_eq(RecallRules.interruption(_casting(), 520.0, 500.0, Vector2.ZERO, 0, true), "",
			"health regen isn't a hit")
	assert_eq(RecallRules.interruption(_casting(), 500.0, 500.0, Vector2.ZERO,
			PlayerState.BUTTON_BLOCK, true), "", "other buttons don't move")


func test_moving_jumping_or_dodging_cancels() -> void:
	assert_eq(RecallRules.interruption(_casting(), 500.0, 500.0, Vector2(0, 1), 0, true), RecallRules.MOVED)
	assert_eq(RecallRules.interruption(_casting(), 500.0, 500.0, Vector2.ZERO, PlayerState.BUTTON_JUMP, true),
			RecallRules.MOVED)
	assert_eq(RecallRules.interruption(_casting(), 500.0, 500.0, Vector2.ZERO, PlayerState.BUTTON_DODGE, true),
			RecallRules.MOVED)


func test_hits_combat_stagger_and_death_interrupt() -> void:
	assert_eq(RecallRules.interruption(_casting(), 480.0, 500.0, Vector2.ZERO, 0, true), RecallRules.HIT)
	var fighting := _casting()
	fighting.combat_ticks = 5
	assert_eq(RecallRules.interruption(fighting, 500.0, 500.0, Vector2.ZERO, 0, true), RecallRules.COMBAT_STARTED)
	assert_eq(RecallRules.interruption(fighting, 500.0, 500.0, Vector2.ZERO, 0, false), "", "rule off")
	var staggered := _casting()
	staggered.stagger_ticks = 4
	assert_eq(RecallRules.interruption(staggered, 500.0, 500.0, Vector2.ZERO, 0, true), RecallRules.INTERRUPTED)
	var dead := _casting()
	dead.dead = true
	assert_eq(RecallRules.interruption(dead, 0.0, 500.0, Vector2.ZERO, 0, true), RecallRules.INTERRUPTED)


func test_lock_ended_early_interrupts_but_not_at_the_finish() -> void:
	var ended := _ready_state()  # equip_left 0
	assert_eq(RecallRules.interruption(ended, 500.0, 500.0, Vector2.ZERO, 0, true), RecallRules.INTERRUPTED,
			"cancelled by the server meanwhile")
	assert_eq(RecallRules.interruption(ended, 500.0, 500.0, Vector2.ZERO, 0, true, false), "",
			"the step the cast ran out")
	assert_eq(RecallRules.interruption(ended, 500.0, 500.0, Vector2(1, 0), 0, true, false), RecallRules.MOVED,
			"a move on the last step still cancels")


func test_time_text_rounds_up() -> void:
	assert_eq(RecallRules.time_text(192 * TPS, TPS), "3:12")
	assert_eq(RecallRules.time_text(300 * TPS, TPS), "5:00")
	assert_eq(RecallRules.time_text(1, TPS), "0:01")
	assert_eq(RecallRules.time_text(0, TPS), "0:00")
	assert_eq(RecallRules.time_text(-5, TPS), "0:00")


func test_cooldown_left() -> void:
	assert_eq(RecallRules.cooldown_left(0, 1000), 0, "never recalled")
	assert_eq(RecallRules.cooldown_left(1600, 1000), 600)
	assert_eq(RecallRules.cooldown_left(1600, 1600), 0)
	assert_eq(RecallRules.cooldown_left(1600, 2000), 0)


func test_arrival_is_on_the_ring_around_the_town() -> void:
	var town := Vector3(0, 7.5, 105)
	for angle: float in [0.0, 1.0, 2.5, 4.0]:
		var p := RecallRules.arrival(town, angle, 3.0)
		assert_almost(p.y, 7.5, 0.0001, "the town's ground height")
		assert_almost(Vector2(p.x - town.x, p.z - town.z).length(), 3.0)


func test_the_cast_kneels_for_everyone_until_it_ends() -> void:
	var state := _ready_state()
	var params := PlayerParams.new()
	var kneel := PlayerState.gather_anim_index("recall")
	assert_true(kneel > 0, "a pose of its own")
	assert_true(state.start_gather(3, kneel))
	assert_eq(state.gather_anim, kneel)
	assert_eq(state.view_array()[34][20], kneel, "others see it")
	state.cancel_equip()
	assert_eq(state.gather_anim, 0, "a cancel stands up")
	assert_true(state.start_gather(2, kneel))
	for i in 2:
		state.step(Vector2.ZERO, 0, 0.0, true, params, 1.0 / TPS)
	assert_eq(state.gather_anim, 0, "the end of the cast stands up")


func test_the_data_names_a_real_pose() -> void:
	var anim := str(Tuning.get_optional("recall", "recall", "animation", ""))
	assert_true(PlayerState.gather_anim_index(anim) >= 0, anim)

func test_hud_text_counts_down_then_hides() -> void:
	assert_eq(RecallRules.hud_text("B", 192.0), "[B] Recall 3:12")
	assert_eq(RecallRules.hud_text("B", 191.2), "[B] Recall 3:12", "rounds up")
	assert_eq(RecallRules.hud_text("B", 0.01), "[B] Recall 0:01", "never 0:00 while waiting")
	assert_eq(RecallRules.hud_text("Mouse 4", 61.0), "[Mouse 4] Recall 1:01")
	assert_eq(RecallRules.hud_text("B", 0.0), "", "ready: no line")
	assert_eq(RecallRules.hud_text("Mouse 4", -3.0), "", "ready: no line")


func test_seconds_left_counts_from_when_it_arrived() -> void:
	assert_almost(RecallRules.seconds_left(300.0, 10000, 10000), 300.0)
	assert_almost(RecallRules.seconds_left(300.0, 10000, 70000), 240.0)
	assert_almost(RecallRules.seconds_left(300.0, 10000, 400000), 0.0)  # never below 0
	assert_almost(RecallRules.seconds_left(0.0, 0, 5000), 0.0)  # nothing sent: ready
