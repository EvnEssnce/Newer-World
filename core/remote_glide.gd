class_name RemoteGlide
extends RefCounted
## Client: another player or an enemy whose snapshots stopped for a moment (a
## lost packet, a Wi-Fi hiccup) was drawn on along its last course and then
## held (SnapshotGap); when they come again it's really somewhere else. It
## glides there over a moment instead of popping. Drawing only. Pure, unit
## tested (tests/test_remote_glide.gd).

var _smoothing: CorrectionSmoothing
var _last_at := Vector3.ZERO
var _last_time := -1.0
## The newest sample when it was last drawn past it, or -1.
var _gap_sample := -1.0


## `time`: seconds of the glide (0 = off). `max_distance`: meters; further than
## that (a respawn, a teleport) it's there at once.
func _init(time := 0.12, max_distance := 2.0) -> void:
	_smoothing = CorrectionSmoothing.new(time, max_distance)


## Where to draw it at `render_time`, with `at` where its samples put it and
## `newest` its newest sample's time.
func step(at: Vector3, render_time: float, newest: float) -> Vector3:
	var passed := maxf(0.0, render_time - _last_time) if _last_time >= 0.0 else 0.0
	if _gap_sample >= 0.0 and newest > _gap_sample:
		_smoothing.add_jump(at - _last_at)
	_gap_sample = newest if render_time > newest else -1.0
	_last_at = at
	_last_time = render_time
	return at + _smoothing.step(passed)
