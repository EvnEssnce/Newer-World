extends TestCase
## The Thaw (design/quests.md 2.5 merged with Coldmarch's zone final quest):
## the real quest walked through QuestRules step by step, its rewards and
## tier 3 unlock (a tier 3 kill drops tier 3 gear only once it is done), and
## the map: the Rime Warden and its two Gloamwardens placed last in one camp
## away from Rime Hollow's Cragmaws, and the ring at the Frostfang Stones.


func _bag(held: Dictionary) -> Callable:
	return func(item_id: String) -> int: return int(held.get(item_id, 0))


func test_the_thaw_walkthrough() -> void:
	var defs := QuestDefs.from_tuning()
	var quest := defs.get_quest("the_thaw")
	assert_true(quest != null, "quests.cfg has the_thaw")
	if quest == null:
		return
	assert_eq(quest.giver, "sela")
	assert_eq(quest.turn_in, "sela")
	assert_eq(quest.unlocks_loot_tier, 3, "opens tier 3 loot")
	var rules := QuestRules.new(defs)
	for required in quest.requires:
		rules.completed.append(required)
	assert_eq(rules.accept("the_thaw", 30, "sela"), "")
	rules.on_accepted_from("the_thaw", "sela")
	assert_eq(rules.on_talk("oren_north").size(), 1, "Oren at the signal fire")
	assert_eq(rules.on_reach(-262.0, -520.0).size(), 1, "Rime Hollow")
	assert_eq(rules.on_kill("rime_warden", "rime_warden").size(), 0, "the boss doesn't count yet")
	assert_eq(rules.on_kill("warden", "rimewood_thicket").size(), 0, "another camp's Gloamwarden")
	assert_eq(rules.on_kill("warden", "rime_warden").size(), 1)
	assert_eq(rules.on_kill("warden", "rime_warden").size(), 1, "its second warder")
	var drops := rules.quest_drops("rime_warden", "rime_warden")
	assert_eq(drops.size(), 1, "the heartcore drops from the boss")
	assert_eq(drops[0]["item"], "frozen_heartcore")
	rules.on_kill("rime_warden", "rime_warden")
	assert_eq(rules.on_items(_bag({"frozen_heartcore": 1})).size(), 1, "carried: step done")
	var take := {}
	assert_eq(rules.on_interact("frostfang_ring", _bag({}), take).size(), 0, "no heartcore, no use")
	assert_eq(rules.on_interact("frostfang_ring", _bag({"frozen_heartcore": 1}), take).size(), 1)
	assert_eq(take.get("frozen_heartcore"), 1, "the heartcore is laid in (taken)")
	take = {}
	assert_eq(rules.on_deliver("hollis", _bag({"thawed_coal": 1}), take).size(), 1, "the coal to Hollis")
	assert_eq(take.get("thawed_coal"), 1)
	assert_false(rules.is_ready("the_thaw"), "still to hand in to Sela")
	rules.turn_in("the_thaw", "sela")
	assert_true(rules.is_ready("the_thaw"))
	assert_true(rules.complete("the_thaw") != null)
	assert_eq(LootRules.quest_tier(rules.completed, defs), 3)


func test_the_coal_is_given_as_the_heartcore_is_laid() -> void:
	var quest := QuestDefs.from_tuning().get_quest("the_thaw")
	var gives_coal := false
	for step in quest.steps:
		for entry in step.give:
			gives_coal = gives_coal or entry.item_id == "thawed_coal"
	assert_true(gives_coal, "a step gives the thawed coal")


func test_the_reward_is_an_epic_tier_2_chest_in_band() -> void:
	var quest := QuestDefs.from_tuning().get_quest("the_thaw")
	var db := ItemDatabase.current()
	assert_eq(quest.items.size(), 1)
	var reward := quest.items[0]
	var def: ItemDatabase.ItemDef = db.items.get(reward.item_id)
	assert_true(def != null and def.slot == "chest" and def.tier == 2, "a tier 2 chest")
	assert_eq(reward.rarity, "epic")
	assert_eq(db.clamp_to_tier(reward.gear_score, 2), reward.gear_score, "inside tier 2's band")
	assert_true(quest.xp >= 2400, "at least 2.5's 2,400 XP")


