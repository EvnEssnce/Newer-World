extends TestCase
## The I panel's view of the bag: comparisons that include affixes, and the
## client-side type/class filters and sorts (InventoryPanel.bag_view).
## Hand-built ItemDatabase.

var db: ItemDatabase

const FIGHTER: PackedStringArray = ["broadsword", "spear"]
const JUGGERNAUT: PackedStringArray = ["halberd"]


func before_each() -> void:
	db = ItemDatabase.new()
	db.rarity_order = PackedStringArray(["common", "rare", "epic"])
	_def("sword", "weapon", "broadsword", "", "weapon_power")
	_def("halberd", "weapon", "halberd", "", "weapon_power")
	_def("cap", "head", "", "", "armor")
	_def("jerkin", "chest", "", "", "armor")
	_def("plumes", "wings", "", "fighter", "wing_power")
	var affix := ItemDatabase.AffixDef.new()
	affix.id = "vigor"
	affix.stat = "max_health"
	db.affixes["vigor"] = affix


func _def(id: String, slot: String, weapon_type: String, class_id: String, primary: String) -> void:
	var def := ItemDatabase.ItemDef.new()
	def.id = id
	def.name = id.capitalize()
	def.slot = slot
	def.weapon_type = weapon_type
	def.class_id = class_id
	def.primary_stat = primary
	def.primary_base = 100.0
	db.items[id] = def


func _item(id: String, gear_score: int, rarity: String = "common", primary: float = 20.0) -> Item:
	var item := Item.new()
	item.item_id = id
	item.rarity = rarity
	item.gear_score = gear_score
	item.primary_value = primary
	return item


func _ids(items: Array[Item]) -> Array:
	var ids := []
	for item in items:
		ids.append("%s%d" % [item.item_id, item.gear_score])
	return ids


func test_comparison_counts_affixes_not_only_the_primary_stat() -> void:
	var common := _item("jerkin", 120, "common", 30.0)
	var rare := _item("jerkin", 115, "rare", 28.0)
	rare.affixes["vigor"] = 42.0
	var changes := Item.stat_changes(rare.stat_totals(db), common.stat_totals(db))
	assert_eq(changes.keys(), ["armor", "max_health"], "primary first, then the affix stat")
	assert_almost(changes["armor"], -2.0, 0.001)
	assert_almost(changes["max_health"], 42.0, 0.001)
	# The other way round, the affix is a loss.
	var back := Item.stat_changes(common.stat_totals(db), rare.stat_totals(db))
	assert_almost(back["max_health"], -42.0, 0.001)


func test_tiny_changes_are_left_out_and_signs_read_right() -> void:
	var changes := Item.stat_changes({"armor": 30.2, "crit_chance": 0.0301},
			{"armor": 30.0, "crit_chance": 0.03})
	assert_true(changes.is_empty(), "under half a point / 0.05%: not shown")
	assert_eq(Item.display_change("armor", -12.0), "-12 armor")
	assert_eq(Item.display_change("max_health", 42.0), "+42 max health")
	assert_eq(Item.display_change("crit_chance", -0.015), "-1.5% crit chance")
	# A reduction stat reads as less cost when it grows.
	assert_eq(Item.display_change("block_stamina_reduction", 0.06), "-6.0% stamina cost of blocked hits")
	assert_eq(Item.display_change("block_stamina_reduction", -0.06), "+6.0% stamina cost of blocked hits")


func test_armor_fits_every_class_weapons_and_wings_only_theirs() -> void:
	assert_true(InventoryPanel.fits_class(db.items["cap"], "juggernaut", JUGGERNAUT))
	assert_true(InventoryPanel.fits_class(db.items["sword"], "fighter", FIGHTER))
	assert_false(InventoryPanel.fits_class(db.items["sword"], "juggernaut", JUGGERNAUT))
	assert_true(InventoryPanel.fits_class(db.items["plumes"], "fighter", FIGHTER))
	assert_false(InventoryPanel.fits_class(db.items["plumes"], "juggernaut", JUGGERNAUT))


func test_filters_by_type_and_class_newest_first() -> void:
	var bag: Array[Item] = [_item("cap", 101), _item("sword", 102), _item("halberd", 103),
			_item("plumes", 104), _item("cap", 105)]
	var classes := {"fighter": FIGHTER, "juggernaut": JUGGERNAUT}
	var newest := InventoryPanel.Sort.NEWEST
	assert_eq(_ids(InventoryPanel.bag_view(bag, db, "", "", classes, newest)),
			["cap105", "plumes104", "halberd103", "sword102", "cap101"])
	assert_eq(_ids(InventoryPanel.bag_view(bag, db, "head", "", classes, newest)),
			["cap105", "cap101"])
	assert_eq(_ids(InventoryPanel.bag_view(bag, db, "", "juggernaut", classes, newest)),
			["cap105", "halberd103", "cap101"])
	assert_eq(_ids(InventoryPanel.bag_view(bag, db, "weapon", "fighter", classes, newest)),
			["sword102"])
	assert_eq(bag.size(), 5, "the bag itself is untouched")


func test_sorts_by_type_gear_score_and_rarity() -> void:
	var bag: Array[Item] = [_item("jerkin", 110, "rare"), _item("sword", 120),
			_item("cap", 130, "epic"), _item("cap", 100, "rare"), _item("sword", 140)]
	assert_eq(_ids(InventoryPanel.bag_view(bag, db, "", "", {}, InventoryPanel.Sort.TYPE)),
			["sword140", "sword120", "cap130", "cap100", "jerkin110"])
	assert_eq(_ids(InventoryPanel.bag_view(bag, db, "", "", {}, InventoryPanel.Sort.GEAR_SCORE)),
			["sword140", "cap130", "sword120", "jerkin110", "cap100"])
	assert_eq(_ids(InventoryPanel.bag_view(bag, db, "", "", {}, InventoryPanel.Sort.RARITY)),
			["cap130", "jerkin110", "cap100", "sword140", "sword120"])


