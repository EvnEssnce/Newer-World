extends TestCase
## The Forge's side window (ForgeResources.rows / refined_ids_of): every
## resource in the bag once, with its total count, raw then refined, by tier.
## Data built by hand.

var db: ItemDatabase


func before_each() -> void:
	db = ItemDatabase.new()
	_resource("ore", "Ore", 1)
	_resource("log", "Log", 1)
	_resource("gloom_ore", "Gloom Ore", 2)
	_resource("ingot", "Ingot", 1)
	_resource("gloom_ingot", "Gloom Ingot", 2)
	var cap := ItemDatabase.ItemDef.new()
	cap.id = "cap"
	cap.name = "Cap"
	cap.slot = "head"
	db.items["cap"] = cap


func _resource(id: String, display_name: String, tier: int) -> void:
	var def := ItemDatabase.ItemDef.new()
	def.id = id
	def.name = display_name
	def.slot = "resource"
	def.max_stack = 10
	def.tier = tier
	db.items[id] = def


func _bag(entries: Array) -> Inventory:
	var bag := Inventory.new(40)
	for entry: Array in entries:
		if entry[0] == "cap":
			var item := Item.new()
			item.item_id = "cap"
			item.rarity = "common"
			bag.items.append(item)
		else:
			bag.items.append(Item.resource(entry[0], entry[1]))
	return bag


func _ids(rows: Array) -> Array:
	return rows.map(func(row: Dictionary) -> String: return row["id"])


func test_raw_first_then_refined_each_by_tier_then_name() -> void:
	var bag := _bag([["gloom_ingot", 1], ["ingot", 2], ["gloom_ore", 3], ["ore", 4], ["log", 5]])
	var rows := ForgeResources.rows(bag, db, {"ingot": true, "gloom_ingot": true})
	assert_eq(_ids(rows), ["log", "ore", "gloom_ore", "ingot", "gloom_ingot"])
	assert_false(rows[0]["refined"])
	assert_true(rows[3]["refined"])
	assert_eq(rows[2]["tier"], 2)


func test_stacks_add_up_and_gear_is_left_out() -> void:
	var bag := _bag([["ore", 10], ["cap", 0], ["ore", 10], ["ore", 3]])
	var rows := ForgeResources.rows(bag, db, {})
	assert_eq(_ids(rows), ["ore"], "one row per resource, no gear")
	assert_eq(rows[0]["count"], 23)
	assert_eq(rows[0]["name"], "Ore")


func test_empty_bag_has_no_rows() -> void:
	assert_eq(ForgeResources.rows(_bag([]), db, {}).size(), 0)
	assert_eq(ForgeResources.rows(_bag([["unknown", 2]]), db, {}).size(), 0, "unknown ids skipped")


func test_refined_ids_are_refining_outputs() -> void:
	var defs := RecipeDefs.new()
	var ingot := defs.add_recipe("ingot", "smelting", "forge")
	ingot.output = "ingot"
	var cap := defs.add_recipe("cap", "armoring", "forge")
	cap.output_kind = RecipeDefs.OUTPUT_GEAR
	cap.output = "cap"
	assert_eq(ForgeResources.refined_ids_of(defs).keys(), ["ingot"])
