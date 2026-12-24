class_name QuestDefs
extends RefCounted
## The quests (data/quests.cfg): each quest's steps, their objectives, the
## quests it needs first, and its rewards; plus the rules ([rules] max_active,
## the reach check's interval). Pure data; tests build one by hand
## (add_quest, Step, Objective). validate() checks it (a unit test runs it on
## the real file; references to other data files: validate_references).

const QUEST_PREFIX := "quest_"
const STEP_PREFIX := "step_"
## step_N_give: the items that step gives as it's done.
const GIVE_SUFFIX := "_give"

## Objective kinds. Each counts up to its `count`; a step is done when all of
## its objectives are.
const KILL := "kill"          ## target = enemy kind (data/enemy_<kind>.cfg); optional camp, marker
const GATHER := "gather"      ## target = node kind (data/gathering.cfg) or gathering skill; counts units
## target = recipe id (data/recipes.cfg), or "" with `slot` (+ optional `tier`):
## any recipe whose output item has that items.cfg slot (and tier); counts items made.
const CRAFT := "craft"
## x, z, radius (m, horizontal); count is always 1. Optional `item`: only
## counts while the bag holds one (not taken).
const REACH := "reach"
const TALK := "talk"          ## target = NPC id (QuestSystem.on_talked)
const INTERACT := "interact"  ## target = an interact target id (QuestSystem.on_interacted)
## at_least: Ember at or above N; settle_to: out of combat with Ember within
## [rules] ember_tolerance of N. Count is always 1.
const EMBER := "ember"
const REBIRTH := "rebirth"    ## rising from a Rebirth (QuestSystem.on_rebirth); counts Rebirths
## target = enemy kind (optional camp): each kill rolls `chance` for one `item`
## into the bag; progress = how many of `item` the bag holds.
const QUEST_DROP := "quest_drop"
## target = NPC id: talking to it while holding `count` of `item` hands them over.
const DELIVER := "deliver"
## target = a [defend_<id>] event (DefendEvent): done by holding its spot
## until its time runs out (QuestSystem.on_defended). Count is always 1.
const DEFEND := "defend"
const KINDS: PackedStringArray = [KILL, GATHER, CRAFT, REACH, TALK, INTERACT, EMBER, REBIRTH,
		QUEST_DROP, DELIVER, DEFEND]
## Kinds whose count is always 1.
const SINGLE_KINDS: PackedStringArray = [REACH, EMBER, DEFEND]
## The items.cfg slots a craft objective's `slot` may name.
const CRAFT_SLOTS: PackedStringArray = ["weapon", "head", "chest", "legs", "wings", "resource"]


class Objective:
	extends RefCounted
	var kind := ""
	var target := ""
	var count := 1
	## KILL: only enemies of this camp (marker metadata/camp) count; "" = any.
	var camp := ""
	## KILL / QUEST_DROP: only the enemy placed by the EnemySpawns marker of
	## this node name (a named enemy: "BramsHusk"); "" = any.
	var marker := ""
	## CRAFT with no target: any recipe whose output item has this items.cfg
	## slot ("weapon"), and this tier (0 = any tier).
	var slot := ""
	var tier := 0
	## REACH: the place's centre (x, z) and radius (m).
	var x := 0.0
	var z := 0.0
	var radius := 0.0
	## EMBER: done at or above `at_least`, or out of combat within the
	## tolerance of `settle_to` (one of them set; -1 = unused).
	var at_least := -1.0
	var settle_to := -1.0
	## QUEST_DROP / DELIVER: the item (items.cfg id) dropped or handed over;
	## INTERACT (optional): an item each use lays in (taken from the bag; the
	## use counts only while the bag holds one).
	var item := ""
	## QUEST_DROP: the chance (0..1) per kill that it drops.
	var chance := 1.0
	## Any kind (optional "sense"): points (x, z) the client's minimap shows a
	## sense arc toward while this objective is open in a current step
	## (QuestRules.sense_points, SenseMath). Drawing only; the server ignores it.
	var sense: PackedVector2Array = []
	## A "sense" entry that isn't {"x": .., "z": ..} (validate() reports it).
	var sense_bad := false
	## Any kind (optional "place"): where the maps send you for it, for an
	## objective that names no place itself (ember, rebirth). One of {"enemy":
	## kind}, {"npc": id} or {"x", "z", optional "radius"}. Drawing only.
	var place: Dictionary = {}
	## Shown in feed lines ("Husks slain 2/3"); "" = made from the kind and target.
	var text := ""
	## TALK / DELIVER: what the NPC says in that conversation ("" = its usual lines).
	var says := ""

	func label() -> String:
		if not text.is_empty():
			return text
		if kind == CRAFT and target.is_empty():
			return "Craft a %s" % slot
		match kind:
			REACH:
				return "Reach (%d, %d)" % [roundi(x), roundi(z)]
			EMBER:
				return "Ember at %d" % roundi(at_least) if at_least >= 0.0 \
						else "Ember settled to %d out of combat" % roundi(settle_to)
			REBIRTH:
				return "Rise in a Rebirth"
			QUEST_DROP:
				return "%s taken" % item.capitalize()
			DELIVER:
				return "Bring %s to %s" % [item.capitalize(), target.capitalize()]
			_:
				return "%s %s" % [kind.capitalize(), target]


