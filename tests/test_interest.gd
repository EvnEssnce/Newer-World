extends TestCase
## Interest: who sees what (radius, hysteresis, always-visible ids, off).

var interest: Interest


func before_each() -> void:
	interest = Interest.new(20.0, 25.0)


func test_only_entities_within_the_enter_radius() -> void:
	var seen := interest.update(1, Vector3.ZERO, {2: Vector3(10, 0, 0), 3: Vector3(30, 0, 0), -1: Vector3(0, 0, -19)})
	assert_eq(seen, [2, -1] as Array[int])


func test_distance_is_horizontal() -> void:
	var seen := interest.update(1, Vector3.ZERO, {2: Vector3(10, 50, 0)})
	assert_eq(seen, [2] as Array[int], "height doesn't count")


func test_stays_in_view_until_past_the_exit_radius() -> void:
	interest.update(1, Vector3.ZERO, {2: Vector3(19, 0, 0)})
	assert_eq(interest.update(1, Vector3.ZERO, {2: Vector3(24, 0, 0)}), [2] as Array[int], "inside the margin")
	assert_eq(interest.update(1, Vector3.ZERO, {2: Vector3(26, 0, 0)}), [] as Array[int], "past it: gone")
	assert_eq(interest.update(1, Vector3.ZERO, {2: Vector3(24, 0, 0)}), [] as Array[int],
			"must come back within the enter radius")
	assert_eq(interest.update(1, Vector3.ZERO, {2: Vector3(20, 0, 0)}), [2] as Array[int])


func test_always_visible_ids() -> void:
	var seen := interest.update(1, Vector3.ZERO, {1: Vector3.ZERO, 5: Vector3(500, 0, 0)}, [1, 5])
	assert_eq(seen, [1, 5] as Array[int], "itself and its party, however far")


func test_each_viewer_has_its_own_view() -> void:
	interest.update(1, Vector3.ZERO, {3: Vector3(19, 0, 0)})
	assert_true(interest.sees(1, 3))
	assert_false(interest.sees(2, 3))
	assert_eq(interest.update(2, Vector3.ZERO, {3: Vector3(24, 0, 0)}), [] as Array[int],
			"viewer 2 never had it in view: the enter radius applies")
	interest.forget(1)
	assert_false(interest.sees(1, 3))


func test_zero_radius_means_off() -> void:
	interest = Interest.new(0.0, 0.0)
	assert_eq(interest.update(1, Vector3.ZERO, {2: Vector3(9999, 0, 0)}), [2] as Array[int])


func test_nothing_in_range_is_left_out() -> void:
	var many := {1: Vector3.ZERO}
	for i in 20:
		many[i + 2] = Vector3(i * 0.2, 0, 0)
		many[-i - 1] = Vector3(0, 0, i * 0.2)
	assert_eq(interest.update(1, Vector3.ZERO, many, [1]).size(), 41, "20 players and 20 enemies a few metres away")


# --- Rotation (pick) ---

## A crowd: viewer 1 at the origin, players 2..(players+1) and enemies
## -1..-enemies along a line, 1 m apart; entry sizes like the real ones.
func _crowd(players: int, enemies: int) -> Dictionary:
	var positions := {1: Vector3.ZERO}
	for i in players:
		positions[i + 2] = Vector3(i + 1, 0, 0)
	for i in enemies:
		positions[-i - 1] = Vector3(0, 0, i + 1)
	return positions


func _sizes(positions: Dictionary) -> Dictionary:
	var sizes := {}
	for id: int in positions:
		sizes[id] = 220 if id == 1 else (160 if id > 0 else 45)
	return sizes


func _rotating(players := 2, enemies := 3, skipped := 2) -> Interest:
	var view := Interest.new(50.0, 60.0)
	view.set_rotation(players, enemies, skipped)
	return view


