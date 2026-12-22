class_name JournalView
extends RefCounted
## What the journal panel lists, from the defs and what's been found: pure, so
## it's unit tested (tests/test_journal.gd). A row is {id, name, found, xp};
## what isn't found keeps its name to itself for places, pages and enemies
## (HIDDEN), and shows it for things to gather or make (a goal to aim at).

const HIDDEN := "???"
const TITLES := {JournalDefs.PLACES: "Places", JournalDefs.PAGES: "Lore pages",
		JournalDefs.KILLS: "Enemies", JournalDefs.GATHERS: "Gathering", JournalDefs.CRAFTS: "Crafting"}
const HINTS := {JournalDefs.PLACES: "Walk into a named place to discover it.",
		JournalDefs.PAGES: "Pages stand on posts around the land. Read each one once.",
		JournalDefs.KILLS: "The first of each kind you help defeat pays extra.",
		JournalDefs.GATHERS: "The first of each thing you gather pays extra.",
		JournalDefs.CRAFTS: "The first of each recipe you make pays extra."}


## The rows of `category`: places and pages of `map_id` in file order, the rest
## in data order (recipes by the Forge's order).
static func rows(defs: JournalDefs, journal: Journal, category: String, map_id: String) -> Array[Dictionary]:
	var ids: Array = []
	match category:
		JournalDefs.PLACES:
			ids = JournalDefs.on_map(defs.places, map_id).map(func(e: JournalDefs.Entry) -> String: return e.id)
		JournalDefs.PAGES:
			ids = JournalDefs.on_map(defs.pages, map_id).map(func(e: JournalDefs.Entry) -> String: return e.id)
		JournalDefs.KILLS:
			ids = defs.kill_xp.keys()
		JournalDefs.GATHERS:
			ids = defs.gather_xp.keys()
		JournalDefs.CRAFTS:
			for id: String in RecipeDefs.current().recipes:
				if RecipeDefs.current().recipes[id].quest.is_empty():
					ids.append(id)
	var out: Array[Dictionary] = []
	for id: String in ids:
		var is_found := journal.has(category, id)
		var tier := 0
		if category == JournalDefs.CRAFTS:
			tier = RecipeDefs.current().get_recipe(id).gear_tier(ItemDatabase.current())
		var secret := category in [JournalDefs.PLACES, JournalDefs.PAGES, JournalDefs.KILLS]
		out.append({"id": id, "found": is_found, "xp": defs.xp_for(category, id, tier),
				"name": JournalSystem.entry_name(category, id) if is_found or not secret else HIDDEN})
	return out


## "3 / 28".
static func count_text(entry_rows: Array[Dictionary]) -> String:
	return "%d / %d" % [entry_rows.filter(func(r: Dictionary) -> bool: return r["found"]).size(),
			entry_rows.size()]


## Place or page `rows` by region, in order: {region, found: its found rows,
## left: "8 more to find, 300 XP each" ("" = none)}.
static func by_region(defs: JournalDefs, category: String, entry_rows: Array[Dictionary]) -> Array[Dictionary]:
	var groups: Array[Dictionary] = []
	var missing: Dictionary[String, Array] = {}
	for row in entry_rows:
		var region := region_name(defs.find(category, row["id"]))
		if not missing.has(region):
			missing[region] = []
			groups.append({"region": region, "found": [], "left": ""})
		if row["found"]:
			for group in groups:
				if group["region"] == region:
					group["found"].append(row)
		else:
			missing[region].append(row["xp"])
	for group in groups:
		var amounts: Array = missing[group["region"]]
		if amounts.is_empty():
			continue
		group["left"] = "%d %sto find, " % [amounts.size(), "more " if not group["found"].is_empty() else ""]
		group["left"] += ("%d XP each" % amounts[0]) if amounts.min() == amounts.max() \
				else "%d to %d XP each" % [amounts.min(), amounts.max()]
	return groups


## The region a place or page lies in ("" outside any).
static func region_name(entry: JournalDefs.Entry) -> String:
	for region in RegionRules.for_map(entry.map).regions:
		if region.contains(entry.at):
			return region.name
	return ""
