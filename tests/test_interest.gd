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


# --- Caps (max_players, max_enemies, cap_margin) and the byte guard (trim) ---

func _capped(players: int, enemies: int, margin := 0.0) -> Interest:
	var capped := Interest.new(50.0, 60.0)
	capped.set_caps(players, enemies, margin)
	return capped


func test_caps_keep_the_nearest_players_and_enemies() -> void:
	var capped := _capped(2, 1)
	var seen := capped.update(1, Vector3.ZERO, {1: Vector3.ZERO, 2: Vector3(30, 0, 0),
			3: Vector3(10, 0, 0), 4: Vector3(0, 0, 20), -1: Vector3(40, 0, 0), -2: Vector3(5, 0, 0)}, [1])
	assert_eq(seen, [1, 3, 4, -2] as Array[int], "itself + the 2 nearest others + the nearest enemy")
	assert_eq(capped.last_capped_players, 1)
	assert_eq(capped.last_capped_enemies, 1)


func test_caps_apply_after_the_radius() -> void:
	var capped := _capped(5, 5)
	assert_eq(capped.update(1, Vector3.ZERO, {2: Vector3(10, 0, 0), 3: Vector3(99, 0, 0)}),
			[2] as Array[int], "out of range stays out; under the cap nothing is capped")
	assert_eq(capped.last_capped_players, 0)


func test_zero_cap_is_off() -> void:
	var capped := _capped(0, 0)
	var many := {}
	for i in 20:
		many[i + 2] = Vector3(i, 0, 0)
		many[-i - 1] = Vector3(0, 0, i)
	assert_eq(capped.update(1, Vector3.ZERO, many).size(), 40)


func test_party_is_always_kept_and_counts_first() -> void:
	var capped := _capped(2, 1)
	var entities := {1: Vector3.ZERO, 7: Vector3(500, 0, 0), 2: Vector3(3, 0, 0), 3: Vector3(4, 0, 0)}
	assert_eq(capped.update(1, Vector3.ZERO, entities, [1, 7]), [1, 7, 2] as Array[int],
			"far party member kept and takes a slot: one stranger left")
	capped = _capped(1, 1)
	entities[8] = Vector3(600, 0, 0)
	assert_eq(capped.update(1, Vector3.ZERO, entities, [1, 7, 8]), [1, 7, 8] as Array[int],
			"a party bigger than the cap: all of it, no strangers")
	assert_eq(capped.last_capped_players, 2)


func test_one_in_view_keeps_its_place_within_the_margin() -> void:
	var capped := _capped(1, 1, 3.0)
	assert_eq(capped.update(1, Vector3.ZERO, {2: Vector3(10, 0, 0), 3: Vector3(12, 0, 0)}), [2] as Array[int])
	assert_eq(capped.update(1, Vector3.ZERO, {2: Vector3(12, 0, 0), 3: Vector3(10, 0, 0)}), [2] as Array[int],
			"the newcomer is 2 m nearer, inside the 3 m margin: no swap")
	assert_eq(capped.update(1, Vector3.ZERO, {2: Vector3(10, 0, 0), 3: Vector3(10, 0, 0)}), [2] as Array[int],
			"equal distance: the one in view wins")
	assert_eq(capped.update(1, Vector3.ZERO, {2: Vector3(14, 0, 0), 3: Vector3(10, 0, 0)}), [3] as Array[int],
			"4 m nearer: past the margin, it swaps")
	assert_eq(capped.update(1, Vector3.ZERO, {-1: Vector3(8, 0, 0), -2: Vector3(10, 0, 0)}), [-1] as Array[int])
	assert_eq(capped.update(1, Vector3.ZERO, {-1: Vector3(10, 0, 0), -2: Vector3(8, 0, 0)}), [-1] as Array[int],
			"enemies too")


func test_capped_out_entity_is_not_seen() -> void:
	var capped := _capped(1, 1)
	capped.update(1, Vector3.ZERO, {2: Vector3(5, 0, 0), 3: Vector3(6, 0, 0)})
	assert_true(capped.sees(1, 2))
	assert_false(capped.sees(1, 3), "events follow the capped view")


func test_trim_drops_the_farthest_until_it_fits() -> void:
	var view := Interest.new(50.0, 60.0)
	var positions := {1: Vector3.ZERO, 2: Vector3(40, 0, 0), 3: Vector3(10, 0, 0), 9: Vector3(45, 0, 0),
			-1: Vector3(30, 0, 0), -2: Vector3(5, 0, 0)}
	var ids := view.update(1, Vector3.ZERO, positions, [1, 9])
	var sizes := {1: 200, 2: 150, 3: 150, 9: 150, -1: 40, -2: 40}
	var kept := view.trim(1, Vector3.ZERO, ids, positions, sizes, 736, 560, [1, 9])
	assert_eq(kept, [1, 3, 9, -2] as Array[int], "2 (40 m) then -1 (30 m) went; party member 9 at 45 m stays")
	assert_eq(view.last_trimmed, 2)
	assert_false(view.sees(1, 2), "dropped ones are no longer in view")
	assert_true(view.sees(1, 3))
	assert_eq(view.trim(1, Vector3.ZERO, kept, positions, sizes, 546, 600, [1, 9]), kept, "fits: unchanged")
	assert_eq(view.last_trimmed, 0)
	assert_eq(view.trim(1, Vector3.ZERO, ids, positions, sizes, 736, 0, [1, 9]), ids, "budget 0: off")


func test_trim_never_drops_self_or_party() -> void:
	var view := Interest.new(50.0, 60.0)
	var positions := {1: Vector3.ZERO, 9: Vector3(500, 0, 0)}
	var ids := view.update(1, Vector3.ZERO, positions, [1, 9])
	assert_eq(view.trim(1, Vector3.ZERO, ids, positions, {1: 900, 9: 900}, 1800, 1000, [1, 9]),
			[1, 9] as Array[int], "still over, but nothing it may drop")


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
