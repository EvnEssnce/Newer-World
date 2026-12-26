class_name QuestRules
extends RefCounted
## One character's quests (QuestDefs): the ones under way (each at a step,
## with a counter per objective of that step) and the ids it has completed.
## Pure logic, unit tested (tests/test_quest_rules.gd); the server owns the
## real one per player (World/Quests) and saves it with the character
## (CharacterSave.quests, to_dict/from_dict). Clients get a copy.
##
## Accepting checks the quest is known, not under way or done, the log has
## room (max_active), the level and the prerequisites, and (a quest that isn't
## `auto`) that its giver offers it. Events (kill, gather, craft, reach, talk,
## interact, Ember, Rebirth, items held, deliveries) count toward the current
## step's matching objectives only, each
## capped at its count; once every objective of a step is done the quest moves
## to the next step (counters from 0), and past its last step it's `ready`.
## complete() then moves it to completed and hands back the quest, whose
## rewards the server grants (reward_items, put_in_bag).


## One active quest: its step and that step's counters.
class Active:
	extends RefCounted
	var step := 0
	var counts: PackedInt32Array = []


## One objective's counter moving (what the feed line shows).
class Advance:
	extends RefCounted
	var quest_id := ""
	## The step (0-based) and objective that moved.
	var step := 0
	var objective := 0
	var count := 0
	var needed := 0
	var label := ""
	## This advance finished its step; the quest moved on (or became ready).
	var step_done := false
	## Every step is done: ready to complete.
	var quest_ready := false

	## "Husks slain 2/3" ("Reach the shrine" when the count is 1 and done).
	func line() -> String:
		if needed <= 1:
			return label + (": done" if count >= needed else "")
		return "%s %d/%d" % [label, count, needed]


var defs: QuestDefs
## Quest id -> Active, in the order they were accepted.
var active: Dictionary[String, Active] = {}
var completed: PackedStringArray = []
## Loot tiers kept from the crafting placeholder by a character saved before
## the quest rule (LootRules.kept_tiers: kind -> tier, only tiers above 1).
## `loot_tiers_settled` = that was worked out (saved as the
## "kept_loot_tiers" key; a save without it is an older one).
var kept_loot_tiers: Dictionary = {}
var loot_tiers_settled := false
## The character's level in a tradeskill: Callable(skill id) -> int, for
## quests' requires_skills (the server: TradeskillSystem.level; a client:
## its local copy). Unset = 0 in every skill (such quests are refused).
var skill_level: Callable = Callable()


func _init(quest_defs: QuestDefs) -> void:
	defs = quest_defs


# --- Accepting and abandoning ---

## "" if this character may take quest `id` now, else why not (shown to the
## player). `level` = its character level; `npc` = the NPC offering it ("" =
## a request with no NPC: only `auto` quests).
func accept_error(id: String, level: int, npc: String = "") -> String:
	var quest := defs.get_quest(id)
	if quest == null:
		return "There's no such quest."
	if completed.has(id):
		return "You've already completed %s." % quest.name
	if active.has(id):
		return "%s is already under way." % quest.name
	if not quest.auto and (quest.giver.is_empty() or npc != quest.giver):
		return "%s is offered by %s." % [quest.name,
				quest.giver.capitalize() if not quest.giver.is_empty() else "someone else"]
	if active.size() >= defs.max_active:
		return "Your quest log is full (%d quests)." % defs.max_active
	if level < quest.min_level:
		return "%s needs level %d." % [quest.name, quest.min_level]
	for skill in quest.requires_skills:
		if level_in(skill) < quest.requires_skills[skill]:
			return "%s needs %s %d." % [quest.name, skill.capitalize(), quest.requires_skills[skill]]
	for required in quest.requires:
		if not completed.has(required):
			var other := defs.get_quest(required)
			return "%s needs %s first." % [quest.name, other.name if other else required]
	return ""


## This character's level in tradeskill `skill` (skill_level; 0 when unset).
func level_in(skill: String) -> int:
	return int(skill_level.call(skill)) if skill_level.is_valid() else 0


## Takes quest `id` (accept_error first); returns the error, "" on success.
func accept(id: String, level: int, npc: String = "") -> String:
	var error := accept_error(id, level, npc)
	if not error.is_empty():
		return error
	var entry := Active.new()
	_start_step(defs.get_quest(id), entry, 0)
	active[id] = entry
	return ""


