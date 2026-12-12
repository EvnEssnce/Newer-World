extends TestCase
## LoginThrottle: failed logins per key within a window lock the key for a
## while. Built by hand (5 failures in 60 s → 60 s lock), not from data/.

var throttle: LoginThrottle


func before_each() -> void:
	throttle = LoginThrottle.create(5, 60.0, 60.0)


func test_a_fresh_key_is_not_locked() -> void:
	assert_eq(throttle.locked_for("peer:2", 0.0), 0.0)


func test_failures_below_the_limit_do_not_lock() -> void:
	for i in 4:
		assert_false(throttle.record_failure("a", float(i)))
	assert_eq(throttle.locked_for("a", 4.0), 0.0)
	assert_eq(throttle.failures("a", 4.0), 4)


func test_the_limit_th_failure_locks_for_the_lockout() -> void:
	for i in 4:
		throttle.record_failure("a", float(i))
	assert_true(throttle.record_failure("a", 10.0))
	assert_almost(throttle.locked_for("a", 10.0), 60.0)
	assert_almost(throttle.locked_for("a", 40.5), 29.5)
	assert_eq(throttle.locked_for("a", 70.0), 0.0)


func test_keys_are_independent() -> void:
	for i in 5:
		throttle.record_failure("a", 0.0)
	assert_true(throttle.locked_for("a", 1.0) > 0.0)
	assert_eq(throttle.locked_for("b", 1.0), 0.0)


func test_failures_older_than_the_window_are_forgotten() -> void:
	for i in 4:
		throttle.record_failure("a", 0.0)
	# 60 s later the first four no longer count.
	assert_false(throttle.record_failure("a", 60.0))
	assert_eq(throttle.failures("a", 60.0), 1)


func test_spread_out_failures_never_lock() -> void:
	for i in 20:
		assert_false(throttle.record_failure("a", i * 15.0), "failure %d" % i)
	# At most 4 within any 60 s.
	assert_eq(throttle.locked_for("a", 300.0), 0.0)


func test_after_a_lock_the_count_starts_again() -> void:
	for i in 5:
		throttle.record_failure("a", 0.0)
	# Lock over at 60; one more failure doesn't lock again at once.
	assert_false(throttle.record_failure("a", 61.0))
	assert_eq(throttle.locked_for("a", 61.0), 0.0)


func test_clear_forgets_failures_and_lock() -> void:
	for i in 5:
		throttle.record_failure("a", 0.0)
	throttle.clear("a")
	assert_eq(throttle.locked_for("a", 1.0), 0.0)
	assert_eq(throttle.failures("a", 1.0), 0)


func test_zero_limit_never_locks() -> void:
	throttle.max_failures = 0
	for i in 50:
		assert_false(throttle.record_failure("a", 0.0))
	assert_eq(throttle.locked_for("a", 0.0), 0.0)


func test_prune_drops_stale_keys_only() -> void:
	throttle.record_failure("old", 0.0)
	throttle.record_failure("new", 100.0)
	for i in 5:
		throttle.record_failure("locked", 90.0)
	throttle.prune(100.0)
	assert_eq(throttle.size(), 2)
	assert_eq(throttle.failures("new", 100.0), 1)
	assert_true(throttle.locked_for("locked", 100.0) > 0.0)
	throttle.prune(200.0)
	assert_eq(throttle.size(), 0)


func test_account_key_ignores_case_and_spaces() -> void:
	assert_eq(LoginThrottle.account_key("  Aldric "), "aldric")
	assert_eq(LoginThrottle.account_key("ALDRIC"), LoginThrottle.account_key("aldric"))


func test_message_rounds_seconds_up() -> void:
	assert_eq(LoginThrottle.message(42.1), "Too many attempts. Try again in 43 s.")
	assert_eq(LoginThrottle.message(0.2), "Too many attempts. Try again in 1 s.")