## Bytes of a pick: headers + carried entries + 5 per skipped id.
func _bytes(pick: Interest.Pick, sizes: Dictionary, fixed: int) -> int:
	var total := fixed
	for id in pick.carried:
		total += sizes[id]
	return total + 5 * pick.skipped.size()


func test_everything_rides_when_it_fits() -> void:
	var view := _rotating()
	var positions := _crowd(3, 3)
	var ids := view.update(1, Vector3.ZERO, positions, [1])
	var pick := view.pick(1, Vector3.ZERO, ids, positions, _sizes(positions), {}, 10, 1360, [1])
	assert_eq(pick.carried, ids)
	assert_eq(pick.skipped, [] as Array[int])
	assert_eq(view.last_skipped, 0)
	positions = _crowd(30, 0)
	ids = view.update(1, Vector3.ZERO, positions, [1])
	pick = view.pick(1, Vector3.ZERO, ids, positions, _sizes(positions), {}, 10, 0, [1])
	assert_eq(pick.skipped.size(), 0, "budget 0: off")


func test_a_crowd_rotates_within_the_budget_and_everyone_stays_in_view() -> void:
	var view := _rotating()
	var positions := _crowd(19, 0)  # 20 players within 20 m
	var sizes := _sizes(positions)
	var ids := view.update(1, Vector3.ZERO, positions, [1])
	for snapshot in 12:
		var pick := view.pick(1, Vector3.ZERO, ids, positions, sizes, {}, 10, 1360, [1])
		assert_eq(pick.carried.size() + pick.skipped.size(), 20, "every one carried or listed")
		assert_true(pick.carried.has(1), "itself every time")
		assert_true(_bytes(pick, sizes, 10) <= 1360, "snapshot %d within the budget" % snapshot)
		for id in ids:
			assert_true(view.sees(1, id), "in view whether carried or not")


func test_everyone_is_updated_within_a_few_snapshots() -> void:
	var view := _rotating()
	var positions := _crowd(19, 0)
	var ids := view.update(1, Vector3.ZERO, positions, [1])
	var carried := {}
	for snapshot in 12:
		var pick := view.pick(1, Vector3.ZERO, ids, positions, _sizes(positions), {}, 10, 1360, [1])
		for id in pick.carried:
			carried[id] = carried.get(id, 0) + 1
	for id in ids:
		assert_true(carried.get(id, 0) >= 3, "%d carried in 3+ of 12 snapshots" % id)
	assert_true(view.longest_wait <= 3, "nobody waited more than 3 in a row (%d)" % view.longest_wait)


func test_rotation_is_fair() -> void:
	var view := _rotating(0, 0, 0)
	var positions := _crowd(9, 0)
	var ids := view.update(1, Vector3.ZERO, positions, [1])
	# Room for itself and 3 others a snapshot (and the skipped ids).
	var counts := {}
	for snapshot in 30:
		var pick := view.pick(1, Vector3.ZERO, ids, positions, _sizes(positions), {}, 0, 220 + 3 * 160 + 6 * 5, [1])
		assert_eq(pick.carried.size(), 4)
		for id in pick.carried:
			counts[id] = counts.get(id, 0) + 1
	for id in ids:
		if id != 1:
			assert_eq(counts[id], 10, "9 others, 3 a snapshot: each every 3rd")


func test_nearest_ride_every_snapshot_and_overdue_ones_come_first() -> void:
	var view := _rotating(2, 1, 2)
	var positions := _crowd(8, 4)
	var sizes := _sizes(positions)
	var ids := view.update(1, Vector3.ZERO, positions, [1])
	var budget := 220 + 4 * 160 + 2 * 45 + 9 * 5
	view.pick(1, Vector3.ZERO, ids, positions, sizes, {}, 0, 100000, [1])  # all sent once
	var near_waits := 0
	for snapshot in 9:
		var pick := view.pick(1, Vector3.ZERO, ids, positions, sizes, {}, 0, budget, [1])
		if not (pick.carried.has(2) and pick.carried.has(3) and pick.carried.has(-1)):
			near_waits += 1
		assert_true(view.longest_wait <= 2, "nothing waits past max_skipped when the budget allows")
	assert_true(near_waits < 9, "the nearest ride most snapshots")
	for id in ids:
		assert_true(view.wait_of(1, id) <= 2)