## Some of a stackable item (quest items, resources): a step's `give`, a
## quest's `consume`.
class ItemCount:
	extends RefCounted
	var item_id := ""
	var count := 1


class Step:
	extends RefCounted
	var objectives: Array[Objective] = []
	## Items put in the bag as this step is done (quests.cfg step_N_give).
	var give: Array[ItemCount] = []
	## The last step a `turn_in` NPC adds (finish()): it moves on only when the
	## player hands the quest in through that NPC's dialogue (QuestRules.turn_in),
	## not on a plain talk.
	var turn_in := false


## One item a quest gives: a gear item rolled at `rarity` and `gear_score`
## (kept in its tier's band), or `count` of a resource. A `class_weapon`
## reward names no item: it is the `tier` item of the weapon the player holds
## as the quest completes (QuestRules.class_weapon_item: a weapon of their
## class, since only those can be out).
class RewardItem:
	extends RefCounted
	var item_id := ""
	var rarity := "common"
	var gear_score := 100
	var count := 1
	var class_weapon := false
	## class_weapon: the item tier (items.cfg tier) of the weapon given.
	var tier := 0


class Quest:
	extends RefCounted
	var id := ""
	var name := ""
	var summary := ""
	## Part of the main story: the maps and the tracker always show where it
	## goes on (QuestRules.next_main while none is under way).
	var main := false
	## Accepted on request (_request_accept), with no NPC giver needed.
	var auto := true
	## The NPC who offers it ("" = none yet) and the NPC it's handed in to
	## ("" = it completes as its last step is done). A turn_in adds a last step:
	## talk to that NPC.
	var giver := ""
	var turn_in := ""
	## What the giver says as the quest is taken through its dialogue, and what
	## the turn_in NPC says as it's handed in ("" = the summary / nothing).
	var offer_text := ""
	var complete_text := ""
	## Something to read once it completes ("" and [] = nothing).
	var letter_title := ""
	var letter: PackedStringArray = []
	## Quest ids to complete first.
	var requires: PackedStringArray = []
	## Character level needed to accept.
	var min_level := 1
	## Tradeskill levels needed to accept: skill id -> level
	## (QuestRules.skill_level answers them; the giver shows no offer until met).
	var requires_skills: Dictionary[String, int] = {}
	var steps: Array[Step] = []
	## Rewards: character XP, mastery XP (for the weapon out when it completes),
	## items.
	var xp := 0
	var mastery_xp := 0
	var items: Array[RewardItem] = []
	## Tradeskill XP when it completes: skill id -> XP (each gain gives
	## character XP too, like every tradeskill gain: TradeskillSystem.grant_xp).
	var skill_xp: Dictionary[String, int] = {}
	## Items the bag must hold to complete it, taken as it completes (a hand-in).
	var consume: Array[ItemCount] = []
	## Completing it opens loot of tiers up to this for the character (a
	## zone's final quest; LootRules.quest_tier); 0 = none.
	var unlocks_loot_tier := 0
	## Completing it opens Wing Enhancement drops up to this tier, past loot.cfg
	## [unlock] wings_cap (LootRules.wing_quest_tier); 0 = none.
	var unlocks_wing_tier := 0

	func step(index: int) -> Step:
		return steps[index] if index >= 0 and index < steps.size() else null

	## Every item id it names (drops, deliveries, gives, consume), once each.
	func item_ids() -> PackedStringArray:
		var ids := PackedStringArray()
		var add := func(id: String) -> void:
			if not id.is_empty() and not ids.has(id):
				ids.append(id)
		for step in steps:
			for objective in step.objectives:
				add.call(objective.item)
			for given in step.give:
				add.call(given.item_id)
		for taken in consume:
			add.call(taken.item_id)
		return ids


