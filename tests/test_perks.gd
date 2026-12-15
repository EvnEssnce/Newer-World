extends TestCase
## Gear perks: PerkDefs (validation, the roll by rarity and slot), perks on
## rolled items, Item round trips, Equipment's perk lists, the effects' maths
## and unknown perks cleared from saves. Hand-built definitions, plus one
## check that data/perks.cfg is consistent.

var db: ItemDatabase
var rng: RandomNumberGenerator


func before_each() -> void:
	db = ItemDatabase.new()
	db.rarity_order = ["common", "rare", "epic", "legendary"]
	for id in db.rarity_order:
		var r := ItemDatabase.RarityDef.new()
		r.id = id
		r.name = id.capitalize()
		db.rarities[id] = r
	_item("sword", "weapon", "broadsword", "weapon_power")
	_item("cap", "head", "", "armor")
	_item("vest", "chest", "", "armor")
	_item("ore", "resource", "", "")
	db.items["ore"].max_stack = 50
	db.perks = _perks()
	rng = RandomNumberGenerator.new()
	rng.seed = 777


func _item(id: String, slot: String, weapon_type: String, primary: String) -> void:
	var item := ItemDatabase.ItemDef.new()
	item.id = id
	item.name = id.capitalize()
	item.slot = slot
	item.weapon_type = weapon_type
	item.primary_stat = primary
	item.primary_base = 20.0
	db.items[id] = item


func _perk(defs: PerkDefs, id: String, slots: PackedStringArray, built := true) -> PerkDefs.PerkDef:
	var perk := PerkDefs.PerkDef.new()
	perk.id = id
	perk.name = id.capitalize()
	perk.slots = slots
	perk.built = built
	perk.description = "Does {amount_pct} below {threshold_pct} for {duration} s ({amount})."
	perk.amount = 0.1
	perk.threshold = 0.3
	perk.duration = 1.0
	defs.perks[id] = perk
	return perk


func _perks() -> PerkDefs:
	var defs := PerkDefs.new()
	defs.chances = {"common": 0.0, "rare": 0.5, "epic": 0.75, "legendary": 1.0}
	_perk(defs, "executioner", ["weapon"])
	_perk(defs, "hamstringer", ["weapon"])
	_perk(defs, "quickened", ["weapon"], false)
	_perk(defs, "foragers_eye", ["head"])
	_perk(defs, "splinters", ["chest"])
	return defs


# --- PerkDefs ---

func test_real_perk_data_is_consistent() -> void:
	var real := PerkDefs.from_tuning()
	assert_false(real.perks.is_empty(), "data/perks.cfg has perks")
	var statuses := PackedStringArray()
	var status_defs := StatusDefs.from_tuning()
	for perk: PerkDefs.PerkDef in real.perks.values():
		if not perk.status.is_empty():
			assert_true(status_defs.index_of(perk.status) >= 0,
					"perk %s's status %s exists" % [perk.id, perk.status])
			statuses.append(perk.status)
	assert_eq(real.validate(ItemDatabase.from_tuning().rarity_order, statuses), PackedStringArray())


func test_hand_built_perks_validate() -> void:
	assert_eq(db.perks.validate(db.rarity_order), PackedStringArray())


func test_validate_catches_problems() -> void:
	var defs := _perks()
	defs.chances["mythic"] = 1.5
	_perk(defs, "made_up", ["boots"])
	defs.perks["splinters"].threshold = 2.0
	defs.perks["splinters"].description = "{nope}"
	var problems := defs.validate(db.rarity_order)
	# chance out of range, unknown rarity, unknown slot, built but not
	# implemented, threshold, placeholder
	assert_eq(problems.size(), 6, str(problems))


func test_text_fills_in_numbers() -> void:
	var perk: PerkDefs.PerkDef = db.perks.get_perk("executioner")
	assert_eq(perk.text(), "Does 10% below 30% for 1 s (0.1).")
	assert_eq(db.perks.line("executioner"), "Executioner: " + perk.text())
	assert_eq(db.perks.line("nope"), "")


func test_pool_leaves_out_unbuilt_perks_and_other_slots() -> void:
	var ids := []
	for perk in db.perks.pool_for("weapon"):
		ids.append(perk.id)
	assert_eq(ids, ["executioner", "hamstringer"])
	assert_eq(db.perks.pool_for("legs").size(), 0)


func test_roll_chance_follows_rarity() -> void:
	var counts := {"common": 0, "rare": 0, "epic": 0, "legendary": 0}
	for rarity: String in counts:
		for i in 4000:
			if not db.perks.roll("weapon", rarity, rng).is_empty():
				counts[rarity] += 1
	assert_eq(counts["common"], 0)
	assert_almost(counts["rare"] / 4000.0, 0.5, 0.03)
	assert_almost(counts["epic"] / 4000.0, 0.75, 0.03)
	assert_eq(counts["legendary"], 4000)


func test_roll_uses_the_slot_pool() -> void:
	for i in 500:
		assert_true(db.perks.roll("weapon", "legendary", rng) in ["executioner", "hamstringer"])
		assert_eq(db.perks.roll("head", "legendary", rng), "foragers_eye")
		assert_eq(db.perks.roll("legs", "legendary", rng), "", "no pool, no perk")


func test_roll_draws_nothing_without_a_chance() -> void:
	var state := rng.state
	assert_eq(db.perks.roll("weapon", "common", rng), "")
	assert_eq(db.perks.roll("legs", "legendary", rng), "")
	assert_eq(rng.state, state)


# --- Rolled items ---

