class_name LostItems
extends RefCounted
## Items that don't survive a death or a Recall (items.cfg `lost_on_death` /
## `lost_on_recall`, resources only: the Harvest Flame goes out). The server
## takes them out of the bag as the player is defeated (World._kill_player,
## a Rebirth too) or arrives by Recall (RecallSystem.finish_recall), with a
## feed line each (`lost_text`, else "<name> was lost."). Pure, unit tested
## (tests/test_lost_items.gd); LootSystem.lose_items applies it.

const DEATH := "death"
const RECALL := "recall"


## What `cause` (DEATH / RECALL) takes from a bag holding `held` (item id ->
## count): item id -> count, every stack of each item that has the rule.
static func taken(held: Dictionary, db: ItemDatabase, cause: String) -> Dictionary:
	var out := {}
	for item_id: String in held:
		var def: ItemDatabase.ItemDef = db.items.get(item_id) if db else null
		if def == null or int(held[item_id]) <= 0:
			continue
		if (cause == DEATH and def.lost_on_death) or (cause == RECALL and def.lost_on_recall):
			out[item_id] = int(held[item_id])
	return out


## The feed line for losing `item_id`.
static func line(item_id: String, db: ItemDatabase) -> String:
	var def: ItemDatabase.ItemDef = db.items.get(item_id) if db else null
	if def == null:
		return "%s was lost." % item_id
	return def.lost_text if not def.lost_text.is_empty() else "%s was lost." % def.name


## Item id -> count of every stack in `bag` (the input to taken()).
static func held_in(bag: Inventory) -> Dictionary:
	var out := {}
	for item: Item in bag.items:
		if item != null:
			out[item.item_id] = int(out.get(item.item_id, 0)) + maxi(1, item.count)
	return out