static var _current: QuestDefs
static var _current_version := -1

var quests: Dictionary[String, Quest] = {}
## Data file order (the bot, listings).
var order: PackedStringArray = []
## Most quests one character can have under way at once.
var max_active := 10
## Seconds between the server's reach checks.
var reach_interval := 0.25
## How close Ember must be to a settle_to objective's value (Ember points).
var ember_tolerance := 1.0
## The defend events ([defend_<id>] sections, DefendEvent.Def) by id.
var defends: Dictionary[String, DefendEvent.Def] = {}


## The game's quests, loaded once (again when Tuning.version moves).
static func current() -> QuestDefs:
	if _current == null or _current_version != Tuning.version:
		_current_version = Tuning.version
		_current = from_tuning()
		for problem in _current.validate():
			push_error("quests.cfg: " + problem)
	return _current


static func from_tuning() -> QuestDefs:
	var defs := QuestDefs.new()
	if not Tuning.has_file("quests"):
		return defs
	defs.max_active = Tuning.get_value("quests", "rules", "max_active")
	defs.reach_interval = Tuning.get_value("quests", "rules", "reach_interval")
	defs.ember_tolerance = Tuning.get_optional("quests", "rules", "ember_tolerance", 1.0)
	defs.defends = DefendEvent.from_tuning("quests", float(Engine.physics_ticks_per_second))
	for section in Tuning.get_sections("quests"):
		if not section.begins_with(QUEST_PREFIX):
			continue
		var quest := defs.add_quest(section.trim_prefix(QUEST_PREFIX))
		quest.name = Tuning.get_value("quests", section, "name")
		quest.summary = Tuning.get_optional("quests", section, "summary", "")
		quest.main = Tuning.get_optional("quests", section, "main", false)
		quest.auto = Tuning.get_optional("quests", section, "auto", true)
		quest.giver = Tuning.get_optional("quests", section, "giver", "")
		quest.turn_in = Tuning.get_optional("quests", section, "turn_in", "")
		quest.offer_text = Tuning.get_optional("quests", section, "offer_text", "")
		quest.complete_text = Tuning.get_optional("quests", section, "complete_text", "")
		quest.letter_title = Tuning.get_optional("quests", section, "letter_title", "")
		quest.letter = PackedStringArray(Tuning.get_optional("quests", section, "letter", []))
		quest.requires = PackedStringArray(Tuning.get_optional("quests", section, "requires", []))
		quest.min_level = Tuning.get_optional("quests", section, "min_level", 1)
		quest.xp = Tuning.get_optional("quests", section, "xp", 0)
		quest.mastery_xp = Tuning.get_optional("quests", section, "mastery_xp", 0)
		quest.unlocks_loot_tier = Tuning.get_optional("quests", section, "unlocks_loot_tier", 0)
		quest.unlocks_wing_tier = Tuning.get_optional("quests", section, "unlocks_wing_tier", 0)
		quest.requires_skills = skill_levels_from(Tuning.get_optional("quests", section,
				"requires_skills", {}))
		quest.skill_xp = skill_levels_from(Tuning.get_optional("quests", section, "skill_xp", {}))
		for entry: Variant in Tuning.get_optional("quests", section, "items", []):
			quest.items.append(reward_from_dict(entry if entry is Dictionary else {}))
		for entry: Variant in Tuning.get_optional("quests", section, "consume", []):
			quest.consume.append(item_count_from_dict(entry if entry is Dictionary else {}))
		# step_1, step_2, ... in number order (a missing number ends the list).
		var n := 1
		while Tuning.has_value("quests", section, STEP_PREFIX + str(n)):
			var step := Step.new()
			for entry: Variant in Tuning.get_value("quests", section, STEP_PREFIX + str(n)):
				step.objectives.append(objective_from_dict(entry if entry is Dictionary else {}))
			for entry: Variant in Tuning.get_optional("quests", section,
					STEP_PREFIX + str(n) + GIVE_SUFFIX, []):
				step.give.append(item_count_from_dict(entry if entry is Dictionary else {}))
			quest.steps.append(step)
			n += 1
		defs.finish(quest)
	return defs


