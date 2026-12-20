extends TestCase
## QuestDefs: validate() on hand-built quests (kinds, counts, steps,
## prerequisites and cycles, rewards), objective parsing, and the real
## data/quests.cfg (its rules and its references to other data files).


func _valid() -> QuestDefs:
	var defs := QuestDefs.new()
	var quest := defs.add_quest("cull", "Cull")
	var step := QuestDefs.Step.new()
	step.objectives.append(QuestDefs.objective_from_dict({"kind": "kill", "target": "husk", "count": 2}))
	quest.steps.append(step)
	return defs


func test_a_valid_quest_has_no_problems() -> void:
	assert_eq(_valid().validate(), PackedStringArray())


func test_objective_problems() -> void:
	var defs := _valid()
	var step := defs.get_quest("cull").steps[0]
	step.objectives.append(QuestDefs.objective_from_dict({"kind": "dance", "target": "x"}))
	step.objectives.append(QuestDefs.objective_from_dict({"kind": "kill", "target": "", "count": 1}))
	step.objectives.append(QuestDefs.objective_from_dict({"kind": "gather", "target": "ore", "count": 0}))
	step.objectives.append(QuestDefs.objective_from_dict({"kind": "reach", "x": 1.0, "z": 2.0}))
	var problems := defs.validate()
	assert_eq(problems.size(), 4, str(problems))
	assert_true(problems[0].contains("unknown objective kind"))
	assert_true(problems[3].contains("radius"))


func test_reach_always_counts_once() -> void:
	var objective := QuestDefs.objective_from_dict({"kind": "reach", "radius": 3.0, "count": 5})
	assert_eq(objective.count, 1)


func test_steps_names_and_rewards() -> void:
	var defs := _valid()
	var empty := defs.add_quest("empty", "Empty")
	empty.steps.append(QuestDefs.Step.new())
	defs.add_quest("none", "None")
	defs.get_quest("cull").xp = -5
	defs.get_quest("cull").items.append(QuestDefs.reward_from_dict({"item": "", "count": 1}))
	var problems := " | ".join(defs.validate())
	assert_true(problems.contains("[quest_empty] step 1 has no objectives"), problems)
	assert_true(problems.contains("[quest_none] has no steps"), problems)
	assert_true(problems.contains("rewards can't be negative"), problems)
	assert_true(problems.contains("item reward"), problems)


func test_prerequisites_must_exist_and_not_loop() -> void:
	var defs := _valid()
	var a := defs.add_quest("a", "A")
	var b := defs.add_quest("b", "B")
	for quest in [a, b]:
		quest.steps = defs.get_quest("cull").steps
	a.requires = PackedStringArray(["b"])
	b.requires = PackedStringArray(["a", "ghost"])
	defs.get_quest("cull").requires = PackedStringArray(["cull"])
	var problems := " | ".join(defs.validate())
	assert_true(problems.contains("[quest_a] is in a prerequisite cycle"), problems)
	assert_true(problems.contains("[quest_b] is in a prerequisite cycle"), problems)
	assert_true(problems.contains("unknown quest ghost"), problems)
	assert_true(problems.contains("[quest_cull] requires itself"), problems)


func test_references_to_other_data() -> void:
	var defs := _valid()
	defs.get_quest("cull").items.append(QuestDefs.reward_from_dict({"item": "nope"}))
	var db := ItemDatabase.new()
	var problems := defs.validate_references(db, PackedStringArray(["thorn"]),
			PackedStringArray(), PackedStringArray())
	assert_eq(problems.size(), 2, str(problems))
	assert_eq(defs.validate_references(null, PackedStringArray(["husk"]), PackedStringArray(),
			PackedStringArray()), PackedStringArray())


func test_npc_names_and_givers() -> void:
	var defs := _valid()
	var quest := defs.get_quest("cull")
	quest.auto = false
	assert_true(" | ".join(defs.validate()).contains("no giver"), "not auto needs a giver")
	quest.giver = "corra"
	quest.turn_in = "ghost"
	defs.finish(quest)
	assert_eq(defs.validate(), PackedStringArray())
	var problems := defs.validate_npcs(PackedStringArray(["corra"]))
	assert_eq(problems.size(), 2, str(problems))  # turn_in and its talk step
	assert_true(problems[0].contains("NPC ghost"))
	assert_eq(defs.validate_npcs(PackedStringArray(["corra", "ghost"])), PackedStringArray())


func test_the_real_quests_file() -> void:
	var defs := QuestDefs.from_tuning()
	assert_eq(defs.validate(), PackedStringArray())
	assert_true(defs.order.size() >= 1, "some quests")
	var enemy_kinds := PackedStringArray()
	for file in Tuning.files_with_prefix("enemy_"):
		enemy_kinds.append(file.trim_prefix("enemy_"))
	var gather_targets := PackedStringArray()
	for kind in GatherNodeParams.all_kinds():
		gather_targets.append(kind.id)
		gather_targets.append(kind.tradeskill)
	gather_targets.append_array(TradeskillDefs.from_tuning().ids_in("gathering"))
	gather_targets.append_array(Skinning.skinnable_kinds())
	var recipe_ids := PackedStringArray(RecipeDefs.from_tuning().recipes.keys())
	assert_eq(defs.validate_references(ItemDatabase.from_tuning(), enemy_kinds, gather_targets,
			recipe_ids), PackedStringArray())
	for id: Variant in Tuning.get_optional("testing", "quests", "bot_quests", []):
		assert_true(defs.has_quest(str(id)), "bot quest %s exists" % id)
	assert_eq(defs.validate_npcs(PackedStringArray(NpcDefs.from_tuning().npcs.keys())),
			PackedStringArray())
	assert_eq(defs.validate_skills(TradeskillDefs.from_tuning().order), PackedStringArray())
