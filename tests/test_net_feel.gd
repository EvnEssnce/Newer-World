extends TestCase
## NetFeel: counting how smooth others look (SUMMARY net_feel).


func test_steady_movement_has_no_pops() -> void:
	var feel := NetFeel.new()
	for i in 30:
		feel.note_body(1, Vector3(i * 0.1, 0, 0), -0.05, 0.1, 0.016)
	assert_eq(feel.pops, 0)
	assert_eq(feel.gap_frames, 0)
	assert_eq(feel.body_frames, 30)


func test_one_jump_is_one_pop() -> void:
	var feel := NetFeel.new()
	for i in 5:
		feel.note_body(1, Vector3(i * 0.1, 0, 0), 0.05, 0.1, 0.016)
	for i in 5:
		feel.note_body(1, Vector3(1.0 + i * 0.1, 0, 0), 0.2, 0.1, 0.016)
	assert_eq([feel.pops, feel.gap_pops], [1, 1])
	assert_eq(feel.gap_frames, 10)
	assert_eq(feel.held_frames, 5)


func test_a_respawn_or_a_return_to_view_is_no_pop() -> void:
	var feel := NetFeel.new()
	feel.note_body(1, Vector3.ZERO, 0.0, 0.1, 0.016)
	feel.note_body(1, Vector3(20, 0, 0), 0.0, 0.1, 0.016)
	feel.note_body(1, Vector3(20, 0, 0), 0.0, 0.1, 0.016)
	feel.forget(1)
	feel.note_body(1, Vector3(22, 0, 0), 0.0, 0.1, 0.016)
	assert_eq(feel.pops, 0)


func test_clock_steps() -> void:
	var feel := NetFeel.new()
	feel.note_clock(0.016, 0.016)
	feel.note_clock(-0.01, 0.016)
	feel.note_clock(0.2, 0.016)
	assert_eq([feel.clock_back, feel.clock_jumps], [1, 1])