func test_party_rides_every_snapshot_past_the_budget() -> void:
	var view := _rotating()
	var positions := _crowd(10, 0)
	positions[90] = Vector3(500, 0, 0)
	var sizes := _sizes(positions)
	sizes[90] = 160
	var ids := view.update(1, Vector3.ZERO, positions, [1, 90])
	for snapshot in 5:
		var pick := view.pick(1, Vector3.ZERO, ids, positions, sizes, {}, 0, 300, [1, 90])
		assert_true(pick.carried.has(1) and pick.carried.has(90), "itself and its far party member")
		assert_eq(pick.carried.size(), 2, "no room for anyone else")


func test_new_ones_come_first_so_the_client_can_draw_them() -> void:
	var view := _rotating(0, 0, 0)
	var positions := _crowd(6, 0)
	var sizes := _sizes(positions)
	var ids := view.update(1, Vector3.ZERO, positions, [1])
	view.pick(1, Vector3.ZERO, ids, positions, sizes, {}, 0, 100000, [1])
	view.pick(1, Vector3.ZERO, ids, positions, sizes, {}, 0, 220 + 160 + 7 * 5, [1])
	positions[50] = Vector3(40, 0, 0)  # far, but new
	sizes[50] = 160
	ids = view.update(1, Vector3.ZERO, positions, [1])
	var pick := view.pick(1, Vector3.ZERO, ids, positions, sizes, {}, 0, 220 + 160 + 7 * 5, [1])
	assert_eq(pick.carried, [1, 50] as Array[int])


func test_skipped_ids_count_toward_the_budget() -> void:
	var view := _rotating(0, 0, 0)
	var positions := _crowd(4, 0)
	var sizes := _sizes(positions)
	var ids := view.update(1, Vector3.ZERO, positions, [1])
	var skip := {2: 50, 3: 50, 4: 50, 5: 50}
	# Itself 220 + one other 160 + three skipped ids at 50 = 530.
	var pick := view.pick(1, Vector3.ZERO, ids, positions, sizes, skip, 0, 530, [1])
	assert_eq(pick.carried.size(), 2)
	pick = view.pick(1, Vector3.ZERO, ids, positions, sizes, skip, 0, 529, [1])
	assert_eq(pick.carried, [1] as Array[int], "a byte short: just itself")


func test_smaller_entries_fill_what_a_big_one_leaves() -> void:
	var view := _rotating(0, 0, 0)
	var positions := {1: Vector3.ZERO, 2: Vector3(1, 0, 0), -1: Vector3(2, 0, 0)}
	var sizes := _sizes(positions)
	var ids := view.update(1, Vector3.ZERO, positions, [1])
	var pick := view.pick(1, Vector3.ZERO, ids, positions, sizes, {}, 0, 220 + 45 + 5, [1])
	assert_eq(pick.carried, [1, -1] as Array[int], "the player doesn't fit, the enemy does")
	assert_eq(pick.skipped, [2] as Array[int])


func test_departures_are_just_no_longer_listed() -> void:
	var view := _rotating(0, 0, 0)
	var positions := _crowd(5, 0)
	var sizes := _sizes(positions)
	var ids := view.update(1, Vector3.ZERO, positions, [1])
	view.pick(1, Vector3.ZERO, ids, positions, sizes, {}, 0, 100000, [1])
	view.pick(1, Vector3.ZERO, ids, positions, sizes, {}, 0, 220 + 160 + 4 * 5, [1])
	positions[6] = Vector3(100, 0, 0)  # walked away
	positions.erase(5)  # left the game
	ids = view.update(1, Vector3.ZERO, positions, [1])
	var pick := view.pick(1, Vector3.ZERO, ids, positions, sizes, {}, 0, 220 + 160 + 4 * 5, [1])
	for id in [5, 6]:
		assert_false(pick.carried.has(id) or pick.skipped.has(id), "%d neither carried nor listed" % id)
		assert_eq(view.wait_of(1, id), 0)
	assert_false(view.sees(1, 6), "events follow the view")


