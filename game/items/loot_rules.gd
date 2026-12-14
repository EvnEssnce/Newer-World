class_name LootRules
## Which item tiers a player can get from drops (PROGRESS.md §3 T3, Evan
## 2026-12-14): a kill's drop tier (ItemDatabase.roll_drop_tier) is capped at
## the player's highest unlocked tier for that kind of gear, so a tier 2 enemy
## drops tier 1 gear for a player who can't get tier 2 yet. Pure, unit tested
## (tests/test_loot_rules.gd). This is the one place the unlock rule lives, so a
## quest gate (a zone's final quest) can replace it later.
##
## Today's rule (a placeholder, loot.cfg [unlock]): tier N is unlocked for a
## kind of gear once the player's crafting skill for it reaches tier N's start
## level (tradeskills.cfg [crafting] tier_start_level): the weapon skill for
## weapon items, the armor skill for armor, the higher of the two for Wing
## Enhancements.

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
