extends TestCase
## Seals, cinders and tempering (AugmentDefs, TemperRules): what a craft with
## them costs and is sure to roll, seals from salvage, cinder finds, tempering's
## cost, limit and scaling. Hand-built data, plus the real files' validation.

var db: ItemDatabase
var defs: RecipeDefs
var skills: TradeskillDefs
var rng: RandomNumberGenerator
var recipe: RecipeDefs.Recipe
var level := 1


func before_each() -> void:
	db = ItemDatabase.new()
	db.rarity_order = ["common", "rare", "epic"]
	for i in 3:
		var rarity := ItemDatabase.RarityDef.new()
		rarity.id = db.rarity_order[i]
		rarity.name = rarity.id.capitalize()
		rarity.affix_count = i
		db.rarities[rarity.id] = rarity
	for id: String in ["blaze", "sear", "hearth"]:
		var affix := ItemDatabase.AffixDef.new()
		affix.id = id
		affix.name = id.capitalize()
		affix.stat = "crit_chance"
		affix.min_per_100_gs = 1.0
		affix.max_per_100_gs = 2.0
		affix.slots = ["head"] if id == "hearth" else ["weapon"]
		db.affixes[id] = affix
	for id: String in ["sharp", "keen", "crown", "later"]:
		var perk := PerkDefs.PerkDef.new()
		perk.id = id
		perk.name = id.capitalize()
		perk.slots = ["head"] if id == "crown" else ["weapon"]
		perk.built = id != "later"
		db.perks.perks[id] = perk
	db.perks.chances = {"common": 0.0, "rare": 0.5, "epic": 1.0}
	_item("sword", "weapon", 1)
	_item("ingot", "resource", 20)
	_item("plank", "resource", 20)
	var a := AugmentDefs.new()
	a.seals_per_craft = 3
	a.cinders_per_craft = 1
	a.seal_salvage = {"rare": 1, "epic": 2}
	a.find_chance = 1.0
	a.find_skills = {"mining": ["blaze"], "logging": ["sear", "hearth"]}
	a.min_rarity = "rare"
	a.temper_step = 10
	a.temper_cost_fraction = 0.25
	a.temper_rarity_multipliers = {"epic": 2.0}
	a.temper_xp_fraction = 0.5
	a.temper_time_fraction = 0.5
	a.temper_fallback_skill = "smithing"
	a.add_items(db)
	db.augments = a
	defs = RecipeDefs.new()
	recipe = defs.add_recipe("sword", "smithing", "forge")
	recipe.inputs = {"ingot": 8, "plank": 3}
	recipe.output_kind = RecipeDefs.OUTPUT_GEAR
	recipe.output = "sword"
	recipe.xp = 100
	recipe.craft_ticks = 120
	skills = TradeskillDefs.new()
	skills.level_cap = 101
	skills.tier_gear_score_min = [100]
	skills.tier_gear_score_max = [200]
	skills.tier_start_level = [1]
	skills.gear_score_spread = 10
	skills.rarity_weights_start = {"common": 1.0}
	skills.rarity_weights_end = {"common": 1.0}
	rng = RandomNumberGenerator.new()
	rng.seed = 5
	level = 1


func _item(id: String, slot: String, max_stack: int) -> void:
	var item := ItemDatabase.ItemDef.new()
	item.id = id
	item.name = id.capitalize()
	item.slot = slot
	item.max_stack = max_stack
	if slot == "weapon":
		item.weapon_type = "broadsword"
		item.primary_stat = "weapon_power"
		item.primary_base = 100.0
	db.items[id] = item


func _level_of(_skill: String) -> int:
	return level


func _bag(stacks: Dictionary) -> Inventory:
	var bag := Inventory.new(10)
	for id: String in stacks:
		bag.add_stack(id, stacks[id], 50)
	return bag


func _sword(rarity: String, gear_score: int, perk := "") -> Item:
	var item := LootRoller.roll_item(db.items["sword"], rarity, gear_score, db, rng)
	item.perk = perk
	return item


func test_real_data_is_consistent() -> void:
	var real := ItemDatabase.from_tuning()
	assert_eq(real.augments.validate(real, TradeskillDefs.from_tuning()), PackedStringArray())
	assert_eq(real.validate(), PackedStringArray())
	for perk: PerkDefs.PerkDef in real.perks.perks.values():
		assert_eq(real.items.has(AugmentDefs.seal_id(perk.id)), perk.built, perk.id)
	var tempers := RecipeDefs.from_tuning().stations.values().any(
			func(s: RecipeDefs.StationDef) -> bool: return s.tempers)
	assert_true(tempers, "some station tempers")


func test_items_exist_for_built_perks_and_found_stats() -> void:
	assert_true(db.items.has("seal_sharp"))
	assert_false(db.items.has("seal_later"), "not built")
	assert_eq(db.items["seal_sharp"].name, "Sharp Seal")
	assert_eq(db.items["cinder_blaze"].name, "Blaze Cinder")
	assert_true(db.items["cinder_blaze"].is_resource())


func test_augmented_costs_more_and_leaves_the_recipe_alone() -> void:
	assert_eq(db.augments.augmented(recipe, "", "", db), recipe)
	var both := db.augments.augmented(recipe, "sharp", "blaze", db)
	assert_eq(both.inputs, {"ingot": 8, "plank": 3, "seal_sharp": 3, "cinder_blaze": 1})
	assert_eq(both.id, recipe.id)
	assert_eq(both.craft_ticks, 120)
	assert_eq(recipe.inputs.size(), 2)
	assert_eq(recipe.with_perk, "")


