class_name ItemDatabase
extends RefCounted
## Every rarity, item, affix and loot table definition, from data/loot.cfg,
## data/items.cfg and data/affixes.cfg. The game uses current(); tests build
## their own and fill the dictionaries by hand.

## Item slots ("wings" = a Wing Enhancement). Equipment maps them to equip slots.
const SLOTS: PackedStringArray = ["weapon", "head", "chest", "legs", "wings"]
## Stackable crafting materials (gathered): never equipped, no stats.
const RESOURCE_SLOT := "resource"
## Every item slot: the gear SLOTS, then resources.
const ITEM_SLOTS: PackedStringArray = ["weapon", "head", "chest", "legs", "wings", "resource"]
const PRIMARY_STATS: PackedStringArray = ["weapon_power", "wing_power", "armor"]
## Inventory icon ids (items.cfg `icon`; ItemIcon draws each): melee weapons
## (crossed swords), ranged weapons (a bow), the armor slots, Wing
## Enhancements, then materials.
const ICONS: PackedStringArray = ["melee", "ranged", "head", "chest", "legs", "wings",
		"ore", "ingot", "log", "plank", "fiber", "cloth", "hide", "leather", "thorn", "brand", "clasp", "letter", "key",
		"badge", "fish", "meal", "seal", "cinder"]
const TABLE_PREFIX := "table_"


class RarityDef:
	var id := ""
	var name := ""
	## Affixes an item of this rarity rolls.
	var affix_count := 0
	var color := Color.WHITE


class ItemDef:
	var id := ""
	var name := ""
	## One of SLOTS.
	var slot := ""
	## Weapons only: the weapon type (data/weapon_<type>.cfg), which is class-locked.
	var weapon_type := ""
	## Wing Enhancements only: the one class that equips it.
	var class_id := ""
	## One of PRIMARY_STATS.
	var primary_stat := ""
	## Its value at the base gear score (GearScore.factor scales it).
	var primary_base := 0.0
	## How many fit in one bag slot: 1 for gear, more for resources.
	var max_stack := 1
	## items.cfg `icon` (one of ICONS), "" = from the slot (icon_id()).
	var icon := ""
	## items.cfg `icon_color` (resources, optional): the icon's colour; alpha 0
	## = the neutral resource colour (ItemIcon.RESOURCE_COLOR).
	var icon_color := Color(0, 0, 0, 0)
	## Weapons only: the weapon file's [weapon] ranged (it throws or shoots),
	## which picks the bow icon.
	var ranged := false
	## items.cfg `tier` (1 = Ashvale's; design/progression.md).
	var tier := 1
	## items.cfg `affix_weights`: affix id -> relative weight when rolling
	## affixes (missing = 1.0): an item family's stat lean.
	var affix_weights: Dictionary = {}
	## items.cfg `quest` (resources only): a quest item. It stacks like a
	## resource, but can't be traded, salvaged or used in recipes, can't be
	## discarded while a quest not yet completed names it, always fits in the
	## bag (past its capacity if need be), and leaves when its quest is
	## abandoned (QuestSystem).
	var quest := false
	## items.cfg `carry_status` (resources, optional): a status
	## (data/status_effects.cfg) the server keeps on whoever has it in the bag
	## (CarriedStatus: the Frozen Heartcore's Heavy Cold); "" = none.
	var carry_status := ""
	## items.cfg `eat_status` (resources, optional): eating it (Meals) gives this
	## status, one with meal=true; "" = not food.
	var eat_status := ""
	## items.cfg `lost_on_death` / `lost_on_recall` (resources only): the
	## server takes every stack of it from the bag as its holder is defeated /
	## arrives by Recall (LostItems: the Harvest Flame goes out), with the feed
	## line `lost_text` ("" = "<name> was lost.").
	var lost_on_death := false
	var lost_on_recall := false
	var lost_text := ""

	## What a family swaps it for across tiers (ItemDatabase.tier_item): the
	## weapon type, the Wing Enhancement's class, else the slot (armor).
	func line() -> String:
		if not weapon_type.is_empty():
			return "weapon:" + weapon_type
		if not class_id.is_empty():
			return "wings:" + class_id
		return slot

	func is_resource() -> bool:
		return slot == ItemDatabase.RESOURCE_SLOT

	## The inventory icon (one of ICONS): `icon` when set, else "ranged" or
	## "melee" for a weapon, the slot for armor and Wing Enhancements, ""
	## for a resource without one (validate() reports it).
	func icon_id() -> String:
		if not icon.is_empty():
			return icon
		if slot == "weapon":
			return "ranged" if ranged else "melee"
		return "" if is_resource() else slot


