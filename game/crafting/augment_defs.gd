class_name AugmentDefs
extends RefCounted
## data/augments.cfg: seals (one resource per built gear perk, from salvaging
## gear that has it) and cinders (one per bonus stat, found while gathering),
## which a gear craft can use up to be sure of that perk or stat, and the
## tempering numbers (TemperRules). Pure data and rules, unit tested
## (tests/test_augments.gd).
##
## ItemDatabase.from_tuning holds one (`augments`) and gets its items from
## add_items. A craft with a seal or a cinder is an ordinary craft of another
## recipe: `augmented` copies the recipe with the extra inputs and what it is
## sure to roll, so CraftingRules' checks, room and costs need nothing new.

const SEAL_PREFIX := "seal_"
const CINDER_PREFIX := "cinder_"

var seal_name := "%s Seal"
## Rarity id -> seals a salvaged item with a perk gives.
var seal_salvage: Dictionary = {}
var seals_per_craft := 0
var seal_stack := 50
var seal_color := Color.WHITE
var cinder_name := "%s Cinder"
var cinders_per_craft := 0
var cinder_stack := 50
var cinder_color := Color.WHITE
## Chance (0-1) a gather finds a cinder, and gathering skill id -> affix ids.
var find_chance := 0.0
var find_skills: Dictionary = {}
## Lowest rarity of a craft with a seal or a cinder.
var min_rarity := ""
var temper_step := 0
var temper_cost_fraction := 0.0
var temper_rarity_multipliers: Dictionary = {}
var temper_xp_fraction := 0.0
var temper_time_fraction := 0.0
var temper_fallback_skill := ""
var temper_fallback_xp := 0
var temper_fallback_ticks := 1


static func from_tuning() -> AugmentDefs:
	var defs := AugmentDefs.new()
	if not Tuning.has_file("augments"):
		return defs
	defs.seal_name = Tuning.get_value("augments", "seals", "name")
	defs.seal_salvage = Tuning.get_value("augments", "seals", "salvage")
	defs.seals_per_craft = Tuning.get_value("augments", "seals", "per_craft")
	defs.seal_stack = Tuning.get_value("augments", "seals", "max_stack")
	defs.seal_color = Tuning.get_value("augments", "seals", "icon_color")
	defs.cinder_name = Tuning.get_value("augments", "cinders", "name")
	defs.cinders_per_craft = Tuning.get_value("augments", "cinders", "per_craft")
	defs.cinder_stack = Tuning.get_value("augments", "cinders", "max_stack")
	defs.cinder_color = Tuning.get_value("augments", "cinders", "icon_color")
	defs.find_chance = Tuning.get_value("augments", "finds", "chance")
	defs.find_skills = Tuning.get_value("augments", "finds", "skills")
	defs.min_rarity = Tuning.get_value("augments", "craft", "min_rarity")
	defs.temper_step = Tuning.get_value("augments", "temper", "step")
	defs.temper_cost_fraction = Tuning.get_value("augments", "temper", "cost_fraction")
	defs.temper_rarity_multipliers = Tuning.get_value("augments", "temper", "rarity_multipliers")
	defs.temper_xp_fraction = Tuning.get_value("augments", "temper", "xp_fraction")
	defs.temper_time_fraction = Tuning.get_value("augments", "temper", "time_fraction")
	defs.temper_fallback_skill = Tuning.get_value("augments", "temper", "fallback_skill")
	defs.temper_fallback_xp = Tuning.get_value("augments", "temper", "fallback_xp")
	defs.temper_fallback_ticks = maxi(1, roundi(float(Tuning.get_value("augments", "temper",
			"fallback_time")) * Engine.physics_ticks_per_second))
	return defs


static func seal_id(perk_id: String) -> String:
	return SEAL_PREFIX + perk_id


static func cinder_id(affix_id: String) -> String:
	return CINDER_PREFIX + affix_id


## Every affix id some skill finds the cinder of, once each.
func cinder_affixes() -> PackedStringArray:
	var ids := PackedStringArray()
	for skill: String in find_skills:
		for affix_id: String in find_skills[skill]:
			if not affix_id in ids:
				ids.append(affix_id)
	return ids


## Adds the seal and cinder items to `db` (after its affixes and perks).
func add_items(db: ItemDatabase) -> void:
	for perk: PerkDefs.PerkDef in db.perks.perks.values():
		if perk.built:
			_add_item(db, seal_id(perk.id), seal_name % perk.name, "seal", seal_stack, seal_color)
	for affix_id in cinder_affixes():
		if db.affixes.has(affix_id):
			_add_item(db, cinder_id(affix_id), cinder_name % db.affixes[affix_id].name, "cinder",
					cinder_stack, cinder_color)


static func _add_item(db: ItemDatabase, id: String, item_name: String, icon: String,
		max_stack: int, color: Color) -> void:
	var def := ItemDatabase.ItemDef.new()
	def.id = id
	def.name = item_name
	def.slot = ItemDatabase.RESOURCE_SLOT
	def.icon = icon
	def.icon_color = color
	def.max_stack = max_stack
	db.items[id] = def


## What a seal or a cinder does, for its tooltip; "" for any other item.
func item_text(item_id: String, db: ItemDatabase) -> String:
	if item_id.begins_with(SEAL_PREFIX):
		var perk := db.perks.get_perk(item_id.trim_prefix(SEAL_PREFIX))
		if perk:
			return "Use %d in a craft at the Forge: the %s is sure to have this perk.\n%s" % [
					seals_per_craft, _slots_text(perk.slots), perk.text()]
	elif item_id.begins_with(CINDER_PREFIX):
		var affix: ItemDatabase.AffixDef = db.affixes.get(item_id.trim_prefix(CINDER_PREFIX))
		if affix:
			return "Use %d in a craft at the Forge: the %s is sure to have the %s bonus\n(%s)." % [
					cinders_per_craft, _slots_text(affix.slots), affix.name, Item.stat_name(affix.stat)]
	return ""


