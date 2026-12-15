extends TestCase
## LaunchPose: a launched body tips back with its height, holds face up as it
## falls, eases back to its usual lean on landing; a push along the ground
## keeps the usual lean. Params built by hand.

const REST := 0.4
const DT := 1.0 / 60.0

var p: LaunchPose.Params
var pose: LaunchPose


func before_each() -> void:
	p = LaunchPose.Params.new()
	p.max_tilt = deg_to_rad(80.0)
	p.full_height = 1.2
	p.start_height = 0.2
	p.ease_back = 0.4
	pose = LaunchPose.new()


func test_ground_push_keeps_the_usual_lean() -> void:
	for i in 30:
		assert_almost(pose.step(DT, true, 0.1 * (i % 2), REST, p), REST)
	assert_false(pose.launched)
	assert_almost(pose.step(DT, false, 0.0, 0.0, p), 0.0)


func test_air_tilt_grows_from_rest_to_max_with_height() -> void:
	assert_almost(LaunchPose.air_tilt(0.2, REST, p), REST)
	assert_almost(LaunchPose.air_tilt(0.7, REST, p), lerpf(REST, p.max_tilt, 0.5))
	assert_almost(LaunchPose.air_tilt(1.2, REST, p), p.max_tilt)
	assert_almost(LaunchPose.air_tilt(5.0, REST, p), p.max_tilt)
	p.full_height = p.start_height  # no span: full at once
	assert_almost(LaunchPose.air_tilt(0.3, REST, p), p.max_tilt)


func test_rising_then_falling_holds_the_highest_tilt() -> void:
	var t1 := pose.step(DT, true, 0.5, REST, p)
	var t2 := pose.step(DT, true, 1.5, REST, p)
	assert_true(pose.launched)
	assert_true(t2 > t1)
	assert_almost(t2, p.max_tilt)
	# Falling (the push may already be over): still face up.
	assert_almost(pose.step(DT, false, 0.6, REST, p), p.max_tilt)
	assert_almost(pose.step(DT, true, 0.3, REST, p), p.max_tilt)


func test_landing_eases_back_to_rest() -> void:
	pose.step(DT, true, 1.5, REST, p)
	var landed := pose.step(DT, true, 0.0, REST, p)  # first frame down: 0 s
	assert_almost(landed, p.max_tilt)
	var mid := 0.0
	for i in 12:  # 0.2 s: halfway, smoothstep = 0.5
		mid = pose.step(1.0 / 60.0, true, 0.0, REST, p)
	assert_almost(mid, lerpf(p.max_tilt, REST, 0.5), 0.01)
	for i in 20:
		pose.step(DT, false, 0.0, 0.0, p)
	assert_false(pose.launched)
	assert_almost(pose.step(DT, false, 0.0, 0.0, p), 0.0)


func test_eased_is_smooth_and_clamped() -> void:
	assert_almost(LaunchPose.eased(1.0, 0.0, 0.0, p), 1.0)
	assert_almost(LaunchPose.eased(1.0, 0.0, 0.2, p), 0.5)
	assert_almost(LaunchPose.eased(1.0, 0.0, 1.0, p), 0.0)
	p.ease_back = 0.0
	assert_almost(LaunchPose.eased(1.0, 0.25, 0.0, p), 0.25)


func test_reset_forgets_a_launch() -> void:
	pose.step(DT, true, 1.0, REST, p)
	pose.reset()
	assert_false(pose.launched)
	assert_almost(pose.step(DT, false, 0.0, REST, p), REST)


func test_not_moved_and_never_launched_is_not_a_launch() -> void:
	# High above the ground but not pushed (walked off a ledge): no pose.
	assert_almost(pose.step(DT, false, 3.0, REST, p), REST)
	assert_false(pose.launched)