class AffixDef:
	var id := ""
	var name := ""
	## The combat number it changes, e.g. "crit_chance".
	var stat := ""
	var min_per_100_gs := 0.0
	var max_per_100_gs := 0.0
	var slots: PackedStringArray = []
	## Lowest rarity id that can roll it ("" = every rarity).
	var min_rarity := ""


class LootTable:
	var id := ""
	## Chance (0-1) that a kill drops anything, per eligible player.
	var drop_chance := 0.0
	var rolls := 0
	var gear_score_min := 0
	var gear_score_max := 0
	## Relative band (gear_score_below / gear_score_above in the file): each item's
	## gear score is the killed enemy's gear score - below .. + above. Then
	## gear_score_min/max aren't used.
	var relative := false
	var gear_score_below := 0
	var gear_score_above := 0

	## An item's gear score from this table, killing an enemy of enemy_gear_score
	## (relative tables), kept within [floor, ceiling] (loot.cfg [drops]).
	func roll_gear_score(enemy_gear_score: int, floor: int, ceiling: int,
			rng: RandomNumberGenerator) -> int:
		var gs := rng.randi_range(gear_score_min, gear_score_max)
		if relative:
			gs = enemy_gear_score + rng.randi_range(-gear_score_below, gear_score_above)
		return clampi(gs, floor, maxi(floor, ceiling))
	## Item id -> relative weight.
	var item_weights: Dictionary = {}
	## Rarity id -> relative weight.
	var rarity_weights: Dictionary = {}


## Rarity ids, worst first.
var rarity_order: PackedStringArray = []
var rarities: Dictionary[String, RarityDef] = {}
var items: Dictionary[String, ItemDef] = {}
var affixes: Dictionary[String, AffixDef] = {}
var tables: Dictionary[String, LootTable] = {}
## Dropped items' gear score is kept within these (loot.cfg [drops]).
var drop_gear_score_floor := 100
var drop_gear_score_ceiling := 700
## Item weight multipliers for the killer's class (LootRoller.class_item_weights).
var own_class_weight := 1.0
var other_class_weight := 1.0
## The gear score curve items' main stats follow.
var gear := GearScore.new()
## Gear perks (data/perks.cfg): what LootRoller.roll_item rolls on Rare+ gear.
## Empty in hand-built databases (tests), so nothing rolls a perk there.
var perks := PerkDefs.new()
## Seals, cinders and tempering (data/augments.cfg). Empty in hand-built
## databases (tests), so nothing there gives a seal or can be tempered.
var augments := AugmentDefs.new()
## Item tiers by the killed enemy's gear score (loot.cfg [tiers]): entry N =
## the lowest enemy GS whose drops are tier N + 1. One entry = only tier 1.
var tier_min_enemy_gear_score: PackedInt32Array = [0]
## Chance (0-1) a drop from a tier 2+ enemy is one tier lower.
var lower_tier_share := 0.0
## Each item tier's gear score band (loot.cfg [tiers] gear_score_min/max;
## entry N = tier N + 1). Empty = no band: drops keep the [drops] floor and
## ceiling only.
var tier_gear_score_min: PackedInt32Array = []
var tier_gear_score_max: PackedInt32Array = []

static var _current: ItemDatabase
static var _current_version := -1


## The game's definitions, loaded once (again when Tuning.version moves: the
## server's tuning). Edits need a server restart.
static func current() -> ItemDatabase:
	if _current == null or _current_version != Tuning.version:
		_current_version = Tuning.version
		_current = from_tuning()
		for problem in _current.validate():
			push_error("Item data: " + problem)
	return _current