# --- Events (event_recipients) ---

func test_event_reaches_viewers_that_see_an_id() -> void:
	var events := Interest.new(20.0, 25.0, 5.0)
	events.update(1, Vector3.ZERO, {-3: Vector3(10, 0, 0)})
	events.update(2, Vector3(100, 0, 0), {-3: Vector3(10, 0, 0)})
	var viewers := {1: Vector3.ZERO, 2: Vector3(100, 0, 0)}
	assert_eq(events.event_recipients(viewers, [7, -3], Vector3(10, 0, 0)), [1] as Array[int],
			"viewer 1 sees enemy -3; viewer 2 is far and sees neither")


func test_event_always_reaches_the_ids_themselves() -> void:
	var events := Interest.new(20.0, 25.0, 5.0)
	var viewers := {1: Vector3.ZERO, 2: Vector3(500, 0, 0)}
	assert_eq(events.event_recipients(viewers, [2], Vector3.ZERO, 0.0, false), [2] as Array[int],
			"its own event, however far and before any snapshot")


func test_event_by_place_uses_enter_radius_plus_margin_plus_extra() -> void:
	var events := Interest.new(20.0, 25.0, 5.0)
	assert_eq(events.event_radius(), 25.0)
	var viewers := {1: Vector3(24, 30, 0), 2: Vector3(26, 0, 0), 3: Vector3(33, 0, 0)}
	assert_eq(events.event_recipients(viewers, [9], Vector3.ZERO), [1] as Array[int],
			"horizontal distance; 26 m is past 20 + 5")
	assert_eq(events.event_recipients(viewers, [9], Vector3.ZERO, 8.0), [1, 2, 3] as Array[int],
			"a projectile's flight widens it")
	assert_eq(events.event_recipients(viewers, [9], Vector3.ZERO, 0.0, false), [] as Array[int],
			"no place: ids only")


func test_party_member_far_away_gets_events_about_its_ally() -> void:
	var events := Interest.new(20.0, 25.0, 5.0)
	events.update(1, Vector3.ZERO, {1: Vector3.ZERO, 2: Vector3(300, 0, 0)}, [1, 2])
	var viewers := {1: Vector3.ZERO, 2: Vector3(300, 0, 0)}
	assert_eq(events.event_recipients(viewers, [2, -5], Vector3(300, 0, 0)), [1, 2] as Array[int])


func test_events_off_go_to_everyone() -> void:
	var events := Interest.new(0.0, 0.0, 5.0)
	var viewers := {1: Vector3.ZERO, 2: Vector3(900, 0, 0)}
	assert_eq(events.event_recipients(viewers, [], Vector3.ZERO), [1, 2] as Array[int])


func test_projectile_flight_reach_is_capped() -> void:
	var p := ProjectileParams.new()
	p.speed = 30.0
	p.lifetime_ticks = 60
	assert_eq(ProjectileSystem.flight_reach(p, 60.0, 0.0), 30.0)
	assert_eq(ProjectileSystem.flight_reach(p, 60.0, 20.0), 20.0)


# --- Late zones (Interest.late_recipients, Zone.catch_up) ---

func _zone(owner: int, at: Vector3, told: Array[int]) -> Zone:
	var p := ZoneParams.new()
	p.id = "test"
	p.radius = 3.0
	p.duration_ticks = 300
	var zone := Zone.new(p, at, 0.0, owner)
	zone.recipients = told
	return zone


