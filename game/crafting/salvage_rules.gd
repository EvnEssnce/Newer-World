class_name SalvageRules
extends RefCounted
## Salvage: a gear item in the bag turned back into part of the materials its
## recipe uses (data/recipes.cfg [salvage], RecipeDefs.salvage_*). Pure logic,
## unit tested (tests/test_salvage.gd). The server runs `apply`
## (LootSystem._request_salvage); the I panel shows `yield_of` before its
## confirm, for display only.
##
## The yield: the first recipe whose output is the item (else the
## fallback_tier_<tier> inputs: Wing Enhancements have no recipe), each input
## floor(count × return_fraction × the rarity's multiplier), the largest input
## at least min_main. Gear with a perk also gives that perk's seals
## (AugmentDefs.seals_from). Resources only; never gear. All or nothing, like
## CraftingRules: the change is made on a copy of the bag first (the item out,
## then the stacks in, so its slot counts as room).

## Rounding slack, so 10 × 0.3 is 3 and not 2.
const EPSILON := 0.000001


## The recipe-like inputs `item` salvages from (item id -> count, in recipe
## order), or {} if it has none (a resource, unknown, or gear with no recipe
## and no fallback for its tier).
static func source_inputs(item: Item, db: ItemDatabase, defs: RecipeDefs) -> Dictionary:
	var def: ItemDatabase.ItemDef = db.items.get(item.item_id) if item else null
	if def == null or def.is_resource():
		return {}
	var recipe := source_recipe(item.item_id, defs)
	return recipe.inputs if recipe else defs.salvage_fallbacks.get(def.tier, {})


## The first gear recipe that makes `item_id`, or null (Wing Enhancements).
static func source_recipe(item_id: String, defs: RecipeDefs) -> RecipeDefs.Recipe:
	for recipe: RecipeDefs.Recipe in defs.recipes.values():
		if recipe.output_kind == RecipeDefs.OUTPUT_GEAR and recipe.output == item_id:
			return recipe
	return null


## What salvaging `item` gives: resource id -> count (> 0 only, in recipe
## order); {} = it can't be salvaged.
static func yield_of(item: Item, db: ItemDatabase, defs: RecipeDefs) -> Dictionary:
	var inputs := source_inputs(item, db, defs)
	var result := {}
	if inputs.is_empty():
		return result
	var fraction := defs.salvage_fraction * float(defs.salvage_rarity_multipliers.get(item.rarity, 1.0))
	var main := ""
	for item_id: String in inputs:
		if main.is_empty() or int(inputs[item_id]) > int(inputs[main]):
			main = item_id
	for item_id: String in inputs:
		var count := floori(int(inputs[item_id]) * fraction + EPSILON)
		if item_id == main:
			count = maxi(count, defs.salvage_min_main)
		if count > 0:
			result[item_id] = count
	var seals := db.augments.seals_from(item, db)
	if not seals.is_empty():
		result[seals[0]] = seals[1]
	return result


## "" if the bag item `uid` can be salvaged now, else why not (shown to the player).
static func check(uid: int, bag: Inventory, db: ItemDatabase, defs: RecipeDefs) -> String:
	var error := _error(bag.get_item(uid), db, defs)
	if not error.is_empty():
		return error
	if not _salvage(uid, bag.copy(), db, defs):
		return "Your inventory is full."
	return ""


## Salvages bag item `uid`: takes it out and adds its yield as stacks. "" when
## done (each stack given appended to `gained`); otherwise why not, and the bag
## is unchanged.
static func apply(uid: int, bag: Inventory, db: ItemDatabase, defs: RecipeDefs,
		gained: Array[Item] = []) -> String:
	var error := check(uid, bag, db, defs)
	if not error.is_empty():
		return error
	var result := yield_of(bag.get_item(uid), db, defs)
	# The same steps just worked on a copy, so they can't fail here.
	_salvage(uid, bag, db, defs)
	for item_id: String in result:
		gained.append(Item.resource(item_id, result[item_id]))
	return ""


## "+1 Rustvein Ingot, +1 Pine Plank" for a yield (yield_of).
static func yield_text(result: Dictionary, db: ItemDatabase) -> String:
	var parts := PackedStringArray()
	for item_id: String in result:
		var def: ItemDatabase.ItemDef = db.items.get(item_id)
		parts.append("+%d %s" % [result[item_id], def.name if def else item_id])
	return ", ".join(parts)


static func _error(item: Item, db: ItemDatabase, defs: RecipeDefs) -> String:
	if item == null:
		return "That item isn't in your bag."
	var def: ItemDatabase.ItemDef = db.items.get(item.item_id)
	if def == null:
		return "Unknown item."
	if def.quest:
		return "Quest items can't be salvaged."
	if def.is_resource():
		return "Only gear can be salvaged."
	if yield_of(item, db, defs).is_empty():
		return "%s can't be salvaged." % item.display_name(db)
	return ""


## Takes the item out and adds its yield; false (with `bag` partly changed:
## only ever called on a copy first) if something didn't fit.
static func _salvage(uid: int, bag: Inventory, db: ItemDatabase, defs: RecipeDefs) -> bool:
	var item := bag.remove(uid)
	if item == null:
		return false
	var result := yield_of(item, db, defs)
	for item_id: String in result:
		var def: ItemDatabase.ItemDef = db.items.get(item_id)
		if def == null or bag.add_stack(item_id, result[item_id], def.max_stack) > 0:
			return false
	return true