## Item id -> its carry_status, for every item that has one (CarriedStatus).
## Built once per database (a new one comes with new tuning).
func carry_statuses() -> Dictionary:
	if _carry == null:
		_carry = {}
		for item: ItemDef in items.values():
			if not item.carry_status.is_empty():
				_carry[item.id] = item.carry_status
	return _carry


var _carry: Variant = null


static func from_tuning() -> ItemDatabase:
	var db := ItemDatabase.new()
	db.gear = GearScore.current()
	db.perks = PerkDefs.current()
	db.rarity_order = PackedStringArray(Tuning.get_value("loot", "rarities", "order"))
	for id in db.rarity_order:
		var r := RarityDef.new()
		r.id = id
		r.name = Tuning.get_value("loot", id, "name")
		r.affix_count = Tuning.get_value("loot", id, "affixes")
		r.color = Tuning.get_value("loot", id, "color")
		db.rarities[id] = r

	db.drop_gear_score_floor = Tuning.get_optional("loot", "drops", "min_gear_score", 100)
	db.drop_gear_score_ceiling = Tuning.get_optional("loot", "drops", "max_gear_score", 700)
	db.own_class_weight = Tuning.get_optional("loot", "drops", "own_class_weight", 1.0)
	db.other_class_weight = Tuning.get_optional("loot", "drops", "other_class_weight", 1.0)
	db.tier_min_enemy_gear_score = PackedInt32Array(
			Tuning.get_optional("loot", "tiers", "min_enemy_gear_score", [0]))
	db.lower_tier_share = Tuning.get_optional("loot", "tiers", "lower_tier_share", 0.0)
	db.tier_gear_score_min = PackedInt32Array(
			Tuning.get_optional("loot", "tiers", "gear_score_min", []))
	db.tier_gear_score_max = PackedInt32Array(
			Tuning.get_optional("loot", "tiers", "gear_score_max", []))
	for section in Tuning.get_sections("loot"):
		if not section.begins_with(TABLE_PREFIX):
			continue
		var t := LootTable.new()
		t.id = section.trim_prefix(TABLE_PREFIX)
		t.drop_chance = Tuning.get_value("loot", section, "drop_chance")
		t.rolls = Tuning.get_value("loot", section, "rolls")
		t.relative = Tuning.has_value("loot", section, "gear_score_below")
		if t.relative:
			t.gear_score_below = Tuning.get_value("loot", section, "gear_score_below")
			t.gear_score_above = Tuning.get_value("loot", section, "gear_score_above")
		else:
			t.gear_score_min = Tuning.get_value("loot", section, "gear_score_min")
			t.gear_score_max = Tuning.get_value("loot", section, "gear_score_max")
		t.item_weights = Tuning.get_value("loot", section, "items")
		t.rarity_weights = Tuning.get_value("loot", section, "rarity_weights")
		db.tables[t.id] = t

	for id in Tuning.get_sections("items"):
		var item := ItemDef.new()
		item.id = id
		item.name = Tuning.get_value("items", id, "name")
		item.slot = Tuning.get_value("items", id, "slot")
		if Tuning.has_value("items", id, "weapon"):
			item.weapon_type = Tuning.get_value("items", id, "weapon")
		item.class_id = Tuning.get_optional("items", id, "class", "")
		item.primary_stat = Tuning.get_optional("items", id, "primary_stat", "")
		item.primary_base = Tuning.get_optional("items", id, "primary_base", 0.0)
		item.max_stack = Tuning.get_optional("items", id, "max_stack", 1)
		item.icon = Tuning.get_optional("items", id, "icon", "")
		item.tier = Tuning.get_optional("items", id, "tier", 1)
		item.affix_weights = Tuning.get_optional("items", id, "affix_weights", {})
		item.quest = Tuning.get_optional("items", id, "quest", false)
		item.carry_status = str(Tuning.get_optional("items", id, "carry_status", ""))
		item.eat_status = str(Tuning.get_optional("items", id, "eat_status", ""))
		item.lost_on_death = bool(Tuning.get_optional("items", id, "lost_on_death", false))
		item.lost_on_recall = bool(Tuning.get_optional("items", id, "lost_on_recall", false))
		item.lost_text = str(Tuning.get_optional("items", id, "lost_text", ""))
		var icon_color: Variant = Tuning.get_optional("items", id, "icon_color", Color(0, 0, 0, 0))
		if icon_color is Color:
			item.icon_color = icon_color
		else:
			push_error("items.cfg: %s icon_color must be a Color(r, g, b, a)" % id)
		if not item.weapon_type.is_empty():
			item.ranged = Tuning.get_optional("weapon_" + item.weapon_type, "weapon", "ranged", false)
		db.items[id] = item

	for id in Tuning.get_sections("affixes"):
		var affix := AffixDef.new()
		affix.id = id
		affix.name = Tuning.get_value("affixes", id, "name")
		affix.stat = Tuning.get_value("affixes", id, "stat")
		affix.min_per_100_gs = Tuning.get_value("affixes", id, "min_per_100_gs")
		affix.max_per_100_gs = Tuning.get_value("affixes", id, "max_per_100_gs")
		affix.slots = PackedStringArray(Tuning.get_value("affixes", id, "slots"))
		affix.min_rarity = Tuning.get_optional("affixes", id, "min_rarity", "")
		db.affixes[id] = affix
	db.augments = AugmentDefs.from_tuning()
	db.augments.add_items(db)
	return db


