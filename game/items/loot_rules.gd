class_name LootRules
## Which item tiers a player can get from drops (PROGRESS.md §3 T3, Evan
## 2026-12-14): a kill's drop tier (ItemDatabase.roll_drop_tier) is capped at
## the player's highest unlocked tier for that kind of gear, so a tier 2 enemy
## drops tier 1 gear for a player who can't get tier 2 yet. Pure, unit tested
## (tests/test_loot_rules.gd). This is the one place the unlock rule lives.
##
## The rule (Q6, design/quests.md "How a final quest gates tier loot"): tier 1
## is always open; a quest with `unlocks_loot_tier` N (data/quests.cfg) opens
## tiers up to N for every kind of gear once the character completes it
## (`quest_tier`). Characters saved before this rule keep the tiers they had by
## the old placeholder (`kept_tiers`, computed once at load and saved in their
## quests, QuestRules.kept_loot_tiers). loot.cfg [unlock] crafting_path=true
## also keeps the old placeholder as a second way in: tier N is unlocked for a
## kind of gear once the player's crafting skill for it reaches tier N's start
## level (tradeskills.cfg [crafting] tier_start_level): the weapon skill for
## weapon items, the armor skill for armor, the higher of the two for Wing
## Enhancements (`unlocked_tiers`). A player's tiers are the highest of the
## three, per kind (`player_tiers`).

const KIND_WEAPON := "weapon"
const KIND_ARMOR := "armor"
const KIND_WINGS := "wings"


## The kind of gear an item counts as for unlocks: weapon, wings or armor.
static func kind_of(def: ItemDatabase.ItemDef) -> String:
	if def.slot == "weapon":
		return KIND_WEAPON
	if def.slot == "wings":
		return KIND_WINGS
	return KIND_ARMOR


## The highest tier a crafting level reaches: the last tier whose start level
## (start_levels[N - 1]) it reaches; always at least 1.
static func tier_for_level(level: int, start_levels: PackedInt32Array) -> int:
	var tier := 1
	for i in range(1, start_levels.size()):
		if level >= start_levels[i]:
			tier = i + 1
	return tier


## Kind -> highest unlocked tier for one player, from their crafting levels
## (skill id -> level; a missing skill counts as level 1).
static func unlocked_tiers(levels: Dictionary, weapon_skill: String, armor_skill: String,
		start_levels: PackedInt32Array) -> Dictionary:
	var weapon := tier_for_level(int(levels.get(weapon_skill, 1)), start_levels)
	var armor := tier_for_level(int(levels.get(armor_skill, 1)), start_levels)
	return {KIND_WEAPON: weapon, KIND_ARMOR: armor, KIND_WINGS: maxi(weapon, armor)}


## A drop's tier for an item of `def` after the cap: at most the player's
## unlocked tier for its kind. An empty `unlocked` (no rule for this player,
## e.g. tools and old tests) leaves the tier as it is.
static func cap_tier(tier: int, def: ItemDatabase.ItemDef, unlocked: Dictionary) -> int:
	if unlocked.is_empty() or def == null:
		return tier
	return clampi(tier, 1, maxi(1, int(unlocked.get(kind_of(def), tier))))


## The highest `unlocks_loot_tier` among the quests in `completed` (ids
## `defs` doesn't know count for nothing); 1 with none.
static func quest_tier(completed: PackedStringArray, defs: QuestDefs) -> int:
	var tier := 1
	if defs == null:
		return tier
	for id in completed:
		var quest := defs.get_quest(id)
		if quest != null:
			tier = maxi(tier, quest.unlocks_loot_tier)
	return tier


## Kind -> unlocked tier for one player: per kind the highest of the quest
## tier (every kind), the tiers kept from the old rule (`kept`, kind -> tier)
## and the crafting path's (`crafting`, unlocked_tiers; {} = that path off).
## Wing Enhancements alone stop at `wings_cap` (loot.cfg [unlock]; 0 = no cap)
## unless a quest opened more for them (`from_wing_quests`, wing_quest_tier):
## Kindled wings are earned in the story before any can drop.
static func player_tiers(from_quests: int, kept: Dictionary, crafting: Dictionary,
		wings_cap := 0, from_wing_quests := 1) -> Dictionary:
	var result := {}
	for kind in [KIND_WEAPON, KIND_ARMOR, KIND_WINGS]:
		result[kind] = maxi(maxi(1, from_quests), maxi(int(kept.get(kind, 1)),
				int(crafting.get(kind, 1))))
	if wings_cap > 0:
		result[KIND_WINGS] = mini(result[KIND_WINGS], wings_cap)
	result[KIND_WINGS] = maxi(result[KIND_WINGS], from_wing_quests)
	return result


## The highest `unlocks_wing_tier` among the quests in `completed`; 1 with none.
static func wing_quest_tier(completed: PackedStringArray, defs: QuestDefs) -> int:
	var tier := 1
	if defs == null:
		return tier
	for id in completed:
		var quest := defs.get_quest(id)
		if quest != null:
			tier = maxi(tier, quest.unlocks_wing_tier)
	return tier


## The wing level (PlayerState.wing_level) of a player wearing the Wing
## Enhancement `worn` (null = none): its tier, never under `at_least`
## (testing.cfg [wings] min_level).
static func wing_level(worn: ItemDatabase.ItemDef, at_least := 0) -> int:
	return maxi(at_least, worn.tier if worn else 0)


## The grandfathering decision for a character loaded from a save made before
## the quest rule (no kept tiers stored yet): the tiers the crafting
## placeholder gave it, from its saved tradeskills (Tradeskills.to_dict:
## skill id -> [level, xp]), only the kinds above tier 1 (a new character, or
## one whose crafting never reached tier 2, keeps nothing).
static func kept_tiers(saved_tradeskills: Dictionary, weapon_skill: String, armor_skill: String,
		start_levels: PackedInt32Array) -> Dictionary:
	var levels := {}
	for skill in [weapon_skill, armor_skill]:
		var entry: Variant = saved_tradeskills.get(skill)
		if entry is Array and not entry.is_empty():
			levels[skill] = int(entry[0])
	var tiers := unlocked_tiers(levels, weapon_skill, armor_skill, start_levels)
	var kept := {}
	for kind: String in tiers:
		if int(tiers[kind]) > 1:
			kept[kind] = int(tiers[kind])
	return kept


## The feed line as a quest completes: "Tier 2 gear can now drop for you." when
## it raises the character's quest tier (`before` -> `after`), else "".
static func unlock_line(before: int, after: int) -> String:
	return "Tier %d gear can now drop for you." % after if after > before else ""


## The quest log's hint: "Tier 2 loot: complete <name>", the quest with the
## lowest `unlocks_loot_tier` above the character's quest tier (ties: the
## first in data order); "" when none does. Tiers kept from the old rule
## (`kept`) count when every kind has them.
static func next_unlock_text(completed: PackedStringArray, defs: QuestDefs,
		kept: Dictionary = {}) -> String:
	if defs == null:
		return ""
	var tiers := player_tiers(quest_tier(completed, defs), kept, {})
	var current: int = tiers.values().min()
	var best: QuestDefs.Quest = null
	for id in defs.order:
		var quest := defs.get_quest(id)
		if quest != null and quest.unlocks_loot_tier > current and (best == null
				or quest.unlocks_loot_tier < best.unlocks_loot_tier):
			best = quest
	if best == null:
		return ""
	return "Tier %d loot: complete %s" % [best.unlocks_loot_tier, best.name]
