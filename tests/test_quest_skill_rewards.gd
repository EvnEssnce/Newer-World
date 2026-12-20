extends TestCase
## Quests and tradeskills (Iron Under Ice's rules): a quest's requires_skills
## gate (accept, the giver's offer and mark), skill_xp rewards (granted
## through TradeskillSystem.grant_xp, which also reports them for character
## XP), and the class_weapon reward (the tier item of the weapon held). Quests
## and items built by hand.

var defs: QuestDefs
var rules: QuestRules
var levels := {}


func _skill_level(skill: String) -> int:
	return int(levels.get(skill, 1))


func _quest(id: String) -> QuestDefs.Quest:
	var quest := defs.add_quest(id, id.capitalize())
	var step := QuestDefs.Step.new()
	step.objectives.append(QuestDefs.objective_from_dict({"kind": "talk", "target": "sela"}))
	quest.steps.append(step)
	return quest


func before_each() -> void:
	defs = QuestDefs.new()
	levels = {}
	var iron := _quest("iron")
	iron.auto = false
	iron.giver = "tovin"
	iron.requires_skills = {"mining": 20}
	rules = QuestRules.new(defs)
	rules.skill_level = _skill_level


func test_a_skill_level_gates_accepting_and_the_offer() -> void:
	assert_eq(rules.accept_error("iron", 30, "tovin"), "Iron needs Mining 20.")
	assert_eq(rules.offers_from("tovin", 30), PackedStringArray(), "no offer below the level")
	assert_eq(rules.npc_mark("tovin", 30), NpcDefs.MARK_NONE, "no ! over Tovin yet")
	levels["mining"] = 19
	assert_true(rules.accept("iron", 30, "tovin").contains("Mining 20"))
	levels["mining"] = 20
	assert_eq(rules.npc_mark("tovin", 30), NpcDefs.MARK_OFFER)
	assert_eq(rules.accept("iron", 30, "tovin"), "")


func test_no_skill_source_means_level_0() -> void:
	var bare := QuestRules.new(defs)
	assert_eq(bare.level_in("mining"), 0)
	assert_true(bare.accept_error("iron", 30, "tovin").contains("Mining 20"))


func test_every_required_skill_counts() -> void:
	defs.get_quest("iron").requires_skills = {"mining": 20, "smelting": 5}
	levels["mining"] = 25
	assert_true(rules.accept_error("iron", 1, "tovin").contains("Smelting 5"))
	levels["smelting"] = 5
	assert_eq(rules.accept_error("iron", 1, "tovin"), "")


func test_skill_dictionaries_from_data_and_validation() -> void:
	assert_eq(QuestDefs.skill_levels_from({"mining": 20, "logging": 12.0}),
			{"mining": 20, "logging": 12})
	assert_eq(QuestDefs.skill_levels_from({"mining": "x"}), {"mining": -1}, "not a number")
	assert_eq(QuestDefs.skill_levels_from([1, 2]), {}, "not a Dictionary")
	assert_eq(defs.validate(), PackedStringArray())
	var quest := defs.get_quest("iron")
	quest.requires_skills = {"mining": 0}
	quest.skill_xp = {"smelting": -5}
	assert_eq(defs.validate().size(), 2, "a level below 1 and negative XP")
	quest.requires_skills = {"mining": 20}
	quest.skill_xp = {"cooking": 100}
	assert_eq(defs.validate_skills(PackedStringArray(["mining", "smelting"])),
			PackedStringArray(["[quest_iron] names tradeskill cooking, not in tradeskills.cfg"]))


func _weapon(db: ItemDatabase, id: String, weapon_type: String, tier: int) -> void:
	var def := ItemDatabase.ItemDef.new()
	def.id = id
	def.slot = "weapon"
	def.weapon_type = weapon_type
	def.tier = tier
	def.primary_base = 100.0
	db.items[id] = def


func _db() -> ItemDatabase:
	var db := ItemDatabase.new()
	for id in ["common", "rare"]:
		var rarity := ItemDatabase.RarityDef.new()
		rarity.id = id
		rarity.name = id.capitalize()
		db.rarities[id] = rarity
	db.rarity_order = PackedStringArray(["common", "rare"])
	db.tier_gear_score_min = PackedInt32Array([100, 200])
	db.tier_gear_score_max = PackedInt32Array([199, 299])
	_weapon(db, "iron_spear", "spear", 1)
	_weapon(db, "gloom_spear", "spear", 2)
	_weapon(db, "iron_bow", "longbow", 1)
	_weapon(db, "frost_bow", "longbow", 2)
	return db