## Drops an active quest (its progress is lost; it can be taken again).
func abandon(id: String) -> bool:
	return active.erase(id)


func is_active(id: String) -> bool:
	return active.has(id)


func is_completed(id: String) -> bool:
	return completed.has(id)


## Every step of active quest `id` is done.
func is_ready(id: String) -> bool:
	var entry: Active = active.get(id)
	var quest := defs.get_quest(id)
	return entry != null and quest != null and entry.step >= quest.steps.size()


## Active quests that are ready to complete, in accept order.
func ready_ids() -> PackedStringArray:
	var ids := PackedStringArray()
	for id in active:
		if is_ready(id):
			ids.append(id)
	return ids


## The active main story quests, in accept order.
func active_main() -> PackedStringArray:
	var ids := PackedStringArray()
	for id in active:
		if defs.has_quest(id) and defs.get_quest(id).main:
			ids.append(id)
	return ids


## Where the main story goes on while none of it is under way: the first main
## quest (data order) not completed whose prerequisites are. Its level may still
## be too high (the player should know what they're levelling for). "" = a main
## quest is under way, or the story is done.
func next_main() -> String:
	if not active_main().is_empty():
		return ""
	for id in defs.order:
		var quest := defs.quests[id]
		if quest.main and not completed.has(id) and Array(quest.requires).all(is_completed):
			return id
	return ""


## Moves a ready quest to completed; returns it (its rewards are the
## caller's to grant), or null if it isn't ready.
func complete(id: String) -> QuestDefs.Quest:
	if not is_ready(id):
		return null
	active.erase(id)
	completed.append(id)
	return defs.get_quest(id)


# --- Progress events ---

## An enemy of `kind` (from camp `camp`, "" = none; placed by the EnemySpawns
## marker named `marker`) died with this character's kill credit.
func on_kill(kind: String, camp: String = "", marker: String = "") -> Array[Advance]:
	return _advance(func(o: QuestDefs.Objective) -> int:
		return 1 if o.kind == QuestDefs.KILL and enemy_matches(o, kind, camp, marker) else 0)


## Whether a kill/quest_drop objective counts an enemy of `kind`, camp `camp`
## and spawn marker `marker`: its kind, and its camp and marker when it names them.
static func enemy_matches(o: QuestDefs.Objective, kind: String, camp: String, marker: String) -> bool:
	return o.target == kind and (o.camp.is_empty() or o.camp == camp) \
			and (o.marker.is_empty() or o.marker == marker)


## A gather of a `node_kind` node of `skill` yielded `amount` units.
func on_gather(node_kind: String, skill: String, amount: int) -> Array[Advance]:
	return _advance(func(o: QuestDefs.Objective) -> int:
		return amount if o.kind == QuestDefs.GATHER and (o.target == node_kind or o.target == skill) else 0)


## A craft of recipe `recipe_id` made `amount` items, its output an item of
## items.cfg slot `slot` and tier `tier` (for objectives with a slot and no target).
func on_craft(recipe_id: String, amount: int, slot: String = "", tier: int = 0) -> Array[Advance]:
	return _advance(func(o: QuestDefs.Objective) -> int:
		if o.kind != QuestDefs.CRAFT:
			return 0
		if not o.target.is_empty():
			return amount if o.target == recipe_id else 0
		return amount if not slot.is_empty() and o.slot == slot \
				and (o.tier <= 0 or o.tier == tier) else 0)


## The character stands at (x, z): reach objectives whose circle holds it.
## One that names an `item` also needs the bag to hold one
## (`held.call(item_id)`, nothing taken): standing in the Frostfang Stones
## holding a ward shard.
func on_reach(x: float, z: float, held: Callable = Callable()) -> Array[Advance]:
	return _advance(func(o: QuestDefs.Objective) -> int:
		if o.kind != QuestDefs.REACH \
				or Vector2(x - o.x, z - o.z).length_squared() > o.radius * o.radius:
			return 0
		if o.item.is_empty():
			return 1
		return 1 if held.is_valid() and int(held.call(o.item)) >= 1 else 0)


