class_name CharacterSave
extends RefCounted
## Everything a character keeps between sessions, as plain data: who it is
## (name, class, account) and the to_dict() of its build, inventory, equipment,
## tradeskills, progression (the journal inside it) and quests. Persistence stores and loads these; the server captures one
## from a player's live objects and rebuilds the objects from one. No database
## here, so it's unit tested on its own (tests/test_persistence.gd).
##
## Rebuilding goes through the same rules as play: CharacterBuild.apply_saved
## (refused parts keep the class default), Inventory.from_dict (capacity from
## data/), Tradeskills.from_dict (levels clamped to the cap), and
## drop_unknown_items for items whose definition left data/items.cfg
## (drop_unknown_perks for perks that left data/perks.cfg: the item stays).

const JOURNAL_KEY := "journal"

## Database row id (0 = not stored yet) and the owning account's.
var id := 0
var account_id := 0
var name := ""
var class_id := ""
## "male" or "female" (which body it's drawn with); "" = before the choice.
var body := ""
## CharacterBuild.to_dict(): weapons, allocations, slots, Wing tree and slots.
var build: Dictionary = {}
## Inventory.to_dict(): items (with uids and stack counts) and the next uid.
var inventory: Dictionary = {}
## Equipment.to_dict(): equip slot -> Item.to_dict().
var equipment: Dictionary = {}
## Tradeskills.to_dict(): skill id -> [level, xp].
var tradeskills: Dictionary = {}
## Progression.to_dict(): character level and XP, mastery per weapon ({} = new),
## and under JOURNAL_KEY the journal (Journal.to_dict(): the finds that have paid
## their XP; left out while empty), so it needs no column of its own.
var progression: Dictionary = {}
## QuestRules.to_dict(): quests under way (step, counters) and completed ids ({} = none).
var quests: Dictionary = {}


## A save of a character's live objects (null ones are saved empty).
static func capture(char_name: String, char_build: CharacterBuild, bag: Inventory,
		gear: Equipment, skills: Tradeskills, levels: Progression = null,
		quest_state: QuestRules = null, journal: Journal = null) -> CharacterSave:
	var save := CharacterSave.new()
	save.name = char_name
	if char_build:
		save.class_id = char_build.class_def.id
		save.build = char_build.to_dict()
	if bag:
		save.inventory = bag.to_dict()
	if gear:
		save.equipment = gear.to_dict()
	if skills:
		save.tradeskills = skills.to_dict()
	if levels:
		save.progression = levels.to_dict()
	if journal and not journal.to_dict().is_empty():
		save.progression[JOURNAL_KEY] = journal.to_dict()
	if quest_state:
		save.quests = quest_state.to_dict()
	return save


## Puts the saved build on `fresh` (normally CharacterBuild.create_default of
## this class). Returns why any refused part was dropped.
func restore_build(fresh: CharacterBuild) -> PackedStringArray:
	return fresh.apply_saved(build)


func make_inventory(slots: int) -> Inventory:
	return Inventory.from_dict(inventory, slots)


func make_equipment() -> Equipment:
	return Equipment.from_dict(equipment)


func make_tradeskills(defs: TradeskillDefs) -> Tradeskills:
	return Tradeskills.from_dict(tradeskills, defs)


## Levels clamped to the current caps (Progression.from_dict); {} = a new one.
func make_progression(defs: ProgressionDefs) -> Progression:
	return Progression.from_dict(progression, defs)


## What the character has found ({} = nothing yet).
func make_journal() -> Journal:
	return Journal.from_dict(progression.get(JOURNAL_KEY))


## The saved quests ({} = none); quest ids data/quests.cfg doesn't know any
## more are dropped and added to `dropped` (the server logs them).
func make_quests(defs: QuestDefs, dropped: PackedStringArray = PackedStringArray()) -> QuestRules:
	return QuestRules.from_dict(quests, defs, dropped)


## A short hash of the save parts as they'd be stored (whole floats read
## back as ints, as Persistence.decode does), so a save and the same character
## captured again after loading match exactly. The server logs it on every
## save and load; the smoke test's restart check compares the two.
func fingerprint() -> String:
	var parts := [build, inventory, equipment, tradeskills, progression, quests]
	return Persistence.encode(Persistence.decode(Persistence.encode(parts))).md5_text().substr(0, 12)


## For the server's log: "bag=12 equipped=3 skill_levels=9 skill_xp=140 level=1"
## (bag = slots used; skill totals over every tradeskill; character level).
func summary_text() -> String:
	var levels := 0
	var xp := 0
	for entry: Variant in tradeskills.values():
		if entry is Array and entry.size() == 2:
			levels += int(entry[0])
			xp += int(entry[1])
	return "bag=%d equipped=%d skill_levels=%d skill_xp=%d level=%d" % [
			inventory.get("items", []).size(), equipment.size(), levels, xp,
			int(progression.get("level", Progression.START_LEVEL))]


## Removes bag and equipped items whose item id isn't in `db` any more (a
## definition renamed or removed from data/items.cfg). Returns their ids, for
## the server's log.
func drop_unknown_items(db: ItemDatabase) -> PackedStringArray:
	var dropped := PackedStringArray()
	var kept := []
	for entry: Variant in inventory.get("items", []):
		var item_id: String = entry.get("item", "") if entry is Dictionary else ""
		if db.items.has(item_id):
			kept.append(entry)
		else:
			dropped.append(item_id)
	if inventory.has("items"):
		inventory["items"] = kept
	for equip_slot: Variant in equipment.keys():
		var entry: Variant = equipment[equip_slot]
		var item_id: String = entry.get("item", "") if entry is Dictionary else ""
		if not db.items.has(item_id):
			dropped.append(item_id)
			equipment.erase(equip_slot)
	return dropped


## Clears perks (Item.perk) that data/perks.cfg doesn't know any more from bag
## and equipped items; the items stay. Returns the perk ids, for the log.
func drop_unknown_perks(db: ItemDatabase) -> PackedStringArray:
	var dropped := PackedStringArray()
	var entries: Array = []
	entries.append_array(inventory.get("items", []))
	entries.append_array(equipment.values())
	for entry: Variant in entries:
		if not entry is Dictionary or not entry.has("perk"):
			continue
		var perk := str(entry["perk"])
		if perk.is_empty() or not db.perks.has_perk(perk):
			if not perk.is_empty():
				dropped.append(perk)
			entry.erase("perk")
	return dropped
