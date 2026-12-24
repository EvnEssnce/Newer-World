class_name QuestLogView
extends RefCounted
## What the quest log (J, QuestLogPanel) and the quest tracker (QuestTracker)
## show, from the local QuestRules: the quests in order, each objective's line
## ("Husks slain 2/3"), the steps (done, current, later), which quests the
## tracker picks and its lines, rewards and the NPCs' names. Pure, unit tested
## (tests/test_quest_log_view.gd).

## A step's state in the log.
const STEP_DONE := 0
const STEP_CURRENT := 1
const STEP_LATER := 2

## Shown for a step still to come (its objectives stay hidden).
const LATER_TEXT := "..."
## The current "step" of a quest whose steps are all done but whose reward
## didn't fit in the bag (the server completes it once there's room).
const READY_TEXT := "Make room in your bag for the reward"


## One objective's line: "Husks slain 2/3"; a one-count objective is just its
## label ("Reach the shrine"; `done` says whether it's ticked). `npcs` names
## the NPC of a "Return to ..." talk objective (null = the id, capitalized).
static func objective_text(objective: QuestDefs.Objective, count: int,
		npcs: NpcDefs = null) -> String:
	var label := objective.label()
	if objective.kind == QuestDefs.TALK and npcs != null \
			and label == "Return to %s" % objective.target.capitalize():
		label = "Return to %s" % npc_name(npcs, objective.target)
	if objective.count <= 1:
		return label
	return "%s %d/%d" % [label, mini(count, objective.count), objective.count]


## An NPC's display name (data/npcs.cfg), else its id capitalized; "" for "".
static func npc_name(npcs: NpcDefs, id: String) -> String:
	if id.is_empty():
		return ""
	var def: NpcDefs.NpcDef = npcs.get_npc(id) if npcs else null
	return def.name if def and not def.name.is_empty() else id.capitalize()


## The active quests in the order they were accepted (only ones the data knows).
static func active_ids(rules: QuestRules) -> PackedStringArray:
	var ids := PackedStringArray()
	for id in rules.active:
		if rules.defs.has_quest(id):
			ids.append(id)
	return ids


## Completed quests, the most recent first (only ones the data knows).
static func completed_ids(rules: QuestRules) -> PackedStringArray:
	var ids := PackedStringArray()
	for i in range(rules.completed.size() - 1, -1, -1):
		if rules.defs.has_quest(rules.completed[i]):
			ids.append(rules.completed[i])
	return ids


## The current step's objectives of active quest `id`: [{text, done}] in data
## order; a quest waiting for bag room gives one READY_TEXT line.
static func current_lines(rules: QuestRules, id: String, npcs: NpcDefs = null) -> Array[Dictionary]:
	var lines: Array[Dictionary] = []
	var entry: QuestRules.Active = rules.active.get(id)
	var quest := rules.defs.get_quest(id)
	if entry == null or quest == null:
		return lines
	var step := quest.step(entry.step)
	if step == null:
		lines.append({"text": READY_TEXT, "done": false})
		return lines
	for i in step.objectives.size():
		var count := entry.counts[i] if i < entry.counts.size() else 0
		lines.append({"text": objective_text(step.objectives[i], count, npcs),
				"done": count >= step.objectives[i].count})
	return lines


## The log's steps of quest `id`: [{state, title, lines: [{text, done}]}]:
## done steps with their objectives all ticked, the current one with its
## counters, every later one as LATER_TEXT with no lines. A completed quest
## shows every step done; an unknown one nothing.
static func step_rows(rules: QuestRules, id: String, npcs: NpcDefs = null) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var quest := rules.defs.get_quest(id)
	if quest == null:
		return rows
	var entry: QuestRules.Active = rules.active.get(id)
	var at := entry.step if entry else (quest.steps.size() if rules.is_completed(id) else 0)
	for i in quest.steps.size():
		var title := "Step %d" % (i + 1)
		if i < at:
			var done: Array[Dictionary] = []
			for objective in quest.steps[i].objectives:
				done.append({"text": objective_text(objective, objective.count, npcs), "done": true})
			rows.append({"state": STEP_DONE, "title": title, "lines": done})
		elif i == at and entry != null:
			rows.append({"state": STEP_CURRENT, "title": title, "lines": current_lines(rules, id, npcs)})
		else:
			rows.append({"state": STEP_LATER, "title": title, "lines": [] as Array[Dictionary]})
	if entry != null and at >= quest.steps.size():
		rows.append({"state": STEP_CURRENT, "title": "Reward",
				"lines": current_lines(rules, id, npcs)})
	return rows