func test_roll_item_gives_at_most_one_perk_by_slot() -> void:
	var seen := {}
	for i in 300:
		var item := LootRoller.roll_item(db.items["sword"], "legendary", 120, db, rng)
		assert_true(item.perk in ["executioner", "hamstringer"])
		seen[item.perk] = true
		assert_eq(LootRoller.roll_item(db.items["cap"], "common", 120, db, rng).perk, "")
	assert_eq(seen.size(), 2, "both weapon perks roll")


func test_roll_item_draws_nothing_more_without_a_perk_chance() -> void:
	var without := ItemDatabase.new()
	without.rarity_order = db.rarity_order
	without.rarities = db.rarities
	without.items = db.items
	for rarity in ["common", "legendary"]:
		var a := RandomNumberGenerator.new()
		a.seed = 99
		var b := RandomNumberGenerator.new()
		b.seed = 99
		LootRoller.roll_item(db.items["sword"], rarity, 120, db, a)
		LootRoller.roll_item(db.items["sword"], rarity, 120, without, b)
		if rarity == "common":
			assert_eq(a.state, b.state, "no perk chance: the same draws as without perks")
		else:
			assert_true(a.state != b.state, "a perk roll draws after the item")


func test_roll_item_perk_is_deterministic_with_a_seed() -> void:
	var a := RandomNumberGenerator.new()
	a.seed = 5
	var b := RandomNumberGenerator.new()
	b.seed = 5
	for i in 50:
		assert_eq(LootRoller.roll_item(db.items["sword"], "rare", 120, db, a).perk,
				LootRoller.roll_item(db.items["sword"], "rare", 120, db, b).perk)


func test_item_round_trip_with_and_without_a_perk() -> void:
	var item := LootRoller.roll_item(db.items["cap"], "legendary", 120, db, rng)
	assert_eq(item.perk, "foragers_eye")
	var back := Item.from_dict(item.to_dict())
	assert_eq(back.perk, "foragers_eye")
	var plain := LootRoller.roll_item(db.items["cap"], "common", 120, db, rng)
	assert_false(plain.to_dict().has("perk"), "no key without a perk (older dicts compare the same)")
	assert_eq(Item.from_dict(plain.to_dict()).perk, "")
	assert_eq(Item.from_dict({"item": "cap", "rarity": "rare", "gs": 110}).perk, "", "an old dict")


func test_stat_lines_end_with_the_perk() -> void:
	var item := LootRoller.roll_item(db.items["cap"], "legendary", 120, db, rng)
	var lines := item.stat_lines(db)
	assert_eq(lines[lines.size() - 1], "Perk · " + db.perks.line("foragers_eye"))
	item.perk = "gone"
	assert_eq(item.perk_line(db), "")


# --- Equipment ---

func test_equipment_lists_perks_weapons_by_type() -> void:
	var equipment := Equipment.new()
	var sword := LootRoller.roll_item(db.items["sword"], "legendary", 120, db, rng)
	sword.perk = "executioner"
	var cap := LootRoller.roll_item(db.items["cap"], "legendary", 120, db, rng)
	var vest := LootRoller.roll_item(db.items["vest"], "rare", 120, db, rng)
	vest.perk = "unknown_perk"
	equipment.equip("weapon_1", sword)
	equipment.equip("head", cap)
	equipment.equip("chest", vest)
	var stats := equipment.stats(db, {})
	assert_eq(stats.weapon_perk("broadsword"), "executioner")
	assert_eq(stats.weapon_perk("spear"), "")
	assert_true(stats.has_perk("foragers_eye"))
	assert_false(stats.has_perk("executioner"), "a weapon perk follows its weapon, not the list")
	assert_false(stats.has_perk("unknown_perk"), "unknown perks do nothing")
	assert_true("Perk: Foragers Eye" in stats.summary_lines())


# --- Effect maths ---

func test_execute_multiplier() -> void:
	assert_almost(PerkDefs.execute_multiplier(0.1, 0.3, 0.29), 1.1)
	assert_almost(PerkDefs.execute_multiplier(0.1, 0.3, 0.3), 1.0)
	assert_almost(PerkDefs.execute_multiplier(0.1, 0.3, 1.0), 1.0)


func test_gather_multiplier() -> void:
	assert_almost(PerkDefs.gather_multiplier(0.1), 0.9)
	assert_almost(PerkDefs.gather_multiplier(1.5), 0.0)
	assert_almost(PerkDefs.gather_multiplier(0.0), 1.0)


func test_splinter_damage_and_evade_heal() -> void:
	assert_almost(PerkDefs.splinter_damage(0.1, 80.0), 8.0)
	assert_almost(PerkDefs.splinter_damage(0.1, -5.0), 0.0)
	assert_almost(PerkDefs.evade_heal(0.02, 1000.0), 20.0)


# --- Saves ---

func test_unknown_perk_cleared_on_load_item_kept() -> void:
	var save := CharacterSave.new()
	var known := LootRoller.roll_item(db.items["cap"], "legendary", 120, db, rng)
	var odd := LootRoller.roll_item(db.items["sword"], "legendary", 120, db, rng)
	odd.perk = "retired_perk"
	var worn := LootRoller.roll_item(db.items["vest"], "legendary", 120, db, rng)
	worn.perk = "another_gone"
	save.inventory = {"items": [known.to_dict(), odd.to_dict()]}
	save.equipment = {"chest": worn.to_dict()}
	var dropped := save.drop_unknown_perks(db)
	assert_eq(dropped, PackedStringArray(["retired_perk", "another_gone"]))
	assert_eq(save.inventory["items"].size(), 2, "items kept")
	assert_eq(save.inventory["items"][0]["perk"], "foragers_eye")
	assert_false(save.inventory["items"][1].has("perk"))
	assert_false(save.equipment["chest"].has("perk"))
	assert_eq(save.make_equipment().get_item("chest").perk, "")