func test_a_tier_3_kill_drops_tier_3_only_after_the_thaw() -> void:
	var defs := QuestDefs.from_tuning()
	var db := ItemDatabase.new()
	db.rarity_order = ["common"]
	var r := ItemDatabase.RarityDef.new()
	r.id = "common"
	r.name = "Common"
	db.rarities["common"] = r
	db.tier_min_enemy_gear_score = PackedInt32Array([0, 200, 300])
	db.tier_gear_score_min = PackedInt32Array([100, 200, 300])
	db.tier_gear_score_max = PackedInt32Array([199, 299, 399])
	for tier in [1, 2, 3]:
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
	table.gear_score_below = 5
	table.gear_score_above = 5
	table.item_weights = {"cap_1": 1}
	table.rarity_weights = {"common": 1}
	var rng := RandomNumberGenerator.new()
	rng.seed = 108
	var ridge := LootRules.player_tiers(LootRules.quest_tier(PackedStringArray(["ash_on_the_ridge"]), defs), {}, {})
	var thaw := LootRules.player_tiers(LootRules.quest_tier(PackedStringArray(["ash_on_the_ridge", "the_thaw"]), defs), {}, {})
	var tier_3 := 0
	for i in 200:
		for item in LootRoller.roll_table(table, db, rng, 330, {}, ridge):
			assert_true(db.items[item.item_id].tier <= 2, "capped at tier 2 before The Thaw")
			assert_true(item.gear_score <= 299, "and inside tier 2's band")
		for item in LootRoller.roll_table(table, db, rng, 330, {}, thaw):
			if db.items[item.item_id].tier == 3:
				tier_3 += 1
				assert_true(item.gear_score >= 300, "tier 3 gear in tier 3's band")
	assert_true(tier_3 > 100, "tier 3 drops once The Thaw is done (%d)" % tier_3)


func test_the_rime_warden_and_its_warders_are_placed() -> void:
	var map := GameMap.instantiate_map("ashvale")
	var spawns := map.markers("EnemySpawns")
	var boss: Marker3D = null
	var warders: Array[Marker3D] = []
	var hollow: Array[Marker3D] = []
	for marker in spawns:
		if String(marker.get_meta("kind", "")) == "rime_warden":
			boss = marker
		elif String(marker.get_meta("camp", "")) == "rime_warden":
			warders.append(marker)
		elif String(marker.get_meta("camp", "")) == "rime_hollow":
			hollow.append(marker)
	assert_true(boss != null, "the Rime Warden is placed")
	if boss == null:
		map.free()
		return
	assert_eq(String(boss.get_meta("camp", "")), "rime_warden")
	assert_eq(int(boss.get_meta("gear_score", 0)), 299)
	assert_eq(warders.size(), 2, "two warders in its camp")
	for warder in warders:
		assert_eq(String(warder.get_meta("kind", "")), "warden", "%s is a Gloamwarden" % warder.name)
		assert_true(spawns.find(warder) > spawns.find(boss), "placed after the boss")
	assert_true(spawns.find(boss) > spawns.find(map.get_node("EnemySpawns/OldCinderhide")),
			"after the older markers (their ids don't move)")
	var at := Vector2(boss.position.x, boss.position.z)
	assert_true(at.distance_to(Vector2(-250, -520)) < 60.0, "at Rime Hollow")
	var params := EnemyParams.for_kind("rime_warden")
	var crag := EnemyParams.for_kind("crag")
	for marker in hollow:
		# A Cragmaw's aggro range from the farthest the boss's fight goes toward it
		# (its leash): pulling one in takes a deliberate run into the hollow.
		var d := at.distance_to(Vector2(marker.position.x, marker.position.z))
		assert_true(d > params.leash_range + crag.aggro_range, "%s %.0f m from the boss" % [marker.name, d])
	map.free()


func test_the_frostfang_ring_stands_among_the_stones() -> void:
	var map := GameMap.instantiate_map("ashvale")
	var ring: Marker3D = null
	for marker in map.markers("Interactables"):
		if String(marker.get_meta("id", "")) == "frostfang_ring":
			ring = marker
	assert_true(ring != null, "placed")
	if ring:
		for stone in ["FrostfangStone1", "FrostfangStone2", "FrostfangStone3"]:
			var body := map.get_node("Props/" + stone) as Node3D
			var d := Vector2(body.position.x - ring.position.x, body.position.z - ring.position.z).length()
			assert_true(d < 7.0, "%s %.1f m away" % [stone, d])
	map.free()
