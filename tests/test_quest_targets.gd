extends TestCase
## Where the tracked quests send you on the maps (QuestTargets), on hand-built
## quests and places, then on the real quests and Ashvale's markers.

const START := Vector2.ZERO

var defs: QuestDefs
var rules: QuestRules
var places: QuestTargets.Places


func before_each() -> void:
	defs = QuestDefs.new()
	rules = QuestRules.new(defs)
	places = QuestTargets.Places.new()
	places.npcs = {"smith": Vector2(5, 5)}
	places.objects = {"altar": Vector2(9, 0), "flame": Vector2(0, 9)}
	places.held = func(_item: String) -> int: return 0


## Accepts a quest whose first step has these objectives.
func _take(id: String, objectives: Array, turn_in := "") -> void:
	var quest := defs.add_quest(id, id.capitalize())
	quest.turn_in = turn_in
	var step := QuestDefs.Step.new()
	for data: Dictionary in objectives:
		step.objectives.append(QuestDefs.objective_from_dict(data))
	quest.steps.append(step)
	defs.finish(quest)
	assert_eq(rules.accept(id, 1), "")


func _find(ids: PackedStringArray, from := START) -> Array:
	return QuestTargets.find(rules, ids, places, from).map(
			func(target: QuestTargets.Target) -> Vector2: return target.pos)


func _spawn(kind: String, pos: Vector2, camp := "", marker := "") -> void:
	places.spawns.append({"kind": kind, "pos": pos, "camp": camp, "marker": marker})


func test_npcs_objects_and_places() -> void:
	_take("a", [{"kind": "talk", "target": "smith"}, {"kind": "interact", "target": "altar"},
			{"kind": "reach", "x": 40.0, "z": -7.0, "radius": 12.0}])
	assert_eq(_find(["a"]), [Vector2(5, 5), Vector2(9, 0), Vector2(40, -7)])
	assert_almost(QuestTargets.find(rules, ["a"], places, START)[2].radius, 12.0, 0.001, "the reach radius")
	assert_eq(_find([]), [], "an untracked quest marks nothing")


func test_done_objectives_drop_out_and_the_hand_in_is_the_npc() -> void:
	_take("a", [{"kind": "interact", "target": "altar"}, {"kind": "interact", "target": "flame"}], "smith")
	rules.on_interact("altar")
	assert_eq(_find(["a"]), [Vector2(0, 9)])
	rules.on_interact("flame")
	assert_eq(_find(["a"]), [Vector2(5, 5)], "the turn-in step")


func test_an_item_you_lack_sends_you_to_what_hands_it_out() -> void:
	places.sources = {"flame": "ember"}
	_take("a", [{"kind": "interact", "target": "altar", "item": "ember"}])
	assert_eq(_find(["a"]), [Vector2(0, 9)], "fetch the ember first")
	places.held = func(_item: String) -> int: return 1
	assert_eq(_find(["a"]), [Vector2(9, 0)], "then the altar")


func test_enemies_mark_every_spot_in_the_nearest_ones_region() -> void:
	places.region_of = func(xz: Vector2) -> String: return "south" if xz.y > -100.0 else "north"
	_spawn("husk", Vector2(50, 0))
	_spawn("husk", Vector2(54, 0))
	_spawn("husk", Vector2(-60, 0))
	_spawn("husk", Vector2(0, -300))
	_spawn("seer", Vector2(1, 1))
	_take("a", [{"kind": "kill", "target": "husk", "count": 3},
			{"kind": "quest_drop", "target": "husk", "item": "clasp"}])
	assert_eq(_find(["a"]), [Vector2(52, 0), Vector2(-60, 0)], "both southern spots, once each")
	assert_almost(QuestTargets.find(rules, ["a"], places, START)[0].radius,
			2.0 + QuestTargets.SPAWN_MARGIN)
	assert_eq(_find(["a"], Vector2(0, -290)), [Vector2(0, -300)], "in the north, the northern one")


func test_a_named_enemy_or_camp_marks_only_that() -> void:
	_spawn("husk", Vector2(5, 0))
	_spawn("husk", Vector2(90, 0), "", "BramsHusk")
	_spawn("husk", Vector2(0, 80), "fields")
	_take("a", [{"kind": "kill", "target": "husk", "marker": "BramsHusk"}])
	_take("b", [{"kind": "kill", "target": "husk", "camp": "fields"}])
	assert_eq(_find(["a", "b"]), [Vector2(90, 0), Vector2(0, 80)])


func test_gathering_marks_the_nearest_node_with_something_left() -> void:
	places.skinnable = {"hart": "skinning"}
	_spawn("hart", Vector2(70, 0))
	places.nodes = [{"pos": Vector2(3, 0), "kind": "ore", "skill": "mining", "available": false},
			{"pos": Vector2(20, 0), "kind": "ore", "skill": "mining", "available": true},
			{"pos": Vector2(1, 0), "kind": "wood", "skill": "logging", "available": true}]
	_take("a", [{"kind": "gather", "target": "ore", "count": 5}])
	_take("b", [{"kind": "gather", "target": "skinning"}])
	assert_eq(_find(["a"]), [Vector2(20, 0)])
	assert_eq(_find(["b"]), [Vector2(70, 0)], "skinning: where the animals are")
	places.nodes[1]["available"] = false
	assert_eq(_find(["a"]), [Vector2(3, 0)], "all empty: the nearest anyway")