## Talking to `npc_id` (a turn-in step isn't moved by this: turn_in does that).
## `only` = just that quest's talk objectives.
func on_talk(npc_id: String, only: String = "") -> Array[Advance]:
	if not only.is_empty():
		var step := _current_step(only) if active.has(only) else null
		if step == null or step.turn_in:
			return []
	return _advance(func(o: QuestDefs.Objective) -> int:
		return 1 if o.kind == QuestDefs.TALK and o.target == npc_id else 0, only)


## The conversation with `npc_id` about active quest `id` alone (visits_to
## lists it): its delivery is handed over (`held`, `take` as in on_deliver),
## then its talk objective counts. No other quest moves, and never a turn-in step.
func on_visit(id: String, npc_id: String, held: Callable, take: Dictionary) -> Array[Advance]:
	if not active.has(id):
		return []
	var moved := on_deliver(npc_id, held, take, id)
	moved.append_array(on_talk(npc_id, id))
	return moved


## Quest `id` was just taken from `npc_id` through its dialogue: the player is
## talking to that NPC, so the quest's own open talk objectives to it count
## (a first step "Talk to Tovin" is done as Tovin gives the quest). Never a
## turn-in step. [] if nothing moved.
func on_accepted_from(id: String, npc_id: String) -> Array[Advance]:
	if npc_id.is_empty() or id.is_empty():
		return []
	return on_talk(npc_id, id)


## Hands active quest `id` in to `npc_id` (the "Complete" option of its turn_in
## NPC): finishes its turn-in step, so it's ready. [] if it isn't at that step
## or that's not its turn_in NPC.
func turn_in(id: String, npc_id: String) -> Array[Advance]:
	if not is_at_turn_in(id, npc_id):
		return []
	return _advance(func(o: QuestDefs.Objective) -> int:
		return 1 if o.kind == QuestDefs.TALK and o.target == npc_id else 0, id)


## Active quest `id` waits at its turn-in step for `npc_id`.
func is_at_turn_in(id: String, npc_id: String) -> bool:
	var quest := defs.get_quest(id)
	if quest == null or not active.has(id) or quest.turn_in != npc_id:
		return false
	var step := _current_step(id)
	return step != null and step.turn_in


## Using interactable `target_id`. An interact objective that names an `item`
## (laying it in: the dimmed feathercores in the brazier) only counts while
## the bag holds one (`held.call(item_id)`) and hands it over: added to `take`
## (item id -> count; the caller takes it out of the bag), one per use.
func on_interact(target_id: String, held: Callable = Callable(), take: Dictionary = {}) -> Array[Advance]:
	return _advance(func(o: QuestDefs.Objective) -> int:
		if o.kind != QuestDefs.INTERACT or o.target != target_id:
			return 0
		if o.item.is_empty():
			return 1
		var spoken_for: int = take.get(o.item, 0)
		if not held.is_valid() or int(held.call(o.item)) - spoken_for < 1:
			return 0
		take[o.item] = spoken_for + 1
		return 1)


## Defend event `event_id` (DefendEvent) was won with this character holding
## its spot: its defend objectives are done.
func on_defended(event_id: String) -> Array[Advance]:
	return _advance(func(o: QuestDefs.Objective) -> int:
		return 1 if o.kind == QuestDefs.DEFEND and o.target == event_id else 0)


## The character's Ember is `ember` and `combat_ticks` (PlayerState) is its
## in-combat timer: at_least objectives at or above theirs, and settle_to ones
## out of combat (0) within defs.ember_tolerance of theirs, are done.
func on_ember(ember: float, combat_ticks: int) -> Array[Advance]:
	return _advance(func(o: QuestDefs.Objective) -> int:
		if o.kind != QuestDefs.EMBER:
			return 0
		if o.at_least >= 0.0:
			return 1 if ember >= o.at_least else 0
		return 1 if combat_ticks <= 0 and absf(ember - o.settle_to) <= defs.ember_tolerance else 0)


## The character rose from a Rebirth.
func on_rebirth() -> Array[Advance]:
	return _advance(func(o: QuestDefs.Objective) -> int:
		return 1 if o.kind == QuestDefs.REBIRTH else 0)


## The bag holds `held.call(item_id)` of each item: quest_drop objectives count
## up to what's held (never down).
func on_items(held: Callable) -> Array[Advance]:
	return _advance_to(func(o: QuestDefs.Objective) -> int:
		return int(held.call(o.item)) if o.kind == QuestDefs.QUEST_DROP else -1)


