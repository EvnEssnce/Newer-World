extends TestCase
## QuestRules: accepting (prerequisites, level, givers, a full log, twice),
## progress per objective kind, steps moving on, completing, abandoning,
## reward items into the bag (all or none), and the save round trip with
## unknown quests dropped. Quests are built by hand.

var defs: QuestDefs
var rules: QuestRules


func _objective(kind: String, target: String, count: int = 1) -> QuestDefs.Objective:
	return QuestDefs.objective_from_dict({"kind": kind, "target": target, "count": count})


func _quest(id: String, steps: Array) -> QuestDefs.Quest:
	var quest := defs.add_quest(id, id.capitalize())
	for objectives: Array in steps:
		var step := QuestDefs.Step.new()
		for objective: QuestDefs.Objective in objectives:
			step.objectives.append(objective)
		quest.steps.append(step)
	return quest


func before_each() -> void:
	defs = QuestDefs.new()
	defs.max_active = 3
	_quest("cull", [[_objective("kill", "husk", 3)]])
	var forge := _quest("forge", [[_objective("gather", "ore", 4), _objective("gather", "fiber", 1)],
			[_objective("craft", "ingot", 2)]])
	forge.xp = 120
	var shrine := _quest("shrine", [[QuestDefs.objective_from_dict(
			{"kind": "reach", "x": 10.0, "z": -5.0, "radius": 4.0, "count": 9})]])
	shrine.requires = PackedStringArray(["cull"])
	shrine.min_level = 2
	rules = QuestRules.new(defs)


func test_accept_and_its_refusals() -> void:
	assert_eq(rules.accept("nope", 1), "There's no such quest.")
	assert_eq(rules.accept("cull", 1), "")
	assert_true(rules.is_active("cull"))
	assert_true(rules.accept("cull", 1).contains("already under way"))
	assert_true(rules.accept("shrine", 5).contains("needs Cull first"))
	rules.completed.append("cull")
	rules.active.erase("cull")
	assert_true(rules.accept("shrine", 1).contains("needs level 2"))
	assert_eq(rules.accept("shrine", 2), "")
	assert_true(rules.accept("cull", 1).contains("already completed"))


func test_the_log_holds_max_active() -> void:
	_quest("a", [[_objective("talk", "maera")]])
	_quest("b", [[_objective("talk", "maera")]])
	_quest("c", [[_objective("talk", "maera")]])
	for id in ["a", "b", "c"]:
		assert_eq(rules.accept(id, 1), "")
	assert_true(rules.accept("cull", 1).contains("full"))
	assert_true(rules.abandon("a"))
	assert_eq(rules.accept("cull", 1), "", "room again after abandoning")


func test_a_quest_with_a_giver_needs_that_npc() -> void:
	var quest := _quest("lesson", [[_objective("talk", "maera")]])
	quest.auto = false
	quest.giver = "maera"
	assert_true(rules.accept("lesson", 1).contains("offered by Maera"))
	assert_true(rules.accept("lesson", 1, "tovin").contains("offered by"))
	assert_eq(rules.accept("lesson", 1, "maera"), "")


func test_kills_count_up_to_the_count_and_complete() -> void:
	rules.accept("cull", 1)
	assert_eq(rules.on_kill("thorn").size(), 0, "another kind")
	var moved := rules.on_kill("husk")
	assert_eq(moved.size(), 1)
	assert_eq(moved[0].line(), "Kill husk 1/3")
	rules.on_kill("husk")
	moved = rules.on_kill("husk")
	assert_true(moved[0].step_done)
	assert_true(moved[0].quest_ready)
	assert_true(rules.is_ready("cull"))
	assert_eq(rules.on_kill("husk").size(), 0, "nothing past the count")
	assert_eq(rules.ready_ids(), PackedStringArray(["cull"]))
	var done := rules.complete("cull")
	assert_eq(done.id, "cull")
	assert_false(rules.is_active("cull"))
	assert_true(rules.is_completed("cull"))
	assert_eq(rules.complete("cull"), null, "only once")


func test_a_kill_objective_with_a_camp_counts_only_that_camp() -> void:
	var objective := _objective("kill", "thorn", 2)
	objective.camp = "west"
	_quest("thicket", [[objective]])
	rules.accept("thicket", 1)
	assert_eq(rules.on_kill("thorn", "east").size(), 0)
	assert_eq(rules.on_kill("thorn", "").size(), 0)
	assert_eq(rules.on_kill("thorn", "west").size(), 1)


