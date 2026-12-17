extends TestCase
## The quest loot tier unlock (PROGRESS.md §3 Q6, design/quests.md "How a final
## quest gates tier loot"): quests' unlocks_loot_tier, LootRules' quest tier,
## per-kind tiers with the kept and crafting paths, the grandfathering of older
## saves (QuestRules.settle_loot_tiers, saved in the quests dict), the feed
## line and the quest log's hint. Quest defs built by hand.

const STARTS := [1, 20, 45]
const W := "weaponsmithing"
const A := "armoring"

var defs: QuestDefs


func before_each() -> void:
	defs = QuestDefs.new()
	_quest("plain", 0)
	_quest("ridge", 2)
	_quest("thaw", 3)
	_quest("also_ridge", 2)


func _quest(id: String, tier: int) -> QuestDefs.Quest:
	var quest := defs.add_quest(id, id.capitalize())
	var step := QuestDefs.Step.new()
	var objective := QuestDefs.Objective.new()
	objective.kind = QuestDefs.TALK
	objective.target = "corra"
	step.objectives.append(objective)
	quest.steps.append(step)
	quest.unlocks_loot_tier = tier
	return quest


func _starts() -> PackedInt32Array:
	return PackedInt32Array(STARTS)


# --- Quest tier ---

func test_quest_tier_is_the_highest_completed_unlock() -> void:
	assert_eq(LootRules.quest_tier(PackedStringArray(), defs), 1, "tier 1 is always open")
	assert_eq(LootRules.quest_tier(PackedStringArray(["plain"]), defs), 1, "a quest without the key")
	assert_eq(LootRules.quest_tier(PackedStringArray(["ridge"]), defs), 2)
	assert_eq(LootRules.quest_tier(PackedStringArray(["thaw", "ridge"]), defs), 3)
	assert_eq(LootRules.quest_tier(PackedStringArray(["gone"]), defs), 1, "unknown ids count for nothing")
	assert_eq(LootRules.quest_tier(PackedStringArray(["ridge"]), null), 1)


func test_player_tiers_take_the_highest_path_per_kind() -> void:
	var tiers := LootRules.player_tiers(1, {}, {})
	for kind in [LootRules.KIND_WEAPON, LootRules.KIND_ARMOR, LootRules.KIND_WINGS]:
		assert_eq(tiers[kind], 1, "nothing done: tier 1 for %s" % kind)
	tiers = LootRules.player_tiers(2, {}, {})
	for kind in [LootRules.KIND_WEAPON, LootRules.KIND_ARMOR, LootRules.KIND_WINGS]:
		assert_eq(tiers[kind], 2, "a quest opens every kind: %s" % kind)
	tiers = LootRules.player_tiers(1, {LootRules.KIND_WEAPON: 3}, {LootRules.KIND_ARMOR: 2})
	assert_eq(tiers[LootRules.KIND_WEAPON], 3, "kept")
	assert_eq(tiers[LootRules.KIND_ARMOR], 2, "crafting path")
	assert_eq(tiers[LootRules.KIND_WINGS], 1)
	assert_eq(LootRules.player_tiers(0, {}, {})[LootRules.KIND_ARMOR], 1, "never below 1")


func test_crafting_path_alone_is_the_old_rule() -> void:
	# crafting_path=true with no quests and nothing kept = the placeholder as before.
	var crafting := LootRules.unlocked_tiers({W: 20, A: 5}, W, A, _starts())
	var tiers := LootRules.player_tiers(1, {}, crafting)
	assert_eq(tiers, crafting)


func test_capped_kill_follows_the_quest_tier() -> void:
	var db := ItemDatabase.new()
	db.rarity_order = ["common"]
	var r := ItemDatabase.RarityDef.new()
	r.id = "common"
	r.name = "Common"
	db.rarities["common"] = r
	db.tier_min_enemy_gear_score = PackedInt32Array([0, 200])
	db.tier_gear_score_min = PackedInt32Array([100, 200])
	db.tier_gear_score_max = PackedInt32Array([199, 299])
	for tier in [1, 2]:
		var item := ItemDatabase.ItemDef.new()
		item.id = "cap_%d" % tier
		item.name = item.id
		item.slot = "head"
		item.tier = tier
		item.primary_stat = "armor"
		item.primary_base = 10.0
		db.items[item.id] = item
	var table := ItemDatabase.LootTable.new()
	table.id = "t"
	table.drop_chance = 1.0
	table.rolls = 1
	table.relative = true
	table.gear_score_below = 10
	table.gear_score_above = 10
	table.item_weights = {"cap_1": 1}
	table.rarity_weights = {"common": 1}
	var rng := RandomNumberGenerator.new()
	rng.seed = 107
	var before := LootRules.player_tiers(LootRules.quest_tier(PackedStringArray(), defs), {}, {})
	var after := LootRules.player_tiers(LootRules.quest_tier(PackedStringArray(["ridge"]), defs), {}, {})
	var tier_2 := 0
	for i in 200:
		for item in LootRoller.roll_table(table, db, rng, 260, {}, before):
			assert_eq(db.items[item.item_id].tier, 1, "capped before the quest")
		for item in LootRoller.roll_table(table, db, rng, 260, {}, after):
			if db.items[item.item_id].tier == 2:
				tier_2 += 1
	assert_true(tier_2 > 100, "tier 2 drops once the quest is done (%d)" % tier_2)


# --- Grandfathering ---