## What a kill of `kind` (camp `camp`, marker `marker`) may drop for this character: one
## {"item", "chance", "quest"} per unfinished quest_drop objective of a
## current step that matches (the server rolls each, one item per success).
## An item already dropping for another objective isn't listed twice.
func quest_drops(kind: String, camp: String = "", marker: String = "") -> Array[Dictionary]:
	var drops: Array[Dictionary] = []
	var listed := {}
	for id in active:
		var step := _current_step(id)
		if step == null or step.turn_in:
			continue
		for i in step.objectives.size():
			var o := step.objectives[i]
			if o.kind != QuestDefs.QUEST_DROP or active[id].counts[i] >= o.count:
				continue
			if not enemy_matches(o, kind, camp, marker) or listed.has(o.item):
				continue
			listed[o.item] = true
			drops.append({"item": o.item, "chance": o.chance, "quest": id})
	return drops


## Talking to `npc_id` while the bag holds `held.call(item_id)` of each item:
## every deliver objective to that NPC whose items are all held is done. What
## it hands over is added to `take` (item id -> count; the caller takes it out
## of the bag). Two deliveries of one item need the sum held. `only` = just
## that quest's deliveries.
func on_deliver(npc_id: String, held: Callable, take: Dictionary, only: String = "") -> Array[Advance]:
	return _advance(func(o: QuestDefs.Objective) -> int:
		if o.kind != QuestDefs.DELIVER or o.target != npc_id:
			return 0
		var spoken_for: int = take.get(o.item, 0)
		if int(held.call(o.item)) - spoken_for < o.count:
			return 0
		take[o.item] = spoken_for + o.count
		return o.count, only)


## "" if the bag holds everything quest `id` consumes (`held.call(item_id)`),
## else what's missing ("Needs 3 Ember-thorn.", names from `db` when given).
func consume_error(id: String, held: Callable, db: ItemDatabase = null) -> String:
	var quest := defs.get_quest(id)
	if quest == null:
		return ""
	for taken in quest.consume:
		if int(held.call(taken.item_id)) < taken.count:
			var def: ItemDatabase.ItemDef = db.items.get(taken.item_id) if db else null
			return "%s needs %d %s." % [quest.name, taken.count,
					def.name if def else taken.item_id.capitalize()]
	return ""


## Whether quest item `item_id` must stay in the bag: a quest this character
## hasn't completed names it (it can't be discarded; abandoning that quest
## takes it).
func keeps_item(item_id: String) -> bool:
	for id in defs.order:
		if not completed.has(id) and defs.quests[id].item_ids().has(item_id):
			return true
	return false


## The items abandoning quest `id` takes from the bag: the quest items
## (`db`) it names that no other active quest names.
func items_left_behind(id: String, db: ItemDatabase) -> PackedStringArray:
	var quest := defs.get_quest(id)
	var ids := PackedStringArray()
	if quest == null:
		return ids
	for item_id in quest.item_ids():
		var def: ItemDatabase.ItemDef = db.items.get(item_id) if db else null
		if def == null or not def.quest:
			continue
		var shared := false
		for other in active:
			if other != id and defs.get_quest(other) and defs.get_quest(other).item_ids().has(item_id):
				shared = true
		if not shared:
			ids.append(item_id)
	return ids


## Whether any active quest's current step has an unfinished objective of
## `kind` (the server skips the reach check without one).
func wants(kind: String) -> bool:
	for id in active:
		var step := _current_step(id)
		if step == null:
			continue
		for i in step.objectives.size():
			if step.objectives[i].kind == kind and active[id].counts[i] < step.objectives[i].count:
				return true
	return false


## The unfinished objectives of the active quests' current steps, accept order.
func open_objectives() -> Array[QuestDefs.Objective]:
	var out: Array[QuestDefs.Objective] = []
	for id in active:
		var step := _current_step(id)
		if step == null:
			continue
		for i in step.objectives.size():
			if active[id].counts[i] < step.objectives[i].count:
				out.append(step.objectives[i])
	return out


