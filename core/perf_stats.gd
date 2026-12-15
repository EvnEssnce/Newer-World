class_name PerfStats
extends RefCounted
## Frame-time totals for `--perf-log`'s SUMMARY perf line (Main): every frame
## after a warm-up (loading stalls left out), its average frame time and FPS,
## the worst one and how many missed 60 fps, so runs with a setting on and
## off (e.g. `--sdfgi=on|off`) compare. Pure, unit tested (tests/test_perf_stats.gd).

## Milliseconds a frame may take at 60 fps.
const FRAME_60_MS := 1000.0 / 60.0

var frames := 0
var total_ms := 0.0
var worst_ms := 0.0
## Frames slower than FRAME_60_MS (each one a missed 60 fps frame).
var over_60 := 0


func add(ms: float) -> void:
	frames += 1
	total_ms += ms
	worst_ms = maxf(worst_ms, ms)
	if ms > FRAME_60_MS:
		over_60 += 1


func average_ms() -> float:
	return total_ms / frames if frames > 0 else 0.0


## Frames per second over the counted frames (frames / their total time).
func average_fps() -> float:
	return 1000.0 * frames / total_ms if total_ms > 0.0 else 0.0


## Percent of the counted frames slower than 60 fps.
func over_60_percent() -> float:
	return 100.0 * over_60 / frames if frames > 0 else 0.0


## "frames=N avg_ms=X avg_fps=Y worst_counted_ms=Z over_16_7ms=K (P%)".
func summary() -> String:
	return "frames=%d avg_ms=%.2f avg_fps=%.1f worst_counted_ms=%.1f over_16_7ms=%d (%.1f%%)" % [
			frames, average_ms(), average_fps(), worst_ms, over_60, over_60_percent()]