## The quests the tracker shows: active ones (the main story's first, then
## accept order) not in `untracked`, at most `max_quests`.
static func tracked_ids(rules: QuestRules, untracked: PackedStringArray,
		max_quests: int) -> PackedStringArray:
	var ids := PackedStringArray()
	var main := rules.active_main()
	for id in main + active_ids(rules):
		if ids.size() >= max_quests:
			break
		if not untracked.has(id) and not ids.has(id):
			ids.append(id)
	return ids


## The quests the maps mark: the tracker's, and the main story's always.
static func map_ids(rules: QuestRules, untracked: PackedStringArray,
		max_quests: int) -> PackedStringArray:
	var ids := tracked_ids(rules, untracked, max_quests)
	for id in rules.active_main():
		if not ids.has(id):
			ids.append(id)
	return ids


## The tracker's lines (tracker_lines' shape) saying where the main story goes
## on while none of it is under way: who has the next quest, and the level it
## needs if `level` is below that. [] while one is, or once the story is done.
static func next_main_lines(rules: QuestRules, level: int, npcs: NpcDefs = null) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var id := rules.next_main()
	if id.is_empty():
		return out
	var quest := rules.defs.get_quest(id)
	var text := "Talk to %s" % npc_name(npcs, quest.giver)
	if level < quest.min_level:
		text = "Reach level %d, then talk to %s" % [quest.min_level, npc_name(npcs, quest.giver)]
	out.append({"kind": "title", "text": "Next: %s" % quest.name, "quest": id})
	out.append({"kind": "objective", "text": text, "done": false, "quest": id, "key": "next/%s" % id})
	return out


## The tracker's lines for `ids`, at most `max_lines` wrapped rows in all: per quest
## {kind: "title", text, quest} then its current objectives {kind: "objective",
## text, done, quest, key}; `key` = counter_key. A title needs at least one
## row below it. Use "+N more" when even the first objective won't fit.
static func tracker_lines(rules: QuestRules, ids: PackedStringArray, max_lines: int,
		npcs: NpcDefs = null, suffixes: Dictionary = {},
		rows_for: Callable = Callable()) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var room := max_lines
	for id in ids:
		var quest := rules.defs.get_quest(id)
		var entry: QuestRules.Active = rules.active.get(id)
		if quest == null or entry == null:
			continue
		var title_rows := int(rows_for.call(quest.name, true)) if rows_for.is_valid() else 1
		if room <= title_rows:
			break
		out.append({"kind": "title", "text": quest.name, "quest": id})
		var lines := current_lines(rules, id, npcs)
		room -= title_rows
		for i in lines.size():
			var key := counter_key(id, entry.step, i)
			var text: String = lines[i]["text"]
			if suffixes.has(key):
				text += ": %s" % suffixes[key]
			var rows := int(rows_for.call(text, false)) if rows_for.is_valid() else 1
			# Reserve a row for overflow when another objective follows.
			if rows > room or (rows == room and i + 1 < lines.size()):
				out.append({"kind": "more", "text": "+%d more" % (lines.size() - i), "quest": id})
				return out
			out.append({"kind": "objective", "text": text, "done": lines[i]["done"],
					"quest": id, "key": key})
			room -= rows
	return out


