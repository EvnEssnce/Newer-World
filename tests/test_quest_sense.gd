extends TestCase
## Quest sense arcs (SenseMath warmth/look, the "sense" key in QuestDefs,
## QuestRules.sense_points), reach objectives that need an item held, and
## quest 2.3 "The Pull at Frostfang" on the real data and map.

var defs: QuestDefs
var rules: QuestRules


func _style() -> SenseMath.Style:
	var style := SenseMath.Style.new()
	style.cold_angle = 180.0
	style.near_distance = 10.0
	style.max_distance = 110.0
	style.facing_share = 0.5
	style.cold_color = Color(0, 0, 1, 1)
	style.warm_color = Color(1, 0.5, 0, 1)
	style.alpha_cold = 0.5
	style.alpha_warm = 1.0
	style.arc_cold = 20.0
	style.arc_warm = 40.0
	return style


func _quest(id: String, steps: Array) -> QuestDefs.Quest:
	var quest := defs.add_quest(id, id.capitalize())
	quest.auto = true
	for objectives: Array in steps:
		var step := QuestDefs.Step.new()
		for data: Dictionary in objectives:
			step.objectives.append(QuestDefs.objective_from_dict(data))
		quest.steps.append(step)
	return quest


func before_each() -> void:
	defs = QuestDefs.new()
	rules = QuestRules.new(defs)


# --- SenseMath ---

func test_facing_a_near_point_is_fully_warm() -> void:
	# Yaw 0 looks north (-Z); the point is 5 m north.
	assert_almost(SenseMath.warmth(Vector2.ZERO, 0.0, Vector2(0, -5), _style()), 1.0, 0.0001)


func test_facing_away_from_a_far_point_is_fully_cold() -> void:
	assert_almost(SenseMath.warmth(Vector2.ZERO, 0.0, Vector2(0, 500), _style()), 0.0, 0.0001)


func test_warmth_falls_off_with_the_angle() -> void:
	var style := _style()
	var point := Vector2(0, -5)
	var ahead := SenseMath.warmth(Vector2.ZERO, 0.0, point, style)
	var side := SenseMath.warmth(Vector2.ZERO, PI / 2.0, point, style)
	var behind := SenseMath.warmth(Vector2.ZERO, PI, point, style)
	assert_true(ahead > side and side > behind, "%f > %f > %f" % [ahead, side, behind])
	# 90 degrees off with cold_angle 180: facing 0.5; near: 1 -> 0.5 x 0.5 + 0.5.
	assert_almost(side, 0.75, 0.0001)
	assert_almost(behind, 0.5, 0.0001)
	# Turning left or right by the same angle feels the same.
	assert_almost(SenseMath.warmth(Vector2.ZERO, -PI / 3.0, point, style),
			SenseMath.warmth(Vector2.ZERO, PI / 3.0, point, style), 0.0001)


func test_warmth_falls_off_with_distance_and_clamps() -> void:
	var style := _style()
	assert_almost(SenseMath.nearness(5.0, 10.0, 110.0), 1.0, 0.0001)
	assert_almost(SenseMath.nearness(60.0, 10.0, 110.0), 0.5, 0.0001)
	assert_almost(SenseMath.nearness(500.0, 10.0, 110.0), 0.0, 0.0001)
	var near := SenseMath.warmth(Vector2.ZERO, 0.0, Vector2(0, -20), style)
	var far := SenseMath.warmth(Vector2.ZERO, 0.0, Vector2(0, -80), style)
	var past := SenseMath.warmth(Vector2.ZERO, 0.0, Vector2(0, -1000), style)
	assert_true(near > far and far > past, "%f > %f > %f" % [near, far, past])
	assert_almost(past, 0.5, 0.0001, "facing it from past max_distance keeps the facing part")
	assert_almost(SenseMath.facing(Vector2.ZERO, 0.0, Vector2(0, 5), 90.0), 0.0, 0.0001,
			"past cold_angle clamps to 0")


func test_standing_on_the_point_is_warm() -> void:
	assert_almost(SenseMath.warmth(Vector2(3, 3), 2.0, Vector2(3, 3), _style()), 1.0, 0.0001)