func test_steps_move_on_when_every_objective_is_done() -> void:
	rules.accept("forge", 1)
	assert_eq(rules.on_craft("ingot", 1).size(), 0, "not the current step")
	var moved := rules.on_gather("ore", "mining", 3)
	assert_eq(moved[0].count, 3)
	moved = rules.on_gather("ore", "mining", 5)
	assert_eq(moved[0].count, 4, "capped at the count")
	assert_false(moved[0].step_done, "fiber still open")
	moved = rules.on_gather("fiber", "harvesting", 1)
	assert_true(moved[0].step_done)
	assert_false(moved[0].quest_ready)
	assert_eq(rules.active["forge"].step, 1)
	assert_eq(rules.active["forge"].counts, PackedInt32Array([0]), "the new step starts at 0")
	moved = rules.on_craft("ingot", 2)
	assert_true(moved[0].quest_ready)


func test_gather_targets_can_name_the_skill() -> void:
	_quest("dig", [[_objective("gather", "mining", 2)]])
	rules.accept("dig", 1)
	assert_eq(rules.on_gather("fiber", "harvesting", 3).size(), 0)
	assert_eq(rules.on_gather("gloomsteel", "mining", 3)[0].count, 2)


func test_reach_talk_and_interact() -> void:
	rules.completed.append("cull")
	rules.accept("shrine", 2)
	assert_true(rules.wants(QuestDefs.REACH))
	assert_eq(rules.on_reach(10.0, 0.0).size(), 0, "5 m away, radius 4")
	var moved := rules.on_reach(12.0, -3.0)
	assert_eq(moved.size(), 1)
	assert_eq(moved[0].needed, 1, "a reach counts once")
	assert_eq(moved[0].line(), "Reach (10, -5): done")
	assert_false(rules.wants(QuestDefs.REACH))
	_quest("chat", [[_objective("talk", "maera")], [_objective("interact", "brazier")]])
	rules.accept("chat", 1)
	assert_eq(rules.on_interact("brazier").size(), 0, "step 2 not yet")
	assert_eq(rules.on_talk("tovin").size(), 0)
	assert_true(rules.on_talk("maera")[0].step_done)
	assert_true(rules.on_interact("brazier")[0].quest_ready)


func test_one_event_moves_every_quest_that_wants_it() -> void:
	_quest("cull2", [[_objective("kill", "husk", 1)]])
	rules.accept("cull", 1)
	rules.accept("cull2", 1)
	assert_eq(rules.on_kill("husk").size(), 2)


func test_abandon_loses_progress() -> void:
	rules.accept("cull", 1)
	rules.on_kill("husk")
	assert_true(rules.abandon("cull"))
	assert_false(rules.abandon("cull"))
	rules.accept("cull", 1)
	assert_eq(rules.active["cull"].counts, PackedInt32Array([0]))


func test_turn_in_adds_a_talk_step() -> void:
	var quest := _quest("errand", [[_objective("kill", "husk")]])
	quest.turn_in = "corra"
	defs.finish(quest)
	assert_eq(quest.steps.size(), 2)
	rules.accept("errand", 1)
	rules.on_kill("husk")
	assert_false(rules.is_ready("errand"))
	assert_true(rules.is_at_turn_in("errand", "corra"))
	assert_true(quest.steps[1].turn_in)
	assert_eq(rules.on_talk("corra").size(), 0, "a plain talk doesn't hand it in")
	assert_eq(rules.turn_in("errand", "maera").size(), 0, "only to its turn_in NPC")
	assert_true(rules.turn_in("errand", "corra")[0].quest_ready)
	assert_eq(rules.turn_in("errand", "corra").size(), 0, "once")


func test_turn_in_needs_the_turn_in_step() -> void:
	var quest := _quest("errand", [[_objective("kill", "husk")]])
	quest.turn_in = "corra"
	defs.finish(quest)
	rules.accept("errand", 1)
	assert_false(rules.is_at_turn_in("errand", "corra"), "the kill isn't done")
	assert_eq(rules.turn_in("errand", "corra").size(), 0)
	assert_eq(rules.active["errand"].step, 0)


func test_a_talk_step_before_the_turn_in_still_moves_on_talk() -> void:
	var quest := _quest("chat", [[_objective("talk", "corra")]])
	quest.turn_in = "corra"
	defs.finish(quest)
	rules.accept("chat", 1)
	assert_eq(rules.on_talk("corra").size(), 1)
	assert_true(rules.is_at_turn_in("chat", "corra"))
	assert_eq(rules.on_talk("corra").size(), 0)