## Affixes an item in this slot can roll, in data file order. With a rarity,
## only those whose min_rarity it reaches.
func affixes_for_slot(slot: String, rarity := "") -> Array[AffixDef]:
	var pool: Array[AffixDef] = []
	for affix: AffixDef in affixes.values():
		if slot in affix.slots and (rarity.is_empty() or rarity_allows(rarity, affix)):
			pool.append(affix)
	return pool


## Highest item tier (loot.cfg [tiers]).
func tier_count() -> int:
	return maxi(1, tier_min_enemy_gear_score.size())


## The item tier an enemy of this gear score drops: the last tier whose
## lowest enemy gear score it reaches (1 below them all).
func tier_for_enemy(enemy_gear_score: int) -> int:
	var tier := 1
	for i in range(1, tier_min_enemy_gear_score.size()):
		if enemy_gear_score >= tier_min_enemy_gear_score[i]:
			tier = i + 1
	return tier


## The tier one drop of a kill at enemy_gear_score rolls: tier_for_enemy, or
## one lower with lower_tier_share chance (no RNG draw at tier 1, so tier 1
## rolls stay as they were).
func roll_drop_tier(enemy_gear_score: int, rng: RandomNumberGenerator) -> int:
	var tier := tier_for_enemy(enemy_gear_score)
	if tier > 1 and rng.randf() < lower_tier_share:
		tier -= 1
	return tier


## The gear score band of item `tier` (loot.cfg [tiers] gear_score_min/max):
## Vector2i(min, max). A tier past the lists, or no lists: the [drops] floor
## and ceiling.
func tier_band(tier: int) -> Vector2i:
	var i := tier - 1
	if i < 0 or i >= mini(tier_gear_score_min.size(), tier_gear_score_max.size()):
		return Vector2i(drop_gear_score_floor, drop_gear_score_ceiling)
	return Vector2i(tier_gear_score_min[i], maxi(tier_gear_score_min[i], tier_gear_score_max[i]))


## A dropped item's gear score kept inside its tier's band (tier_band), so a
## tier 1 item from a GS 250 enemy is 199 at most.
func clamp_to_tier(gear_score: int, tier: int) -> int:
	var band := tier_band(tier)
	return clampi(gear_score, band.x, band.y)


## Item ids of the same line (ItemDef.line) and tier as `line`/`tier`, in
## data file order (gear only).
func items_in_line(line: String, tier: int) -> PackedStringArray:
	var ids := PackedStringArray()
	for def: ItemDef in items.values():
		if not def.is_resource() and def.tier == tier and def.line() == line:
			ids.append(def.id)
	return ids