## The targets of every unfinished objective of `kind` in the active quests'
## current steps (no repeats, accept order): which interactables a player may
## use now (QuestInteractable.pick, InteractSystem).
func open_targets(kind: String) -> PackedStringArray:
	var targets := PackedStringArray()
	for id in active:
		var step := _current_step(id)
		if step == null:
			continue
		for i in step.objectives.size():
			var objective := step.objectives[i]
			if objective.kind == kind and active[id].counts[i] < objective.count \
					and not targets.has(objective.target):
				targets.append(objective.target)
	return targets


## The items (no repeats) unfinished objectives of the active quests' current
## steps name (not a turn-in step): what a source object may hand out.
func open_items() -> PackedStringArray:
	var items := PackedStringArray()
	for id in active:
		var step := _current_step(id)
		if step == null or step.turn_in:
			continue
		for i in step.objectives.size():
			var objective := step.objectives[i]
			if not objective.item.is_empty() and active[id].counts[i] < objective.count \
					and not items.has(objective.item):
				items.append(objective.item)
	return items


## Which quest interactables (ids) this character may use now (F's prompt on
## a client, the server's check): every open interact target; a source object
## (`sources`: object id -> the item it hands out, data/interactables.cfg
## [source_<id>]) while an open objective names its item and the bag
## (`held.call(item_id)`) holds none (light the flame again after it went
## out); and the spot of each open defend objective's event while no event
## runs there (`running`: spot ids).
func wanted_interactables(sources: Dictionary = {}, held: Callable = Callable(),
		running: PackedStringArray = PackedStringArray()) -> PackedStringArray:
	var ids := open_targets(QuestDefs.INTERACT)
	if not sources.is_empty():
		var named := open_items()
		for object_id: String in sources:
			var item := str(sources[object_id])
			if named.has(item) and not ids.has(object_id) \
					and (not held.is_valid() or int(held.call(item)) < 1):
				ids.append(object_id)
	for event_id in open_targets(QuestDefs.DEFEND):
		var defend: DefendEvent.Def = defs.defends.get(event_id)
		if defend and not running.has(defend.at) and not ids.has(defend.at):
			ids.append(defend.at)
	return ids


## The sense points (x, z) of every unfinished objective with a `sense` in the
## active quests' current steps (not a turn-in step), accept order: what the
## client's minimap draws sense arcs toward (SenseMath). Two points of one
## objective (a split pull) are both listed.
func sense_points() -> PackedVector2Array:
	var points := PackedVector2Array()
	for id in active:
		var step := _current_step(id)
		if step == null or step.turn_in:
			continue
		for i in step.objectives.size():
			var objective := step.objectives[i]
			if i < active[id].counts.size() and active[id].counts[i] >= objective.count:
				continue
			points.append_array(objective.sense)
	return points


## Counts `gain(objective)` toward each active quest's current step (only
## quest `only` when given; a turn-in step only then); moves steps on.
## Returns what moved.
func _advance(gain: Callable, only: String = "") -> Array[Advance]:
	return _move(gain, false, only)


## Like _advance, but `level(objective)` is the count to bring an objective
## up to (-1 = not this one); counts never go down.
func _advance_to(level: Callable) -> Array[Advance]:
	return _move(level, true, "")


func _move(gain: Callable, absolute: bool, only: String) -> Array[Advance]:
	var moved: Array[Advance] = []
	for id in active:
		if not only.is_empty() and id != only:
			continue
		var quest := defs.get_quest(id)
		var entry := active[id]
		var step := _current_step(id)
		if step == null or (step.turn_in and only.is_empty()):
			continue
		var in_step: Array[Advance] = []
		for i in step.objectives.size():
			var objective := step.objectives[i]
			if entry.counts[i] >= objective.count:
				continue
			var amount: int = gain.call(objective)
			if absolute:
				amount -= entry.counts[i]
			if amount <= 0:
				continue
			entry.counts[i] = mini(objective.count, entry.counts[i] + amount)
			var advance := Advance.new()
			advance.quest_id = id
			advance.step = entry.step
			advance.objective = i
			advance.count = entry.counts[i]
			advance.needed = objective.count
			advance.label = objective.label()
			in_step.append(advance)
		if in_step.is_empty():
			continue
		if _step_done(step, entry):
			_start_step(quest, entry, entry.step + 1)
			in_step[-1].step_done = true
			in_step[-1].quest_ready = entry.step >= quest.steps.size()
		moved.append_array(in_step)
	return moved