func _npc_quests() -> void:
	var cull := defs.get_quest("cull")
	cull.giver = "corra"
	cull.auto = false
	cull.offer_text = "Put them down."
	var errand := _quest("errand", [[_objective("kill", "husk")]])
	errand.giver = "corra"
	errand.turn_in = "oren"
	errand.complete_text = "Thank you."
	errand.summary = "Go see Oren."
	errand.requires = PackedStringArray(["cull"])
	defs.finish(errand)
	var deep := _quest("deep", [[_objective("kill", "crag")]])
	deep.giver = "corra"
	deep.min_level = 5


func test_offers_follow_accept_error() -> void:
	_npc_quests()
	assert_eq(rules.offers_from("corra", 1), PackedStringArray(["cull"]), "errand needs cull, deep level 5")
	assert_eq(rules.offers_from("corra", 5), PackedStringArray(["cull", "deep"]))
	assert_eq(rules.offers_from("oren", 5), PackedStringArray())
	assert_eq(rules.offers_from("", 5), PackedStringArray(), "no giver isn't an NPC")
	assert_eq(rules.accept("cull", 1, "corra"), "")
	assert_eq(rules.offers_from("corra", 1), PackedStringArray(), "taken: no longer offered")
	rules.on_kill("husk")
	rules.on_kill("husk")
	rules.on_kill("husk")
	assert_true(rules.is_completed("cull") or rules.is_ready("cull"))
	rules.complete("cull")
	assert_eq(rules.offers_from("corra", 1), PackedStringArray(["errand"]))


func test_a_full_log_offers_nothing() -> void:
	_npc_quests()
	for id in ["forge", "shrine", "deep"]:
		rules.active[id] = QuestRules.Active.new()
	assert_eq(rules.offers_from("corra", 9), PackedStringArray())
	assert_eq(rules.npc_mark("corra", 9), NpcDefs.MARK_NONE)


func test_intermediate_visits_mark_only_open_objectives_without_complete_buttons() -> void:
	var delivery := _objective("deliver", "tovin", 3)
	delivery.item = "ore"
	_quest("visit", [[_objective("talk", "oren"), _objective("kill", "husk")],
			[delivery], [_objective("talk", "corra")]])
	_quest("offer", [[_objective("kill", "husk")]]).giver = "oren"
	rules.accept("visit", 1)
	assert_eq(rules.npc_mark("oren", 1), NpcDefs.MARK_TURN_IN)
	assert_eq(rules.turn_ins_to("oren").size(), 0)
	assert_eq(_ids(rules.npc_options("oren", 1)), ["continue:visit", "offer:offer"], "two separate topics")
	rules.on_talk("oren")
	assert_eq(rules.npc_mark("oren", 1), NpcDefs.MARK_OFFER)
	var bag := Inventory.new(3)
	bag.add_stack("ore", 3, 2)
	assert_eq(rules.npc_mark("tovin", 1, bag.count_of), NpcDefs.MARK_NONE, "future step")
	rules.on_kill("husk")
	assert_eq(rules.npc_mark("tovin", 1, bag.count_of), NpcDefs.MARK_TURN_IN)
	bag.remove_count("ore", 1)
	assert_eq(rules.npc_mark("tovin", 1, bag.count_of), NpcDefs.MARK_NONE)
	bag.add_stack("ore", 1, 2)
	rules.on_deliver("tovin", bag.count_of, {})
	assert_eq(rules.npc_mark("tovin", 1, bag.count_of), NpcDefs.MARK_NONE)
	assert_eq(rules.npc_mark("corra", 1), NpcDefs.MARK_TURN_IN)


func test_marks_turn_in_outranks_offer() -> void:
	_npc_quests()
	assert_eq(rules.npc_mark("corra", 1), NpcDefs.MARK_OFFER)
	assert_eq(rules.npc_mark("oren", 1), NpcDefs.MARK_NONE)
	rules.completed.append("cull")
	rules.accept("errand", 1, "corra")
	assert_eq(rules.npc_mark("oren", 1), NpcDefs.MARK_NONE, "the kill isn't done yet")
	rules.on_kill("husk")
	assert_eq(rules.npc_mark("oren", 1), NpcDefs.MARK_TURN_IN)
	var also := _quest("also", [[_objective("kill", "thorn")]])
	also.giver = "oren"
	assert_eq(rules.offers_from("oren", 1), PackedStringArray(["also"]))
	assert_eq(rules.npc_mark("oren", 1), NpcDefs.MARK_TURN_IN, "turn_in outranks offer")
	rules.turn_in("errand", "oren")
	assert_eq(rules.npc_mark("oren", 1), NpcDefs.MARK_OFFER)


