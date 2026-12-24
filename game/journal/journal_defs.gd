class_name JournalDefs
extends RefCounted
## data/journal.cfg: the places to discover, the lore pages and the first-time
## bonuses, with the character XP each pays once. Read-only, the same on both
## sides (a client has the server's tuning). Pure apart from from_tuning; tests
## build one by hand (tests/test_journal.gd).

## The kinds of journal entry (Journal's lists, and what the network sends).
const PLACES := "places"
const PAGES := "pages"
const KILLS := "kills"
const GATHERS := "gathers"
const CRAFTS := "crafts"
const CATEGORIES: Array[String] = [PLACES, PAGES, KILLS, GATHERS, CRAFTS]

const PLACE_PREFIX := "place_"
const PAGE_PREFIX := "page_"


## A place ([place_<id>]) or a page ([page_<id>], radius 0).
class Entry:
	extends RefCounted
	var id := ""
	var map := ""
	## A place's name or a page's title.
	var name := ""
	## Meters on the ground (x, z).
	var at := Vector2.ZERO
	var radius := 0.0
	var xp := 0
	## A page's words ("" for a place).
	var text := ""

	func has(point: Vector2) -> bool:
		return at.distance_squared_to(point) <= radius * radius


static var _current: JournalDefs
static var _current_version := -1

var check_interval := 0.5
var read_time := 1.0
var view_distance := 90.0
var banner_hold := 2.5
var banner_fade := 0.5
## In file order.
var places: Array[Entry] = []
var pages: Array[Entry] = []
## Enemy kind -> XP; node kind (or skinned enemy kind) -> XP; XP by output tier.
var kill_xp: Dictionary = {}
var gather_xp: Dictionary = {}
var craft_xp: Array = []


## The game's, loaded once (again when Tuning.version moves).
static func current() -> JournalDefs:
	if _current == null or _current_version != Tuning.version:
		_current_version = Tuning.version
		_current = from_tuning()
	return _current


static func from_tuning() -> JournalDefs:
	var defs := JournalDefs.new()
	if not Tuning.has_file("journal"):
		return defs
	defs.check_interval = float(Tuning.get_value("journal", "rules", "check_interval"))
	defs.read_time = float(Tuning.get_value("journal", "rules", "read_time"))
	defs.view_distance = float(Tuning.get_value("journal", "rules", "view_distance"))
	defs.banner_hold = float(Tuning.get_value("journal", "rules", "banner_hold"))
	defs.banner_fade = float(Tuning.get_value("journal", "rules", "banner_fade"))
	defs.kill_xp = Tuning.get_value("journal", "firsts", "kills")
	defs.gather_xp = Tuning.get_value("journal", "firsts", "gathers")
	defs.craft_xp = Tuning.get_value("journal", "firsts", "crafts_by_tier")
	for section in Tuning.get_sections("journal"):
		var is_place := section.begins_with(PLACE_PREFIX)
		if not is_place and not section.begins_with(PAGE_PREFIX):
			continue
		var entry := Entry.new()
		entry.id = section.trim_prefix(PLACE_PREFIX if is_place else PAGE_PREFIX)
		entry.map = str(Tuning.get_value("journal", section, "map"))
		entry.at = Vector2(float(Tuning.get_value("journal", section, "x")),
				float(Tuning.get_value("journal", section, "z")))
		entry.xp = int(Tuning.get_value("journal", section, "xp"))
		if is_place:
			entry.name = str(Tuning.get_value("journal", section, "name"))
			entry.radius = float(Tuning.get_value("journal", section, "radius"))
			defs.places.append(entry)
		else:
			entry.name = str(Tuning.get_value("journal", section, "title"))
			entry.text = str(Tuning.get_value("journal", section, "text"))
			defs.pages.append(entry)
	return defs


static func on_map(entries: Array[Entry], map_id: String) -> Array[Entry]:
	return entries.filter(func(e: Entry) -> bool: return e.map == map_id)


## The place or page `id`, or null.
func find(category: String, id: String) -> Entry:
	for entry in (places if category == PLACES else pages if category == PAGES else [] as Array[Entry]):
		if entry.id == id:
			return entry
	return null


## The XP a first `id` of `category` pays (0 = no such entry). `craft_tier`:
## the tier of what a recipe makes.
func xp_for(category: String, id: String, craft_tier := 0) -> int:
	match category:
		PLACES, PAGES:
			var entry := find(category, id)
			return entry.xp if entry else 0
		KILLS:
			return int(kill_xp.get(id, 0))
		GATHERS:
			return int(gather_xp.get(id, 0))
		CRAFTS:
			return int(craft_xp[craft_tier - 1]) if craft_tier >= 1 and craft_tier <= craft_xp.size() else 0
	return 0


## What's wrong with the values ([] = fine). `kinds` and `nodes`: the enemy
## kinds and the node kinds (gather nodes and fish) the game has.
func validate(kinds: PackedStringArray, nodes: PackedStringArray) -> PackedStringArray:
	var problems := PackedStringArray()
	if check_interval <= 0.0 or read_time <= 0.0 or view_distance <= 0.0 or banner_hold <= 0.0 \
			or banner_fade <= 0.0:
		problems.append("[rules] values must be > 0")
	for entry in places + pages:
		var is_page := pages.has(entry)
		var label := (PAGE_PREFIX if is_page else PLACE_PREFIX) + entry.id
		if entry.id.is_empty() or entry.name.strip_edges().is_empty() or entry.map.is_empty():
			problems.append("%s needs an id, a map and a name" % label)
		if entry.xp <= 0:
			problems.append("%s: xp must be > 0" % label)
		if is_page and entry.text.strip_edges().is_empty():
			problems.append("%s has no text" % label)
		if not is_page and entry.radius <= 0.0:
			problems.append("%s: radius must be > 0" % label)
	for kind: String in kill_xp:
		if not kinds.has(kind):
			problems.append("kills: no enemy kind '%s'" % kind)
	for kind: String in gather_xp:
		if not nodes.has(kind) and not kinds.has(kind):
			problems.append("gathers: no node or enemy kind '%s'" % kind)
	for xp: Variant in kill_xp.values() + gather_xp.values() + craft_xp:
		if not (xp is int) or xp <= 0:
			problems.append("[firsts] XP must be whole and > 0 (%s)" % str(xp))
	return problems
