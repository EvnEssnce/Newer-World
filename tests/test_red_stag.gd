extends TestCase
## "Follow the Red Stag" (design/quests.md, Tovin's side quest): the real quest
## walked through QuestRules, its rewards (character XP, Skinning XP, Cured
## Leather), and the Strapped Padded recipes it teaches (requires_quest,
## CraftingRules.quest_error) on the real data and on hand-built recipes.


func _bag(held: Dictionary) -> Callable:
	return func(item_id: String) -> int: return int(held.get(item_id, 0))


func test_the_red_stag_walkthrough() -> void:
	var defs := QuestDefs.from_tuning()
	var quest := defs.get_quest("red_stag")
	assert_true(quest != null, "quests.cfg has red_stag")
	if quest == null:
		return
	assert_eq(quest.giver, "tovin")
	assert_eq(quest.turn_in, "tovin")
	var rules := QuestRules.new(defs)
	assert_false(rules.accept_error("red_stag", 1, "tovin").is_empty(), "after The Waking Core")
	for required in quest.requires:
		rules.completed.append(required)
	assert_eq(rules.accept("red_stag", 1, "tovin"), "")
	assert_eq(rules.on_accepted_from("red_stag", "tovin").size(), 1, "taking it from Tovin is the talk")
	assert_eq(rules.on_reach(0.0, 105.0).size(), 0, "not in town")
	assert_eq(rules.on_reach(-70.0, 148.0).size(), 1, "the herd's meadow")
	assert_eq(rules.on_kill("husk").size(), 0, "Husks don't count")
	for i in 3:
		assert_eq(rules.on_kill("hart", "emberhart_meadow").size(), 1, "Emberhart %d" % i)
	assert_eq(rules.on_gather("ore", "mining", 3).size(), 0, "ore isn't hide")
	assert_eq(rules.on_gather("hart", "skinning", 2).size(), 1)
	assert_eq(rules.on_gather("hart", "skinning", 1).size(), 1, "the third hide ends the step")
	assert_eq(rules.on_craft("cured_leather", 1).size(), 1, "the leather cured")
	assert_false(rules.is_ready("red_stag"), "to hand in to Tovin")
	assert_false(rules.consume_error("red_stag", _bag({})).is_empty(), "with a strip of leather")
	assert_eq(rules.consume_error("red_stag", _bag({"cured_leather": 1})), "")
	rules.turn_in("red_stag", "tovin")
	assert_true(rules.is_ready("red_stag"))
	assert_true(rules.complete("red_stag") != null)
	assert_true(rules.is_completed("red_stag"))


func test_skinning_before_the_kills_are_done_still_counts() -> void:
	var defs := QuestDefs.from_tuning()
	var rules := QuestRules.new(defs)
	for required in defs.get_quest("red_stag").requires:
		rules.completed.append(required)
	rules.accept("red_stag", 1, "tovin")
	rules.on_accepted_from("red_stag", "tovin")
	rules.on_reach(-72.0, 150.0)
	rules.on_kill("hart")
	assert_eq(rules.on_gather("hart", "skinning", 1).size(), 1, "kills and skins share a step")


func test_rewards() -> void:
	var quest := QuestDefs.from_tuning().get_quest("red_stag")
	assert_eq(quest.xp, 300)
	assert_eq(quest.tradeskill_xp, {"skinning": 200} as Dictionary[String, int])
	assert_eq(quest.items.size(), 1)
	assert_eq(quest.items[0].item_id, "cured_leather")
	assert_eq(quest.items[0].count, 3)
	var skills := TradeskillDefs.from_tuning()
	for skill in quest.tradeskill_xp:
		assert_true(skills.has_skill(skill), skill)
	var lines := QuestLogView.reward_lines(quest, ItemDatabase.current())
	assert_true(lines.has("200 Skinning XP"), str(lines))


func test_tradeskill_xp_validates() -> void:
	var defs := QuestDefs.new()
	var quest := defs.add_quest("q")
	var step := QuestDefs.Step.new()
	var talk := QuestDefs.Objective.new()
	talk.kind = QuestDefs.TALK
	talk.target = "npc"
	step.objectives.append(talk)
	quest.steps.append(step)
	quest.tradeskill_xp = {"skinning": 50}
	assert_eq(defs.validate(), PackedStringArray())
	quest.tradeskill_xp = {"skinning": 0}
	assert_eq(defs.validate().size(), 1)


func test_the_strapped_padded_recipes_need_the_quest() -> void:
	var recipes := RecipeDefs.from_tuning()
	var db := ItemDatabase.from_tuning()
	var taught := 0
	for recipe: RecipeDefs.Recipe in recipes.recipes.values():
		if recipe.requires_quest != "red_stag":
			continue
		taught += 1
		var def: ItemDatabase.ItemDef = db.items.get(recipe.output)
		assert_true(def != null and def.tier == 1 and def.slot in ["head", "chest", "legs"], recipe.id)
		assert_true(recipe.inputs.has("cured_leather"), recipe.id + " uses Cured Leather")
		assert_eq(CraftingRules.quest_error(recipe, PackedStringArray()),
				"Learned in the quest Follow the Red Stag.")
		assert_eq(CraftingRules.quest_error(recipe, PackedStringArray(["red_stag"])), "")
		var band := TradeskillDefs.from_tuning().gear_score_range(1, recipe.gear_tier(db))
		assert_true(band.x >= 120 and band.y <= 199, "tier 1's band")
	assert_eq(taught, 3, "cap, jerkin and leggings")
	assert_eq(CraftingRules.quest_error(recipes.get_recipe("padded_cap"), PackedStringArray()), "",
			"other recipes need no quest")


func test_requires_quest_must_name_a_quest() -> void:
	var recipes := RecipeDefs.from_tuning()
	var db := ItemDatabase.from_tuning()
	var skills := TradeskillDefs.from_tuning()
	assert_eq(recipes.validate(db, skills), PackedStringArray())
	recipes.get_recipe("strapped_padded_cap").requires_quest = "no_such_quest"
	assert_eq(recipes.validate(db, skills).size(), 1)