func _current_step(id: String) -> QuestDefs.Step:
	var quest := defs.get_quest(id)
	return quest.step(active[id].step) if quest else null


static func _step_done(step: QuestDefs.Step, entry: Active) -> bool:
	for i in step.objectives.size():
		if entry.counts[i] < step.objectives[i].count:
			return false
	return true


func _start_step(quest: QuestDefs.Quest, entry: Active, index: int) -> void:
	entry.step = mini(index, quest.steps.size())
	entry.counts = PackedInt32Array()
	var step := quest.step(entry.step)
	if step:
		entry.counts.resize(step.objectives.size())
		entry.counts.fill(0)


# --- NPCs: what they offer and take ---

## Option ids in an NPC's dialogue: READ_PREFIX + quest id hears its offer,
## OFFER_PREFIX + quest id takes it (in that offer's conversation only),
## TURN_IN_PREFIX + quest id hands it in, STEP_PREFIX + quest id has the
## conversation a quest under way wants there (on_visit), TOPICS goes back to
## the list of everything that NPC has.
const READ_PREFIX := "offer:"
const OFFER_PREFIX := "accept:"
const TURN_IN_PREFIX := "complete:"
const STEP_PREFIX := "continue:"
const TOPICS := "topics"
## "Not now": the conversation ends, nothing taken.
const LATER := "later"


## Quests `npc_id` gives that this character may take now (accept_error ""
## at `level`), in data order.
func offers_from(npc_id: String, level: int) -> PackedStringArray:
	var ids := PackedStringArray()
	if npc_id.is_empty():
		return ids
	for id in defs.order:
		if defs.quests[id].giver == npc_id and accept_error(id, level, npc_id).is_empty():
			ids.append(id)
	return ids


## Quests `npc_id` would offer now if the character's level weren't too low, in
## data order (the panel says from which level, so an NPC with nothing to offer
## doesn't leave the player guessing).
func offers_later(npc_id: String, level: int) -> PackedStringArray:
	var ids := PackedStringArray()
	for id in defs.order:
		var quest := defs.quests[id]
		if not npc_id.is_empty() and quest.giver == npc_id and level < quest.min_level \
				and accept_error(id, quest.min_level, npc_id).is_empty():
			ids.append(id)
	return ids


## Active quests waiting at their turn-in step for `npc_id`, in accept order.
func turn_ins_to(npc_id: String) -> PackedStringArray:
	var ids := PackedStringArray()
	for id in active:
		if is_at_turn_in(id, npc_id):
			ids.append(id)
	return ids


## Active quests whose current step (not a turn-in) wants a visit to `npc_id`
## now: an open talk objective, or a delivery whose items the bag holds
## (`held.call(item_id)`). Accept order, each quest once.
func visits_to(npc_id: String, held: Callable = Callable()) -> PackedStringArray:
	var ids := PackedStringArray()
	for id in active:
		var step := _current_step(id)
		if step == null or step.turn_in:
			continue
		for i in step.objectives.size():
			var objective := step.objectives[i]
			if objective.target != npc_id or active[id].counts[i] >= objective.count:
				continue
			if objective.kind == QuestDefs.TALK or (objective.kind == QuestDefs.DELIVER
					and held.is_valid() and int(held.call(objective.item)) >= objective.count):
				ids.append(id)
				break
	return ids


## The mark over `npc_id` for this character (NpcDefs.MARK_*): "turn_in" with
## an actionable visit (a hand-in or an intermediate step), before any offer.
func npc_mark(npc_id: String, level: int, held: Callable = Callable()) -> String:
	if not visits_to(npc_id, held).is_empty() or not turn_ins_to(npc_id).is_empty():
		return NpcDefs.MARK_TURN_IN
	if not offers_from(npc_id, level).is_empty():
		return NpcDefs.MARK_OFFER
	return NpcDefs.MARK_NONE


