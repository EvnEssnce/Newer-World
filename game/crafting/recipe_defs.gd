class_name RecipeDefs
extends RefCounted
## Every crafting recipe (data/recipes.cfg) and station kind (data/stations.cfg),
## in simulation units (ticks). Pure data; tests build one by hand (add_recipe,
## add_station). Loaded once, again when Tuning.version moves.
##
## Output kinds: OUTPUT_ITEM makes `output_count` of a fixed item (refining:
## resources). OUTPUT_GEAR makes one piece of gear per craft, rolled through
## LootRoller.roll_item with a gear score range and rarity weights from the
## crafter's level (TradeskillDefs.gear_score_range / gear_rarity_weights;
## CraftingRules.roll_gear). A gear recipe's **gear tier** is its output item's
## items.cfg `tier` (Recipe.gear_tier): it picks the gear score band
## (tradeskills.cfg [crafting] tier_*); recipes have no tier key of their own.

const RECIPE_PREFIX := "recipe_"
const STATION_PREFIX := "station_"
const OUTPUT_ITEM := "item"
const OUTPUT_GEAR := "gear"
const OUTPUT_KINDS: PackedStringArray = [OUTPUT_ITEM, OUTPUT_GEAR]
const SALVAGE_FALLBACK_PREFIX := "fallback_tier_"


