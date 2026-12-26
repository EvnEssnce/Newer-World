extends TestCase
## The tier 2 tradeskill quests in the real data (design/quests.md "Iron Under
## Ice" and "Bark That Won't Burn"): Tovin offers each only at the skill's
## level 20, his letter goes north, the camp, the gathering and the refining
## count, the hand-in takes the four refined pieces, and the rewards are
## 900 XP, the skills' XP and a Rare tier 2 weapon of the kind held at GS 215.


func _bag(held: Dictionary) -> Callable:
	return func(item_id: String) -> int: return int(held.get(item_id, 0))


func _walk(id: String, skill: String, turn_in: String, letter: String, camp: String,
		campmate: String, node: String, recipe: String, refined: String) -> void:
	var defs := QuestDefs.from_tuning()
	var quest := defs.get_quest(id)
	assert_true(quest != null, "quests.cfg has %s" % id)
	if quest == null:
		return
	assert_eq(quest.giver, "tovin")
	assert_eq(quest.turn_in, turn_in)
	assert_eq(quest.requires_skills, {skill: 20})
	var levels := {}
	var rules := QuestRules.new(defs)
	rules.skill_level = func(s: String) -> int: return int(levels.get(s, 1))
	assert_false(rules.offers_from("tovin", 30).has(id), "no offer below %s 20" % skill)
	assert_true(rules.accept(id, 30, "tovin").contains("20"), "refused below the level")
	levels[skill] = 20
	assert_true(rules.offers_from("tovin", 30).has(id), "offered at %s 20" % skill)
	assert_eq(rules.accept(id, 30, "tovin"), "")
	var moved := rules.on_accepted_from(id, "tovin")
	assert_true(moved.size() == 1 and moved[0].step_done, "taking it is talking to Tovin")
	assert_eq(quest.steps[0].give.size(), 1)
	assert_eq(quest.steps[0].give[0].item_id, letter, "the letter is handed over")
	var take := {}
	assert_eq(rules.on_deliver(turn_in, _bag({}), take).size(), 0, "no letter, no delivery")
	assert_eq(rules.on_deliver(turn_in, _bag({letter: 1}), take).size(), 1)
	assert_eq(take.get(letter), 1, "the letter is taken")
	assert_eq(rules.sense_points().size(), 1, "an arc points at the camp")
	assert_eq(rules.on_kill("warden", "elsewhere").size(), 0, "another camp's Gloamwarden")
	assert_eq(rules.on_kill("warden", camp).size(), 1)
	for i in 3:
		assert_eq(rules.on_kill(campmate, camp).size(), 1)
	assert_eq(rules.on_gather(node, skill, 11).size(), 1)
	var last := rules.on_gather(node, skill, 1)
	assert_true(last.size() == 1 and last[0].step_done, "12 gathered")
	assert_eq(rules.on_craft(recipe, 4).size(), 1)
	assert_true(rules.is_at_turn_in(id, turn_in), "then the hand-in")
	assert_eq(rules.consume_error(id, _bag({refined: 3})), "%s needs 4 %s." % [quest.name,
			refined.capitalize()], "the four refined pieces are handed in")
	assert_eq(rules.consume_error(id, _bag({refined: 4})), "")
	rules.turn_in(id, turn_in)
	assert_true(rules.complete(id) != null)


func test_iron_under_ice_walkthrough() -> void:
	_walk("iron_under_ice", "mining", "sela", "tovins_letter", "frostgate_husks", "husk",
			"gloomsteel", "gloomsteel_ingot", "gloomsteel_ingot")


func test_bark_that_wont_burn_walkthrough() -> void:
	_walk("bark_that_wont_burn", "logging", "hollis", "tovins_note", "rimewood_thicket", "thorn",
			"frostbark", "frostbark_plank", "frostbark_plank")


func test_the_rewards() -> void:
	var defs := QuestDefs.from_tuning()
	var db := ItemDatabase.from_tuning()
	for entry: Array in [["iron_under_ice", {"mining": 600, "smelting": 400}],
			["bark_that_wont_burn", {"logging": 600, "timbercraft": 400}]]:
		var quest := defs.get_quest(entry[0])
		if quest == null:
			continue
		assert_eq(quest.xp, 2000)
		assert_eq(quest.skill_xp, entry[1])
		assert_eq(quest.items.size(), 1)
		var reward := quest.items[0]
		assert_true(reward.class_weapon and reward.tier == 2, "a tier 2 class weapon")
		assert_eq(reward.rarity, "rare")
		assert_eq(db.clamp_to_tier(reward.gear_score, 2), 215, "GS 215, inside tier 2's band")
	# Every class's every weapon has a tier 2 item to give.
	for class_id in ClassDef.all_ids():
		var class_def := ClassDef.from_tuning(class_id)
		for weapon in class_def.weapons:
			var item_id := QuestRules.class_weapon_item(db, weapon, 2)
			assert_true(not item_id.is_empty(), "%s: a tier 2 %s" % [class_def.id, weapon])
			if not item_id.is_empty():
				assert_eq(db.items[item_id].weapon_type, weapon)


func test_the_letters_are_quest_items_and_the_skills_exist() -> void:
	var db := ItemDatabase.from_tuning()
	for id in ["tovins_letter", "tovins_note"]:
		var def: ItemDatabase.ItemDef = db.items.get(id)
		assert_true(def != null and def.quest, "%s is a quest item" % id)
	var skills := PackedStringArray(TradeskillDefs.from_tuning().order)
	assert_eq(QuestDefs.from_tuning().validate_skills(skills), PackedStringArray())