## `npc_id`'s dialogue options for this character (NpcSystem.options_hook's
## shape), one per quest: hand-ins ("Complete: <name>"), quests under way that
## want a visit ("Continue: <name>"), then offers ("Quest: <name>"). Each is
## its own conversation: with `topic` (the quest being talked about) only that
## quest's own options are listed, plus "Something else" (TOPICS, back to the
## list) while the NPC has anything about another quest.
func npc_options(npc_id: String, level: int, held: Callable = Callable(), topic: String = "") -> Array:
	var options: Array = []
	for id in turn_ins_to(npc_id):
		options.append(_option(TURN_IN_PREFIX, id, "Complete", NpcDefs.KIND_TURN_IN))
	for id in visits_to(npc_id, held):
		options.append(_option(STEP_PREFIX, id, "Continue", NpcDefs.KIND_TURN_IN))
	for id in offers_from(npc_id, level):
		options.append(_option(READ_PREFIX, id, "Quest", NpcDefs.KIND_OFFER))
	if topic.is_empty():
		return options
	var own: Array = []
	var other_kind := ""
	for option: Dictionary in options:
		if str(option["id"]) == READ_PREFIX + topic:
			own.append({"id": OFFER_PREFIX + topic, "text": "I'll do it", "kind": NpcDefs.KIND_OFFER})
			own.append({"id": LATER, "text": "Not now", "kind": NpcDefs.KIND_TALK})
		elif str(option["id"]).get_slice(":", 1) == topic:
			own.append(option)
		elif other_kind.is_empty():
			other_kind = option["kind"]  # the list's first: a hand-in or step before an offer
	if not other_kind.is_empty():
		own.append({"id": TOPICS, "text": "Something else", "kind": other_kind})
	return own


func _option(prefix: String, id: String, verb: String, kind: String) -> Dictionary:
	return {"id": prefix + id, "text": "%s: %s" % [verb, defs.get_quest(id).name], "kind": kind}


## What the giver says as quest `id` is taken: its offer_text, else its summary.
func offer_lines(id: String) -> PackedStringArray:
	var quest := defs.get_quest(id)
	return _lines(quest.offer_text if not quest.offer_text.is_empty() else quest.summary)


## What the turn_in NPC says as quest `id` is handed in (its complete_text).
func complete_lines(id: String) -> PackedStringArray:
	return _lines(defs.get_quest(id).complete_text)


## What the NPC says in the visit that moved `moved` on (on_visit): each
## objective's `says`, in order.
func visit_lines(moved: Array[Advance]) -> PackedStringArray:
	var lines := PackedStringArray()
	for advance in moved:
		lines.append_array(_lines(
				defs.get_quest(advance.quest_id).step(advance.step).objectives[advance.objective].says))
	return lines


static func _lines(text: String) -> PackedStringArray:
	return PackedStringArray([text]) if not text.is_empty() else PackedStringArray()


# --- Rewards ---

## The items quest `quest` gives, made now: gear rolled (LootRoller.roll_item)
## at its rarity and gear score kept in its tier's band; resources as stacks.
## A class_weapon reward is the tier item of `weapon_type` (the weapon the
## player holds; class_weapon_item). Unknown item ids (or no weapon) are skipped.
static func reward_items(quest: QuestDefs.Quest, db: ItemDatabase,
		rng: RandomNumberGenerator, weapon_type: String = "") -> Array[Item]:
	var made: Array[Item] = []
	for reward in quest.items:
		var item_id := class_weapon_item(db, weapon_type, reward.tier) if reward.class_weapon \
				else reward.item_id
		var def: ItemDatabase.ItemDef = db.items.get(item_id)
		if def == null:
			continue
		if def.is_resource():
			made.append(Item.resource(def.id, reward.count))
			continue
		var rarity := reward.rarity if db.rarities.has(reward.rarity) else "common"
		for i in reward.count:
			made.append(LootRoller.roll_item(def, rarity, db.clamp_to_tier(reward.gear_score, def.tier),
					db, rng))
	return made


## Puts every item in `bag`, or none: tried on a copy first. False (bag
## unchanged) if they don't all fit. `take` (item id -> count) comes out of
## the bag first (a quest's consume), so its slots count as room; it must be
## held (false otherwise).
static func put_in_bag(items: Array[Item], bag: Inventory, db: ItemDatabase,
		take: Dictionary = {}) -> bool:
	var trial := bag.copy()
	if not _take_all(take, trial) or not _add_all(items, trial, db):
		return false
	_take_all(take, bag)
	_add_all(items, bag, db)
	return true


## A quest's consume as {item id: count}.
static func consume_of(quest: QuestDefs.Quest) -> Dictionary:
	var take := {}
	for taken in quest.consume:
		take[taken.item_id] = int(take.get(taken.item_id, 0)) + taken.count
	return take