func test_crafting_marks_the_nearest_station_and_ember_nothing() -> void:
	places.stations = PackedVector2Array([Vector2(100, 0), Vector2(30, 0)])
	_take("a", [{"kind": "craft", "target": "ingot"}, {"kind": "ember", "at_least": 75},
			{"kind": "rebirth"}])
	assert_eq(_find(["a"]), [Vector2(30, 0)])


func test_a_place_marks_an_objective_with_none_of_its_own() -> void:
	_spawn("dummy", Vector2(-13, 0))
	_take("a", [{"kind": "ember", "at_least": 75, "place": {"enemy": "dummy"}}])
	_take("b", [{"kind": "rebirth", "place": {"npc": "smith"}}])
	_take("c", [{"kind": "ember", "settle_to": 50, "place": {"x": 7.0, "z": 8.0, "radius": 4.0}}])
	assert_eq(_find(["a", "b", "c"]), [Vector2(-13, 0), Vector2(5, 5), Vector2(7, 8)])


func test_the_next_story_quest_marks_its_giver() -> void:
	var first := defs.add_quest("first")
	first.main = true
	first.giver = "smith"
	first.min_level = 15
	assert_eq(QuestTargets.next_main(rules, places)[0].pos, Vector2(5, 5), "whatever its level")
	assert_true(QuestTargets.next_main(rules, places)[0].main)
	rules.active["first"] = QuestRules.Active.new()
	assert_eq(QuestTargets.next_main(rules, places).size(), 0, "under way: its own objectives")


func test_a_split_pull_marks_where_to_go() -> void:
	_take("a", [{"kind": "reach", "x": 4.0, "z": 4.0, "radius": 3.0,
			"sense": [{"x": 4.0, "z": 4.0}, {"x": -50.0, "z": 0.0}]}])
	_take("b", [{"kind": "reach", "x": 8.0, "z": 8.0, "radius": 3.0, "sense": {"x": 8.0, "z": 8.0}}])
	assert_eq(_find(["a", "b"]), [Vector2(4, 4), Vector2(8, 8)])


## Every step of every quest that has somewhere to go marks at least one place
## on Ashvale (a renamed NPC, object, camp or marker would leave it blank).
func test_every_real_quest_step_is_marked_on_ashvale() -> void:
	defs = QuestDefs.current()
	rules = QuestRules.new(defs)
	var map: Node = load("res://game/maps/ashvale.tscn").instantiate()
	places = QuestTargets.Places.new()
	var xz := func(marker: Node) -> Vector2:
		return Vector2((marker as Node3D).position.x, (marker as Node3D).position.z)
	for marker in map.get_node("Npcs").get_children():
		places.npcs[marker.get_meta("npc")] = xz.call(marker)
	for marker in map.get_node("Interactables").get_children():
		places.objects[marker.get_meta("id")] = xz.call(marker)
	for marker in map.get_node("EnemySpawns").get_children():
		places.spawns.append({"pos": xz.call(marker), "kind": marker.get_meta("kind"),
				"camp": marker.get_meta("camp", ""), "marker": String(marker.name)})
	for marker in map.get_node("GatherNodes").get_children():
		var kind: String = marker.get_meta("kind")
		places.nodes.append({"pos": xz.call(marker), "kind": kind,
				"skill": GatherNodeParams.get_kind(kind).tradeskill, "available": true})
	for marker in map.get_node("Stations").get_children():
		places.stations.append(xz.call(marker))
	for kind in Skinning.skinnable_kinds():
		places.skinnable[kind] = Skinning.params_for(kind).tradeskill
	map.free()
	for id in defs.order:
		var quest := defs.get_quest(id)
		for index in quest.steps.size():
			var entry := QuestRules.Active.new()
			entry.step = index
			entry.counts.resize(quest.steps[index].objectives.size())
			rules.active = {id: entry}
			assert_false(QuestTargets.find(rules, [id], places, START).is_empty(),
					"%s step %d" % [id, index + 1])
	# From a new character to the end of the story, something is always marked.
	rules = QuestRules.new(defs)
	var story := PackedStringArray()
	while not rules.next_main().is_empty():
		var next := QuestTargets.next_main(rules, places)
		assert_eq(next.size(), 1, rules.next_main())
		story.append(rules.next_main())
		rules.completed.append(rules.next_main())
	assert_eq(story[0], "waking_core")
	assert_eq(story[-1], "not_among_them")
	assert_eq(story.size(), defs.order.size() - Array(defs.order).filter(
			func(id: String) -> bool: return not defs.quests[id].main).size(), "every main quest once")
