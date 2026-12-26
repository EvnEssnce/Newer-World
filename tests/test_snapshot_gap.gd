extends TestCase
## SnapshotGap: drawing past the newest sample (a skipped or lost snapshot).


func test_velocity_between_two_samples() -> void:
	assert_eq(SnapshotGap.velocity(1.0, Vector3.ZERO, 1.5, Vector3(2, 0, 1)), Vector3(4, 0, 2))


func test_no_velocity_from_samples_out_of_order() -> void:
	assert_eq(SnapshotGap.velocity(1.0, Vector3.ZERO, 1.0, Vector3(2, 0, 0)), Vector3.ZERO)
	assert_eq(SnapshotGap.velocity(2.0, Vector3.ZERO, 1.0, Vector3(2, 0, 0)), Vector3.ZERO)


func test_carries_on_then_holds_at_the_limit() -> void:
	var v := Vector3(4, 0, 0)
	assert_eq(SnapshotGap.position(1.0, Vector3.ZERO, v, 1.05, 0.1, 20.0), Vector3(0.2, 0, 0))
	assert_eq(SnapshotGap.position(1.0, Vector3.ZERO, v, 1.5, 0.1, 20.0), Vector3(0.4, 0, 0), "0.1 s at most")
	assert_eq(SnapshotGap.position(1.0, Vector3.ZERO, v, 0.9, 0.1, 20.0), Vector3.ZERO, "not yet past it")
	assert_eq(SnapshotGap.position(1.0, Vector3.ZERO, v, 1.5, 0.0, 20.0), Vector3.ZERO, "0: held")


func test_too_fast_is_held() -> void:
	assert_eq(SnapshotGap.position(1.0, Vector3.ZERO, Vector3(500, 0, 0), 1.05, 0.1, 20.0), Vector3.ZERO,
			"a respawn between the samples doesn't fling it")


func test_a_swing_goes_on_through_a_gap() -> void:
	assert_almost(SnapshotGap.attack_tick(1.0, 10.0, 1.05, 0.1, 40, 60.0), 13.0, 0.001)
	assert_almost(SnapshotGap.attack_tick(1.0, 10.0, 2.0, 0.1, 40, 60.0), 16.0, 0.001, "for 0.1 s at most")
	assert_almost(SnapshotGap.attack_tick(1.0, 38.0, 1.1, 0.1, 40, 60.0), 39.0, 0.001, "not past its end")
	assert_almost(SnapshotGap.attack_tick(1.0, -1.0, 1.1, 0.1, 40, 60.0), -1.0, 0.001, "not attacking")
