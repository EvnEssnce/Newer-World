extends TestCase
## PerfStats: --perf-log's frame-time totals (average, FPS, frames past 60 fps).


func test_empty() -> void:
	var p := PerfStats.new()
	assert_eq(p.frames, 0)
	assert_almost(p.average_ms(), 0.0, 0.0001)
	assert_almost(p.average_fps(), 0.0, 0.0001)
	assert_almost(p.over_60_percent(), 0.0, 0.0001)


func test_averages_worst_and_missed_frames() -> void:
	var p := PerfStats.new()
	for ms in [10.0, 10.0, 20.0, 40.0]:
		p.add(ms)
	assert_eq(p.frames, 4)
	assert_almost(p.average_ms(), 20.0, 0.0001)
	assert_almost(p.average_fps(), 50.0, 0.0001, "frames over their total time, not the mean of FPS")
	assert_almost(p.worst_ms, 40.0, 0.0001)
	assert_eq(p.over_60, 2, "20 and 40 ms miss 60 fps")
	assert_almost(p.over_60_percent(), 50.0, 0.0001)
	p.add(1000.0 / 60.0)
	assert_eq(p.over_60, 2, "exactly 16.67 ms still makes 60 fps")
	assert_true(p.summary().begins_with("frames=5 avg_ms="), p.summary())
	assert_true(p.summary().contains("over_16_7ms=2"), p.summary())
