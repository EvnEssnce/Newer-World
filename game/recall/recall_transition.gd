class_name RecallTransition
extends RefCounted
## The full-screen veil a long Recall shows on its owner's screen (RecallVeil
## draws it; data/recall.cfg [transition]). Drawing only: nothing here touches
## PlayerState, input or the server. Pure, unit tested (tests/test_recall_transition.gd).
##
## Timeline (all in seconds of the caller's clock, passed in):
## - begin(now): the cast is about to end (the predicted lock has `fade_in` s
##   left): the veil rises from where it is to full over `fade_in` s, then stays
##   full while the server's answer is on its way (at most `wait_max` s).
## - arrived(now): the server said the recall is done: the veil rises to full if
##   it isn't yet (the rest of `fade_in`), holds `hold` s with the town's name
##   while the camera and the ground catch up at the new spot, then fades out
##   over `fade_out` s.
## - abort(now): cancelled, refused, or no answer in time: fades out from
##   where it is (no name), over `fade_out` × its alpha.

enum Phase { IDLE, RISING, ARRIVED, FALLING }

var fade_in := 0.4
var hold := 0.6
var fade_out := 0.9
var wait_max := 2.0

var phase := Phase.IDLE
## Alpha when the current phase started, and when it started.
var _from := 0.0
var _since := 0.0


func _init(fade_in_s := 0.4, hold_s := 0.6, fade_out_s := 0.9, wait_max_s := 2.0) -> void:
	set_timings(fade_in_s, hold_s, fade_out_s, wait_max_s)


## Seconds for each part (negative = 0).
func set_timings(fade_in_s: float, hold_s: float, fade_out_s: float, wait_max_s: float) -> void:
	fade_in = maxf(0.0, fade_in_s)
	hold = maxf(0.0, hold_s)
	fade_out = maxf(0.0, fade_out_s)
	wait_max = maxf(0.0, wait_max_s)


## Whether a recall whose cast spot is `distance` m (horizontally) from the
## town it goes to gets the veil. `threshold` < 0 = never; 0 = every recall.
static func should_show(distance: float, threshold: float) -> bool:
	return threshold >= 0.0 and distance >= threshold


## Horizontal distance between two points (heights don't count, like
## RecallRules.nearest_town).
static func horizontal_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Smoothstep of a linear 0..1 alpha (what the veil draws).
static func eased(alpha: float) -> float:
	var a := clampf(alpha, 0.0, 1.0)
	return a * a * (3.0 - 2.0 * a)


func begin(now: float) -> void:
	if phase == Phase.RISING or phase == Phase.ARRIVED:
		return
	_from = alpha(now)
	_since = now
	phase = Phase.RISING


func arrived(now: float) -> void:
	if phase == Phase.ARRIVED:
		return
	_from = alpha(now)
	_since = now
	phase = Phase.ARRIVED


func abort(now: float) -> void:
	if phase == Phase.IDLE or phase == Phase.FALLING:
		return
	_from = alpha(now)
	_since = now
	phase = Phase.FALLING


## The veil's linear alpha (0..1) at `now`.
func alpha(now: float) -> float:
	var t := maxf(0.0, now - _since)
	match phase:
		Phase.RISING:
			return _rise(t)
		Phase.ARRIVED:
			var rise := _rise_time()
			if t < rise:
				return _rise(t)
			t -= rise + hold
			if t <= 0.0:
				return 1.0
			return 0.0 if fade_out <= 0.0 else clampf(1.0 - t / fade_out, 0.0, 1.0)
		Phase.FALLING:
			return 0.0 if fade_out <= 0.0 else clampf(_from - t / fade_out, 0.0, 1.0)
	return 0.0


## The town name's alpha: with the veil once the recall is done, else 0.
func name_alpha(now: float) -> float:
	return alpha(now) if phase == Phase.ARRIVED else 0.0


## True once a rising veil has waited `wait_max` s at full for the server's
## answer (the caller then aborts).
func waited_too_long(now: float) -> bool:
	return phase == Phase.RISING and now - _since > _rise_time() + wait_max


## Updates the phase to IDLE once the veil is gone; true while it shows.
func update(now: float) -> bool:
	if phase == Phase.IDLE:
		return false
	if (phase == Phase.ARRIVED or phase == Phase.FALLING) and alpha(now) <= 0.0 \
			and now > _since:
		phase = Phase.IDLE
		return false
	return true


## Seconds to rise from `_from` to full.
func _rise_time() -> float:
	return fade_in * (1.0 - _from)


func _rise(t: float) -> float:
	var rise := _rise_time()
	if rise <= 0.0:
		return 1.0
	return clampf(_from + (1.0 - _from) * t / rise, 0.0, 1.0)