func test_late_recipients_leave_out_the_known() -> void:
	var events := Interest.new(20.0, 25.0, 5.0)
	var viewers := {1: Vector3.ZERO, 2: Vector3(10, 0, 0), 3: Vector3(200, 0, 0)}
	assert_eq(events.late_recipients(viewers, [9], Vector3.ZERO, 0.0, [1]), [2] as Array[int],
			"2 is near and new; 1 was told; 3 is far")


func test_still_present_drops_who_left() -> void:
	assert_eq(Interest.still_present([1, 2, 3] as Array[int], {3: Vector3.ZERO, 1: Vector3.ZERO}),
			[1, 3] as Array[int])


func test_catch_up_sends_a_new_joiner_near_the_zone() -> void:
	var events := Interest.new(20.0, 25.0, 5.0)
	var zone := _zone(1, Vector3.ZERO, [1] as Array[int])
	var sends := Zone.catch_up([zone] as Array[Zone], events, {1: Vector3.ZERO, 2: Vector3(5, 0, 0)})
	assert_eq(sends.size(), 1)
	assert_eq(sends[0][1], 2)
	assert_eq(zone.recipients, [1, 2] as Array[int], "it gets the later events too")
	assert_eq(Zone.catch_up([zone] as Array[Zone], events, {1: Vector3.ZERO, 2: Vector3(5, 0, 0)}).size(),
			0, "never twice")


func test_catch_up_when_walking_into_range() -> void:
	var events := Interest.new(20.0, 25.0, 5.0)
	var zone := _zone(1, Vector3.ZERO, [1] as Array[int])
	var viewers := {1: Vector3.ZERO, 2: Vector3(40, 0, 0)}
	assert_eq(Zone.catch_up([zone] as Array[Zone], events, viewers).size(), 0,
			"40 m: past 25 + the zone's 3 m")
	viewers[2] = Vector3(27, 0, 0)
	var sends := Zone.catch_up([zone] as Array[Zone], events, viewers)
	assert_eq(sends.size(), 1, "within event radius + reach")
	assert_eq(sends[0][1], 2)


func test_catch_up_when_the_owner_comes_into_view() -> void:
	var events := Interest.new(20.0, 25.0, 5.0)
	var zone := _zone(1, Vector3(300, 0, 0), [1] as Array[int])
	var viewers := {1: Vector3(300, 0, 0), 2: Vector3.ZERO}
	events.update(2, Vector3.ZERO, {1: Vector3(300, 0, 0)}, [2, 1])  # a party member
	assert_eq(Zone.catch_up([zone] as Array[Zone], events, viewers).size(), 1,
			"seeing the owner is enough, as at placement")


func test_catch_up_skips_ended_zones() -> void:
	var events := Interest.new(20.0, 25.0, 5.0)
	var zone := _zone(1, Vector3.ZERO, [1] as Array[int])
	zone.ended = true
	assert_eq(Zone.catch_up([zone] as Array[Zone], events, {1: Vector3.ZERO, 2: Vector3.ZERO}).size(), 0)


func test_catch_up_forgets_who_left() -> void:
	var events := Interest.new(20.0, 25.0, 5.0)
	var zone := _zone(1, Vector3.ZERO, [1, 2] as Array[int])
	assert_eq(Zone.catch_up([zone] as Array[Zone], events, {1: Vector3.ZERO}).size(), 0)
	assert_eq(zone.recipients, [1] as Array[int], "2 left the game")


func test_catch_up_with_interest_off_sends_everyone_missing() -> void:
	var events := Interest.new(0.0, 0.0, 5.0)
	var zone := _zone(1, Vector3.ZERO, [1] as Array[int])
	var sends := Zone.catch_up([zone] as Array[Zone], events, {1: Vector3.ZERO, 2: Vector3(900, 0, 0)})
	assert_eq(sends.size(), 1)


func test_zone_reach_is_its_radius_or_half_a_walls_diagonal() -> void:
	var zone := _zone(1, Vector3.ZERO, [] as Array[int])
	assert_eq(zone.reach(), 3.0)
	zone.scale = 2.0
	assert_eq(zone.reach(), 6.0)