func test_colour_arc_and_pulse_run_cold_to_warm() -> void:
	var style := _style()
	assert_eq(SenseMath.color(0.0, style), Color(0, 0, 1, 0.5))
	assert_eq(SenseMath.color(1.0, style), Color(1, 0.5, 0, 1.0))
	assert_eq(SenseMath.color(3.0, style), Color(1, 0.5, 0, 1.0), "clamped")
	assert_almost(SenseMath.arc_degrees(0.5, style), 30.0, 0.0001)
	style.pulse_depth = 0.4
	for t: float in [0.0, 0.1, 0.37, 2.0]:
		var p := SenseMath.pulse(t, 1.0, style)
		assert_true(p >= 0.6 - 0.0001 and p <= 1.0 + 0.0001, "pulse %f in range" % p)
	style.pulse_rate = 0.0
	assert_eq(SenseMath.pulse(0.3, 1.0, style), 1.0, "no pulse at rate 0")


# --- QuestDefs: the sense key ---

func test_sense_parses_one_point_or_a_list() -> void:
	var one := QuestDefs.objective_from_dict({"kind": "reach", "x": 1, "z": 2, "radius": 3,
			"sense": {"x": 10, "z": -20}})
	assert_eq(one.sense, PackedVector2Array([Vector2(10, -20)]))
	var two := QuestDefs.objective_from_dict({"kind": "kill", "target": "seer",
			"sense": [{"x": 1.5, "z": 2}, {"x": -3, "z": 4.25}]})
	assert_eq(two.sense, PackedVector2Array([Vector2(1.5, 2), Vector2(-3, 4.25)]))
	assert_false(two.sense_bad)
	var none := QuestDefs.objective_from_dict({"kind": "kill", "target": "seer"})
	assert_eq(none.sense.size(), 0)


func test_a_bad_sense_entry_fails_validation() -> void:
	_quest("bad", [[{"kind": "kill", "target": "seer", "sense": [{"x": 1}]}]])
	_quest("bad2", [[{"kind": "kill", "target": "seer", "sense": "north"}]])
	_quest("good", [[{"kind": "kill", "target": "seer", "sense": {"x": 1, "z": 2}}]])
	var problems := defs.validate()
	assert_eq(problems.size(), 2, str(problems))


# --- QuestRules.sense_points ---

func test_sense_points_follow_the_current_step() -> void:
	_quest("pull", [
		[{"kind": "reach", "x": 0, "z": 0, "radius": 5}],
		[{"kind": "reach", "x": 40, "z": -455, "radius": 18,
				"sense": [{"x": 40, "z": -455}, {"x": -250, "z": -520}]}],
		[{"kind": "kill", "target": "seer"}],
	])
	assert_eq(rules.accept("pull", 1), "")
	assert_eq(rules.sense_points().size(), 0, "step 1 has no sense")
	rules.on_reach(0, 0)
	assert_eq(rules.sense_points(), PackedVector2Array([Vector2(40, -455), Vector2(-250, -520)]),
			"both points of the split pull")
	rules.on_reach(40, -455)
	assert_eq(rules.sense_points().size(), 0, "gone once the step moves on")


func test_a_done_objective_drops_its_sense_and_two_quests_add_up() -> void:
	_quest("a", [[{"kind": "reach", "x": 0, "z": 0, "radius": 5, "sense": {"x": 0, "z": 0}},
			{"kind": "kill", "target": "husk", "sense": {"x": 9, "z": 9}}]])
	_quest("b", [[{"kind": "kill", "target": "seer", "sense": {"x": 7, "z": 7}}]])
	rules.accept("a", 1)
	rules.accept("b", 1)
	assert_eq(rules.sense_points().size(), 3)
	rules.on_reach(0, 0)
	assert_eq(rules.sense_points(), PackedVector2Array([Vector2(9, 9), Vector2(7, 7)]))


# --- Reach while holding an item ---

func test_reach_with_an_item_needs_it_held_and_takes_nothing() -> void:
	_quest("stones", [[{"kind": "reach", "x": 4, "z": -336.5, "radius": 3.5, "item": "ward_shard"}],
			[{"kind": "kill", "target": "seer"}]])
	rules.accept("stones", 1)
	var held := {"ward_shard": 0}
	var count := func(item_id: String) -> int:
		return int(held.get(item_id, 0))
	assert_eq(rules.on_reach(4, -336.5, count).size(), 0, "no shard: nothing")
	assert_eq(rules.on_reach(4, -336.5).size(), 0, "no bag given: nothing")
	held["ward_shard"] = 1
	assert_eq(rules.on_reach(30, -336.5, count).size(), 0, "outside the circle: nothing")
	var moved := rules.on_reach(5, -337, count)
	assert_eq(moved.size(), 1)
	assert_true(moved[0].step_done)
	assert_eq(int(held["ward_shard"]), 1, "the shard stays in the bag")
	assert_true("ward_shard" in defs.get_quest("stones").item_ids(), "the quest names its item")


