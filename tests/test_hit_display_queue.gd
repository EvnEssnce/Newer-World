extends TestCase
## HitDisplayQueue: when a hit event's drawing shows (others' hits wait for the
## render clock to reach their tick, capped).


func test_only_others_hits_wait_and_only_when_on() -> void:
	assert_true(HitDisplayQueue.waits(5, 3, true), "a remote player's hit")
	assert_true(HitDisplayQueue.waits(-2, 3, true), "an enemy's hit")
	assert_false(HitDisplayQueue.waits(3, 3, true), "the local player's own hit")
	assert_false(HitDisplayQueue.waits(5, 3, false), "sync off")


func test_due_once_the_render_clock_reaches_the_tick() -> void:
	assert_false(HitDisplayQueue.is_due(100, 94.0, 0.0, 0.3))
	assert_false(HitDisplayQueue.is_due(100, 99.9, 0.05, 0.3))
	assert_true(HitDisplayQueue.is_due(100, 100.0, 0.05, 0.3))
	assert_true(HitDisplayQueue.is_due(100, 103.5, 0.0, 0.3), "already past it")


func test_due_at_the_cap_or_without_a_clock() -> void:
	assert_true(HitDisplayQueue.is_due(100, 50.0, 0.3, 0.3), "waited the cap")
	assert_false(HitDisplayQueue.is_due(100, 50.0, 0.29, 0.3))
	assert_true(HitDisplayQueue.is_due(100, -1.0, 0.0, 0.3), "no render clock yet")
	assert_true(HitDisplayQueue.is_due(100, 50.0, 0.0, 0.0), "cap 0 = never wait")


func test_show_on_arrival() -> void:
	assert_true(HitDisplayQueue.show_on_arrival(3, 3, true, 100, 90.0, 0.3), "own hit")
	assert_true(HitDisplayQueue.show_on_arrival(5, 3, false, 100, 90.0, 0.3), "sync off")
	assert_false(HitDisplayQueue.show_on_arrival(5, 3, true, 100, 90.0, 0.3), "remote, clock behind")
	assert_true(HitDisplayQueue.show_on_arrival(5, 3, true, 100, 100.0, 0.3), "remote, clock there")


func test_take_due_in_arrival_order_and_keeps_the_rest() -> void:
	var q := HitDisplayQueue.new()
	q.add(5, 7, 40.0, 1, 100)
	q.add(-2, 3, 12.0, 1, 106)
	q.add(5, -4, 30.0, 2, 101)
	var due := q.take_due(101.0, 1.0 / 60.0, 0.3)
	assert_eq(due.size(), 2)
	assert_eq(due[0].tick, 100)
	assert_eq(due[0].target_id, 7)
	assert_eq(due[0].damage, 40.0)
	assert_eq(due[1].tick, 101)
	assert_eq(due[1].result, 2)
	assert_eq(q.size(), 1)
	assert_eq(q.take_due(105.0, 1.0 / 60.0, 0.3).size(), 0, "still behind")
	var last := q.take_due(106.0, 1.0 / 60.0, 0.3)
	assert_eq(last.size(), 1)
	assert_eq(last[0].attacker_id, -2)
	assert_eq(q.size(), 0)


func test_waits_add_up_to_the_cap() -> void:
	var q := HitDisplayQueue.new()
	q.add(5, 7, 40.0, 1, 1000)
	for i in 2:
		assert_eq(q.take_due(10.0, 0.1, 0.3).size(), 0)
	var due := q.take_due(10.0, 0.1, 0.3)
	assert_eq(due.size(), 1, "out after 3 frames of 0.1 s = the 0.3 s cap")
	assert_almost(due[0].waited, 0.3)
