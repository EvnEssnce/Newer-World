extends TestCase
## Ashvale's side quests (session 107): a kill/quest_drop objective that only
## counts one named enemy (`marker`), a craft objective by the output's slot
## and tier, taking a quest in its giver's dialogue counting as talking to it,
## and the real data: the named Husk's marker, Hesta, the lantern brazier.


func _defs() -> QuestDefs:
	var defs := QuestDefs.new()
	var lantern := defs.add_quest("lantern", "Lantern")
	lantern.giver = "hesta"
	_step(lantern, [{"kind": "kill", "target": "husk", "marker": "Named"},
			{"kind": "quest_drop", "target": "husk", "marker": "Named", "item": "lamp"}])
	var iron := defs.add_quest("iron", "Iron")
	iron.giver = "smith"
	iron.turn_in = "smith"
	_step(iron, [{"kind": "talk", "target": "smith"}])
	_step(iron, [{"kind": "craft", "slot": "weapon", "tier": 1, "count": 2}])
	defs.finish(iron)
	return defs


static func _step(quest: QuestDefs.Quest, objectives: Array) -> void:
	var step := QuestDefs.Step.new()
	for entry: Dictionary in objectives:
		step.objectives.append(QuestDefs.objective_from_dict(entry))
	quest.steps.append(step)


func test_the_defs_are_valid() -> void:
	assert_eq(_defs().validate(), PackedStringArray())


# --- Named enemies ---

func test_a_marker_objective_counts_only_that_enemy() -> void:
	var rules := QuestRules.new(_defs())
	assert_eq(rules.accept("lantern", 1, "hesta"), "")
	assert_eq(rules.on_kill("husk", "", "Husk2").size(), 0, "another Husk")
	assert_eq(rules.on_kill("thorn", "", "Named").size(), 0, "the marker but another kind")
	var moved := rules.on_kill("husk", "", "Named")
	assert_eq(moved.size(), 1)
	assert_false(moved[0].step_done, "the drop is still open")


func test_a_marker_quest_drop_rolls_only_for_that_enemy() -> void:
	var rules := QuestRules.new(_defs())
	rules.accept("lantern", 1, "hesta")
	assert_eq(rules.quest_drops("husk", "", "Husk2").size(), 0)
	assert_eq(rules.quest_drops("husk").size(), 0, "no marker given")
	var drops := rules.quest_drops("husk", "", "Named")
	assert_eq(drops.size(), 1)
	assert_eq(drops[0]["item"], "lamp")


func test_objectives_without_a_marker_count_any_enemy_of_the_kind() -> void:
	var defs := QuestDefs.new()
	_step(defs.add_quest("cull"), [{"kind": "kill", "target": "husk", "count": 2}])
	var rules := QuestRules.new(defs)
	rules.accept("cull", 1)
	assert_eq(rules.on_kill("husk", "", "Named").size(), 1, "a named Husk is still a Husk")
	assert_true(rules.on_kill("husk")[0].quest_ready)


# --- Crafting by slot ---

func test_a_slot_craft_counts_any_recipe_of_that_slot_and_tier() -> void:
	var rules := QuestRules.new(_defs())
	rules.accept("iron", 1, "smith")
	rules.on_accepted_from("iron", "smith")
	assert_eq(rules.on_craft("rustvein_ingot", 3, "resource", 1).size(), 0, "a resource")
	assert_eq(rules.on_craft("gloomsteel_spear", 1, "weapon", 2).size(), 0, "a tier 2 weapon")
	assert_eq(rules.on_craft("padded_cap", 1, "head", 1).size(), 0, "armor")
	assert_eq(rules.on_craft("iron_spear", 1).size(), 0, "no output slot given")
	var moved := rules.on_craft("iron_broadsword", 1, "weapon", 1)
	assert_eq(moved.size(), 1)
	assert_eq(moved[0].line(), "Craft a weapon 1/2")
	assert_true(rules.on_craft("ashwood_longbow", 1, "weapon", 1)[0].step_done)


func test_a_slot_craft_with_no_tier_takes_any_tier() -> void:
	var defs := QuestDefs.new()
	_step(defs.add_quest("any"), [{"kind": "craft", "slot": "weapon"}])
	var rules := QuestRules.new(defs)
	rules.accept("any", 1)
	assert_true(rules.on_craft("gloomsteel_spear", 1, "weapon", 2)[0].quest_ready)


func test_a_recipe_craft_ignores_the_slot() -> void:
	var defs := QuestDefs.new()
	_step(defs.add_quest("ingots"), [{"kind": "craft", "target": "rustvein_ingot", "count": 6}])
	var rules := QuestRules.new(defs)
	rules.accept("ingots", 1)
	assert_eq(rules.on_craft("pine_plank", 6, "resource", 1).size(), 0)
	assert_eq(rules.on_craft("rustvein_ingot", 4, "resource", 1)[0].count, 4)


func test_craft_objective_problems() -> void:
	var defs := QuestDefs.new()
	_step(defs.add_quest("bad"), [{"kind": "craft"},
			{"kind": "craft", "slot": "boots"},
			{"kind": "craft", "target": "iron_spear", "slot": "weapon"},
			{"kind": "craft", "slot": "weapon", "tier": -1}])
	assert_eq(defs.validate().size(), 4, str(defs.validate()))


func test_a_slot_craft_needs_no_known_recipe_id() -> void:
	var defs := QuestDefs.new()
	_step(defs.add_quest("any"), [{"kind": "craft", "slot": "weapon"}])
	assert_eq(defs.validate_references(null, PackedStringArray(["husk"]), PackedStringArray(["ore"]),
			PackedStringArray(["iron_spear"])), PackedStringArray())