## The item of item_id's kind at `tier`: item_id itself when it's that tier
## (or unknown, or no item of its kind has that tier), else one of
## items_in_line, evenly (an RNG draw only when there are two or more).
func tier_item(item_id: String, tier: int, rng: RandomNumberGenerator) -> String:
	var def: ItemDef = items.get(item_id)
	if def == null or def.tier == tier or def.is_resource():
		return item_id
	var ids := items_in_line(def.line(), tier)
	if ids.is_empty():
		return item_id
	if ids.size() == 1:
		return ids[0]
	return ids[rng.randi_range(0, ids.size() - 1)]


## Whether an item of this rarity may roll the affix: no min_rarity, or the
## rarity is that one or later in rarity_order.
func rarity_allows(rarity: String, affix: AffixDef) -> bool:
	if affix.min_rarity.is_empty():
		return true
	return rarity_order.find(rarity) >= rarity_order.find(affix.min_rarity)


## Problems with the definitions, e.g. a loot table naming an item that doesn't
## exist. Empty when everything is consistent.
func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	for id in rarity_order:
		if not rarities.has(id):
			problems.append("rarity '%s' is in the order list but has no section" % id)
	for item: ItemDef in items.values():
		if item.slot not in ITEM_SLOTS:
			problems.append("item '%s' has unknown slot '%s'" % [item.id, item.slot])
		if not item.icon.is_empty() and item.icon not in ICONS:
			problems.append("item '%s' has unknown icon '%s'" % [item.id, item.icon])
		elif item.icon_id().is_empty():
			problems.append("resource '%s' needs an icon" % item.id)
		if item.tier < 1 or item.tier > tier_count():
			problems.append("item '%s' has tier %d (loot.cfg [tiers] has 1..%d)" % [item.id, item.tier, tier_count()])
		if item.quest and not item.is_resource():
			problems.append("item '%s': only resources can be quest items (quest=true)" % item.id)
		if not item.carry_status.is_empty():
			if not item.is_resource():
				problems.append("item '%s': only resources can have a carry_status" % item.id)
			elif StatusDefs.current().index_of(item.carry_status) < 0:
				problems.append("item '%s': unknown carry_status '%s'" % [item.id, item.carry_status])
		if not item.eat_status.is_empty():
			var defs := StatusDefs.current()
			var status := defs.get_def(defs.index_of(item.eat_status))
			if not item.is_resource() or item.quest:
				problems.append("item '%s': only plain resources can have an eat_status" % item.id)
			elif status == null or not status.meal:
				problems.append("item '%s': eat_status '%s' isn't a status with meal=true" % [item.id, item.eat_status])
		if (item.lost_on_death or item.lost_on_recall) and not item.is_resource():
			problems.append("item '%s': only resources can be lost_on_death/lost_on_recall" % item.id)
		if item.icon_color.a > 0.0 and not item.is_resource():
			problems.append("item '%s': only resources take an icon_color" % item.id)
		if item.is_resource():
			if item.max_stack < 1:
				problems.append("resource '%s' needs a max_stack of at least 1" % item.id)
			if not item.primary_stat.is_empty() or not item.weapon_type.is_empty() or not item.class_id.is_empty():
				problems.append("resource '%s' mustn't have a primary_stat, weapon or class" % item.id)
			if not item.affix_weights.is_empty():
				problems.append("resource '%s' mustn't have affix_weights" % item.id)
			continue
		if item.max_stack != 1:
			problems.append("item '%s': only resources stack (max_stack)" % item.id)
		if item.primary_stat not in PRIMARY_STATS:
			problems.append("item '%s' has unknown primary_stat '%s'" % [item.id, item.primary_stat])
		var is_weapon := item.slot == "weapon"
		var has_weapon_type := not item.weapon_type.is_empty()
		if is_weapon != has_weapon_type:
			problems.append("item '%s': weapons need a weapon type, other slots mustn't have one" % item.id)
		if (item.slot == "wings") != not item.class_id.is_empty():
			problems.append("item '%s': Wing Enhancements need a class, other slots mustn't have one" % item.id)
		for affix_id: Variant in item.affix_weights:
			var weight: Variant = item.affix_weights[affix_id]
			var affix: AffixDef = affixes.get(str(affix_id))
			if affix == null:
				problems.append("item '%s': affix_weights names unknown affix '%s'" % [item.id, affix_id])
			elif item.slot not in affix.slots:
				problems.append("item '%s': affix '%s' can't roll on its slot (affix_weights)" % [item.id, affix_id])
			if not (weight is float or weight is int) or float(weight) < 0.0:
				problems.append("item '%s': affix_weights '%s' needs a weight >= 0" % [item.id, affix_id])
	problems.append_array(_validate_tiers())
	problems.append_array(perks.validate(rarity_order))
	for affix: AffixDef in affixes.values():
		if affix.min_per_100_gs > affix.max_per_100_gs:
			problems.append("affix '%s' has min above max" % affix.id)
		if not affix.min_rarity.is_empty() and affix.min_rarity not in rarity_order:
			problems.append("affix '%s' has unknown min_rarity '%s'" % [affix.id, affix.min_rarity])
		for slot in affix.slots:
			if slot not in SLOTS:
				problems.append("affix '%s' has unknown slot '%s'" % [affix.id, slot])
	for table: LootTable in tables.values():
		if table.drop_chance < 0.0 or table.drop_chance > 1.0:
			problems.append("loot table '%s' drop_chance must be 0-1" % table.id)
		if table.relative and -table.gear_score_below > table.gear_score_above:
			problems.append("loot table '%s' has -gear_score_below above gear_score_above" % table.id)
		if not table.relative and table.gear_score_min > table.gear_score_max:
			problems.append("loot table '%s' has gear_score_min above max" % table.id)
		for item_id: String in table.item_weights:
			if not items.has(item_id):
				problems.append("loot table '%s' names unknown item '%s'" % [table.id, item_id])
			elif items[item_id].is_resource():
				problems.append("loot table '%s' names resource '%s' (tables roll gear)" % [table.id, item_id])
		for rarity_id: String in table.rarity_weights:
			if not rarities.has(rarity_id):
				problems.append("loot table '%s' names unknown rarity '%s'" % [table.id, rarity_id])
	return problems