func test_reach_without_an_item_still_counts_anywhere_in_its_circle() -> void:
	_quest("walk", [[{"kind": "reach", "x": 0, "z": 0, "radius": 5}]])
	rules.accept("walk", 1)
	assert_eq(rules.on_reach(3, 3).size(), 1)


# --- 2.3 on the real data ---

func test_the_pull_at_frostfang_plays_through() -> void:
	var real := QuestDefs.from_tuning()
	assert_eq(real.validate(), PackedStringArray())
	var r := QuestRules.new(real)
	var quest := real.get_quest("pull_at_frostfang")
	assert_true(quest != null, "the quest exists")
	assert_eq(quest.giver, "oren_north")
	assert_eq(quest.turn_in, "sela")
	for required in quest.requires:
		r.completed.append(required)
	assert_eq(r.accept("pull_at_frostfang", quest.min_level, "oren_north"), "")
	assert_eq(r.on_accepted_from("pull_at_frostfang", "oren_north").size(), 1, "taking it is the talk")
	assert_eq(quest.steps[0].give[0].item_id, "ward_shard", "Oren gives the shard")
	var bag := {"ward_shard": 0, "ash_grain_sheaf": 0}
	var held := func(item_id: String) -> int:
		return int(bag.get(item_id, 0))
	var stones := quest.steps[1].objectives[0]
	assert_eq(r.on_reach(stones.x, stones.z, held).size(), 0, "no shard, no pull")
	bag["ward_shard"] = 1
	assert_eq(r.on_reach(stones.x, stones.z, held).size(), 1)
	var points := r.sense_points()
	assert_eq(points.size(), 2, "the warm and the cold pull")
	assert_true(points.has(Vector2(40, -455)) and points.has(Vector2(-250, -520)))
	assert_eq(r.on_reach(40, -455, held).size(), 1, "the Divide ruins")
	assert_eq(r.on_kill("seer", "divide_ruins").size(), 1)
	assert_eq(r.on_kill("seer", "seer_circle").size(), 0, "another camp's Seers don't count")
	assert_eq(r.on_kill("seer", "divide_ruins").size(), 1)
	assert_eq(r.on_interact("seer_cart").size(), 1)
	assert_eq(quest.steps[4].give[0].item_id, "ash_grain_sheaf")
	bag["ash_grain_sheaf"] = 1
	var take := {}
	assert_eq(r.on_deliver("sela", held, take).size(), 1)
	assert_eq(take, {"ash_grain_sheaf": 1})
	r.turn_in("pull_at_frostfang", "sela")
	assert_true(r.is_ready("pull_at_frostfang"))
	assert_eq(quest.xp, 3600)
	assert_eq(quest.mastery_xp, 450)


func test_the_pull_at_frostfang_fits_the_map() -> void:
	var quest := QuestDefs.from_tuning().get_quest("pull_at_frostfang")
	var map := GameMap.instantiate_map("ashvale")
	# The stones' circle is inside the ring of the three Frostfang Stones and
	# clear of each one's collider.
	var stones := quest.steps[1].objectives[0]
	var centre := Vector2(stones.x, stones.z)
	for i in 3:
		var stone := map.get_node("Props/FrostfangStone%d" % (i + 1)) as MapProp
		var at := Vector2(stone.position.x, stone.position.z)
		assert_true(at.distance_to(centre) > stones.radius * 0.5, "stone %d round the circle" % (i + 1))
		assert_true(at.distance_to(centre) < stones.radius + 3.0, "stone %d near the circle" % (i + 1))
	# The Divide ruins' Seers are the divide_ruins camp.
	var seers := 0
	for marker in map.markers("EnemySpawns"):
		if String(marker.get_meta("camp", "")) == "divide_ruins":
			assert_eq(String(marker.get_meta("kind", "")), "seer")
			seers += 1
	assert_eq(seers, 2)
	# The Seers' cart: an interactable at the ruins, within the reach circle.
	var found := false
	for marker in map.markers("Interactables"):
		if String(marker.get_meta("id", "")) == "seer_cart":
			found = true
			assert_eq(String(marker.get_meta("verb", "")), "Search")
			assert_true(Vector2(marker.position.x - 40.0, marker.position.z + 455.0).length() < 18.0)
	assert_true(found, "seer_cart placed")
	var npcs := {}
	for marker in map.markers("Npcs"):
		npcs[String(marker.get_meta("npc", ""))] = true
	assert_true(npcs.has("oren_north") and npcs.has("sela"))
	map.free()
