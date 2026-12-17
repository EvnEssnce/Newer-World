extends TestCase
## Tier bands and the loot tier unlock (PROGRESS.md §3 T1, T3): item tiers'
## gear score bands (ItemDatabase.tier_band / clamp_to_tier), LootRules (which
## tiers a player has unlocked; the crafting path, loot.cfg [unlock]
## crafting_path; the quest path: tests/test_loot_unlock.gd) and kills
## capped by it. A hand-built
## ItemDatabase, plus checks that the real data's bands agree.

var db: ItemDatabase
var rng: RandomNumberGenerator
const STARTS := [1, 40, 75]


func before_each() -> void:
	db = ItemDatabase.new()
	db.rarity_order = ["common"]
	var r := ItemDatabase.RarityDef.new()
	r.id = "common"
	r.name = "Common"
	db.rarities["common"] = r
	db.tier_min_enemy_gear_score = PackedInt32Array([0, 200, 300])
	db.tier_gear_score_min = PackedInt32Array([100, 200, 300])
	db.tier_gear_score_max = PackedInt32Array([199, 299, 399])
	db.lower_tier_share = 0.2
	for tier in [1, 2, 3]:
		_item("sword_%d" % tier, "weapon", "broadsword", "", tier)
		_item("cap_%d" % tier, "head", "", "", tier)
		_item("wing_%d" % tier, "wings", "", "fighter", tier)
	var table := ItemDatabase.LootTable.new()
	table.id = "test"
	table.drop_chance = 1.0
	table.rolls = 1
	table.relative = true
	table.gear_score_below = 20
	table.gear_score_above = 20
	table.item_weights = {"sword_1": 1, "cap_1": 1, "wing_1": 1}
	table.rarity_weights = {"common": 1}
	db.tables["test"] = table
	rng = RandomNumberGenerator.new()
	rng.seed = 1214


func _item(id: String, slot: String, weapon_type: String, class_id: String, tier: int) -> void:
	var item := ItemDatabase.ItemDef.new()
	item.id = id
	item.name = id
	item.slot = slot
	item.weapon_type = weapon_type
	item.class_id = class_id
	item.tier = tier
	item.primary_stat = "armor"
	item.primary_base = 10.0
	db.items[id] = item


func _unlocked(tier: int) -> Dictionary:
	return {LootRules.KIND_WEAPON: tier, LootRules.KIND_ARMOR: tier, LootRules.KIND_WINGS: tier}


# --- Bands ---

func test_tier_bands_and_clamp() -> void:
	assert_eq(db.tier_band(1), Vector2i(100, 199))
	assert_eq(db.tier_band(2), Vector2i(200, 299))
	assert_eq(db.clamp_to_tier(250, 1), 199, "a tier 1 item is 199 at most")
	assert_eq(db.clamp_to_tier(190, 2), 200, "a tier 2 item is 200 at least")
	assert_eq(db.clamp_to_tier(150, 1), 150)
	db.tier_gear_score_min = PackedInt32Array()
	db.tier_gear_score_max = PackedInt32Array()
	assert_eq(db.clamp_to_tier(650, 1), 650, "no bands: only the drop floor and ceiling")


func test_validate_catches_bad_bands() -> void:
	assert_true(_band_problems().is_empty(), "the hand-built bands are fine")
	db.tier_gear_score_max = PackedInt32Array([199, 299])
	assert_false(_band_problems().is_empty(), "lists of different lengths")
	db.tier_gear_score_max = PackedInt32Array([199, 310, 399])
	assert_false(_band_problems().is_empty(), "overlapping bands")


func _band_problems() -> Array:
	return Array(db.validate()).filter(func(p: String) -> bool: return p.contains("[tiers]"))


func test_drops_stay_inside_their_tiers_band() -> void:
	for i in 300:
		for item in LootRoller.roll_table(db.tables["test"], db, rng, 210):
			var band := db.tier_band(db.items[item.item_id].tier)
			assert_true(item.gear_score >= band.x and item.gear_score <= band.y,
					"GS %d inside tier %d's band" % [item.gear_score, db.items[item.item_id].tier])


# --- LootRules ---

func test_tier_for_level() -> void:
	var starts := PackedInt32Array(STARTS)
	assert_eq(LootRules.tier_for_level(1, starts), 1)
	assert_eq(LootRules.tier_for_level(39, starts), 1)
	assert_eq(LootRules.tier_for_level(40, starts), 2)
	assert_eq(LootRules.tier_for_level(100, starts), 3)


func test_unlocked_tiers_by_skill() -> void:
	var unlocked := LootRules.unlocked_tiers({"weaponsmithing": 45, "armoring": 10},
			"weaponsmithing", "armoring", PackedInt32Array(STARTS))
	assert_eq(unlocked[LootRules.KIND_WEAPON], 2)
	assert_eq(unlocked[LootRules.KIND_ARMOR], 1)
	assert_eq(unlocked[LootRules.KIND_WINGS], 2, "Wing Enhancements: the higher of the two")
	var none := LootRules.unlocked_tiers({}, "weaponsmithing", "armoring", PackedInt32Array(STARTS))
	assert_eq(none[LootRules.KIND_WINGS], 1, "a skill not given counts as level 1")


