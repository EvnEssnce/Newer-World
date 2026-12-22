extends TestCase
## RemoteGlide: easing a body to where it is after a gap in its snapshots.


func test_follows_exactly_while_snapshots_come() -> void:
	var glide := RemoteGlide.new(0.12, 2.0)
	for i in 10:
		var at := Vector3(i * 0.1, 0, 0)
		assert_eq(glide.step(at, i * 0.016, i * 0.016 + 0.05), at)


func test_glides_after_a_gap() -> void:
	var glide := RemoteGlide.new(0.12, 2.0)
	glide.step(Vector3.ZERO, 1.0, 1.05)
	glide.step(Vector3.ZERO, 1.1, 1.05)  # past its newest sample: held
	var first := glide.step(Vector3(1, 0, 0), 1.116, 1.3)
	assert_true(first.x < 0.4, "still near where it was drawn: %s" % first)
	var at := first
	for i in 20:
		var next := glide.step(Vector3(1, 0, 0), 1.132 + i * 0.016, 1.3 + i * 0.016)
		assert_true(next.x >= at.x)
		at = next
	assert_almost(at.x, 1.0, 0.01)


func test_too_far_is_there_at_once() -> void:
	var glide := RemoteGlide.new(0.12, 2.0)
	glide.step(Vector3.ZERO, 1.1, 1.05)
	assert_eq(glide.step(Vector3(5, 0, 0), 1.116, 1.3), Vector3(5, 0, 0))


func test_a_jump_without_a_gap_is_left_alone() -> void:
	var glide := RemoteGlide.new(0.12, 2.0)
	glide.step(Vector3.ZERO, 1.0, 1.05)
	assert_eq(glide.step(Vector3(1, 0, 0), 1.016, 1.1), Vector3(1, 0, 0), "a dash or blink")
