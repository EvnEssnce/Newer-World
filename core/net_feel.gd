class_name NetFeel
extends RefCounted
## How smooth a connection looks on one client, counted for its SUMMARY
## net_feel line (bots only): how often other players and enemies are drawn past
## their newest snapshot (gap) or have stopped there waiting for the next one
## (held), how often one jumps instead of moving on (pops), and how often the
## render clock runs backwards or jumps. Pure, unit tested
## (tests/test_net_feel.gd); it changes nothing in the game.

## Meters a body may land from where its last speed would have put it in one
## frame before that's a pop you'd notice.
const POP_DISTANCE := 0.15
## Meters in one frame that are a teleport or respawn, not a pop.
const TELEPORT_DISTANCE := 3.0
## Seconds the render clock may move more than the frame took.
const CLOCK_JUMP := 0.03

var body_frames := 0
var gap_frames := 0
var held_frames := 0
var pops := 0
## The biggest pop, meters.
var worst_pop := 0.0
## The pops as a body's snapshots came again after a gap: the connection's
## doing (the rest are dashes, shoves and the like).
var gap_pops := 0
var worst_gap_pop := 0.0
var clock_back := 0
var clock_jumps := 0

var _bodies: Dictionary[int, Array] = {}  # id -> [position, velocity, in a gap] last frame


## One drawn body this frame: where it is, and how far past its newest sample
## the render clock is (seconds, 0 or less = none), of which `max_ahead` is
## drawn on.
func note_body(id: int, at: Vector3, ahead: float, max_ahead: float, delta: float) -> void:
	if delta <= 0.0:
		return
	body_frames += 1
	if ahead > 0.0:
		gap_frames += 1
	if ahead > max_ahead:
		held_frames += 1
	var velocity := Vector3.ZERO
	if _bodies.has(id):
		var last: Array = _bodies[id]
		var moved: Vector3 = at - last[0]
		velocity = moved / delta
		var off: float = (moved - last[1] * delta).length()
		if moved.length() >= TELEPORT_DISTANCE:
			velocity = Vector3.ZERO
		elif off > POP_DISTANCE and moved.length() > POP_DISTANCE:
			pops += 1
			worst_pop = maxf(worst_pop, off)
			if last[2]:
				gap_pops += 1
				worst_gap_pop = maxf(worst_gap_pop, off)
			velocity = last[1]  # one jump is one pop, not a second as it ends
	_bodies[id] = [at, velocity, ahead > 0.0]


## Forgets a body out of view (it comes back somewhere else).
func forget(id: int) -> void:
	_bodies.erase(id)


## The render clock moved by `step` s in a frame of `delta` s.
func note_clock(step: float, delta: float) -> void:
	if step < 0.0:
		clock_back += 1
	elif step - delta > CLOCK_JUMP:
		clock_jumps += 1


func summary() -> String:
	return "body_frames=%d gap=%.2f%% held=%.2f%% pops=%d worst_pop=%.2f gap_pops=%d worst_gap_pop=%.2f clock_back=%d clock_jumps=%d" % [
			body_frames, 100.0 * gap_frames / maxi(1, body_frames),
			100.0 * held_frames / maxi(1, body_frames), pops, worst_pop, gap_pops, worst_gap_pop, clock_back, clock_jumps]
