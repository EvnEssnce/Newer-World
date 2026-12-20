extends TestCase
## Act 2's quests in the real data (design/quests.md 2.1 The Last Signal, 2.2
## Shards of the Ward, 2.4 The Stopped Harvest): the chain, their NPCs placed
## where the story has them, the camps and items they name, and the fourth
## tier 2 Gloamwarden at the Hoarstone circle.

const ACT_2_NPCS := ["sela", "hollis", "oren_north", "tamsin", "wyn"]


func test_the_chain_and_givers() -> void:
	var defs := QuestDefs.from_tuning()
	var npcs := NpcDefs.from_tuning()
	for id in ["last_signal", "shards_of_the_ward", "stopped_harvest"]:
		assert_true(defs.has_quest(id), "%s is in quests.cfg" % id)
	if not (defs.has_quest("last_signal") and defs.has_quest("shards_of_the_ward")
			and defs.has_quest("stopped_harvest")):
		return
	var signal_quest := defs.get_quest("last_signal")
	var shards := defs.get_quest("shards_of_the_ward")
	var harvest := defs.get_quest("stopped_harvest")
	assert_eq(signal_quest.requires, PackedStringArray(["ash_on_the_ridge"]))
	assert_eq(shards.requires, PackedStringArray(["last_signal"]))
	# 2.3 (pull_at_frostfang) comes from another branch: once it's here, 2.4 follows it.
	if defs.has_quest("pull_at_frostfang"):
		assert_eq(harvest.requires, PackedStringArray(["pull_at_frostfang"]))
	for quest: QuestDefs.Quest in [signal_quest, shards, harvest]:
		assert_false(quest.auto, "%s comes from its giver" % quest.id)
		assert_true(npcs.has_npc(quest.giver), "%s's giver %s" % [quest.id, quest.giver])
		assert_true(npcs.has_npc(quest.turn_in), "%s's turn-in %s" % [quest.id, quest.turn_in])
	assert_eq(signal_quest.giver, "oren")
	assert_eq(shards.giver, "sela")
	assert_eq(shards.turn_in, "oren_north")
	assert_eq(harvest.giver, "tamsin")
	assert_eq(harvest.turn_in, "tamsin")


func test_the_rewards_are_tier_2_rare_gear() -> void:
	var defs := QuestDefs.from_tuning()
	var db := ItemDatabase.from_tuning()
	for entry: Array in [["shards_of_the_ward", "head", 225], ["stopped_harvest", "legs", 240]]:
		var quest := defs.get_quest(entry[0])
		assert_true(quest != null and quest.items.size() == 1, "%s gives one piece" % entry[0])
		if quest == null or quest.items.size() != 1:
			continue
		var reward: QuestDefs.RewardItem = quest.items[0]
		var def: ItemDatabase.ItemDef = db.items.get(reward.item_id)
		assert_true(def != null, reward.item_id)
		if def:
			assert_eq(def.slot, entry[1])
			assert_eq(def.tier, 2)
		assert_eq(reward.rarity, "rare")
		assert_eq(reward.gear_score, entry[2])


func test_the_quest_items_and_no_shard_handed_back() -> void:
	var db := ItemDatabase.from_tuning()
	for id in ["ward_shard", "ember_sheaf"]:
		var def: ItemDatabase.ItemDef = db.items.get(id)
		assert_true(def != null, id)
		if def:
			assert_true(def.quest, "%s is a quest item" % id)
			assert_eq(def.max_stack, 4)
	var shards := QuestDefs.from_tuning().get_quest("shards_of_the_ward")
	if shards == null:
		return
	var gives := 0
	for step in shards.steps:
		for give in step.give:
			if give.item_id == "ward_shard":
				gives += give.count
	assert_eq(gives, 0, "2.2 keeps every shard: 2.3's Oren gives one as it starts")


func test_every_camp_a_quest_names_holds_that_kind_on_ashvale() -> void:
	var defs := QuestDefs.from_tuning()
	var map := GameMap.instantiate_map("ashvale")
	var camps := {}
	for marker in map.markers("EnemySpawns"):
		var key := "%s/%s" % [marker.get_meta("camp", ""), marker.get_meta("kind", "husk")]
		camps[key] = int(camps.get(key, 0)) + 1
	var named := 0
	for id in defs.order:
		for step in defs.quests[id].steps:
			for objective in step.objectives:
				if objective.camp.is_empty():
					continue
				named += 1
				assert_true(camps.has("%s/%s" % [objective.camp, objective.target]),
						"%s: camp %s has a %s" % [id, objective.camp, objective.target])
	assert_true(named >= 3, "Act 1 and 2 name camps")
	map.free()


func test_four_gloamwardens_stand_in_tier_2() -> void:
	var map := GameMap.instantiate_map("ashvale")
	var spawns := map.markers("EnemySpawns")
	var wardens := 0
	var hoarstone: Marker3D = null
	for marker in spawns:
		if String(marker.get_meta("kind", "")) != "warden":
			continue
		var gs := int(marker.get_meta("gear_score", 0))
		if gs >= 200 and gs <= 299:
			wardens += 1
		if marker.name == "HoarstoneWarden":
			hoarstone = marker
	assert_true(wardens >= 4, "%d tier 2 Gloamwardens" % wardens)
	assert_true(hoarstone != null, "HoarstoneWarden placed")
	if hoarstone:
		assert_eq(String(hoarstone.get_meta("camp", "")), "hoarstone_circle")
		assert_true(Vector2(hoarstone.position.x + 150, hoarstone.position.z + 395).length() < 6.0,
				"in the Hoarstone circle")
		var before := -1
		for i in spawns.size():
			if spawns[i].name == "OldCinderhide":
				before = i
		assert_true(spawns.find(hoarstone) > before, "after the older markers: their ids don't move")
	map.free()


func test_act_2_npcs_stand_where_the_story_has_them() -> void:
	var map := GameMap.instantiate_map("ashvale")
	var at := {}
	for marker in map.markers("Npcs"):
		at[String(marker.get_meta("npc", ""))] = Vector2(marker.position.x, marker.position.z)
	for id: String in ACT_2_NPCS:
		assert_true(at.has(id), "%s is placed" % id)
	if at.size() >= ACT_2_NPCS.size() and at.has("tamsin") and at.has("wyn"):
		for id in ["sela", "hollis", "oren_north"]:
			assert_true(at[id].distance_to(Vector2(-45, -285)) < 15.0, "%s at Coldmarch Watch" % id)
		assert_true(at["tamsin"].distance_to(Vector2(274.5, -266)) < 8.0, "Tamsin at the ford's lanterns")
		assert_true(at["wyn"].distance_to(Vector2(240, -310)) < 24.0, "Wyn in Lanternford")
	var calendar := false
	for marker in map.markers("Interactables"):
		if String(marker.get_meta("id", "")) == "sundial_calendar":
			calendar = true
			var p := Vector2(marker.position.x, marker.position.z)
			var from_dial := p.distance_to(Vector2(255, -392))
			# Outside the sundial's 3.2 m plinth, within reach of it.
			assert_true(from_dial > 2.6 and from_dial < 8.0, "at the Harvest Sundial (%.1f m)" % from_dial)
	assert_true(calendar, "the sundial calendar is placed")
	map.free()
