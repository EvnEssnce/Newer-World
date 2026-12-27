class_name TemperRules
extends RefCounted
## Tempering: a gear item in the bag gains gear score at a station (data/
## augments.cfg [temper]), and its stats grow with it; rarity, bonus stats and
## perk stay as rolled. Pure logic, unit tested (tests/test_augments.gd). The
## server runs `check` before the lock and `apply` when it ends
## (CraftingSystem); the panel shows the same `plan`.
##
## The limit is what the player's level could craft: the top of
## TradeskillDefs.gear_score_range at the item's tier, in the skill of the
## recipe that makes it. So a crafter can temper what a friend trades over.

## Rounding slack, so 8 × 0.25 costs 2 and not 3.
const EPSILON := 0.000001


## What the next tempering of one item means for a crafter.
class Plan:
	extends RefCounted
	var skill := ""
	var level_needed := 1
	## Gear score after it (the item's own when it's at the limit).
	var gear_score := 0
	## Item id -> count.
	var inputs: Dictionary[String, int] = {}
	var xp := 0
	var ticks := 1


## The plan for `item` at the levels `level_of.call(skill id) -> int`, or null
## if it can't be tempered at all (a resource, unknown, or no materials known).
static func plan(item: Item, db: ItemDatabase, defs: RecipeDefs, skills: TradeskillDefs,
		level_of: Callable) -> Plan:
	var inputs := SalvageRules.source_inputs(item, db, defs)
	if inputs.is_empty() or db.augments.temper_step < 1:
		return null
	var tuning := db.augments
	var result := Plan.new()
	var recipe := SalvageRules.source_recipe(item.item_id, defs)
	result.skill = recipe.tradeskill if recipe else tuning.temper_fallback_skill
	result.xp = roundi((recipe.xp if recipe else tuning.temper_fallback_xp) * tuning.temper_xp_fraction)
	result.ticks = maxi(1, roundi((recipe.craft_ticks if recipe else tuning.temper_fallback_ticks)
			* tuning.temper_time_fraction))
	var tier := item.tier(db)
	result.level_needed = skills.gear_tier_start(tier)
	var limit := skills.gear_score_range(int(level_of.call(result.skill)), tier).y
	result.gear_score = maxi(item.gear_score, mini(item.gear_score + tuning.temper_step, limit))
	var fraction := tuning.temper_cost_fraction \
			* float(tuning.temper_rarity_multipliers.get(item.rarity, 1.0))
	for item_id: String in inputs:
		result.inputs[item_id] = maxi(1, ceili(int(inputs[item_id]) * fraction - EPSILON))
	return result


## "" if bag item `uid` can be tempered now, else why not (shown to the player).
static func check(uid: int, bag: Inventory, db: ItemDatabase, defs: RecipeDefs,
		skills: TradeskillDefs, level_of: Callable) -> String:
	var item := bag.get_item(uid)
	if item == null:
		return "That item isn't in your bag."
	var next := plan(item, db, defs, skills, level_of)
	if next == null:
		return "%s can't be tempered." % item.display_name(db)
	if int(level_of.call(next.skill)) < next.level_needed:
		return "Requires %s %d." % [skills.display_name(next.skill), next.level_needed]
	if next.gear_score <= item.gear_score:
		return "As high as your %s level can take it." % skills.display_name(next.skill)
	for item_id in next.inputs:
		var have := bag.count_of(item_id)
		if have < next.inputs[item_id]:
			var def: ItemDatabase.ItemDef = db.items.get(item_id)
			return "Not enough %s (%d/%d)." % [def.name if def else item_id, have, next.inputs[item_id]]
	return ""


## Tempers bag item `uid`: takes the materials and raises it. "" when done;
## otherwise why not, and the bag is unchanged.
static func apply(uid: int, bag: Inventory, db: ItemDatabase, defs: RecipeDefs,
		skills: TradeskillDefs, level_of: Callable) -> String:
	var error := check(uid, bag, db, defs, skills, level_of)
	if not error.is_empty():
		return error
	var item := bag.get_item(uid)
	var next := plan(item, db, defs, skills, level_of)
	for item_id in next.inputs:
		bag.remove_count(item_id, next.inputs[item_id])
	raise(item, next.gear_score, db)
	return ""


## Sets an item's gear score, its stats scaled as if it had rolled there: the
## main stat along the gear score curve, bonus stats in proportion
## (LootRoller.roll_item's own rules).
static func raise(item: Item, gear_score: int, db: ItemDatabase) -> void:
	if item.gear_score <= 0:
		return
	item.primary_value *= db.gear.factor(gear_score) / db.gear.factor(item.gear_score)
	for affix_id in item.affixes:
		item.affixes[affix_id] *= float(gear_score) / item.gear_score
	item.gear_score = gear_score