## loot.cfg [tiers] and the families: thresholds start at 0 and rise, the
## lower-tier share is a chance, and every kind of gear tier 1 has (a weapon
## type, an armor slot, a class's Wing Enhancement) has an item at every tier.
func _validate_tiers() -> PackedStringArray:
	var problems := PackedStringArray()
	if tier_min_enemy_gear_score.is_empty() or tier_min_enemy_gear_score[0] != 0:
		problems.append("loot.cfg [tiers] min_enemy_gear_score must start at 0")
	for i in range(1, tier_min_enemy_gear_score.size()):
		if tier_min_enemy_gear_score[i] <= tier_min_enemy_gear_score[i - 1]:
			problems.append("loot.cfg [tiers] min_enemy_gear_score must rise tier by tier")
	if lower_tier_share < 0.0 or lower_tier_share > 1.0:
		problems.append("loot.cfg [tiers] lower_tier_share must be 0-1")
	if tier_gear_score_min.size() != tier_gear_score_max.size():
		problems.append("loot.cfg [tiers] gear_score_min and gear_score_max must have the same length")
	elif not tier_gear_score_min.is_empty():
		if tier_gear_score_min.size() < tier_count():
			problems.append("loot.cfg [tiers] gear_score_min/max need a band for every tier (%d)" % tier_count())
		for i in tier_gear_score_min.size():
			if tier_gear_score_max[i] < tier_gear_score_min[i]:
				problems.append("loot.cfg [tiers] tier %d's gear score band is backwards" % (i + 1))
			if i > 0 and tier_gear_score_min[i] <= tier_gear_score_max[i - 1]:
				problems.append("loot.cfg [tiers] tier %d's band overlaps tier %d's" % [i + 1, i])
	var lines := PackedStringArray()
	for def: ItemDef in items.values():
		if not def.is_resource() and def.tier == 1 and def.line() not in lines:
			lines.append(def.line())
	for tier in range(2, tier_count() + 1):
		for line in lines:
			if items_in_line(line, tier).is_empty():
				problems.append("tier %d has no item for '%s' (every tier 1 kind needs one)" % [tier, line])
	return problems