func test_kept_tiers_from_saved_tradeskills() -> void:
	var kept := LootRules.kept_tiers({W: [25, 100], A: [3, 0]}, W, A, _starts())
	assert_eq(kept, {LootRules.KIND_WEAPON: 2, LootRules.KIND_WINGS: 2}, "only kinds above tier 1")
	assert_eq(LootRules.kept_tiers({}, W, A, _starts()), {}, "a new character keeps nothing")
	assert_eq(LootRules.kept_tiers({W: [10, 5], A: [19, 0]}, W, A, _starts()), {},
			"below tier 2's start: nothing")
	assert_eq(LootRules.kept_tiers({A: [50, 0]}, W, A, _starts()),
			{LootRules.KIND_ARMOR: 3, LootRules.KIND_WINGS: 3})
	assert_eq(LootRules.kept_tiers({W: "bad"}, W, A, _starts()), {}, "a malformed entry counts as level 1")


func test_settle_runs_once_and_round_trips() -> void:
	var old_save := {"active": {}, "completed": []}  # before the rule: no marker
	var rules := QuestRules.from_dict(old_save, defs)
	assert_false(rules.loot_tiers_settled)
	assert_true(rules.settle_loot_tiers({W: [30, 0]}, W, A, _starts()), "worked out now")
	assert_eq(rules.kept_loot_tiers, {LootRules.KIND_WEAPON: 2, LootRules.KIND_WINGS: 2})
	assert_false(rules.settle_loot_tiers({W: [60, 0], A: [60, 0]}, W, A, _starts()),
			"never again: later crafting levels don't add kept tiers")
	assert_eq(rules.kept_loot_tiers[LootRules.KIND_WEAPON], 2)
	var saved := rules.to_dict()
	assert_true(saved.has("kept_loot_tiers"), "saved with the quests")
	var loaded := QuestRules.from_dict(saved, defs)
	assert_true(loaded.loot_tiers_settled, "the marker comes back")
	assert_eq(loaded.kept_loot_tiers, rules.kept_loot_tiers)
	assert_false(loaded.settle_loot_tiers({A: [60, 0]}, W, A, _starts()))
	assert_eq(loaded.to_dict(), saved, "loads and saves the same")


func test_a_new_character_settles_with_nothing() -> void:
	var rules := QuestRules.new(defs)
	assert_false(rules.to_dict().has("kept_loot_tiers"), "unsettled: no marker written")
	assert_true(rules.settle_loot_tiers({}, W, A, _starts()))
	assert_eq(rules.kept_loot_tiers, {})
	assert_eq(rules.to_dict()["kept_loot_tiers"], {}, "the marker, empty")
	assert_true(QuestRules.from_dict(rules.to_dict(), defs).loot_tiers_settled)


func test_settled_save_fingerprint_is_stable() -> void:
	var rules := QuestRules.new(defs)
	rules.settle_loot_tiers({W: [50, 0]}, W, A, _starts())
	var save := CharacterSave.new()
	save.quests = rules.to_dict()
	var stored: Dictionary = Persistence.decode(Persistence.encode(save.quests))
	var again := CharacterSave.new()
	again.quests = QuestRules.from_dict(stored, defs).to_dict()
	assert_eq(again.fingerprint(), save.fingerprint())


# --- What the player sees ---

func test_unlock_line() -> void:
	assert_eq(LootRules.unlock_line(1, 2), "Tier 2 gear can now drop for you.")
	assert_eq(LootRules.unlock_line(2, 2), "", "no change: no line")
	assert_eq(LootRules.unlock_line(3, 2), "")


func test_next_unlock_text() -> void:
	assert_eq(LootRules.next_unlock_text(PackedStringArray(), defs), "Tier 2 loot: complete Ridge",
			"the lowest tier above, first in data order")
	assert_eq(LootRules.next_unlock_text(PackedStringArray(["ridge"]), defs),
			"Tier 3 loot: complete Thaw")
	assert_eq(LootRules.next_unlock_text(PackedStringArray(["thaw"]), defs), "", "nothing above")
	var all_kept := {LootRules.KIND_WEAPON: 2, LootRules.KIND_ARMOR: 2, LootRules.KIND_WINGS: 2}
	assert_eq(LootRules.next_unlock_text(PackedStringArray(), defs, all_kept),
			"Tier 3 loot: complete Thaw", "kept tiers on every kind count")
	assert_eq(LootRules.next_unlock_text(PackedStringArray(), defs, {LootRules.KIND_WEAPON: 2}),
			"Tier 2 loot: complete Ridge", "kept on one kind only: tier 2 still to open")
	var none := QuestDefs.new()
	_quest_in(none, "plain")
	assert_eq(LootRules.next_unlock_text(PackedStringArray(), none), "", "no quest unlocks anything")


func _quest_in(quest_defs: QuestDefs, id: String) -> void:
	quest_defs.add_quest(id)


# --- QuestDefs ---

func test_quest_defs_read_and_check_the_key() -> void:
	# A hand-made section in the loaded quests file, removed again after.
	var cfg: ConfigFile = Tuning._files.get("quests")
	assert_true(cfg != null, "quests.cfg loaded")
	cfg.set_value("quest_test_unlock", "name", "Unlock Test")
	cfg.set_value("quest_test_unlock", "unlocks_loot_tier", 2)
	cfg.set_value("quest_test_unlock", "step_1", [{"kind": "talk", "target": "corra"}])
	cfg.set_value("quest_test_plain", "name", "Plain Test")
	cfg.set_value("quest_test_plain", "step_1", [{"kind": "talk", "target": "corra"}])
	var read := QuestDefs.from_tuning()
	cfg.erase_section("quest_test_unlock")
	cfg.erase_section("quest_test_plain")
	assert_eq(read.get_quest("test_unlock").unlocks_loot_tier, 2)
	assert_eq(read.get_quest("test_plain").unlocks_loot_tier, 0, "left out = none")
	defs.get_quest("ridge").unlocks_loot_tier = -1
	var problems := defs.validate()
	assert_eq(problems.size(), 1, str(problems))
	assert_true(problems[0].contains("unlocks_loot_tier"))
