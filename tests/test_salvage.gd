extends TestCase
## Salvage (SalvageRules): the yield from a gear item's recipe by rarity,
## rounding and the main-material floor, the no-recipe fallback by tier,
## refusals (not in the bag, resources, no recipe, full bag) and all-or-nothing.
## Data is built by hand, except the real-data check.

var db: ItemDatabase
var defs: RecipeDefs


func before_each() -> void:
	db = ItemDatabase.new()
	_resource("ingot", "Ingot", 10)
	_resource("plank", "Plank", 10)
	_resource("linen", "Linen", 10)
	_resource("weave", "Weave", 10)
	_gear_def("sword", "Sword", "weapon", 1)
	_gear_def("blade", "Blade", "weapon", 2)
	_gear_def("plumes", "Plumes", "wings", 1)
	_gear_def("halo", "Halo", "wings", 3)
	for rarity in ["common", "rare", "epic", "legendary"]:
		var def := ItemDatabase.RarityDef.new()
		def.id = rarity
		def.name = rarity.capitalize()
		db.rarities[rarity] = def
		db.rarity_order.append(rarity)
	defs = RecipeDefs.new()
	defs.add_station("forge", "Forge")
	_recipe("sword", {"ingot": 6, "plank": 2, "linen": 1})
	_recipe("blade", {"weave": 4, "ingot": 4})
	defs.salvage_fraction = 0.3
	defs.salvage_rarity_multipliers = {"common": 1.0, "rare": 1.25, "epic": 1.5, "legendary": 2.0}
	defs.salvage_min_main = 1
	defs.salvage_fallbacks = {1: {"linen": 5, "ingot": 2}}


func _resource(id: String, display_name: String, stack: int) -> void:
	var def := ItemDatabase.ItemDef.new()
	def.id = id
	def.name = display_name
	def.slot = "resource"
	def.max_stack = stack
	db.items[id] = def


func _gear_def(id: String, display_name: String, slot: String, tier: int) -> void:
	var def := ItemDatabase.ItemDef.new()
	def.id = id
	def.name = display_name
	def.slot = slot
	def.tier = tier
	db.items[id] = def


func _recipe(output: String, inputs: Dictionary) -> void:
	var recipe := defs.add_recipe(output, "weaponsmithing", "forge")
	recipe.output_kind = RecipeDefs.OUTPUT_GEAR
	recipe.output = output
	for item_id: String in inputs:
		recipe.inputs[item_id] = inputs[item_id]


func _gear(item_id: String, rarity: String = "common") -> Item:
	var item := Item.new()
	item.item_id = item_id
	item.rarity = rarity
	item.gear_score = 120
	return item


func _bag_with(item: Item, slots: int = 10) -> Inventory:
	var bag := Inventory.new(slots)
	bag.add(item)
	return bag


# --- Yield ---

func test_common_yield_rounds_down_and_keeps_the_main_material() -> void:
	# 6 × 0.3 = 1.8 → 1; 2 × 0.3 = 0.6 → 0; 1 × 0.3 → 0.
	assert_eq(SalvageRules.yield_of(_gear("sword"), db, defs), {"ingot": 1})


func test_rarity_raises_the_yield() -> void:
	assert_eq(SalvageRules.yield_of(_gear("sword", "rare"), db, defs), {"ingot": 2})  # 2.25
	assert_eq(SalvageRules.yield_of(_gear("sword", "epic"), db, defs), {"ingot": 2})  # 2.7
	# 3.6 → 3, 1.2 → 1, 0.6 → 0.
	assert_eq(SalvageRules.yield_of(_gear("sword", "legendary"), db, defs), {"ingot": 3, "plank": 1})


func test_unknown_rarity_counts_as_one() -> void:
	assert_eq(SalvageRules.yield_of(_gear("sword", "mythic"), db, defs), {"ingot": 1})


func test_exact_products_are_not_lost_to_float_error() -> void:
	defs.salvage_fraction = 0.5
	# 6 × 0.5 = 3 exactly; 10 × 0.3 below would be 2.9999... without the slack.
	assert_eq(SalvageRules.yield_of(_gear("sword"), db, defs), {"ingot": 3, "plank": 1})
	_recipe("halo", {"ingot": 10})
	defs.salvage_fraction = 0.3
	assert_eq(SalvageRules.yield_of(_gear("halo"), db, defs), {"ingot": 3})


func test_main_material_floor_and_a_tie_takes_the_first() -> void:
	# Blade: weave 4, ingot 4 → 1.2 → 1 each at common.
	assert_eq(SalvageRules.yield_of(_gear("blade"), db, defs), {"weave": 1, "ingot": 1})
	defs.salvage_fraction = 0.1  # 0.4 → 0: only the main (first on a tie) is promised
	assert_eq(SalvageRules.yield_of(_gear("blade"), db, defs), {"weave": 1})
	defs.salvage_min_main = 0
	assert_eq(SalvageRules.yield_of(_gear("blade"), db, defs), {})