## Where the tracker goes in its column: (top, bottom) of the first free gap
## from the top, between `boxes` ((top, bottom) of the boxes it keeps clear
## of) and the screen's edges, `margin` from each, that is `needed` tall;
## else the tallest gap. (margin, margin) when there's no room at all.
static func tracker_gap(boxes: Array[Vector2], screen_height: float, margin: float,
		needed: float) -> Vector2:
	var sorted := boxes.duplicate()
	sorted.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	var gaps: Array[Vector2] = []
	var cursor := 0.0
	for box in sorted:
		if box.x - margin > cursor + margin:
			gaps.append(Vector2(cursor + margin, box.x - margin))
		cursor = maxf(cursor, box.y)
	if screen_height - margin > cursor + margin:
		gaps.append(Vector2(cursor + margin, screen_height - margin))
	var best := Vector2(margin, margin)
	for gap in gaps:
		if gap.y - gap.x >= needed:
			return gap
		if gap.y - gap.x > best.y - best.x:
			best = gap
	return best


## Names one counter: quest, step and objective.
static func counter_key(id: String, step: int, objective: int) -> String:
	return "%s/%d/%d" % [id, step, objective]


## Every active quest's current counters: counter_key -> count.
static func counters(rules: QuestRules) -> Dictionary:
	var out := {}
	for id in rules.active:
		var entry := rules.active[id]
		for i in entry.counts.size():
			out[counter_key(id, entry.step, i)] = entry.counts[i]
	return out


## Keys whose count rose from `before` to `after` (a new step's first counts
## included once they're above 0): the tracker highlights them.
static func changed_keys(before: Dictionary, after: Dictionary) -> PackedStringArray:
	var keys := PackedStringArray()
	for key: String in after:
		if int(after[key]) > int(before.get(key, 0)):
			keys.append(key)
	return keys


## The reward lines: "150 XP", "50 mastery XP (the weapon you hold)", then
## one per item ("Padded Leggings (Common, GS 110)", "3 x Rustvein Ore"). An
## item the database doesn't know shows its id.
static func reward_lines(quest: QuestDefs.Quest, db: ItemDatabase) -> PackedStringArray:
	var lines := PackedStringArray()
	if quest.xp > 0:
		lines.append("%d XP" % quest.xp)
	if quest.mastery_xp > 0:
		lines.append("%d mastery XP (the weapon you hold)" % quest.mastery_xp)
	for skill in quest.skill_xp:
		if quest.skill_xp[skill] > 0:
			lines.append("%d %s XP" % [quest.skill_xp[skill], TradeskillDefs.current().display_name(skill)])
	for reward in quest.items:
		lines.append(reward_text(reward, db))
	return lines


static func reward_text(reward: QuestDefs.RewardItem, db: ItemDatabase) -> String:
	if reward.class_weapon:
		var rarity_def: ItemDatabase.RarityDef = db.rarities.get(reward.rarity) if db else null
		var band_gs := db.clamp_to_tier(reward.gear_score, reward.tier) if db else reward.gear_score
		return "A tier %d weapon of the kind you hold (%s, GS %d)" % [reward.tier,
				rarity_def.name if rarity_def != null else reward.rarity.capitalize(), band_gs]
	var def: ItemDatabase.ItemDef = db.items.get(reward.item_id) if db else null
	var item_name := def.name if def else reward.item_id
	if def == null or def.is_resource():
		return "%d x %s" % [reward.count, item_name] if reward.count > 1 else item_name
	var rarity: ItemDatabase.RarityDef = db.rarities.get(reward.rarity)
	var rarity_name := rarity.name if rarity != null else reward.rarity.capitalize()
	var text := "%s (%s, GS %d)" % [item_name, rarity_name, db.clamp_to_tier(reward.gear_score, def.tier)]
	return ("%d x %s" % [reward.count, text]) if reward.count > 1 else text


## The log's list entry for a quest: "Name" with its level ("Lv 3").
static func level_text(quest: QuestDefs.Quest) -> String:
	return "Lv %d" % quest.min_level


## Untracked ids kept only while their quest is active (an abandoned or
## completed quest taken again is tracked again).
static func prune_untracked(untracked: PackedStringArray, rules: QuestRules) -> PackedStringArray:
	var kept := PackedStringArray()
	for id in untracked:
		if rules.is_active(id) and not kept.has(id):
			kept.append(id)
	return kept