static func objective_from_dict(data: Dictionary) -> Objective:
	var objective := Objective.new()
	objective.kind = str(data.get("kind", ""))
	objective.target = str(data.get("target", ""))
	objective.count = int(data.get("count", 1))
	objective.camp = str(data.get("camp", ""))
	objective.marker = str(data.get("marker", ""))
	objective.slot = str(data.get("slot", ""))
	objective.tier = int(data.get("tier", 0))
	objective.x = float(data.get("x", 0.0))
	objective.z = float(data.get("z", 0.0))
	objective.radius = float(data.get("radius", 0.0))
	objective.at_least = float(data.get("at_least", -1.0))
	objective.settle_to = float(data.get("settle_to", -1.0))
	objective.item = str(data.get("item", ""))
	objective.chance = float(data.get("chance", 1.0))
	objective.text = str(data.get("text", ""))
	objective.says = str(data.get("says", ""))
	objective.place = data.get("place", {})
	var sense: Variant = data.get("sense", [])
	for entry: Variant in (sense if sense is Array else [sense]):
		if entry is Dictionary and entry.has("x") and entry.has("z") \
				and typeof(entry["x"]) in [TYPE_INT, TYPE_FLOAT] and typeof(entry["z"]) in [TYPE_INT, TYPE_FLOAT]:
			objective.sense.append(Vector2(float(entry["x"]), float(entry["z"])))
		else:
			objective.sense_bad = true
	if objective.kind in SINGLE_KINDS:
		objective.count = 1
	return objective


static func item_count_from_dict(data: Dictionary) -> ItemCount:
	var entry := ItemCount.new()
	entry.item_id = str(data.get("item", ""))
	entry.count = int(data.get("count", 1))
	return entry


static func reward_from_dict(data: Dictionary) -> RewardItem:
	var reward := RewardItem.new()
	reward.item_id = str(data.get("item", ""))
	reward.rarity = str(data.get("rarity", "common"))
	reward.gear_score = int(data.get("gear_score", 100))
	reward.count = int(data.get("count", 1))
	reward.class_weapon = bool(data.get("class_weapon", false))
	reward.tier = int(data.get("tier", 0))
	return reward


## {skill id: number} from a quests.cfg Dictionary (requires_skills,
## skill_xp); a value that isn't a number is kept as -1 (validate() reports it).
static func skill_levels_from(data: Variant) -> Dictionary[String, int]:
	var out: Dictionary[String, int] = {}
	if data is Dictionary:
		for key: Variant in data:
			var value: Variant = data[key]
			out[str(key)] = int(value) if typeof(value) in [TYPE_INT, TYPE_FLOAT] else -1
	return out


## Adds a quest (data loading and tests). Call finish() once its steps are in.
func add_quest(id: String, quest_name: String = "") -> Quest:
	var quest := Quest.new()
	quest.id = id
	quest.name = quest_name if not quest_name.is_empty() else id
	quests[id] = quest
	order.append(id)
	return quest


## A quest with a turn_in NPC gets its last step: talk to that NPC.
func finish(quest: Quest) -> void:
	if quest.turn_in.is_empty():
		return
	var step := Step.new()
	step.turn_in = true
	var talk := Objective.new()
	talk.kind = TALK
	talk.target = quest.turn_in
	talk.text = "Return to %s" % quest.turn_in.capitalize()
	step.objectives.append(talk)
	quest.steps.append(step)


func get_quest(id: String) -> Quest:
	return quests.get(id)


func has_quest(id: String) -> bool:
	return quests.has(id)