func test_bag_cards_share_the_width_equally() -> void:
	# 1080p: 1532 px inside the window; the equipped column takes 383, the gap 10
	# and the scroll bar's room 14, so the bag has 1125 px for two columns.
	var width := InventoryPanel.card_width(1125.0, 2, 6.0)
	assert_almost(width, 559.0)
	assert_true(width * 2 + 6 <= 1125.0, "two cards and the gap fit")
	assert_almost(InventoryPanel.card_width(361.0, 1, 6.0), 361.0)  # one column: all of it
	assert_almost(InventoryPanel.card_width(100.0, 0, 6.0), 100.0)  # no columns counts as one
	assert_almost(InventoryPanel.card_width(10.0, 4, 6.0), 1.0)  # never below a pixel


func test_equipped_column_is_a_quarter_never_too_narrow() -> void:
	assert_almost(InventoryPanel.equipped_width(1532.0), 383.0)  # 1080p: a quarter
	# 1280 x 720 at UI scale 1.5: 785 px inside; a quarter (196) is too narrow.
	assert_almost(InventoryPanel.equipped_width(785.0), InventoryPanel.EQUIPPED_MIN_WIDTH)
	assert_almost(InventoryPanel.equipped_width(2000.0), 500.0)


func test_bag_has_two_columns_at_most() -> void:
	assert_eq(InventoryPanel.bag_columns(1125.0), 2, "1080p: two")
	assert_eq(InventoryPanel.bag_columns(5000.0), 2, "never more than two")
	assert_eq(InventoryPanel.bag_columns(800.0), 2)
	assert_eq(InventoryPanel.bag_columns(521.0), 1, "720p at UI scale 1.5: one")
	assert_eq(InventoryPanel.bag_columns(100.0), 1, "never fewer than one")


func test_the_bag_splits_into_four_sections_keeping_the_order() -> void:
	_def("ore", "resource", "", "", "")
	_def("brand", "resource", "", "", "")
	db.items["brand"].quest = true
	var bag: Array[Item] = [_item("cap", 1), _item("brand", 2), _item("sword", 3), _item("ore", 4),
			_item("plumes", 5), _item("gone", 6), _item("halberd", 7), _item("jerkin", 8)]
	var sections := InventoryPanel.by_section(bag, db)
	assert_eq(sections.size(), InventoryPanel.SECTION_NAMES.size())
	var ids := func(section: int) -> Array:
		return sections[section].map(func(item: Item) -> String: return item.item_id)
	assert_eq(ids.call(InventoryPanel.Section.RESOURCES), ["ore"])
	assert_eq(ids.call(InventoryPanel.Section.WEAPONS), ["sword", "halberd"])
	assert_eq(ids.call(InventoryPanel.Section.ARMOR), ["cap", "plumes", "jerkin"], "wings go with armor")
	assert_eq(ids.call(InventoryPanel.Section.OTHER), ["brand", "gone"], "quest items, and unknown ones")


func test_every_real_item_has_the_section_its_kind_says() -> void:
	var real := ItemDatabase.current()
	for id in real.items:
		var def: ItemDatabase.ItemDef = real.items[id]
		var expected := InventoryPanel.Section.ARMOR
		if def.quest:
			expected = InventoryPanel.Section.OTHER
		elif def.slot in ["resource", "weapon"]:
			expected = InventoryPanel.Section.RESOURCES if def.slot == "resource" else InventoryPanel.Section.WEAPONS
		assert_eq(InventoryPanel.section_of(def), expected, id)


func _slot_for(id: String, wanted: String, worn: Equipment, in_hand := 0) -> String:
	return InventoryPanel.equip_slot_for(db.items[id], wanted, FIGHTER, worn, in_hand)


func test_a_double_click_or_drop_finds_the_right_slot() -> void:
	_def("axes", "weapon", "dual_axes", "", "weapon_power")
	var worn := Equipment.new()
	assert_eq(_slot_for("cap", "", worn), "head", "armor goes in its own slot")
	assert_eq(_slot_for("cap", "chest", worn), "head", "wherever it's dropped")
	assert_eq(_slot_for("sword", "weapon_2", worn), "weapon_1", "a loadout weapon in its type's slot")
	assert_eq(_slot_for("axes", "weapon_2", worn), "weapon_2", "another weapon in the slot asked for")
	worn.equip("weapon_1", _item("sword", 120))
	assert_eq(_slot_for("axes", "", worn), "weapon_2", "double-click: the empty weapon slot first")
	worn.equip("weapon_2", _item("sword", 120))
	assert_eq(_slot_for("axes", "", worn, 1), "weapon_2", "none empty: the weapon in your hand")
	assert_eq(_slot_for("axes", "head", worn, 0), "weapon_1", "dropped on armor: same as a double-click")


func test_changed_slots_name_what_was_put_on_swapped_or_taken_off() -> void:
	var before := Equipment.new()
	before.equip("head", _item("cap", 120))
	before.equip("chest", _item("jerkin", 120))
	var after := Equipment.from_dict(before.to_dict())
	assert_eq(InventoryPanel.changed_slots(before, after), PackedStringArray(), "a copy is the same gear")
	after.unequip("head")
	after.equip("chest", _item("jerkin", 130))
	after.equip("wings", _item("plumes", 120))
	assert_eq(InventoryPanel.changed_slots(before, after), PackedStringArray(["head", "chest", "wings"]))