func test_cap_tier() -> void:
	var sword: ItemDatabase.ItemDef = db.items["sword_1"]
	assert_eq(LootRules.cap_tier(3, sword, {}), 3, "no rule: no cap")
	assert_eq(LootRules.cap_tier(3, sword, {LootRules.KIND_WEAPON: 2}), 2)
	assert_eq(LootRules.cap_tier(1, sword, {LootRules.KIND_WEAPON: 3}), 1, "never raises a tier")


# --- Kills ---

func test_a_tier_1_enemy_never_drops_tier_2() -> void:
	for i in 300:
		for item in LootRoller.roll_table(db.tables["test"], db, rng, 180, {}, _unlocked(3)):
			assert_eq(db.items[item.item_id].tier, 1)


func test_a_tier_2_enemy_drops_tier_1_without_the_unlock() -> void:
	for i in 300:
		for item in LootRoller.roll_table(db.tables["test"], db, rng, 260, {}, _unlocked(1)):
			assert_eq(db.items[item.item_id].tier, 1, "capped at tier 1")
			assert_true(item.gear_score <= 199, "in tier 1's band")


func test_a_tier_2_enemy_drops_tier_2_with_the_unlock() -> void:
	var tier_2 := 0
	var total := 0
	for i in 500:
		for item in LootRoller.roll_table(db.tables["test"], db, rng, 260, {}, _unlocked(2)):
			total += 1
			if db.items[item.item_id].tier == 2:
				tier_2 += 1
	assert_true(tier_2 > total * 0.7 and tier_2 < total * 0.9, "about 80%% tier 2 (%d of %d)" % [tier_2, total])


func test_unlocks_are_per_kind_and_per_player() -> void:
	var weapons_only := {LootRules.KIND_WEAPON: 2, LootRules.KIND_ARMOR: 1, LootRules.KIND_WINGS: 1}
	var unlocked: Dictionary[int, Dictionary] = {4: weapons_only}
	for i in 200:
		var loot := LootRoller.roll_kill(db.tables["test"], db, [4, 5] as Array[int], rng, 260, {}, unlocked)
		for item: Item in loot[4]:
			var def: ItemDatabase.ItemDef = db.items[item.item_id]
			if def.slot != "weapon":
				assert_eq(def.tier, 1, "peer 4's armor and wings stay tier 1")


# --- Real data ---

func test_real_data_bands_agree() -> void:
	var items := ItemDatabase.from_tuning()
	var skills := TradeskillDefs.from_tuning()
	assert_true(items.tier_gear_score_min.size() >= items.tier_count(), "a band per item tier")
	assert_eq(items.tier_gear_score_min.size(), 5, "five bands (design/world.md)")
	for tier in range(1, items.tier_count() + 1):
		var band := items.tier_band(tier)
		# Crafts follow the drop band; tier 1's start at 120 (design/world.md).
		assert_eq(skills.tier_gear_score_max[tier - 1], band.y, "crafted tier %d tops out with its band" % tier)
		assert_true(skills.tier_gear_score_min[tier - 1] >= band.x, "crafted tier %d inside its band" % tier)
		if tier > 1:
			assert_eq(items.tier_min_enemy_gear_score[tier - 1], band.x,
					"tier %d enemies start where its band does" % tier)
	var order := PackedStringArray(Tuning.get_value("tradeskills", "tradeskills", "order"))
	assert_true(String(Tuning.get_value("loot", "unlock", "weapon_skill")) in order)
	assert_true(String(Tuning.get_value("loot", "unlock", "armor_skill")) in order)


func test_real_regions_use_the_bands() -> void:
	var items := ItemDatabase.from_tuning()
	for section in Tuning.get_sections("regions"):
		if not section.begins_with("region_"):
			continue
		var tier: int = Tuning.get_value("regions", section, "tier")
		var band := items.tier_band(tier)
		assert_eq(int(Tuning.get_value("regions", section, "gs_min")), band.x, section)
		assert_eq(int(Tuning.get_value("regions", section, "gs_max")), band.y, section)


func test_real_tradeskill_levels_follow_the_world_plan() -> void:
	# Evan's world plan (2026-12-14): cap 200, tiers unlock at 20/45/80/130, and
	# each tier's crafts reach their band's top at the next tier's start level.
	var skills := TradeskillDefs.from_tuning()
	var items := ItemDatabase.from_tuning()
	assert_eq(skills.level_cap, 200)
	assert_eq(skills.tier_start_level, PackedInt32Array([1, 20, 45, 80, 130]))
	assert_eq(skills.gear_score_range(1, 1).x, 120, "tier 1 crafts start at 120")
	assert_eq(skills.gear_score_range(20, 1).y, 199, "tier 1 tops out at level 20")
	assert_eq(skills.gear_score_range(20, 2).x, 200)
	assert_eq(skills.gear_score_range(45, 2).y, 299, "tier 2 tops out at level 45")
	assert_eq(skills.gear_score_range(45, 3).x, 300)
	assert_eq(skills.gear_score_range(80, 3).y, 399, "tier 3 tops out at level 80")
	assert_eq(skills.gear_score_range(200, 3).y, 399, "and stays there")
	var recipes := RecipeDefs.from_tuning()
	for r: RecipeDefs.Recipe in recipes.recipes.values():
		var tier := r.gear_tier(items)
		if r.output_kind != RecipeDefs.OUTPUT_GEAR or tier < 2:
			continue
		assert_true(r.level >= skills.tier_start_level[tier - 1]
				and r.level < skills.tier_start_level[tier], "%s within tier %d's levels" % [r.id, tier])