## One recipe ([recipe_<id>]).
class Recipe:
	extends RefCounted
	var id := ""
	## "" = the output item's name (display_name).
	var name := ""
	var tradeskill := ""
	var level := 1
	var station := ""
	## Ticks one craft takes (at least 1).
	var craft_ticks := 60
	## Tradeskill XP per craft.
	var xp := 0
	## Item id -> count per craft.
	var inputs: Dictionary[String, int] = {}
	var output_kind := OUTPUT_ITEM
	var output := ""
	var output_count := 1
	## recipes.cfg `quest` (optional): a quest id (data/quests.cfg); the recipe
	## is only listed and craftable while that quest is under way
	## (CraftingRules.quest_error). Its output may then be a quest item.
	var quest := ""
	## A quest id (data/quests.cfg) the crafter must have completed: a recipe
	## the quest teaches (CraftingRules.quest_error). "" = anyone.
	var requires_quest := ""
	## Only on a copy made by AugmentDefs.augmented (a craft with a seal or a
	## cinder): the perk and bonus stat its gear is sure to have, and the
	## lowest rarity it rolls. "" = as rolled.
	var with_perk := ""
	var with_affix := ""
	var min_rarity := ""

	func copy() -> Recipe:
		var other := Recipe.new()
		for property in get_property_list():
			if property["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
				other.set(property["name"], get(property["name"]))
		other.inputs = inputs.duplicate()
		return other

	## Ticks a batch of `quantity` takes.
	func ticks_for(quantity: int) -> int:
		return maxi(1, craft_ticks * maxi(1, quantity))

	## The output item's tier (items.cfg), which sets a gear recipe's gear
	## score band; 1 if the output is unknown.
	func gear_tier(db: ItemDatabase) -> int:
		var def: ItemDatabase.ItemDef = db.items.get(output) if db else null
		return def.tier if def else 1

	func display_name(db: ItemDatabase) -> String:
		if not name.is_empty():
			return name
		var def: ItemDatabase.ItemDef = db.items.get(output) if db else null
		return def.name if def else output


## One station kind ([station_<kind>]).
class StationDef:
	extends RefCounted
	var id := ""
	var name := ""
	## The prompt's verb ("Use").
	var action := "Use"
	## Meters (horizontal) from its center it can be used from.
	var reach := 3.0
	var visual := ""
	## Its panel has the Temper tab (TemperRules).
	var tempers := false
	## The boxes it collides as ([station_<kind>] colliders): the station's own
	## space (m, origin on the ground at its marker, +Z its front), turned with
	## the marker (CraftingStation.hulls). None = walk-through.
	var colliders: Array[AABB] = []


static var _current: RecipeDefs
static var _current_version := -1

## Most crafts one request can queue.
var max_batch := 50
## Extra meters the server allows past a station's reach.
var range_tolerance := 0.75
## Recipe id -> Recipe, in file order.
var recipes: Dictionary[String, Recipe] = {}
var stations: Dictionary[String, StationDef] = {}
## Salvage ([salvage], SalvageRules): fraction of each recipe input returned,
## rarity id -> multiplier on it, the fewest of the main input, and per gear
## tier the inputs to salvage gear with no recipe by (item id -> count).
var salvage_fraction := 0.0
var salvage_rarity_multipliers: Dictionary[String, float] = {}
var salvage_min_main := 0
var salvage_fallbacks: Dictionary[int, Dictionary] = {}


## The game's recipes and stations, loaded once (again when Tuning.version moves).
static func current() -> RecipeDefs:
	if _current == null or _current_version != Tuning.version:
		_current_version = Tuning.version
		_current = from_tuning()
	return _current


static func from_tuning() -> RecipeDefs:
	var defs := RecipeDefs.new()
	if not Tuning.has_file("recipes"):
		return defs
	var tps := float(Engine.physics_ticks_per_second)
	defs.max_batch = Tuning.get_value("recipes", "crafting", "max_batch")
	defs.range_tolerance = Tuning.get_value("recipes", "crafting", "range_tolerance")
	for section in Tuning.get_sections("recipes"):
		if not section.begins_with(RECIPE_PREFIX):
			continue
		var recipe := defs.add_recipe(section.trim_prefix(RECIPE_PREFIX),
				Tuning.get_value("recipes", section, "tradeskill"),
				Tuning.get_value("recipes", section, "station"))
		recipe.name = Tuning.get_optional("recipes", section, "name", "")
		recipe.level = Tuning.get_value("recipes", section, "level")
		recipe.craft_ticks = maxi(1, roundi(float(Tuning.get_value("recipes", section, "craft_time")) * tps))
		recipe.xp = Tuning.get_value("recipes", section, "xp")
		var inputs: Dictionary = Tuning.get_value("recipes", section, "inputs")
		for item_id: Variant in inputs:
			var count: Variant = inputs[item_id]
			recipe.inputs[str(item_id)] = int(count) if (count is int or count is float) else 0
		recipe.output_kind = Tuning.get_optional("recipes", section, "output_kind", OUTPUT_ITEM)
		recipe.output = Tuning.get_value("recipes", section, "output")
		recipe.output_count = Tuning.get_optional("recipes", section, "output_count", 1)
		recipe.quest = str(Tuning.get_optional("recipes", section, "quest", ""))
		recipe.requires_quest = Tuning.get_optional("recipes", section, "requires_quest", "")
	if Tuning.get_sections("recipes").has("salvage"):
		defs.salvage_fraction = Tuning.get_value("recipes", "salvage", "return_fraction")
		defs.salvage_min_main = Tuning.get_value("recipes", "salvage", "min_main")
		var multipliers: Dictionary = Tuning.get_value("recipes", "salvage", "rarity_multipliers")
		for rarity: Variant in multipliers:
			defs.salvage_rarity_multipliers[str(rarity)] = float(multipliers[rarity])
		for key in Tuning.get_keys("recipes", "salvage"):
			if key.begins_with(SALVAGE_FALLBACK_PREFIX):
				var fallback: Dictionary = Tuning.get_value("recipes", "salvage", key)
				var inputs := {}
				for item_id: Variant in fallback:
					inputs[str(item_id)] = int(fallback[item_id])
				defs.salvage_fallbacks[key.trim_prefix(SALVAGE_FALLBACK_PREFIX).to_int()] = inputs
	if Tuning.has_file("stations"):
		for section in Tuning.get_sections("stations"):
			if not section.begins_with(STATION_PREFIX):
				continue
			var station := defs.add_station(section.trim_prefix(STATION_PREFIX),
					Tuning.get_value("stations", section, "name"))
			station.action = Tuning.get_optional("stations", section, "action", "Use")
			station.reach = Tuning.get_value("stations", section, "range")
			station.visual = Tuning.get_optional("stations", section, "visual", station.id)
			station.tempers = Tuning.get_optional("stations", section, "tempers", false)
			for box: Variant in Tuning.get_optional("stations", section, "colliders", []):
				if box is AABB:
					station.colliders.append(box)
				else:
					push_error("stations.cfg [%s] colliders: %s isn't an AABB" % [section, box])
	return defs


## Adds a recipe (data loading and tests).
func add_recipe(id: String, tradeskill: String, station: String) -> Recipe:
	var recipe := Recipe.new()
	recipe.id = id
	recipe.tradeskill = tradeskill
	recipe.station = station
	recipes[id] = recipe
	return recipe


## Adds a station kind (data loading and tests).
func add_station(id: String, display_name: String) -> StationDef:
	var station := StationDef.new()
	station.id = id
	station.name = display_name
	stations[id] = station
	return station


func get_recipe(id: String) -> Recipe:
	return recipes.get(id)


func get_station(kind: String) -> StationDef:
	return stations.get(kind)


## The recipes a station kind crafts, in file order.
func recipes_for(station_kind: String) -> Array[Recipe]:
	var result: Array[Recipe] = []
	for recipe: Recipe in recipes.values():
		if recipe.station == station_kind:
			result.append(recipe)
	return result


## Problems with the data against the items and tradeskills, or none (a unit
## test runs it on the real files).
func validate(db: ItemDatabase, skills: TradeskillDefs) -> PackedStringArray:
	var problems := PackedStringArray()
	if max_batch < 1:
		problems.append("[crafting] max_batch must be at least 1")
	if range_tolerance < 0.0:
		problems.append("[crafting] range_tolerance must be >= 0")
	for station: StationDef in stations.values():
		if station.name.is_empty() or station.reach <= 0.0:
			problems.append("station '%s' needs a name and a range above 0" % station.id)
		for box in station.colliders:
			if box.size.x <= 0.0 or box.size.y <= 0.0 or box.size.z <= 0.0:
				problems.append("station '%s': collider %s needs a size above 0" % [station.id, box])
		# F must work from wherever a player can stand against it.
		var touch := CraftingStation.farthest_touch(station.colliders, Player.BODY_RADIUS)
		if touch > station.reach:
			problems.append("station '%s': a player against its colliders can stand %.2f m away, past its range %.2f"
					% [station.id, touch, station.reach])
	for recipe: Recipe in recipes.values():
		var where := "recipe '%s'" % recipe.id
		if not skills.has_skill(recipe.tradeskill):
			problems.append("%s: unknown tradeskill '%s'" % [where, recipe.tradeskill])
		elif skills.is_gathering(recipe.tradeskill):
			problems.append("%s: '%s' is a gathering skill" % [where, recipe.tradeskill])
		if recipe.level < Tradeskills.START_LEVEL or recipe.level > skills.level_cap:
			problems.append("%s: level must be %d..%d" % [where, Tradeskills.START_LEVEL, skills.level_cap])
		if not stations.has(recipe.station):
			problems.append("%s: unknown station '%s'" % [where, recipe.station])
		if recipe.craft_ticks < 1 or recipe.xp < 0:
			problems.append("%s: craft_time must be above 0 and xp >= 0" % where)
		if recipe.inputs.is_empty():
			problems.append("%s has no inputs" % where)
		if not recipe.requires_quest.is_empty() and not QuestDefs.current().has_quest(recipe.requires_quest):
			problems.append("%s: requires_quest '%s' isn't in quests.cfg" % [where, recipe.requires_quest])
		for item_id in recipe.inputs:
			if not db.items.has(item_id):
				problems.append("%s: unknown input '%s'" % [where, item_id])
			elif not db.items[item_id].is_resource():
				problems.append("%s: input '%s' isn't a resource" % [where, item_id])
			elif db.items[item_id].quest:
				problems.append("%s: input '%s' is a quest item" % [where, item_id])
			if recipe.inputs[item_id] < 1:
				problems.append("%s: input '%s' needs a count of at least 1" % [where, item_id])
			if item_id == recipe.output:
				problems.append("%s uses its own output" % where)
		if not recipe.output_kind in OUTPUT_KINDS:
			problems.append("%s: unknown output_kind '%s'" % [where, recipe.output_kind])
		var out: ItemDatabase.ItemDef = db.items.get(recipe.output)
		if out == null:
			problems.append("%s: unknown output '%s'" % [where, recipe.output])
		elif recipe.output_kind == OUTPUT_ITEM:
			if out.quest and recipe.quest.is_empty():
				problems.append("%s: output '%s' is a quest item (only a recipe with a `quest` may make one)" % [where, recipe.output])
			if not out.is_resource():
				problems.append("%s: an \"item\" output must be a resource ('%s' isn't)" % [where, recipe.output])
			if recipe.output_count < 1:
				problems.append("%s: output_count must be at least 1" % where)
		elif recipe.output_kind == OUTPUT_GEAR:
			if out.is_resource():
				problems.append("%s: a \"gear\" output must be gear ('%s' is a resource)" % [where, recipe.output])
			if recipe.output_count != 1:
				problems.append("%s: gear recipes make 1 per craft (output_count=1)" % where)
			if out.tier > skills.gear_tier_count():
				problems.append("%s: tier %d gear has no crafting band (tradeskills.cfg [crafting] tier_*)" % [where, out.tier])
			elif recipe.level < skills.gear_tier_start(out.tier):
				problems.append("%s: level %d is below tier %d's start level %d" % [where, recipe.level, out.tier, skills.gear_tier_start(out.tier)])
	if recipes.values().any(func(r: Recipe) -> bool: return r.output_kind == OUTPUT_GEAR):
		problems.append_array(_validate_gear_odds(db, skills))
	problems.append_array(_validate_salvage(db))
	return problems


## The [salvage] section against the item data.
func _validate_salvage(db: ItemDatabase) -> PackedStringArray:
	var problems := PackedStringArray()
	if salvage_fraction < 0.0 or salvage_fraction > 1.0:
		problems.append("[salvage] return_fraction must be 0..1")
	if salvage_min_main < 0:
		problems.append("[salvage] min_main must be >= 0")
	for rarity in salvage_rarity_multipliers:
		if not db.rarities.has(rarity):
			problems.append("[salvage] rarity_multipliers: unknown rarity '%s'" % rarity)
		elif salvage_rarity_multipliers[rarity] < 0.0:
			problems.append("[salvage] rarity_multipliers: '%s' must be >= 0" % rarity)
	for tier in salvage_fallbacks:
		if tier < 1:
			problems.append("[salvage] %s%d: tiers start at 1" % [SALVAGE_FALLBACK_PREFIX, tier])
		for item_id: String in salvage_fallbacks[tier]:
			var def: ItemDatabase.ItemDef = db.items.get(item_id)
			if def == null or not def.is_resource():
				problems.append("[salvage] %s%d: '%s' isn't a resource" % [SALVAGE_FALLBACK_PREFIX, tier, item_id])
			elif int(salvage_fallbacks[tier][item_id]) < 1:
				problems.append("[salvage] %s%d: '%s' needs a count of at least 1" % [SALVAGE_FALLBACK_PREFIX, tier, item_id])
	return problems


## Crafted gear's rarity weights (data/tradeskills.cfg [crafting]) against the
## item data: only known rarities, and one to roll at every level.
func _validate_gear_odds(db: ItemDatabase, skills: TradeskillDefs) -> PackedStringArray:
	var problems := PackedStringArray()
	for weights: Dictionary in [skills.rarity_weights_start, skills.rarity_weights_end]:
		for id: Variant in weights:
			if not db.rarities.has(str(id)):
				problems.append("crafted gear: unknown rarity '%s' in rarity_weights" % id)
	for level in [Tradeskills.START_LEVEL, skills.level_cap]:
		if skills.gear_rarity_odds(level).is_empty():
			problems.append("crafted gear: no rarity has a weight at level %d" % level)
	return problems
