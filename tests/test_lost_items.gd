extends TestCase
## Items lost on death or Recall (LostItems; items.cfg lost_on_death /
## lost_on_recall): what each cause takes, the feed line, counting a bag, and
## the real Harvest Flame.


func _db() -> ItemDatabase:
	var db := ItemDatabase.new()
	for entry in [["flame", true, true, "The flame went out."], ["candle", true, false, ""],
			["map", false, true, ""], ["ore", false, false, ""]]:
		var def := ItemDatabase.ItemDef.new()
		def.id = entry[0]
		def.name = String(entry[0]).capitalize()
		def.slot = "resource"
		def.max_stack = 5
		def.lost_on_death = entry[1]
		def.lost_on_recall = entry[2]
		def.lost_text = entry[3]
		db.items[def.id] = def
	return db


func test_each_cause_takes_its_items() -> void:
	var db := _db()
	var held := {"flame": 1, "candle": 3, "map": 1, "ore": 9, "unknown": 2}
	assert_eq(LostItems.taken(held, db, LostItems.DEATH), {"flame": 1, "candle": 3})
	assert_eq(LostItems.taken(held, db, LostItems.RECALL), {"flame": 1, "map": 1})
	assert_eq(LostItems.taken({"ore": 4}, db, LostItems.DEATH), {}, "nothing to lose")
	assert_eq(LostItems.taken({"flame": 0}, db, LostItems.DEATH), {})


func test_the_feed_line() -> void:
	var db := _db()
	assert_eq(LostItems.line("flame", db), "The flame went out.")
	assert_eq(LostItems.line("candle", db), "Candle was lost.")


func test_held_in_counts_every_stack() -> void:
	var bag := Inventory.new(5)
	bag.add_stack("candle", 7, 5)
	bag.add_stack("flame", 1, 1, true)
	assert_eq(LostItems.held_in(bag), {"candle": 7, "flame": 1})
	var taken := LostItems.taken(LostItems.held_in(bag), _db(), LostItems.DEATH)
	for item_id: String in taken:
		assert_true(bag.remove_count(item_id, taken[item_id]))
	assert_eq(bag.items.size(), 0, "every stack went")


func test_only_resources_may_be_lost() -> void:
	var db := ItemDatabase.current()
	var gear: ItemDatabase.ItemDef = null
	for def: ItemDatabase.ItemDef in db.items.values():
		if not def.is_resource():
			gear = def
			break
	assert_true(gear != null)
	gear.lost_on_death = true
	var problems := db.validate()
	gear.lost_on_death = false
	assert_true(", ".join(problems).contains("lost_on_death"), str(problems))


func test_the_real_harvest_flame() -> void:
	var flame: ItemDatabase.ItemDef = ItemDatabase.current().items.get("harvest_flame")
	assert_true(flame != null, "items.cfg has harvest_flame")
	if flame == null:
		return
	assert_true(flame.quest, "a quest item")
	assert_true(flame.lost_on_death and flame.lost_on_recall, "dying or Recalling puts it out")
	assert_false(flame.lost_text.is_empty())
	assert_eq(flame.max_stack, 1, "one flame at a time")
