class_name LaunchPose
extends RefCounted
## LaunchPose: how far a body launched upward (a forced move with height:
## Rising Cut, Meteor Drop) is drawn tipped back, face up, while it rises and
## falls, then eased back to its usual lean on landing. Client drawing only:
## the caller works out, from what it already draws, whether the body is being
## moved (staggered or forced) and how high it is above the ground; nothing
## new is sent and no sim state is touched. A push along the ground (no
## height) never reaches `start_height`, so it keeps the usual stagger lean.
## Pure: tuning in data/animations.cfg [launch_pose], `tuned()`.

## Tuning: radians and metres and seconds (converted from the file's degrees).
class Params:
	## The tilt back at `full_height` and above (radians).
	var max_tilt := deg_to_rad(70.0)
	## Height above the ground (m) at which the tilt reaches max_tilt.
	var full_height := 1.0
	## Height above the ground (m) a moved body must pass to count as launched.
	var start_height := 0.3
	## Seconds from landing back to the usual lean.
	var ease_back := 0.35

## The tilt the pose is easing back from (held from the launch's highest).
var held := 0.0
## True from the launch until the ease back after landing ends.
var launched := false
## Seconds since it landed (-1 while in the air or not launched).
var landed_for := -1.0


static var _tuned: Params
static var _tuned_version := -1


## The live tuning (rebuilt when Tuning.version moves).
static func tuned() -> Params:
	if _tuned == null or _tuned_version != Tuning.version:
		_tuned_version = Tuning.version
		_tuned = Params.new()
		_tuned.max_tilt = deg_to_rad(float(Tuning.get_value("animations", "launch_pose", "max_tilt")))
		_tuned.full_height = float(Tuning.get_value("animations", "launch_pose", "full_height"))
		_tuned.start_height = float(Tuning.get_value("animations", "launch_pose", "start_height"))
		_tuned.ease_back = float(Tuning.get_value("animations", "launch_pose", "ease_back"))
	return _tuned


## The tilt in the air at `height` m above the ground: from `rest` (the usual
## lean) at start_height to max_tilt at full_height.
static func air_tilt(height: float, rest: float, p: Params) -> float:
	var span := p.full_height - p.start_height
	var w := 1.0 if span <= 0.0 else clampf((height - p.start_height) / span, 0.0, 1.0)
	return lerpf(rest, p.max_tilt, w)


## After landing: from `from` to `rest` over ease_back seconds (smoothstep).
static func eased(from: float, rest: float, since_landed: float, p: Params) -> float:
	if p.ease_back <= 0.0:
		return rest
	var w := clampf(since_landed / p.ease_back, 0.0, 1.0)
	return lerpf(from, rest, w * w * (3.0 - 2.0 * w))


## One drawn frame: `moved` = staggered or forcibly moved, `height` = the
## drawn body's height above the ground (m), `rest` = the tilt it would show
## without a launch (the stagger lean, or 0). Returns the tilt to draw
## (radians, positive = back): `rest` itself unless a launch shows. Once
## launched it holds until the height drops to start_height, moved or not.
func step(delta: float, moved: bool, height: float, rest: float, p: Params) -> float:
	# Once launched it stays launched until it comes down, even if the push
	# (or stagger) ends first.
	if (moved or (launched and landed_for < 0.0)) and height > p.start_height:
		var tilt := air_tilt(height, rest, p)
		# Hold the highest tilt reached: falling stays face up.
		held = tilt if not launched or landed_for >= 0.0 else maxf(held, tilt)
		launched = true
		landed_for = -1.0
		return held
	if not launched:
		return rest
	# The first frame on the ground is 0 s since landing.
	landed_for = 0.0 if landed_for < 0.0 else landed_for + delta
	if landed_for >= p.ease_back:
		reset()
		return rest
	return eased(held, rest, landed_for, p)


## Forget any launch (death, respawn: the dead pose wins).
func reset() -> void:
	held = 0.0
	launched = false
	landed_for = -1.0
