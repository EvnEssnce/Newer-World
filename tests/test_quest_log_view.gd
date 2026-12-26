extends TestCase
## QuestLogView: objective lines, the log's steps (done, current, later), the
## tracker's picks and lines, counter changes, rewards and NPC names. Quests
## and NPCs are built by hand.

var defs: QuestDefs
var rules: QuestRules
var npcs: NpcDefs


func _objective(kind: String, target: String, count: int = 1, text: String = "") -> QuestDefs.Objective:
	return QuestDefs.objective_from_dict({"kind": kind, "target": target, "count": count, "text": text})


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
	_quest("cull", [[_objective("kill", "husk", 3, "Husks slain")]])
	var forge := _quest("forge", [
			[_objective("gather", "ore", 4, "Ore dug"), _objective("gather", "fiber", 1, "Fiber cut")],
			[_objective("craft", "ingot", 2, "Ingots smelted")]])
	forge.turn_in = "tovin"
	defs.finish(forge)
	_quest("walk", [[QuestDefs.objective_from_dict(
			{"kind": "reach", "x": 1.0, "z": 2.0, "radius": 3.0, "text": "Reach the shrine"})]])
	_quest("many", [[_objective("kill", "a", 2, "A"), _objective("kill", "b", 2, "B"),
			_objective("kill", "c", 2, "C"), _objective("kill", "d", 2, "D")]])
	rules = QuestRules.new(defs)
	npcs = NpcDefs.new()
	npcs.add("tovin", "Tovin Coalhand", "Smith")


func test_objective_text_counts_and_single_objectives() -> void:
	var husks := defs.get_quest("cull").steps[0].objectives[0]
	assert_eq(QuestLogView.objective_text(husks, 2), "Husks slain 2/3")
	assert_eq(QuestLogView.objective_text(husks, 9), "Husks slain 3/3", "capped at the count")
	var shrine := defs.get_quest("walk").steps[0].objectives[0]
	assert_eq(QuestLogView.objective_text(shrine, 0), "Reach the shrine")


func test_turn_in_step_names_the_npc() -> void:
	var talk := defs.get_quest("forge").steps[2].objectives[0]
	assert_eq(QuestLogView.objective_text(talk, 0), "Return to Tovin")
	assert_eq(QuestLogView.objective_text(talk, 0, npcs), "Return to Tovin Coalhand")
	assert_eq(QuestLogView.npc_name(npcs, "maera"), "Maera", "unknown NPC: its id")
	assert_eq(QuestLogView.npc_name(npcs, ""), "")


func test_active_in_accept_order_and_completed_newest_first() -> void:
	rules.accept("walk", 1)
	rules.accept("cull", 1)
	assert_eq(QuestLogView.active_ids(rules), PackedStringArray(["walk", "cull"]))
	rules.completed = PackedStringArray(["forge", "many", "gone"])
	assert_eq(QuestLogView.completed_ids(rules), PackedStringArray(["many", "forge"]),
			"newest first, unknown ids left out")


func test_current_lines_tick_done_objectives() -> void:
	rules.accept("forge", 1)
	rules.on_gather("fiber", "harvesting", 1)
	rules.on_gather("ore", "mining", 2)
	var lines := QuestLogView.current_lines(rules, "forge")
	assert_eq(lines.size(), 2)
	assert_eq(lines[0]["text"], "Ore dug 2/4")
	assert_false(lines[0]["done"])
	assert_eq(lines[1]["text"], "Fiber cut")
	assert_true(lines[1]["done"])
	assert_true(QuestLogView.current_lines(rules, "cull").is_empty(), "not active: nothing")


func test_step_rows_done_current_and_later() -> void:
	rules.accept("forge", 1)
	rules.on_gather("ore", "mining", 4)
	rules.on_gather("fiber", "harvesting", 1)
	rules.on_craft("ingot", 1)
	var rows := QuestLogView.step_rows(rules, "forge", npcs)
	assert_eq(rows.size(), 3)
	assert_eq(rows[0]["state"], QuestLogView.STEP_DONE)
	assert_eq(rows[0]["lines"][0]["text"], "Ore dug 4/4")
	assert_true(rows[0]["lines"][1]["done"])
	assert_eq(rows[1]["state"], QuestLogView.STEP_CURRENT)
	assert_eq(rows[1]["lines"][0]["text"], "Ingots smelted 1/2")
	assert_eq(rows[2]["state"], QuestLogView.STEP_LATER)
	assert_true((rows[2]["lines"] as Array).is_empty(), "later steps stay hidden")


func test_step_rows_of_completed_and_ready_quests() -> void:
	rules.completed = PackedStringArray(["cull"])
	var rows := QuestLogView.step_rows(rules, "cull")
	assert_eq(rows.size(), 1)
	assert_eq(rows[0]["state"], QuestLogView.STEP_DONE)
	rules.accept("walk", 1)
	rules.on_reach(1.0, 2.0)  # ready: every step done, waiting for its reward
	rows = QuestLogView.step_rows(rules, "walk")
	assert_eq(rows.size(), 2)
	assert_eq(rows[0]["state"], QuestLogView.STEP_DONE)
	assert_eq(rows[1]["lines"][0]["text"], QuestLogView.READY_TEXT)


