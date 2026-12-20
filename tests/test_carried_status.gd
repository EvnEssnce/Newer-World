extends TestCase
## A status a carried item keeps on its holder (CarriedStatus; items.cfg
## carry_status: the Frozen Heartcore's Heavy Cold): which statuses a bag
## wants, when the server applies, refreshes or removes one, and the real
## heartcore's data.

const CARRY := {"heartcore": "heavy_cold", "ember": "warm", "other": ""}


func test_carried_status_ids() -> void:
	var ids := CarriedStatus.carried_status_ids(CARRY)
	assert_eq(ids.size(), 2)
	assert_true(ids.has("heavy_cold") and ids.has("warm"))
	assert_eq(CarriedStatus.carried_status_ids({}).size(), 0)


func test_wanted_from_the_bag() -> void:
	assert_eq(CarriedStatus.wanted(PackedStringArray(["ore", "heartcore"]), CARRY),
			PackedStringArray(["heavy_cold"]))
	assert_eq(CarriedStatus.wanted(PackedStringArray(["heartcore", "heartcore"]), CARRY).size(), 1,
			"two stacks: one status")
	assert_eq(CarriedStatus.wanted(PackedStringArray(["ore", "other"]), CARRY).size(), 0)
	assert_eq(CarriedStatus.wanted(PackedStringArray(), CARRY).size(), 0, "an empty bag")


func test_applied_when_missing_and_refreshed_at_half() -> void:
	assert_eq(CarriedStatus.action(true, false, 0, 600, false), CarriedStatus.APPLY, "picked up")
	assert_eq(CarriedStatus.action(true, true, 600, 600, false), CarriedStatus.NONE, "fresh")
	assert_eq(CarriedStatus.action(true, true, 300, 600, false), CarriedStatus.NONE, "half left")
	assert_eq(CarriedStatus.action(true, true, 299, 600, false), CarriedStatus.APPLY,
			"under half: refreshed (one server event every half duration)")


func test_removed_when_the_item_leaves() -> void:
	assert_eq(CarriedStatus.action(false, true, 400, 600, false), CarriedStatus.REMOVE)
	assert_eq(CarriedStatus.action(false, false, 0, 600, false), CarriedStatus.NONE)


func test_nothing_while_dead() -> void:
	assert_eq(CarriedStatus.action(true, false, 0, 600, true), CarriedStatus.NONE,
			"comes back after the revive")
	assert_eq(CarriedStatus.action(false, true, 10, 600, true), CarriedStatus.NONE)


func test_the_real_heartcore_slows_and_is_a_quest_item() -> void:
	var db := ItemDatabase.current()
	var heartcore: ItemDatabase.ItemDef = db.items.get("frozen_heartcore")
	assert_true(heartcore != null, "items.cfg has frozen_heartcore")
	if heartcore == null:
		return
	assert_true(heartcore.quest, "a quest item: can't be dropped, traded or salvaged")
	assert_eq(db.carry_statuses().get("frozen_heartcore"), "heavy_cold")
	var defs := StatusDefs.current()
	var status := defs.get_def(defs.index_of(heartcore.carry_status))
	assert_true(status != null, "the status exists")
	assert_eq(status.affects, "sim", "a slow is sim state (predicted)")
	var p := StatusEffects.new()
	p.apply(defs, defs.index_of("heavy_cold"))
	assert_true(p.move_multiplier(defs) < 1.0, "it slows")
	assert_true(p.move_multiplier(defs) > 0.3, "but not to a crawl")