func test_npc_options_hand_ins_first_then_offers() -> void:
	_npc_quests()
	var options := rules.npc_options("corra", 1)
	assert_eq(options.size(), 1)
	assert_eq(options[0]["id"], "offer:cull")
	assert_eq(options[0]["text"], "Quest: Cull")
	assert_eq(options[0]["kind"], NpcDefs.KIND_OFFER)
	assert_eq(rules.offer_lines("cull"), PackedStringArray(["Put them down."]))
	rules.completed.append("cull")
	rules.accept("errand", 1, "corra")
	rules.on_kill("husk")
	var also := _quest("also", [[_objective("kill", "thorn")]])
	also.giver = "oren"
	options = rules.npc_options("oren", 1)
	assert_eq(options.size(), 2)
	assert_eq(options[0]["id"], "complete:errand")
	assert_eq(options[0]["text"], "Complete: Errand")
	assert_eq(options[0]["kind"], NpcDefs.KIND_TURN_IN)
	assert_eq(rules.complete_lines("errand"), PackedStringArray(["Thank you."]))
	assert_eq(options[1]["id"], "offer:also")
	assert_eq(rules.offer_lines("also"), PackedStringArray(), "no offer text or summary: nothing said")
	assert_eq(NpcDefs.clean_options(options).size(), 2, "the shape NpcSystem takes")
	assert_eq(rules.npc_options("errand_summary_check", 1), [])


func _ids(options: Array) -> Array:
	return options.map(func(option: Dictionary) -> String: return option["id"])


func test_a_topic_lists_only_its_own_options() -> void:
	_npc_quests()
	rules.completed.append("cull")
	rules.accept("errand", 1, "corra")
	rules.on_kill("husk")
	_quest("also", [[_objective("kill", "thorn")]]).giver = "oren"
	var none := func(_item: String) -> int: return 0
	assert_eq(_ids(rules.npc_options("oren", 1, none, "errand")), ["complete:errand", "topics"])
	assert_eq(rules.npc_options("oren", 1, none, "errand")[1]["kind"], NpcDefs.KIND_OFFER, "what's left: an offer")
	assert_eq(_ids(rules.npc_options("oren", 1, none, "gone")), ["topics"])
	assert_eq(rules.npc_options("oren", 1, none, "gone")[0]["kind"], NpcDefs.KIND_TURN_IN)
	assert_eq(rules.npc_options("maera", 1, none, "errand"), [], "nothing else to talk about")
	# An offer being told: take it or not, then the way back.
	assert_eq(_ids(rules.npc_options("oren", 1, none, "also")), ["accept:also", "later", "topics"])


func test_a_visit_moves_only_its_quest() -> void:
	var first := _objective("deliver", "tovin", 2)
	first.item = "ore"
	first.says = "Good ore."
	_quest("first", [[first]])
	var then := _objective("talk", "tovin")
	then.says = "And another thing."
	var second := _objective("deliver", "tovin", 2)
	second.item = "ore"
	var quest := _quest("second", [[second], [then]])
	quest.turn_in = "tovin"
	defs.finish(quest)
	rules.accept("first", 1)
	rules.accept("second", 1)
	var held := func(_item: String) -> int: return 2
	assert_eq(rules.visits_to("tovin", held), PackedStringArray(["first", "second"]))
	assert_eq(rules.visits_to("tovin"), PackedStringArray(), "nothing held")
	var take := {}
	var moved := rules.on_visit("second", "tovin", held, take)
	assert_eq(take, {"ore": 2}, "one quest's delivery only")
	assert_eq(moved.size(), 2, "handed over, then talked")
	assert_eq(rules.visit_lines(moved), PackedStringArray(["And another thing."]))
	assert_true(rules.is_at_turn_in("second", "tovin"), "the hand-in is still the player's to pick")
	assert_eq(rules.on_visit("second", "tovin", held, {}).size(), 0)
	assert_eq(rules.active["first"].step, 0, "the other quest didn't move")
	assert_eq(rules.visit_lines(rules.on_visit("first", "tovin", held, {})), PackedStringArray(["Good ore."]))
	assert_eq(rules.on_visit("nope", "tovin", held, {}).size(), 0)


