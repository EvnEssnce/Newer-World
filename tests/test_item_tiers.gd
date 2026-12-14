extends TestCase
## Item tiers (F5): the tier a kill drops by the enemy's gear score, the
## lower-tier share, swapping a table's tier 1 item for its kind at another
## tier, validate() on tiers and families, and an item family's affix lean.
## A hand-built ItemDatabase (not data/).

var db: ItemDatabase
var rng: RandomNumberGenerator


func before_each() -> void:
	db = ItemDatabase.new()
	db.rarity_order = ["common", "epic"]
	_rarity("common", 0)
	_rarity("epic", 1)
	db.tier_min_enemy_gear_score = PackedInt32Array([0, 190, 300])
	db.lower_tier_share = 0.2
	for tier in [1, 2, 3]:
		_item("sword_%d" % tier, "weapon", "broadsword", "", tier)
		_item("wing_%d" % tier, "wings", "", "fighter", tier)
	_item("cap_1", "head", "", "", 1)
	_item("heavy_cap_2", "head", "", "", 2)
	_item("light_cap_2", "head", "", "", 2)
	_item("cap_3", "head", "", "", 3)
	_affix("hale", "max_health", ["head"])
	_affix("keen", "crit_chance", ["head", "weapon"])
	_affix("brisk", "stamina_regen_pct", ["head"])
	var table := ItemDatabase.LootTable.new()
	table.id = "test"
	table.drop_chance = 1.0
	table.rolls = 1
	table.relative = true
	table.gear_score_below = 10
	table.gear_score_above = 10
	table.item_weights = {"sword_1": 1, "cap_1": 1, "wing_1": 1}
	table.rarity_weights = {"common": 1}
	db.tables["test"] = table
	rng = RandomNumberGenerator.new()
	rng.seed = 2026


func _rarity(id: String, affix_count: int) -> void:
	var r := ItemDatabase.RarityDef.new()
	r.id = id
	r.name = id.capitalize()
	r.affix_count = affix_count
	db.rarities[id] = r


func _item(id: String, slot: String, weapon_type: String, class_id: String, tier: int) -> void:
	var item := ItemDatabase.ItemDef.new()
	item.id = id
	item.name = id.capitalize()
	item.slot = slot
	item.weapon_type = weapon_type
	item.class_id = class_id
	item.tier = tier
	item.primary_stat = "weapon_power" if slot == "weapon" else ("wing_power" if slot == "wings" else "armor")
	item.primary_base = 10.0
	db.items[id] = item


func _affix(id: String, stat: String, slots: PackedStringArray) -> void:
	var affix := ItemDatabase.AffixDef.new()
	affix.id = id
	affix.name = id.capitalize()
	affix.stat = stat
	affix.min_per_100_gs = 1.0
	affix.max_per_100_gs = 2.0
	affix.slots = slots
	db.affixes[id] = affix


# --- Which tier ---

func test_tier_by_enemy_gear_score() -> void:
	assert_eq(db.tier_count(), 3)
	assert_eq(db.tier_for_enemy(120), 1)
	assert_eq(db.tier_for_enemy(189), 1)
	assert_eq(db.tier_for_enemy(190), 2, "at the lowest tier 2 enemy GS")
	assert_eq(db.tier_for_enemy(299), 2)
	assert_eq(db.tier_for_enemy(300), 3)
	assert_eq(db.tier_for_enemy(600), 3, "past the last threshold stays the top tier")
	db.tier_min_enemy_gear_score = PackedInt32Array([0])
	assert_eq(db.tier_for_enemy(600), 1, "one entry: tier 1 only")


func test_tier_1_drops_never_draw_for_the_lower_tier() -> void:
	var a := RandomNumberGenerator.new()
	a.seed = 7
	var b := RandomNumberGenerator.new()
	b.seed = 7
	for i in 50:
		assert_eq(db.roll_drop_tier(150, a), 1)
	assert_eq(a.randi(), b.randi(), "tier 1 rolls take nothing from the RNG")


func test_lower_tier_share_is_about_a_fifth() -> void:
	var lower := 0
	var n := 20000
	for i in n:
		var tier := db.roll_drop_tier(200, rng)
		assert_true(tier == 1 or tier == 2, "tier 2 kill: tier %d" % tier)
		if tier == 1:
			lower += 1
	var share := float(lower) / n
	# 20000 draws at p = 0.2: standard deviation ~0.0028; allow ~5 of them.
	assert_almost(share, 0.2, 0.015, "share of tier 1 drops %.3f" % share)
	db.lower_tier_share = 0.0
	for i in 200:
		assert_eq(db.roll_drop_tier(350, rng), 3, "no share: always the enemy's tier")


# --- Which item ---

func test_tier_item_keeps_the_kind() -> void:
	assert_eq(db.tier_item("sword_1", 2, rng), "sword_2", "same weapon type")
	assert_eq(db.tier_item("sword_1", 3, rng), "sword_3")
	assert_eq(db.tier_item("wing_1", 2, rng), "wing_2", "same class's Wing Enhancement")
	assert_eq(db.tier_item("sword_3", 1, rng), "sword_1", "down too")
	assert_eq(db.tier_item("sword_1", 1, rng), "sword_1", "its own tier: unchanged")
	assert_eq(db.tier_item("sword_1", 5, rng), "sword_1", "no item at that tier: unchanged")
	assert_eq(db.tier_item("nothing", 2, rng), "nothing")
	var seen := {}
	for i in 200:
		var id := db.tier_item("cap_1", 2, rng)
		assert_true(id in ["heavy_cap_2", "light_cap_2"], id)
		seen[id] = true
	assert_eq(seen.size(), 2, "two families at tier 2: both drop")