## What's wrong with the quests ([] if nothing): rules, kinds, counts, steps,
## prerequisites (known, not itself, no cycles), rewards.
func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if max_active < 1:
		problems.append("[rules] max_active must be at least 1")
	if reach_interval <= 0.0:
		problems.append("[rules] reach_interval must be above 0")
	if ember_tolerance < 0.0:
		problems.append("[rules] ember_tolerance can't be negative")
	var spots := {}
	for defend: DefendEvent.Def in defends.values():
		problems.append_array(DefendEvent.problems(defend))
		if spots.has(defend.at):
			problems.append("[%s%s] starts at '%s' like [%s%s]" % [DefendEvent.SECTION_PREFIX,
					defend.id, defend.at, DefendEvent.SECTION_PREFIX, spots[defend.at]])
		spots[defend.at] = defend.id
	for id in order:
		var quest := quests[id]
		var where := "[%s%s]" % [QUEST_PREFIX, id]
		if quest.name.is_empty():
			problems.append("%s has no name" % where)
		if quest.steps.is_empty():
			problems.append("%s has no steps" % where)
		for i in quest.steps.size():
			var step := quest.steps[i]
			if step.objectives.is_empty():
				problems.append("%s step %d has no objectives" % [where, i + 1])
			for objective in step.objectives:
				var problem := _objective_problem(objective)
				if not problem.is_empty():
					problems.append("%s step %d: %s" % [where, i + 1, problem])
			for given in step.give:
				if given.item_id.is_empty() or given.count < 1:
					problems.append("%s step %d gives no item or a count below 1" % [where, i + 1])
		for taken in quest.consume:
			if taken.item_id.is_empty() or taken.count < 1:
				problems.append("%s consumes no item or a count below 1" % where)
		for required in quest.requires:
			if required == id:
				problems.append("%s requires itself" % where)
			elif not quests.has(required):
				problems.append("%s requires unknown quest %s" % [where, required])
		if quest.main and quest.giver.is_empty():
			problems.append("%s is main but has no giver to send the player to" % where)
		if not quest.auto and quest.giver.is_empty():
			problems.append("%s isn't auto and has no giver: nobody can give it" % where)
		if quest.min_level < 1:
			problems.append("%s min_level must be at least 1" % where)
		if quest.unlocks_loot_tier < 0:
			problems.append("%s unlocks_loot_tier can't be negative" % where)
		if quest.unlocks_wing_tier < 0:
			problems.append("%s unlocks_wing_tier can't be negative" % where)
		if quest.xp < 0 or quest.mastery_xp < 0:
			problems.append("%s rewards can't be negative" % where)
		for reward in quest.items:
			if reward.class_weapon:
				if not reward.item_id.is_empty() or reward.tier < 1 or reward.count < 1:
					problems.append("%s class_weapon reward needs a tier of 1 or more, a count of 1 or more and no item" % where)
			elif reward.item_id.is_empty() or reward.count < 1:
				problems.append("%s has an item reward with no item or a count below 1" % where)
		for skill in quest.requires_skills:
			if quest.requires_skills[skill] < 1:
				problems.append("%s requires_skills %s must be a level of 1 or more" % [where, skill])
		for skill in quest.skill_xp:
			if quest.skill_xp[skill] < 0:
				problems.append("%s skill_xp %s must be 0 or more" % [where, skill])
		if _in_cycle(id):
			problems.append("%s is in a prerequisite cycle" % where)
	return problems


func _objective_problem(objective: Objective) -> String:
	if not objective.kind in KINDS:
		return "unknown objective kind \"%s\"" % objective.kind
	if objective.count < 1:
		return "%s count must be at least 1" % objective.kind
	if objective.sense_bad:
		return "%s sense must be {\"x\": X, \"z\": Z} or a list of them" % objective.kind
	if not objective.place.is_empty() and not (objective.place.has("enemy") or objective.place.has("npc")
			or (objective.place.has("x") and objective.place.has("z"))):
		return "%s place must name an enemy, an npc or x and z" % objective.kind
	if objective.kind == REACH:
		return "" if objective.radius > 0.0 else "reach radius must be above 0"
	if objective.kind == EMBER:
		if (objective.at_least >= 0.0) == (objective.settle_to >= 0.0):
			return "ember needs one of at_least or settle_to"
		return ""
	if objective.kind == REBIRTH:
		return ""
	if objective.kind == DEFEND:
		return "" if defends.has(objective.target) \
				else "defend target '%s' isn't a [%s<id>] section" % [objective.target, DefendEvent.SECTION_PREFIX]
	if objective.kind in [QUEST_DROP, DELIVER] and objective.item.is_empty():
		return "%s has no item" % objective.kind
	if objective.kind == QUEST_DROP and (objective.chance <= 0.0 or objective.chance > 1.0):
		return "quest_drop chance must be above 0 and at most 1"
	if objective.kind == CRAFT and objective.target.is_empty():
		if not objective.slot in CRAFT_SLOTS:
			return "craft needs a target recipe or a slot (%s)" % ", ".join(CRAFT_SLOTS)
		return "" if objective.tier >= 0 else "craft tier can't be negative"
	if objective.kind == CRAFT and not objective.slot.is_empty():
		return "craft takes a target or a slot, not both"
	if objective.target.is_empty():
		return "%s has no target" % objective.kind
	return ""


