extends TestCase
## Fishing's rules (FishingRules): where a line lands, what bites, when a pull
## lands it, what ends a cast; and the real data and map agree with them.

var rules: FishingRules


func before_each() -> void:
	rules = FishingRules.new()
	rules.add_fish("minnow", 1, {"south": 100, "north": 10})
	rules.add_fish("pike", 5, {"south": 50})
	rules.add_fish("eel", 20, {"north": 100})


func _ids(region: String, level: int) -> Array:
	return rules.biting(region, level).map(func(f: FishingRules.Fish) -> String: return f.id)


func test_fish_bite_by_region_and_level() -> void:
	assert_eq(_ids("south", 1), ["minnow"])
	assert_eq(_ids("south", 5), ["minnow", "pike"])
	assert_eq(_ids("north", 19), ["minnow"])
	assert_eq(_ids("north", 20), ["minnow", "eel"])
	assert_eq(_ids("elsewhere", 200), [])


func test_the_catch_follows_the_weights() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var counts := {"minnow": 0, "pike": 0}
	for i in 3000:
		counts[rules.pick_fish("south", 10, rng)] += 1
	assert_almost(counts["minnow"] / 3000.0, 2.0 / 3.0, 0.04)
	assert_eq(rules.pick_fish("elsewhere", 10, rng), "", "nothing lives there")


func test_the_bite_comes_within_its_times_and_sooner_with_levels() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for i in 200:
		var ticks := rules.roll_bite_ticks(rng, 1.0, 60.0)
		assert_true(ticks >= 300 and ticks <= 660, str(ticks))
		assert_true(rules.roll_bite_ticks(rng, 0.6, 60.0) <= 396)


func test_a_pull_counts_only_after_the_bite_and_in_time() -> void:
	assert_eq(rules.pull(299, 300, 60.0), FishingRules.Pull.EARLY)
	assert_eq(rules.pull(300, 300, 60.0), FishingRules.Pull.CAUGHT)
	var last := 300 + rules.hook_ticks(60.0)
	assert_eq(rules.hook_ticks(60.0), 105, "the window and the grace")
	assert_eq(rules.pull(last, 300, 60.0), FishingRules.Pull.CAUGHT)
	assert_eq(rules.pull(last + 1, 300, 60.0), FishingRules.Pull.LATE)


func test_why_a_cast_cant_start() -> void:
	var water := Vector3(1, 0, 1)
	assert_eq(FishingRules.start_error(false, false, water, true, true), "")
	assert_false(FishingRules.start_error(true, false, water, true, true).is_empty(), "defeated")
	assert_false(FishingRules.start_error(false, true, water, true, true).is_empty(), "busy")
	assert_false(FishingRules.start_error(false, false, FishingRules.NOWHERE, true, true).is_empty(), "dry land")
	assert_false(FishingRules.start_error(false, false, water, false, true).is_empty(), "nothing bites")
	assert_false(FishingRules.start_error(false, false, water, true, false).is_empty(), "no room")


func test_what_ends_a_cast() -> void:
	assert_eq(FishingRules.interruption(false, true, false, false), "")
	assert_false(FishingRules.interruption(true, true, false, false).is_empty(), "defeated")
	assert_false(FishingRules.interruption(false, false, false, false).is_empty(), "the lock is gone")
	assert_false(FishingRules.interruption(false, true, true, false).is_empty(), "hurt")
	assert_false(FishingRules.interruption(false, true, false, true).is_empty(), "walking off")


func test_f_fishes_only_when_nothing_else_is_there() -> void:
	assert_eq(GatherNode.interact_choice(false, -1, -1, false, false, false, true), GatherNode.Interact.FISH)
	assert_eq(GatherNode.interact_choice(false, -1, 2, false, false, false, true), GatherNode.Interact.CRAFT)
	assert_eq(GatherNode.interact_choice(true, -1, -1, false, false, false, true), GatherNode.Interact.PICKUP)
	assert_eq(GatherNode.interact_choice(false, 3, -1, false, false, false, true), GatherNode.Interact.GATHER)
	assert_eq(GatherNode.interact_choice(false, -1, -1), GatherNode.Interact.PICKUP)


func test_the_real_data_is_consistent() -> void:
	var real := FishingRules.from_tuning()
	var regions := PackedStringArray()
	for region in RegionRules.for_map("ashvale").regions:
		regions.append(region.id)
		assert_false(real.biting(region.id, 1).is_empty(), "a beginner catches something in " + region.id)
	assert_eq(Array(real.validate(ItemDatabase.from_tuning(), TradeskillDefs.from_tuning(), regions)), [])
	var firsts := JournalDefs.from_tuning().gather_xp
	var node_xp := TradeskillDefs.from_tuning().skills["fishing"].node_xp
	for f in real.fish:
		assert_true(firsts.has(f.id), "journal.cfg [firsts] gathers has " + f.id)
		assert_true(node_xp.has(f.id), "tradeskills.cfg node_xp has " + f.id)


## From the bank of every pond and stream you can reach water deep enough, and
## a line cast inland finds none.
func test_every_water_on_the_map_can_be_fished() -> void:
	var map: Node = (load("res://game/maps/ashvale.tscn") as PackedScene).instantiate()
	var shape: TerrainShape = (map.get_node("Terrain") as Terrain).shape()
	var real := FishingRules.from_tuning()
	assert_true(shape.waters.size() >= 7 and shape.streams.size() >= 4, "the map's waters")
	for i in shape.waters.size():
		var centre: Vector2 = shape.waters[i][0]
		var found := 0
		for k in 16:
			var out := Vector2.from_angle(TAU * k / 16.0)
			# Walk in from outside to the first water, step back, then face it
			# (from outside: Drowsmere's mere has islands in the middle).
			var at := centre + out * (shape.water_reach(i) + 4.0)
			while is_nan(shape.water_height_at(at.x, at.y)) and at.distance_to(centre) > 1.0:
				at -= out * 0.5
			at += out * 1.5
			# A shore that shelves gently (the mere) may take a few steps into the shallows.
			for step in 5:
				var from := at - out * 2.0 * step
				var feet := Vector3(from.x, shape.surface_height(from.x, from.y), from.y)
				if real.cast_point(shape, 0.0, feet, PlayerState.yaw_for_direction(-out)) != FishingRules.NOWHERE:
					found += 1
					break
		assert_true(found >= 12, "pond %d: fishable from %d of 16 sides" % [i, found])
	# The town square: no water whichever way you face.
	for k in 8:
		assert_true(real.cast_point(shape, 0.0, Vector3(0, shape.surface_height(0, 105), 105), TAU * k / 8.0)
				== FishingRules.NOWHERE)
	map.free()


func test_the_first_catch_is_said_right() -> void:
	assert_eq(JournalSystem.first_line(JournalDefs.GATHERS, "silverfin"), "First Silverfin caught")
	assert_true(JournalSystem.first_line(JournalDefs.GATHERS, "ore").ends_with("gathered"))