func test_what_doesnt_fit_is_refused() -> void:
	assert_eq(db.augments.augmented(recipe, "crown", "", db), null, "a head perk")
	assert_eq(db.augments.augmented(recipe, "later", "", db), null, "not built")
	assert_eq(db.augments.augmented(recipe, "nope", "", db), null)
	assert_eq(db.augments.augmented(recipe, "", "hearth", db), null, "a head stat")
	assert_eq(db.augments.augmented(null, "sharp", "", db), null)
	recipe.output_kind = RecipeDefs.OUTPUT_ITEM
	assert_eq(db.augments.augmented(recipe, "sharp", "", db), null, "not gear")


func test_a_sealed_craft_is_sure_of_its_perk_and_stat() -> void:
	var both := db.augments.augmented(recipe, "keen", "sear", db)
	for i in 30:
		var bag := _bag({"ingot": 16, "plank": 6, "seal_keen": 6, "cinder_sear": 2})
		var made: Array[Item] = []
		assert_eq(CraftingRules.apply(both, 2, bag, 1, db, 50, skills, rng, made), "")
		for item in made:
			assert_eq(item.perk, "keen")
			assert_eq(item.rarity, "rare", "Common odds only, raised")
			assert_eq(item.affixes.keys(), ["sear"])
		assert_eq(bag.items.size(), 2, "everything used")


func test_a_craft_short_of_seals_changes_nothing() -> void:
	var sealed := db.augments.augmented(recipe, "keen", "", db)
	var bag := _bag({"ingot": 8, "plank": 3, "seal_keen": 2})
	assert_eq(CraftingRules.apply(sealed, 1, bag, 1, db, 50, skills, rng), "Not enough Keen Seal (2/3).")
	assert_eq(bag.count_of("ingot"), 8)
	assert_eq(bag.count_of("seal_keen"), 2)


func test_a_sure_stat_takes_one_of_the_usual_places() -> void:
	for i in 30:
		var item := LootRoller.roll_item(db.items["sword"], "epic", 100, db, rng, "sear")
		assert_eq(item.affixes.size(), 2)
		assert_true(item.affixes.has("sear"))


func test_salvage_gives_seals_of_the_perk() -> void:
	defs.salvage_fraction = 0.5
	assert_eq(SalvageRules.yield_of(_sword("epic", 100, "sharp"), db, defs),
			{"ingot": 4, "plank": 1, "seal_sharp": 2})
	assert_false(SalvageRules.yield_of(_sword("epic", 100), db, defs).has("seal_sharp"))
	assert_false(SalvageRules.yield_of(_sword("epic", 100, "gone"), db, defs).has("seal_gone"),
			"a perk the data no longer has")


func test_finds() -> void:
	assert_eq(db.augments.roll_find("mining", rng), "cinder_blaze")
	assert_eq(db.augments.roll_find("smithing", rng), "")
	db.augments.find_chance = 0.0
	assert_eq(db.augments.roll_find("mining", rng), "")


func test_tempering_raises_the_item_as_if_rolled_there() -> void:
	level = 101
	var item := _sword("rare", 150, "sharp")
	var stat: String = item.affixes.keys()[0]
	var affix := item.affixes[stat]
	var bag := _bag({"ingot": 5, "plank": 5})
	bag.add(item)
	assert_eq(TemperRules.apply(item.uid, bag, db, defs, skills, _level_of), "")
	assert_eq(item.gear_score, 160)
	assert_almost(item.primary_value, 100.0 * db.gear.factor(160), 0.001)
	assert_almost(item.affixes[stat], affix * 160.0 / 150.0, 0.0001)
	assert_eq(item.perk, "sharp")
	assert_eq(bag.count_of("ingot"), 3, "a quarter of 8")
	assert_eq(bag.count_of("plank"), 4, "a quarter of 3, rounded up")


func test_temper_plan() -> void:
	level = 101
	var plan := TemperRules.plan(_sword("epic", 195), db, defs, skills, _level_of)
	assert_eq(plan.gear_score, 200, "the last step stops at the limit")
	assert_eq(plan.inputs, {"ingot": 4, "plank": 2}, "an Epic costs double here")
	assert_eq(plan.xp, 50)
	assert_eq(plan.ticks, 60)
	assert_eq(plan.skill, "smithing")
	assert_eq(TemperRules.plan(Item.resource("ingot", 3), db, defs, skills, _level_of), null)


func test_tempering_refusals_change_nothing() -> void:
	var item := _sword("common", 115)
	var bag := _bag({"ingot": 20, "plank": 20})
	bag.add(item)
	assert_true(TemperRules.apply(item.uid, bag, db, defs, skills, _level_of).begins_with("As high as"),
			"past what level 1 could craft")
	level = 101
	bag.remove_count("ingot", 19)
	assert_eq(TemperRules.apply(item.uid, bag, db, defs, skills, _level_of), "Not enough Ingot (1/2).")
	assert_true(TemperRules.apply(999, bag, db, defs, skills, _level_of) != "")
	assert_eq(item.gear_score, 115)
	assert_eq(bag.count_of("plank"), 20)


func test_temper_needs_the_tiers_start_level() -> void:
	skills.tier_start_level = [20]
	var bag := _bag({"ingot": 20, "plank": 20})
	bag.add(_sword("common", 100))
	assert_true(TemperRules.check(bag.items[-1].uid, bag, db, defs, skills, _level_of).begins_with("Requires"))


func test_the_makers_name_is_kept() -> void:
	var item := _sword("rare", 100)
	assert_false(item.to_dict().has("maker"))
	item.crafted = true
	item.maker = "Maera"
	var copy := Item.from_dict(item.to_dict())
	assert_eq(copy.maker, "Maera")
	assert_true(copy.kind_text(db).ends_with("Crafted by Maera"))
