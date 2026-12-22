extends TestCase
## The bridge chapter between Acts 2 and 3 (after The Thaw): The River Comes
## Home, Names on the Wall and Not Among Them walked through QuestRules on the
## real data, their places on the map, and the river that is dry until then
## (StoryWorld).

var defs: QuestDefs
var rules: QuestRules


func before_each() -> void:
	defs = QuestDefs.from_tuning()
	rules = QuestRules.new(defs)


func _bag(held: Dictionary) -> Callable:
	return func(item_id: String) -> int: return int(held.get(item_id, 0))


func _take(id: String, giver: String) -> void:
	for required in defs.get_quest(id).requires:
		rules.completed.append(required)
	assert_eq(rules.accept(id, 30, giver), "")


func test_they_follow_the_thaw_in_order() -> void:
	assert_eq(defs.get_quest("the_river_comes_home").requires, PackedStringArray(["the_thaw"]))
	assert_eq(defs.get_quest("names_on_the_wall").requires, PackedStringArray(["the_thaw"]))
	assert_eq(defs.get_quest("not_among_them").requires, PackedStringArray(["the_river_comes_home"]))
	assert_true(rules.accept("not_among_them", 30, "oren_north") != "", "not before the river")


func test_the_river_comes_home() -> void:
	const ID := "the_river_comes_home"
	_take(ID, "tamsin")
	assert_eq(rules.on_reach(341.0, -252.0).size(), 1, "the head gate")
	assert_eq(rules.on_interact("head_gate_marks", _bag({}), {}).size(), 1, "searched")
	assert_eq(rules.on_visit(ID, "wyn", _bag({}), {}).size(), 1, "Wyn reads the tally")
	assert_eq(rules.on_kill("seer", "millrace", "SeerCircle1").size(), 0, "another Seer")
	assert_eq(rules.quest_drops("seer", "millrace", "TheReeve").size(), 1, "the Reeve carries the key")
	assert_eq(rules.on_kill("seer", "millrace", "TheReeve").size(), 1)
	rules.on_items(_bag({"head_gate_key": 1}))
	assert_false(StoryWorld.has_done(rules, ID, 5), "the gate is still shut")
	assert_eq(rules.on_interact("head_gate", _bag({}), {}).size(), 0, "no key, no use")
	var take := {}
	assert_eq(rules.on_interact("head_gate", _bag({"head_gate_key": 1}), take).size(), 1)
	assert_eq(take, {"head_gate_key": 1})
	assert_true(StoryWorld.has_done(rules, ID, 5), "the gate stands open")
	assert_false(StoryWorld.has_done(rules, ID, 6), "no water yet")
	assert_eq(rules.on_defended("head_gate_flood").size(), 1, "held")
	assert_true(StoryWorld.has_done(rules, ID, 6), "the river runs")
	assert_true(rules.is_at_turn_in(ID, "tamsin"))
	rules.turn_in(ID, "tamsin")
	assert_true(rules.complete(ID) != null)
	assert_true(StoryWorld.has_done(rules, ID, 6), "and goes on running")


func test_names_on_the_wall_in_any_order() -> void:
	const ID := "names_on_the_wall"
	_take(ID, "sela")
	var held := {}
	for pair: Array in [["MarrecSnowden", "marrecs_badge"], ["EddaFrostholt", "eddas_badge"],
			["JorenPinewhistle", "jorens_badge"]]:
		assert_eq(rules.active[ID].step, 0)
		var drops := rules.quest_drops("husk", "", pair[0])
		assert_eq(drops.size(), 1, pair[0])
		assert_eq(drops[0]["item"], pair[1], "their own badge")
		held[pair[1]] = 1
		assert_eq(rules.on_items(_bag(held)).size(), 1, pair[0])
	var take := {}
	var moved := rules.on_visit(ID, "hollis", _bag(held), take)
	assert_eq(moved.size(), 3, "all three badges at once")
	assert_eq(take.size(), 3)
	assert_eq(rules.visit_lines(moved).size(), 3, "a word for each")
	assert_true(rules.is_at_turn_in(ID, "sela"))


func test_not_among_them() -> void:
	const ID := "not_among_them"
	_take(ID, "oren_north")
	assert_eq(rules.on_interact("heartcore_marks", _bag({}), {}).size(), 1)
	assert_eq(defs.get_quest(ID).steps[0].give[0].item_id, "core_rubbing")
	assert_eq(rules.on_interact("brazier_cores", _bag({}), {}).size(), 1)
	assert_eq(rules.on_visit(ID, "maera", _bag({"core_rubbing": 1}), {}).size(), 1)
	assert_true(rules.is_at_turn_in(ID, "tovin"))
	var quest := defs.get_quest(ID)
	assert_eq(quest.items[0].item_id, "tovins_half_clasp")
	assert_true(not quest.letter_title.is_empty() and not quest.letter.is_empty(), "Oren's note closes the chapter")


func test_the_story_world_needs_the_step_done() -> void:
	assert_false(StoryWorld.has_done(null, "the_thaw", 1))
	assert_false(StoryWorld.has_done(rules, "the_thaw", 1), "not taken")


func test_the_places_are_on_the_map() -> void:
	var map := GameMap.instantiate_map("ashvale")
	var enemies := {}
	for marker in map.markers("EnemySpawns"):
		enemies[String(marker.name)] = marker
	var camps := {}
	for name: String in ["EddaFrostholt", "JorenPinewhistle", "MarrecSnowden"]:
		assert_true(enemies.has(name), name)
		assert_eq(enemies[name].get_meta("kind"), "husk", name)
		assert_false(str(enemies[name].get_meta("name", "")).is_empty(), name + " has a name over their head")
		camps[enemies[name].get_meta("camp")] = true
	assert_eq(camps.size(), 3, "three different places")
	assert_eq(enemies["TheReeve"].get_meta("kind"), "seer")
	var ids := PackedStringArray()
	for marker in map.markers("Interactables"):
		ids.append(str(marker.get_meta("id")))
	for id: String in ["head_gate_marks", "head_gate", "heartcore_marks", "brazier_cores"]:
		assert_true(ids.has(id), id)
	# The gate stands across the river, and both follow the quest.
	var gate := map.get_node("Props/HeadGateFrame") as MapProp
	var terrain := map.get_node("Terrain") as Terrain
	var river := -1
	for i in terrain.stream_nodes().size():
		if terrain.stream_nodes()[i].has_meta("after_quest"):
			river = i
	assert_true(river >= 0, "a river that waits for the quest")
	if river < 0:
		map.free()
		return
	for node: Node in [gate, terrain.stream_nodes()[river]]:
		var quest := defs.get_quest(str(node.get_meta("after_quest")))
		assert_true(quest != null and int(node.get_meta("after_step")) <= quest.steps.size(), node.name)
	var shape := terrain.shape()
	assert_eq(shape.streams.size(), terrain.stream_nodes().size(), "same order")
	assert_eq(shape.drawn_stream_at(gate.position.x, gate.position.z), river)
	# Dry: no water to wade in or float on; the ground is the same.
	var at := gate.position
	var ground := shape.surface_height(at.x, at.z)
	assert_false(is_nan(shape.water_height_at(at.x, at.z)))
	shape.set_stream_dry(river, true)
	assert_true(is_nan(shape.water_height_at(at.x, at.z)), "dry")
	assert_eq(shape.surface_height(at.x, at.z), ground)
	shape.set_stream_dry(river, false)
	assert_false(is_nan(shape.water_height_at(at.x, at.z)), "running again")
	map.free()