func test_tracked_ids_skip_untracked_up_to_the_max() -> void:
	for id in ["cull", "forge", "walk", "many"]:
		rules.accept(id, 1)
	assert_eq(QuestLogView.tracked_ids(rules, PackedStringArray(), 3),
			PackedStringArray(["cull", "forge", "walk"]))
	assert_eq(QuestLogView.tracked_ids(rules, PackedStringArray(["forge"]), 3),
			PackedStringArray(["cull", "walk", "many"]))
	assert_eq(QuestLogView.tracked_ids(rules, PackedStringArray(), 0), PackedStringArray())


func test_the_main_story_comes_first_and_stays_on_the_maps() -> void:
	for id in ["cull", "forge", "walk", "many"]:
		rules.accept(id, 1)
	defs.get_quest("many").main = true
	assert_eq(QuestLogView.tracked_ids(rules, PackedStringArray(), 3),
			PackedStringArray(["many", "cull", "forge"]))
	var untracked := PackedStringArray(["many", "cull"])
	assert_eq(QuestLogView.tracked_ids(rules, untracked, 3), PackedStringArray(["forge", "walk"]))
	assert_eq(QuestLogView.map_ids(rules, untracked, 3), PackedStringArray(["forge", "walk", "many"]),
			"unticked: off the tracker, still on the maps")


func test_the_tracker_says_who_has_the_next_story_quest() -> void:
	var forge := defs.get_quest("forge")
	forge.main = true
	forge.giver = "tovin"
	forge.min_level = 15
	forge.requires = ["cull"]
	assert_true(QuestLogView.next_main_lines(rules, 20, npcs).is_empty(), "not opened yet")
	rules.completed = PackedStringArray(["cull"])
	var lines := QuestLogView.next_main_lines(rules, 5, npcs)
	assert_eq(lines[0]["text"], "Next: Forge")
	assert_eq(lines[1]["text"], "Reach level 15, then talk to Tovin Coalhand")
	assert_eq(QuestLogView.next_main_lines(rules, 15, npcs)[1]["text"], "Talk to Tovin Coalhand")
	rules.accept("forge", 15)
	assert_true(QuestLogView.next_main_lines(rules, 15, npcs).is_empty(), "under way")


func test_tracker_lines_cut_at_max_lines() -> void:
	rules.accept("cull", 1)
	rules.accept("many", 1)
	rules.on_kill("husk")
	var lines := QuestLogView.tracker_lines(rules, PackedStringArray(["cull", "many"]), 10)
	assert_eq(lines.size(), 7, "two titles and five objectives")
	assert_eq(lines[0]["kind"], "title")
	assert_eq(lines[0]["text"], "Cull")
	assert_eq(lines[1]["text"], "Husks slain 1/3")
	assert_eq(lines[1]["key"], QuestLogView.counter_key("cull", 0, 0))
	# 5 lines: cull's two, then "Many", "A 0/2", "+3 more".
	lines = QuestLogView.tracker_lines(rules, PackedStringArray(["cull", "many"]), 5)
	assert_eq(lines.size(), 5)
	assert_eq(lines[3]["text"], "A 0/2")
	assert_eq(lines[4]["kind"], "more")
	assert_eq(lines[4]["text"], "+3 more")
	# 3 lines: no room for "many"'s title and an objective.
	lines = QuestLogView.tracker_lines(rules, PackedStringArray(["cull", "many"]), 3)
	assert_eq(lines.size(), 2)


func test_wrapped_tracker_has_a_bounded_height_before_container_layout() -> void:
	var tracker := QuestTracker.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(tracker)
	tracker._width = 260.0
	var text := "Bring the Frostbark Logs to Hollis at the signal fire in Coldmarch Watch"
	var rows := tracker._rows_for(text, false)
	assert_true(rows > 1)
	tracker._rebuild([{"kind": "title", "text": "The Last Signal"},
			{"kind": "objective", "text": text, "done": false, "key": "signal/0/0"}])
	var label: Label = tracker._objective_labels[0][0]
	assert_eq(label.get_line_count(), rows)
	assert_false(label.clip_text)
	var line_height := ceilf(tracker.get_theme_default_font().get_height(QuestTracker.TITLE_SIZE))
	var budget := (rows + 1) * (line_height + QuestTracker.SEPARATION) + 2 * QuestTracker.PADDING
	assert_true(tracker.get_combined_minimum_size().y <= budget)
	tracker.free()