static func _take_all(take: Dictionary, bag: Inventory) -> bool:
	for item_id: String in take:
		if not bag.remove_count(item_id, int(take[item_id])):
			return false
	return true


static func _add_all(items: Array[Item], bag: Inventory, db: ItemDatabase) -> bool:
	for item in items:
		var def: ItemDatabase.ItemDef = db.items.get(item.item_id)
		if def and def.is_resource():
			if bag.add_stack(item.item_id, item.count, def.max_stack, def.quest) > 0:
				return false
		elif not bag.add(item):  # a trial add sets a uid the real add replaces
			return false
	return true


## The item a class_weapon reward of `tier` gives for `weapon_type` (a
## weapon file id, the weapon the player holds): the first items.cfg weapon of
## that type and tier (data file order); "" if none.
static func class_weapon_item(db: ItemDatabase, weapon_type: String, tier: int) -> String:
	if weapon_type.is_empty():
		return ""
	var ids := db.items_in_line("weapon:" + weapon_type, tier)
	return ids[0] if not ids.is_empty() else ""


# --- Saving and sending ---

## A character saved before the quest loot rule keeps the tiers the crafting
## placeholder gave it (LootRules.kept_tiers, from its saved tradeskills);
## done once: a save that already has kept tiers (or a character settled
## before) is left alone. Returns true when it was worked out now.
func settle_loot_tiers(saved_tradeskills: Dictionary, weapon_skill: String, armor_skill: String,
		start_levels: PackedInt32Array) -> bool:
	if loot_tiers_settled:
		return false
	loot_tiers_settled = true
	kept_loot_tiers = LootRules.kept_tiers(saved_tradeskills, weapon_skill, armor_skill, start_levels)
	return true


## {"active": {id: {"step": n, "counts": [..]}}, "completed": [ids]}, plus
## "kept_loot_tiers": {kind: tier} once worked out (loot_tiers_settled).
func to_dict() -> Dictionary:
	var running := {}
	for id in active:
		running[id] = {"step": active[id].step, "counts": Array(active[id].counts)}
	var data := {"active": running, "completed": Array(completed)}
	if loot_tiers_settled:
		data["kept_loot_tiers"] = kept_loot_tiers.duplicate()
	return data


## The state saved as to_dict. Quest ids `defs` doesn't know any more are
## dropped and their ids added to `dropped` (the caller logs them); steps and
## counters are fitted to the quest as it is now.
static func from_dict(data: Dictionary, quest_defs: QuestDefs,
		dropped: PackedStringArray = PackedStringArray()) -> QuestRules:
	var rules := QuestRules.new(quest_defs)
	var done: Variant = data.get("completed", [])
	if done is Array:
		for id: Variant in done:
			if quest_defs.has_quest(str(id)):
				if not rules.completed.has(str(id)):
					rules.completed.append(str(id))
			else:
				dropped.append(str(id))
	var kept: Variant = data.get("kept_loot_tiers")
	if kept is Dictionary:
		rules.loot_tiers_settled = true
		for kind: Variant in kept:
			if int(kept[kind]) > 1:
				rules.kept_loot_tiers[str(kind)] = int(kept[kind])
	var running: Variant = data.get("active", {})
	if running is Dictionary:
		for key: Variant in running:
			var id := str(key)
			var quest := quest_defs.get_quest(id)
			if quest == null:
				dropped.append(id)
				continue
			if rules.completed.has(id):
				continue
			var saved: Variant = running[key]
			var entry := Active.new()
			var step_index := int(saved.get("step", 0)) if saved is Dictionary else 0
			rules._start_step(quest, entry, clampi(step_index, 0, quest.steps.size()))
			var counts: Variant = saved.get("counts", []) if saved is Dictionary else []
			var step := quest.step(entry.step)
			if step and counts is Array:
				for i in mini(counts.size(), entry.counts.size()):
					entry.counts[i] = clampi(int(counts[i]), 0, step.objectives[i].count)
			# A step already done (its counts lowered in data since): move on.
			while quest.step(entry.step) and _step_done(quest.step(entry.step), entry):
				rules._start_step(quest, entry, entry.step + 1)
			rules.active[id] = entry
	return rules