# --- Taking a quest from its giver counts as talking to it ---

func test_taking_a_quest_from_its_giver_counts_its_talk_step() -> void:
	var rules := QuestRules.new(_defs())
	rules.accept("iron", 1, "smith")
	assert_eq(rules.on_accepted_from("iron", "other").size(), 0, "another NPC")
	var moved := rules.on_accepted_from("iron", "smith")
	assert_eq(moved.size(), 1)
	assert_true(moved[0].step_done, "on to the crafting step")
	assert_eq(rules.active["iron"].step, 1)
	assert_eq(rules.on_accepted_from("iron", "smith").size(), 0, "only once")


func test_taking_a_quest_never_hands_it_in() -> void:
	var defs := QuestDefs.new()
	var quest := defs.add_quest("chat")
	quest.giver = "smith"
	quest.turn_in = "smith"
	defs.finish(quest)  # its only step: hand it in to the smith
	var rules := QuestRules.new(defs)
	rules.accept("chat", 1, "smith")
	assert_eq(rules.on_accepted_from("chat", "smith").size(), 0)
	assert_false(rules.is_ready("chat"))


func test_taking_a_quest_moves_no_other_quest() -> void:
	var defs := _defs()
	var other := defs.add_quest("other")
	_step(other, [{"kind": "talk", "target": "smith"}])
	var rules := QuestRules.new(defs)
	rules.accept("other", 1)
	rules.accept("iron", 1, "smith")
	rules.on_accepted_from("iron", "smith")
	assert_eq(rules.active["other"].step, 0, "the other quest's talk isn't counted")


# --- The real data and map ---

func test_every_marker_a_quest_names_places_that_kind_on_ashvale() -> void:
	var defs := QuestDefs.from_tuning()
	var map := GameMap.instantiate_map("ashvale")
	var kinds := {}
	for marker in map.markers("EnemySpawns"):
		kinds[String(marker.name)] = String(marker.get_meta("kind", "husk"))
	var named := 0
	for id in defs.order:
		for step in defs.quests[id].steps:
			for objective in step.objectives:
				if objective.marker.is_empty():
					continue
				named += 1
				assert_true(kinds.has(objective.marker), "%s: marker %s placed" % [id, objective.marker])
				assert_eq(kinds.get(objective.marker, ""), objective.target,
						"%s: %s is a %s" % [id, objective.marker, objective.target])
	assert_true(named > 0, "some quest names a marker")
	map.free()


func test_brams_husk_is_named_at_the_east_camp_and_placed_after_older_markers() -> void:
	var map := GameMap.instantiate_map("ashvale")
	var spawns := map.markers("EnemySpawns")
	var bram: Marker3D = null
	for marker in spawns:
		if marker.name == "BramsHusk":
			bram = marker
	assert_true(bram != null, "placed")
	if bram:
		assert_eq(String(bram.get_meta("name", "")), "Bram's Husk")
		assert_eq(int(bram.get_meta("gear_score", 0)), 130)
		assert_true(Vector2(bram.position.x - 55, bram.position.z - 66).length() < 12.0,
				"at the east Husk camp")
		var before := -1
		for i in spawns.size():
			if spawns[i].name == "StubbleCrag":
				before = i
		assert_eq(spawns.find(bram), before + 1,
				"right after the markers before it (StubbleCrag): older ids don't move")
	map.free()


func test_hesta_stands_inside_the_east_gate() -> void:
	var map := GameMap.instantiate_map("ashvale")
	var found := false
	for marker in map.markers("Npcs"):
		if String(marker.get_meta("npc", "")) == "hesta":
			found = true
			var at := Vector2(marker.position.x, marker.position.z)
			assert_true(at.distance_to(Vector2(36, 105)) < 10.0, "at the east gate")
			assert_true(at.distance_to(Vector2(0, 105)) < 34.0, "inside the Hold's wall")
	assert_true(found, "Hesta is placed")
	map.free()


func test_the_lantern_brazier_stands_at_the_plaza_brazier() -> void:
	var map := GameMap.instantiate_map("ashvale")
	var at := {}
	for marker in map.markers("Interactables"):
		at[String(marker.get_meta("id", ""))] = marker.position
	assert_true(at.has("lantern_brazier") and at.has("plaza_brazier"))
	if at.has("lantern_brazier") and at.has("plaza_brazier"):
		var a: Vector3 = at["lantern_brazier"]
		var b: Vector3 = at["plaza_brazier"]
		assert_true(Vector2(a.x - b.x, a.z - b.z).length() < 2.0)
	map.free()


func test_first_iron_can_be_done_with_its_gifts_and_six_ingots() -> void:
	# Some tier 1 level-1 weapon needs no more than 6 ingots plus what Tovin gives.
	var recipes := RecipeDefs.from_tuning()
	var db := ItemDatabase.from_tuning()
	var gifts := {"rustvein_ingot": 6, "pine_plank": 2, "thistle_linen": 1}
	var doable := false
	for id: String in recipes.recipes:
		var recipe: RecipeDefs.Recipe = recipes.recipes[id]
		var output: ItemDatabase.ItemDef = db.items.get(recipe.output)
		if output == null or output.slot != "weapon" or output.tier != 1 or recipe.level > 1:
			continue
		var fits := true
		for input: String in recipe.inputs:
			if int(recipe.inputs[input]) > int(gifts.get(input, 0)):
				fits = false
		doable = doable or fits
	assert_true(doable, "a weapon from the quest's own materials")
