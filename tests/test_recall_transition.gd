extends TestCase
## RecallTransition: which recalls get the veil, and its alpha over time
## (rise, wait, hold, fade; cancelled; no answer).


func _transition() -> RecallTransition:
	return RecallTransition.new(0.4, 0.6, 0.8, 2.0)


func test_only_long_recalls_show_it() -> void:
	assert_true(RecallTransition.should_show(200.0, 150.0))
	assert_true(RecallTransition.should_show(150.0, 150.0), "exactly the distance counts")
	assert_false(RecallTransition.should_show(149.9, 150.0))
	assert_true(RecallTransition.should_show(0.0, 0.0), "0 = every recall")
	assert_false(RecallTransition.should_show(5000.0, -1.0), "negative = never")


func test_distance_is_horizontal() -> void:
	assert_almost(RecallTransition.horizontal_distance(Vector3(0, 0, 0), Vector3(30, 80, 40)), 50.0)


func test_idle_shows_nothing() -> void:
	var t := _transition()
	assert_eq(t.alpha(10.0), 0.0)
	assert_eq(t.name_alpha(10.0), 0.0)
	assert_false(t.update(10.0))


func test_rises_over_fade_in_then_waits_full() -> void:
	var t := _transition()
	t.begin(10.0)
	assert_almost(t.alpha(10.0), 0.0)
	assert_almost(t.alpha(10.2), 0.5)
	assert_almost(t.alpha(10.4), 1.0)
	assert_almost(t.alpha(11.5), 1.0, 0.001, "stays full while the answer comes")
	assert_eq(t.name_alpha(11.5), 0.0, "no name before the server says done")
	assert_true(t.update(11.5))
	assert_false(t.waited_too_long(12.3))
	assert_true(t.waited_too_long(12.5), "fade_in + wait_max")


func test_arrival_holds_with_the_name_then_fades() -> void:
	var t := _transition()
	t.begin(0.0)
	t.arrived(1.0)
	assert_almost(t.alpha(1.0), 1.0)
	assert_almost(t.name_alpha(1.3), 1.0)
	assert_almost(t.alpha(1.6), 1.0, 0.001, "the end of the hold")
	assert_almost(t.alpha(2.0), 0.5)
	assert_almost(t.name_alpha(2.0), 0.5, 0.001, "the name fades with the veil")
	assert_almost(t.alpha(2.4), 0.0)
	assert_true(t.update(2.3))
	assert_false(t.update(2.5))
	assert_eq(t.phase, RecallTransition.Phase.IDLE)


func test_arrival_without_a_rise_rises_first() -> void:
	var t := _transition()
	t.arrived(5.0)
	assert_almost(t.alpha(5.0), 0.0)
	assert_almost(t.alpha(5.2), 0.5)
	assert_almost(t.alpha(5.4), 1.0)
	assert_almost(t.alpha(6.0), 1.0, 0.001, "then the whole hold")
	assert_almost(t.alpha(6.4), 0.5)


func test_arrival_during_a_rise_rises_the_rest() -> void:
	var t := _transition()
	t.begin(0.0)
	t.arrived(0.2)  # at 0.5
	assert_almost(t.alpha(0.3), 0.75)
	assert_almost(t.alpha(0.4), 1.0)
	assert_almost(t.alpha(1.0), 1.0)
	assert_almost(t.alpha(1.4), 0.5)


func test_cancelled_fades_from_where_it_is_without_a_name() -> void:
	var t := _transition()
	t.begin(0.0)
	t.abort(0.2)  # at 0.5
	assert_almost(t.alpha(0.2), 0.5)
	assert_almost(t.alpha(0.4), 0.25)
	assert_eq(t.name_alpha(0.3), 0.0)
	assert_almost(t.alpha(0.6), 0.0)
	assert_false(t.update(0.7))


func test_abort_when_idle_stays_idle() -> void:
	var t := _transition()
	t.abort(1.0)
	assert_eq(t.phase, RecallTransition.Phase.IDLE)
	assert_eq(t.alpha(1.0), 0.0)


func test_begin_again_while_rising_keeps_the_rise() -> void:
	var t := _transition()
	t.begin(0.0)
	t.begin(0.2)
	assert_almost(t.alpha(0.4), 1.0)


func test_eased_alpha_keeps_its_ends() -> void:
	assert_eq(RecallTransition.eased(0.0), 0.0)
	assert_eq(RecallTransition.eased(1.0), 1.0)
	assert_almost(RecallTransition.eased(0.5), 0.5)
	assert_true(RecallTransition.eased(0.2) < 0.2, "slow start")
	assert_eq(RecallTransition.eased(-1.0), 0.0)
	assert_eq(RecallTransition.eased(2.0), 1.0)


func test_zero_timings_jump() -> void:
	var t := RecallTransition.new(0.0, 0.0, 0.0, 0.0)
	t.begin(0.0)
	assert_eq(t.alpha(0.0), 1.0)
	t.abort(0.1)
	assert_eq(t.alpha(0.1), 0.0)
	assert_false(t.update(0.2))
