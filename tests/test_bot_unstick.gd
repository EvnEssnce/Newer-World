extends TestCase
## BotUnstick: a bot walking into a collider sidesteps past it.

const TICK := 50

var unstick: BotUnstick
var now := 0


func before_each() -> void:
	unstick = BotUnstick.new()
	now = 0


## Calls step every TICK ms up to `until` (ms) at `position`; the last move.
func _walk_until(until: int, position: Vector2, wanted: Vector2) -> Vector2:
	var move := Vector2.ZERO
	while now <= until:
		move = unstick.step(now, position, wanted)
		now += TICK
	return move


func test_walking_freely_is_left_alone() -> void:
	var position := Vector2.ZERO
	for i in 60:
		assert_eq(unstick.step(i * TICK, position, Vector2(0, 1)), Vector2(0, 1))
		position += Vector2(0, 0.3)
	assert_eq(unstick.sidesteps, 0)


func test_stuck_in_place_sidesteps_then_walks_on() -> void:
	var wanted := Vector2(0, 1)
	assert_eq(_walk_until(BotUnstick.STUCK_MS - TICK, Vector2(0.1, 0), wanted), wanted)
	assert_eq(unstick.sidesteps, 0)
	var side := _walk_until(BotUnstick.STUCK_MS, Vector2(0.1, 0), wanted)
	assert_true(absf(side.dot(wanted)) < 0.001, "sideways")
	assert_true(absf(side.length() - 1.0) < 0.001)
	assert_eq(unstick.sidesteps, 1)
	var started := now - TICK
	assert_eq(_walk_until(started + BotUnstick.SIDESTEP_MS - TICK, Vector2(1, 0), wanted), side,
			"keeps the sidestep")
	assert_eq(_walk_until(started + BotUnstick.SIDESTEP_MS, Vector2(1.5, 0), wanted), wanted,
			"then walks on")


func test_the_side_alternates() -> void:
	var wanted := Vector2(1, 0)
	var first := _walk_until(BotUnstick.STUCK_MS, Vector2.ZERO, wanted)
	assert_eq(unstick.sidesteps, 1)
	var second := Vector2.ZERO
	while unstick.sidesteps < 2 and now < 5000:
		second = unstick.step(now, Vector2.ZERO, wanted)
		now += TICK
	assert_eq(unstick.sidesteps, 2)
	assert_true(first.dot(second) < -0.99, "the other way")


func test_standing_still_resets() -> void:
	var wanted := Vector2(0, 1)
	_walk_until(BotUnstick.STUCK_MS - 2 * TICK, Vector2.ZERO, wanted)
	assert_eq(unstick.step(now, Vector2.ZERO, Vector2.ZERO), Vector2.ZERO)
	now += TICK
	assert_eq(_walk_until(now + BotUnstick.STUCK_MS - TICK, Vector2.ZERO, wanted), wanted,
			"a new walk starts its own wait")
	assert_eq(unstick.sidesteps, 0)


func test_a_pause_between_calls_starts_a_new_walk() -> void:
	var wanted := Vector2(0, 1)
	_walk_until(BotUnstick.STUCK_MS - 2 * TICK, Vector2.ZERO, wanted)
	now += BotUnstick.GAP_MS + 1
	assert_eq(_walk_until(now + BotUnstick.STUCK_MS - TICK, Vector2.ZERO, wanted), wanted,
			"its own wait from the new start")
	assert_eq(unstick.sidesteps, 0)
