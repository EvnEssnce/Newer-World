extends TestCase
## RenderClock: the server time others are drawn at, on steady and bad connections.

const FRAME := 1.0 / 60.0


## Plays `seconds` of snapshots 0.05 s apart, each arriving `lateness.call(i)`
## seconds after it was sent (in order), and returns [clock, the biggest step
## in one frame, the smallest, frames past the newest snapshot, frames].
func _play(clock: RenderClock, seconds: float, lateness: Callable) -> Array:
	var arrivals: Array = []
	var last := 0.0
	for i in int(seconds / 0.05):
		last = maxf(last, 100.0 + i * 0.05 + float(lateness.call(i)))
		arrivals.append([last, i * 0.05])
	var newest := 0.0
	var biggest := 0.0
	var smallest := INF
	var past := 0
	var frames := 0
	for frame in int(seconds / FRAME):
		var now := 100.0 + frame * FRAME
		while not arrivals.is_empty() and arrivals[0][0] <= now:
			newest = arrivals[0][1]
			clock.note_snapshot(newest, now)
			arrivals.pop_front()
		var before := clock.time
		var started := clock.has_started()
		clock.step(now)
		if started and now > 103.0:
			biggest = maxf(biggest, clock.time - before)
			smallest = minf(smallest, clock.time - before)
			frames += 1
			if clock.time > newest:
				past += 1
	return [clock, biggest, smallest, past, frames]


func test_steady_connection_is_exactly_the_delay_behind() -> void:
	var clock := RenderClock.new(0.1, 0.1, 0.05)
	_play(clock, 6.0, func(_i: int) -> float: return 0.05)
	assert_almost(clock.extra(), 0.0, 0.001)
	assert_almost(clock.time, 6.0 - 0.05 - 0.1, 0.03)


func test_one_long_hiccup_moves_nothing() -> void:
	# Snapshots of 0.3 s arrive at once after a dropout.
	var clock := RenderClock.new(0.1, 0.1, 0.05)
	var late := func(i: int) -> float: return 0.05 + (maxf(0.0, 4.35 - i * 0.05) if i >= 81 else 0.0)
	var got := _play(clock, 8.0, late)
	assert_true(got[2] >= FRAME * 0.89, "never backwards or stopped: %s" % got[2])
	assert_true(got[1] <= FRAME * 1.11, "never jumps ahead: %s" % got[1])


func test_unsteady_connection_is_drawn_further_behind() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var late := func(_i: int) -> float: return 0.05 + rng.randf() * 0.12
	var adaptive := _play(RenderClock.new(0.1, 0.1, 0.05), 20.0, late)
	rng.seed = 7
	var fixed := _play(RenderClock.new(0.1, 0.0, 0.05), 20.0, late)
	assert_true((adaptive[0] as RenderClock).extra() > 0.005)
	assert_true((adaptive[0] as RenderClock).extra() <= 0.1)
	assert_true(adaptive[3] < fixed[3], "fewer frames without a snapshot: %d, %d" % [adaptive[3], fixed[3]])
	assert_true(adaptive[2] > 0.0, "never backwards")


func test_far_off_is_set_at_once() -> void:
	var clock := RenderClock.new(0.1, 0.0, 0.05)
	clock.note_snapshot(10.0, 50.0)
	clock.step(50.0)
	assert_almost(clock.time, 9.9)
	for i in RenderClock.WINDOW:
		clock.note_snapshot(20.0 + i * 0.05, 51.0 + i * 0.05)
	clock.step(53.0)
	assert_almost(clock.time, 20.0 + 2.0 - 0.1, 0.01)


func test_not_started_before_a_snapshot() -> void:
	var clock := RenderClock.new()
	clock.step(5.0)
	assert_false(clock.has_started())
	assert_eq(clock.time, -1.0)