## "weapon", "head, chest or legs item".
static func _slots_text(slots: PackedStringArray) -> String:
	var names := PackedStringArray()
	for slot in slots:
		names.append("Wing Enhancement" if slot == "wings" else slot)
	if names.size() == 1:
		return names[0] if names[0] == "weapon" else names[0] + " item"
	return "%s or %s item" % [", ".join(names.slice(0, -1)), names[-1]]


## Built perks a craft of `recipe` can be sealed with, in file order.
func perks_for(recipe: RecipeDefs.Recipe, db: ItemDatabase) -> Array[PerkDefs.PerkDef]:
	var result: Array[PerkDefs.PerkDef] = []
	var def: ItemDatabase.ItemDef = db.items.get(recipe.output)
	if def == null or recipe.output_kind != RecipeDefs.OUTPUT_GEAR:
		return result
	for perk: PerkDefs.PerkDef in db.perks.perks.values():
		if perk.built and def.slot in perk.slots:
			result.append(perk)
	return result


## Bonus stats a craft of `recipe` can be given by a cinder.
func affixes_for(recipe: RecipeDefs.Recipe, db: ItemDatabase) -> Array[ItemDatabase.AffixDef]:
	var result: Array[ItemDatabase.AffixDef] = []
	var def: ItemDatabase.ItemDef = db.items.get(recipe.output)
	if def == null or recipe.output_kind != RecipeDefs.OUTPUT_GEAR:
		return result
	for affix_id in cinder_affixes():
		var affix: ItemDatabase.AffixDef = db.affixes.get(affix_id)
		if affix and def.slot in affix.slots:
			result.append(affix)
	return result


## `recipe` made with seals of `perk_id` and a cinder of `affix_id` ("" = none;
## with neither, `recipe` itself): a copy that costs them too and is sure to
## roll them. Null if one of them doesn't exist or doesn't fit the item.
func augmented(recipe: RecipeDefs.Recipe, perk_id: String, affix_id: String,
		db: ItemDatabase) -> RecipeDefs.Recipe:
	if recipe == null or (perk_id.is_empty() and affix_id.is_empty()):
		return recipe
	if not perk_id.is_empty() and not perks_for(recipe, db).any(
			func(p: PerkDefs.PerkDef) -> bool: return p.id == perk_id):
		return null
	if not affix_id.is_empty() and not affixes_for(recipe, db).any(
			func(a: ItemDatabase.AffixDef) -> bool: return a.id == affix_id):
		return null
	var result := recipe.copy()
	result.with_perk = perk_id
	result.with_affix = affix_id
	result.min_rarity = min_rarity
	if not perk_id.is_empty():
		result.inputs[seal_id(perk_id)] = seals_per_craft
	if not affix_id.is_empty():
		result.inputs[cinder_id(affix_id)] = cinders_per_craft
	return result


## Seals salvaging `item` gives: [item id, count], or [] for none.
func seals_from(item: Item, db: ItemDatabase) -> Array:
	var id := seal_id(item.perk)
	var count := int(seal_salvage.get(item.rarity, 0))
	return [id, count] if not item.perk.is_empty() and count > 0 and db.items.has(id) else []


## The cinder a finished gather with `skill` turns up (its item id), or "".
func roll_find(skill: String, rng: RandomNumberGenerator) -> String:
	var affixes: Array = find_skills.get(skill, [])
	if affixes.is_empty() or rng.randf() >= find_chance:
		return ""
	return cinder_id(affixes[rng.randi_range(0, affixes.size() - 1)])


## Problems with the data against the items and tradeskills, or none.
func validate(db: ItemDatabase, skills: TradeskillDefs) -> PackedStringArray:
	var problems := PackedStringArray()
	if seals_per_craft < 1 or cinders_per_craft < 1:
		problems.append("per_craft must be at least 1")
	if seal_stack < 1 or cinder_stack < 1:
		problems.append("max_stack must be at least 1")
	if find_chance < 0.0 or find_chance > 1.0:
		problems.append("[finds] chance must be 0..1")
	for rarity: String in seal_salvage.keys() + temper_rarity_multipliers.keys():
		if not db.rarities.has(rarity):
			problems.append("unknown rarity '%s'" % rarity)
	if not db.rarities.has(min_rarity) or db.rarities[min_rarity].affix_count < 1:
		problems.append("[craft] min_rarity '%s' must be a rarity with a bonus stat" % min_rarity)
	for skill: String in find_skills:
		if not skills.has_skill(skill) or not skills.is_gathering(skill):
			problems.append("[finds] '%s' isn't a gathering skill" % skill)
	for affix_id in cinder_affixes():
		if not db.affixes.has(affix_id):
			problems.append("[finds] unknown bonus stat '%s'" % affix_id)
		elif not db.rarity_allows(min_rarity, db.affixes[affix_id]):
			problems.append("[finds] '%s' can't be on %s gear" % [affix_id, min_rarity])
	if temper_step < 1 or temper_cost_fraction <= 0.0 or temper_xp_fraction < 0.0 \
			or temper_time_fraction <= 0.0:
		problems.append("[temper] step, cost_fraction and time_fraction must be above 0, xp_fraction at least 0")
	if not skills.has_skill(temper_fallback_skill) or skills.is_gathering(temper_fallback_skill):
		problems.append("[temper] fallback_skill '%s' isn't a crafting skill" % temper_fallback_skill)
	return problems