## Whether following `id`'s prerequisites leads back to it.
func _in_cycle(id: String) -> bool:
	var seen := {}
	var queue: Array[String] = []
	for required in quests[id].requires:
		queue.append(required)
	while not queue.is_empty():
		var next: String = queue.pop_back()
		if next == id:
			return true
		if seen.has(next) or not quests.has(next):
			continue
		seen[next] = true
		for required in quests[next].requires:
			queue.append(required)
	return false


## Problems with what the quests name in other data: item ids and rarities
## (`items`), enemy kinds, gather node kinds or skills, recipe ids. Pass the
## known ids; an empty list skips that check.
func validate_references(items: ItemDatabase, enemy_kinds: PackedStringArray,
		gather_targets: PackedStringArray, recipe_ids: PackedStringArray) -> PackedStringArray:
	var problems := PackedStringArray()
	for id in order:
		var quest := quests[id]
		for step in quest.steps:
			for objective in step.objectives:
				var known: PackedStringArray = []
				match objective.kind:
					KILL, QUEST_DROP: known = enemy_kinds
					GATHER: known = gather_targets
					CRAFT: known = recipe_ids
				if objective.kind == DEFEND and defends.has(objective.target):
					for wave in defends[objective.target].waves:
						if not enemy_kinds.is_empty() and not wave.kind in enemy_kinds:
							problems.append("[%s%s] defend wave kind %s isn't known" % [
									QUEST_PREFIX, id, wave.kind])
				if not known.is_empty() and not objective.target in known \
						and not (objective.kind == CRAFT and objective.target.is_empty()):
					problems.append("[%s%s] %s target %s isn't known" % [QUEST_PREFIX, id,
							objective.kind, objective.target])
		if items == null:
			continue
		# Dropped, given, delivered and consumed items must be stackable
		# (resources or quest items).
		for item_id in quest.item_ids():
			if not items.items.has(item_id):
				problems.append("[%s%s] names item %s, not in items.cfg" % [QUEST_PREFIX, id, item_id])
			elif not items.items[item_id].is_resource():
				problems.append("[%s%s] item %s must be a resource or quest item (stackable)" % [
						QUEST_PREFIX, id, item_id])
		for reward in quest.items:
			if reward.class_weapon:
				if not items.rarities.has(reward.rarity):
					problems.append("[%s%s] reward rarity %s isn't in loot.cfg" % [QUEST_PREFIX, id,
							reward.rarity])
				# Every tier 1 weapon line must have an item at that tier.
				for def: ItemDatabase.ItemDef in items.items.values():
					if def.tier == 1 and not def.weapon_type.is_empty() \
							and items.items_in_line(def.line(), reward.tier).is_empty():
						problems.append("[%s%s] class_weapon: no tier %d %s in items.cfg" % [
								QUEST_PREFIX, id, reward.tier, def.weapon_type])
				continue
			if not items.items.has(reward.item_id):
				problems.append("[%s%s] reward item %s isn't in items.cfg" % [QUEST_PREFIX, id,
						reward.item_id])
			elif not items.items[reward.item_id].is_resource() and not items.rarities.has(reward.rarity):
				problems.append("[%s%s] reward rarity %s isn't in loot.cfg" % [QUEST_PREFIX, id,
						reward.rarity])
	return problems


## Problems with the tradeskill ids the quests name (requires_skills,
## skill_xp) against `skill_ids` (data/tradeskills.cfg).
func validate_skills(skill_ids: PackedStringArray) -> PackedStringArray:
	var problems := PackedStringArray()
	for id in order:
		var quest := quests[id]
		for skill in quest.requires_skills.keys() + quest.skill_xp.keys():
			if not skill in skill_ids:
				problems.append("[%s%s] names tradeskill %s, not in tradeskills.cfg" % [
						QUEST_PREFIX, id, skill])
	return problems


## Problems with the NPC ids the quests name (giver, turn_in, talk targets)
## against `npc_ids` (data/npcs.cfg).
func validate_npcs(npc_ids: PackedStringArray) -> PackedStringArray:
	var problems := PackedStringArray()
	for id in order:
		var quest := quests[id]
		var named: Array[String] = [quest.giver, quest.turn_in]
		for step in quest.steps:
			for objective in step.objectives:
				if objective.kind == TALK or objective.kind == DELIVER:
					named.append(objective.target)
		for npc in named:
			if not npc.is_empty() and not npc in npc_ids:
				problems.append("[%s%s] names NPC %s, not in npcs.cfg" % [QUEST_PREFIX, id, npc])
	return problems