func test_every_visit_in_the_real_quests_has_its_own_text() -> void:
	var real := QuestDefs.from_tuning()
	for id in real.order:
		var quest := real.get_quest(id)
		for i in quest.steps.size():
			if quest.steps[i].turn_in:
				continue
			for o in quest.steps[i].objectives:
				if not o.kind in [QuestDefs.TALK, QuestDefs.DELIVER]:
					continue
				if i == 0 and o.kind == QuestDefs.TALK and o.target == quest.giver:
					continue  # done as the quest is taken: offer_text
				assert_false(o.says.is_empty(), "%s step %d has no says" % [id, i + 1])


func test_dict_round_trip_and_unknown_quests_dropped() -> void:
	rules.accept("cull", 1)
	rules.on_kill("husk")
	rules.accept("forge", 1)
	rules.on_gather("fiber", "harvesting", 1)
	rules.completed.append("shrine")
	var data := rules.to_dict()
	var json: Variant = Persistence.decode(Persistence.encode(data))
	var copy := QuestRules.from_dict(json, defs)
	assert_eq(copy.to_dict(), data)
	assert_eq(copy.active.keys(), ["cull", "forge"], "accept order kept")

	data["active"]["gone"] = {"step": 0, "counts": [1]}
	data["completed"].append("old")
	var dropped := PackedStringArray()
	copy = QuestRules.from_dict(data, defs, dropped)
	assert_eq(dropped, PackedStringArray(["old", "gone"]))
	assert_false(copy.is_active("gone"))
	assert_false(copy.is_completed("old"))
	assert_eq(QuestRules.from_dict({}, defs).to_dict(), {"active": {}, "completed": []})


func test_from_dict_fits_stale_steps_and_counts() -> void:
	var data := {"active": {"cull": {"step": 0, "counts": [99, 4]},
			"forge": {"step": 7, "counts": []}}, "completed": "junk"}
	var copy := QuestRules.from_dict(data, defs)
	assert_true(copy.is_ready("cull"), "a step done by its saved counts moves on")
	assert_true(copy.is_ready("forge"), "a step past the end = ready")
	data = {"active": {"forge": {"step": 0, "counts": [2]}}}
	copy = QuestRules.from_dict(data, defs)
	assert_eq(copy.active["forge"].counts, PackedInt32Array([2, 0]))


func _item_db() -> ItemDatabase:
	var db := ItemDatabase.new()
	var common := ItemDatabase.RarityDef.new()
	common.id = "common"
	db.rarities["common"] = common
	db.rarity_order = PackedStringArray(["common"])
	db.tier_gear_score_min = PackedInt32Array([100])
	db.tier_gear_score_max = PackedInt32Array([199])
	var legs := ItemDatabase.ItemDef.new()
	legs.id = "legs"
	legs.slot = "legs"
	legs.primary_base = 10.0
	db.items["legs"] = legs
	var ingot := ItemDatabase.ItemDef.new()
	ingot.id = "ingot"
	ingot.slot = "resource"
	ingot.max_stack = 10
	db.items["ingot"] = ingot
	return db


func test_reward_items_are_rolled_in_band_and_go_in_all_or_none() -> void:
	var db := _item_db()
	var quest := defs.get_quest("cull")
	quest.items.append(QuestDefs.reward_from_dict({"item": "legs", "gear_score": 250}))
	quest.items.append(QuestDefs.reward_from_dict({"item": "ingot", "count": 12}))
	quest.items.append(QuestDefs.reward_from_dict({"item": "missing"}))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var items := QuestRules.reward_items(quest, db, rng)
	assert_eq(items.size(), 2, "unknown ids skipped")
	assert_eq(items[0].gear_score, 199, "kept in tier 1's band")
	assert_eq(items[0].rarity, "common")
	assert_eq(items[1].count, 12)

	var bag := Inventory.new(2)
	assert_false(QuestRules.put_in_bag(items, bag, db), "legs + 2 ingot stacks need 3 slots")
	assert_eq(bag.items.size(), 0, "nothing went in")
	bag.capacity = 3
	assert_true(QuestRules.put_in_bag(items, bag, db))
	assert_eq(bag.items.size(), 3)
	assert_eq(bag.count_of("ingot"), 12)


func test_an_npc_says_what_it_offers_at_a_higher_level() -> void:
	_npc_quests()
	defs.get_quest("cull").min_level = 5
	assert_eq(rules.offers_from("corra", 4), PackedStringArray())
	assert_true(rules.offers_later("corra", 4).has("cull"), "only the level is missing")
	assert_false(rules.offers_later("corra", 5).has("cull"), "offered now")
	assert_eq(rules.offers_later("", 1), PackedStringArray())
	rules.completed.append("cull")
	assert_false(rules.offers_later("corra", 1).has("cull"), "done")