func test_no_recipe_uses_the_tier_fallback() -> void:
	# Plumes (tier 1): linen 5 → 1, ingot 2 → 0.
	assert_eq(SalvageRules.yield_of(_gear("plumes"), db, defs), {"linen": 1})
	assert_eq(SalvageRules.yield_of(_gear("plumes", "legendary"), db, defs), {"linen": 3, "ingot": 1})
	# Halo (tier 3) has neither a recipe nor a fallback.
	assert_eq(SalvageRules.yield_of(_gear("halo"), db, defs), {})
	var bag := _bag_with(_gear("halo"))
	assert_eq(SalvageRules.check(1, bag, db, defs), "Halo can't be salvaged.")


func test_yield_text() -> void:
	var text := SalvageRules.yield_text({"ingot": 3, "plank": 1}, db)
	assert_eq(text, "+3 Ingot, +1 Plank")


# --- Refusals ---

func test_resources_are_refused() -> void:
	var bag := Inventory.new(5)
	bag.add_stack("ingot", 5, 10)
	assert_eq(SalvageRules.yield_of(bag.items[0], db, defs), {})
	assert_eq(SalvageRules.check(bag.items[0].uid, bag, db, defs), "Only gear can be salvaged.")


func test_only_bag_items_can_be_salvaged() -> void:
	# Equipped gear lives in Equipment, not the bag: its uid isn't found.
	var bag := _bag_with(_gear("sword"))
	assert_eq(SalvageRules.check(99, bag, db, defs), "That item isn't in your bag.")
	assert_eq(bag.items.size(), 1)


func test_salvaged_slot_counts_as_room() -> void:
	# A full one-slot bag: the sword's slot takes the ingot.
	var bag := _bag_with(_gear("sword"), 1)
	var gained: Array[Item] = []
	assert_eq(SalvageRules.apply(1, bag, db, defs, gained), "")
	assert_eq(bag.items.size(), 1)
	assert_eq(bag.count_of("ingot"), 1)
	assert_eq(gained.size(), 1)
	assert_eq(gained[0].item_id, "ingot")
	assert_eq(gained[0].count, 1)


func test_full_bag_refuses_and_changes_nothing() -> void:
	# A legendary sword gives ingot and plank: two new stacks, one freed slot.
	var bag := Inventory.new(2)
	bag.add(_gear("sword", "legendary"))
	bag.add(_gear("blade"))
	var before := bag.to_dict()
	var gained: Array[Item] = []
	assert_eq(SalvageRules.apply(1, bag, db, defs, gained), "Your inventory is full.")
	assert_eq(bag.to_dict(), before, "unchanged")
	assert_true(gained.is_empty())


func test_existing_stacks_take_the_yield() -> void:
	var bag := Inventory.new(3)
	bag.add(_gear("sword", "legendary"))
	bag.add_stack("ingot", 4, 10)
	bag.add_stack("plank", 9, 10)
	assert_eq(SalvageRules.apply(1, bag, db, defs), "")
	assert_eq(bag.count_of("ingot"), 7)
	assert_eq(bag.count_of("plank"), 10)
	assert_eq(bag.items.size(), 2, "the sword's slot is free")
	assert_eq(bag.get_item(1), null)


# --- Data ---

func test_validate_checks_the_salvage_section() -> void:
	var base := defs._validate_salvage(db)
	assert_eq(base, PackedStringArray())
	defs.salvage_fraction = 1.5
	defs.salvage_min_main = -1
	defs.salvage_rarity_multipliers["mythic"] = 2.0
	defs.salvage_fallbacks[2] = {"sword": 1, "nothing": 2, "linen": 0}
	# fraction, min_main, rarity, sword not a resource, unknown item, count 0
	var problems := defs._validate_salvage(db)
	assert_eq(problems.size(), 6, "\n".join(problems))


func test_every_real_gear_item_salvages_into_something() -> void:
	var real_db := ItemDatabase.from_tuning()
	var real := RecipeDefs.from_tuning()
	assert_true(real.salvage_fraction > 0.0, "the [salvage] section loads")
	for item_id: String in real_db.items:
		var def: ItemDatabase.ItemDef = real_db.items[item_id]
		if def.is_resource():
			continue
		var item := _gear(item_id)
		var gives := SalvageRules.yield_of(item, real_db, real)
		assert_false(gives.is_empty(), "%s salvages into something" % item_id)
		for given: String in gives:
			assert_true(real_db.items[given].is_resource(), "%s gives resources only" % item_id)