func test_a_class_weapon_reward_is_the_tier_item_of_the_weapon_held() -> void:
	var db := _db()
	assert_eq(QuestRules.class_weapon_item(db, "spear", 2), "gloom_spear")
	assert_eq(QuestRules.class_weapon_item(db, "longbow", 2), "frost_bow")
	assert_eq(QuestRules.class_weapon_item(db, "longbow", 3), "", "no tier 3 bow")
	assert_eq(QuestRules.class_weapon_item(db, "", 2), "", "no weapon")
	var quest := defs.get_quest("iron")
	quest.items.append(QuestDefs.reward_from_dict({"class_weapon": true, "tier": 2,
			"rarity": "rare", "gear_score": 215}))
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var items := QuestRules.reward_items(quest, db, rng, "longbow")
	assert_eq(items.size(), 1)
	assert_eq(items[0].item_id, "frost_bow")
	assert_eq(items[0].rarity, "rare")
	assert_eq(items[0].gear_score, 215)
	assert_eq(QuestRules.reward_items(quest, db, rng, "").size(), 0, "no weapon held: nothing")


func test_class_weapon_rewards_are_validated() -> void:
	var quest := defs.get_quest("iron")
	quest.items.append(QuestDefs.reward_from_dict({"class_weapon": true, "rarity": "rare"}))
	assert_eq(defs.validate().size(), 1, "no tier")
	quest.items[0] = QuestDefs.reward_from_dict({"class_weapon": true, "tier": 2, "rarity": "rare"})
	assert_eq(defs.validate(), PackedStringArray())
	var db := _db()
	assert_eq(defs.validate_references(db, PackedStringArray(), PackedStringArray(),
			PackedStringArray()), PackedStringArray())
	_weapon(db, "iron_axe", "dual_axes", 1)
	assert_eq(defs.validate_references(db, PackedStringArray(), PackedStringArray(),
			PackedStringArray()).size(), 1, "a weapon with no tier 2 item")
	quest.items[0].rarity = "mythic"
	db.items.erase("iron_axe")
	assert_eq(defs.validate_references(db, PackedStringArray(), PackedStringArray(),
			PackedStringArray()).size(), 1, "an unknown rarity")


func test_the_quest_log_shows_skill_xp_and_the_class_weapon() -> void:
	var quest := defs.get_quest("iron")
	quest.xp = 900
	quest.skill_xp = {"mining": 600, "smelting": 400}
	quest.items.append(QuestDefs.reward_from_dict({"class_weapon": true, "tier": 2,
			"rarity": "rare", "gear_score": 215}))
	assert_eq(QuestLogView.reward_lines(quest, _db()), PackedStringArray(["900 XP",
			"600 Mining XP", "400 Smelting XP",
			"A tier 2 weapon of the kind you hold (Rare, GS 215)"]))


func test_skill_xp_is_granted_through_tradeskills_on_completion() -> void:
	const PEER := 5
	var quest := defs.get_quest("iron")
	quest.skill_xp = {"mining": 600, "smelting": 400}
	var skills := TradeskillSystem.new()
	skills.defs = TradeskillDefs.current()
	skills._skills[PEER] = Tradeskills.new(skills.defs)
	var earned := {}
	skills.xp_earned.connect(func(peer: int, skill: String, xp: int) -> void:
		earned[skill] = xp if peer == PEER else -1)
	var system := QuestSystem.new()
	system.defs = defs
	system.tradeskills = skills
	var mine := QuestRules.new(defs)
	mine.skill_level = func(skill: String) -> int: return skills.level(PEER, skill)
	system._rules[PEER] = mine
	skills._skills[PEER].add_xp("mining", 1_000_000)  # well past 20
	assert_eq(system.accept(PEER, "iron", "tovin"), "")
	var before := skills._skills[PEER].xp("smelting") + skills._skills[PEER].level("smelting") * 1000
	system.on_talked(PEER, "sela")
	assert_true(mine.is_completed("iron"), "talk to Sela: done (no turn_in, no items)")
	assert_eq(earned, {"mining": 600, "smelting": 400}, "reported for character XP")
	var after := skills._skills[PEER].xp("smelting") + skills._skills[PEER].level("smelting") * 1000
	assert_true(after > before, "Smelting XP went up")
	system.free()
	skills.free()