func test_tracker_budgets_wrapped_rows_including_live_timer() -> void:
	rules.accept("cull", 1)
	rules.accept("many", 1)
	var ids := PackedStringArray(["cull", "many"])
	var suffixes := {"cull/0/0": "52 s to hold"}
	var measure := func(text: String, title: bool) -> int:
		return 2 if text.ends_with("52 s to hold") or (title and text == "Many") else 1
	var lines := QuestLogView.tracker_lines(rules, ids, 7, null, suffixes, measure)
	assert_eq(lines[1]["text"], "Husks slain 0/3: 52 s to hold")
	assert_eq(lines[4]["text"], "+3 more")
	assert_eq(QuestLogView.tracker_lines(rules, ids, 5, null, suffixes, measure).size(), 2)
	var short := QuestLogView.tracker_lines(rules, ids, 2, null, suffixes, measure)
	assert_eq(short.size(), 2)
	assert_eq(short[0]["text"], "Cull")
	assert_eq(short[1]["text"], "+1 more")


func test_three_tracked_quests_keep_the_last_title_when_objectives_wrap() -> void:
	# Two objectives on the ridge and one each for Bram and the stag.
	var ids := PackedStringArray(["ridge", "bram", "stag"])
	_quest("ridge", [[_objective("kill", "cinderhide"), _objective("kill", "thornling")]])
	_quest("bram", [[_objective("interact", "lantern_brazier")]])
	_quest("stag", [[_objective("craft", "cured_leather")]])
	for id in ids:
		assert_eq(rules.accept(id, 1), "")
	var measure := func(_text: String, title: bool) -> int:
		return 1 if title else 2
	var full := QuestLogView.tracker_lines(rules, ids, 16, null, {}, measure)
	assert_eq(full.size(), 7)
	assert_eq(full[5]["text"], "Stag")
	assert_eq(full[6]["kind"], "objective")
	assert_eq(full[6]["quest"], "stag")
	var short := QuestLogView.tracker_lines(rules, ids, 10, null, {}, measure)
	assert_eq(short.size(), 7)
	assert_eq(short[5]["text"], "Stag")
	assert_eq(short[6]["text"], "+1 more")


func test_changed_keys_find_counters_that_rose() -> void:
	rules.accept("forge", 1)
	var before := QuestLogView.counters(rules)
	rules.on_gather("ore", "mining", 1)
	var changed := QuestLogView.changed_keys(before, QuestLogView.counters(rules))
	assert_eq(changed, PackedStringArray([QuestLogView.counter_key("forge", 0, 0)]))
	before = QuestLogView.counters(rules)
	rules.on_gather("ore", "mining", 3)
	rules.on_gather("fiber", "harvesting", 1)  # step 1 done: the counters start over
	assert_true(QuestLogView.changed_keys(before, QuestLogView.counters(rules)).is_empty(),
			"a new step's zeros aren't a change")


func test_reward_lines() -> void:
	var db := ItemDatabase.new()
	var legs := ItemDatabase.ItemDef.new()
	legs.id = "legs"
	legs.name = "Padded Leggings"
	legs.slot = "legs"
	db.items["legs"] = legs
	var ore := ItemDatabase.ItemDef.new()
	ore.id = "ore"
	ore.name = "Rustvein Ore"
	ore.slot = "resource"
	db.items["ore"] = ore
	var common := ItemDatabase.RarityDef.new()
	common.id = "common"
	common.name = "Common"
	db.rarities["common"] = common
	var quest := defs.get_quest("cull")
	quest.xp = 150
	quest.mastery_xp = 50
	quest.items.append(QuestDefs.reward_from_dict({"item": "legs", "rarity": "common", "gear_score": 110}))
	quest.items.append(QuestDefs.reward_from_dict({"item": "ore", "count": 3}))
	quest.items.append(QuestDefs.reward_from_dict({"item": "mystery"}))
	assert_eq(QuestLogView.reward_lines(quest, db), PackedStringArray(["150 XP",
			"50 mastery XP (the weapon you hold)", "Padded Leggings (Common, GS 110)",
			"3 x Rustvein Ore", "mystery"]))


func test_prune_untracked_keeps_active_quests_only() -> void:
	rules.accept("cull", 1)
	var kept := QuestLogView.prune_untracked(PackedStringArray(["cull", "forge", "cull"]), rules)
	assert_eq(kept, PackedStringArray(["cull"]))


func test_tracker_gap_first_that_fits_else_tallest() -> void:
	# Gear box 8..100, pinned recipes 300..400, minimap 700..1072 on a 1080 screen.
	var boxes: Array[Vector2] = [Vector2(700, 1072), Vector2(8, 100), Vector2(300, 400)]
	assert_eq(QuestLogView.tracker_gap(boxes, 1080.0, 8.0, 150.0), Vector2(108, 292),
			"under the gear box when it fits there")
	assert_eq(QuestLogView.tracker_gap(boxes, 1080.0, 8.0, 250.0), Vector2(408, 692),
			"else under the pinned recipes")
	assert_eq(QuestLogView.tracker_gap(boxes, 1080.0, 8.0, 900.0), Vector2(408, 692),
			"nothing fits: the tallest gap")
	var full: Array[Vector2] = [Vector2(0, 1080)]
	assert_eq(QuestLogView.tracker_gap(full, 1080.0, 8.0, 50.0), Vector2(8, 8), "no room")
	var none: Array[Vector2] = []
	assert_eq(QuestLogView.tracker_gap(none, 480.0, 8.0, 50.0), Vector2(8, 472))