func test_a_tier_2_kill_drops_tier_2_families_and_some_tier_1() -> void:
	var table: ItemDatabase.LootTable = db.tables["test"]
	var counts := {1: 0, 2: 0, 3: 0}
	for i in 3000:
		for item in LootRoller.roll_table(table, db, rng, 220):
			counts[db.items[item.item_id].tier] += 1
			assert_true(item.gear_score >= 210 and item.gear_score <= 230, "GS %d" % item.gear_score)
	assert_eq(counts[3], 0)
	var share: float = float(counts[1]) / (counts[1] + counts[2])
	assert_almost(share, 0.2, 0.04, "tier 1 share %.3f" % share)
	for i in 200:
		for item in LootRoller.roll_table(table, db, rng, 150):
			assert_eq(db.items[item.item_id].tier, 1, "a tier 1 kill drops tier 1")


func test_tier_1_kills_roll_as_before() -> void:
	# The same seed gives the same items with or without higher tiers in the data.
	var table: ItemDatabase.LootTable = db.tables["test"]
	var a := RandomNumberGenerator.new()
	a.seed = 99
	var with_tiers: Array = []
	for i in 30:
		for item in LootRoller.roll_table(table, db, a, 140):
			with_tiers.append([item.item_id, item.gear_score])
	db.tier_min_enemy_gear_score = PackedInt32Array([0])
	var b := RandomNumberGenerator.new()
	b.seed = 99
	var without: Array = []
	for i in 30:
		for item in LootRoller.roll_table(table, db, b, 140):
			without.append([item.item_id, item.gear_score])
	assert_eq(with_tiers, without)


# --- validate() ---

func test_hand_built_tiers_validate() -> void:
	assert_eq(db.validate(), PackedStringArray())


func test_validate_catches_bad_tiers() -> void:
	db.items["sword_2"].tier = 4
	var problems := db.validate()
	assert_true(problems.size() >= 1 and "tier 4" in problems[0], str(problems))
	db.items["sword_2"].tier = 0
	assert_true(db.validate().size() >= 1, "tier 0")


func test_validate_catches_a_missing_family_member() -> void:
	db.items.erase("wing_3")
	var problems := db.validate()
	assert_eq(problems.size(), 1, str(problems))
	assert_true("wings:fighter" in problems[0], problems[0])


func test_validate_catches_bad_thresholds() -> void:
	db.tier_min_enemy_gear_score = PackedInt32Array([0, 300, 190])
	assert_true(db.validate().size() >= 1, "falling thresholds")
	db.tier_min_enemy_gear_score = PackedInt32Array([10, 190, 300])
	assert_true(db.validate().size() >= 1, "must start at 0")
	db.tier_min_enemy_gear_score = PackedInt32Array([0, 190, 300])
	db.lower_tier_share = 1.5
	assert_eq(db.validate().size(), 1, "share over 1")


func test_validate_catches_bad_affix_weights() -> void:
	db.items["heavy_cap_2"].affix_weights = {"hale": 3.0}
	assert_eq(db.validate(), PackedStringArray(), "a head affix on a head piece")
	db.items["heavy_cap_2"].affix_weights = {"nope": 3.0}
	assert_eq(db.validate().size(), 1, "unknown affix")
	db.items["heavy_cap_2"].affix_weights = {"hale": -1.0}
	assert_eq(db.validate().size(), 1, "negative weight")
	db.items["heavy_cap_2"].affix_weights = {}
	db.items["sword_2"].affix_weights = {"hale": 2.0}
	assert_eq(db.validate().size(), 1, "an affix its slot can't roll")


# --- Affix lean ---

func test_affix_weights_lean_the_rolls() -> void:
	db.items["heavy_cap_2"].affix_weights = {"hale": 8.0}
	var hale := 0
	var n := 4000
	for i in n:
		var item := LootRoller.roll_item(db.items["heavy_cap_2"], "epic", 200, db, rng)
		assert_eq(item.affixes.size(), 1)
		if item.affixes.has("hale"):
			hale += 1
	# hale 8, keen 1, brisk 1: 80%.
	assert_almost(float(hale) / n, 0.8, 0.03, "leaned affix share")
	var plain := 0
	for i in n:
		if LootRoller.roll_item(db.items["light_cap_2"], "epic", 200, db, rng).affixes.has("hale"):
			plain += 1
	assert_almost(float(plain) / n, 1.0 / 3.0, 0.03, "no lean: even")


func test_zero_weight_affix_never_rolls_while_others_can() -> void:
	db.items["heavy_cap_2"].affix_weights = {"hale": 0.0}
	for i in 300:
		var item := LootRoller.roll_item(db.items["heavy_cap_2"], "epic", 200, db, rng)
		assert_false(item.affixes.has("hale"))


# --- Shown ---

func test_kind_text_names_the_tier() -> void:
	var item := Item.new()
	item.item_id = "sword_2"
	item.rarity = "common"
	assert_eq(item.tier(db), 2)
	assert_true(item.kind_text(db).ends_with("Tier 2"), item.kind_text(db))
	item.crafted = true
	assert_true(item.kind_text(db).ends_with("Tier 2  ·  Crafted"), item.kind_text(db))
	item.item_id = "unknown"
	assert_eq(item.tier_text(db), "Tier 1")


func test_real_data_has_every_family() -> void:
	var real := ItemDatabase.from_tuning()
	assert_eq(real.validate(), PackedStringArray())
	assert_true(real.tier_count() >= 3, "three tiers in loot.cfg [tiers]")
	for def: ItemDatabase.ItemDef in real.items.values():
		if def.tier >= 2 and not def.is_resource():
			assert_false(def.name.begins_with("Iron") or def.name.begins_with("Padded"),
					"%s: a tier %d family name" % [def.name, def.tier])
