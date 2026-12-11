extends TestCase
## Gear stamina stats (Ferocity: max stamina, Rage: stamina regen) as synced
## PlayerState values: the cap, regen, clamping, network round trip and the
## Equipment totals that set them. Hand-built params and items.

const DELTA := 1.0 / 60.0

var params: PlayerParams
var state: PlayerState


func before_each() -> void:
	params = PlayerParams.new()
	params.turn_speed = TAU
	params.max_stamina = 100.0
	params.stamina_regen_per_tick = 1.0
	params.stamina_regen_delay_ticks = 10
	params.block_regen_multiplier = 0.5
	params.dodge_stamina_cost = 30.0
	params.dodge_ticks = 20
	params.dodge_speed = 8.0
	params.max_air_dodges = 1
	state = PlayerState.new()
	state.stamina = params.max_stamina


func _steps(count: int) -> void:
	for i in count:
		state.step(Vector2.ZERO, 0, 0.0, true, params, DELTA)


func test_no_gear_uses_the_tuning() -> void:
	assert_almost(state.max_stamina(params), 100.0)
	assert_almost(state.stamina_regen_per_tick(params), 1.0)
	assert_almost(state.stamina_fraction(params), 1.0)


func test_gear_raises_the_stamina_cap() -> void:
	state.set_gear_stamina(12500, 0, params)
	assert_almost(state.max_stamina(params), 112.5)
	_steps(30)
	assert_almost(state.stamina, 112.5, 0.0001, "regenerates up to the new cap")
	_steps(30)
	assert_almost(state.stamina, 112.5, 0.0001, "and no further")
	assert_almost(state.stamina_fraction(params), 1.0)


func test_gear_speeds_up_regen() -> void:
	state.set_gear_stamina(0, 100, params)  # +10%
	assert_almost(state.stamina_regen_per_tick(params), 1.1)
	state.stamina = 50.0
	_steps(10)
	assert_almost(state.stamina, 61.0, 0.0001)


func test_blocking_regen_is_a_share_of_the_geared_regen() -> void:
	state.set_gear_stamina(0, 200, params)  # +20%
	state.stamina = 50.0
	for i in 10:
		state.step(Vector2.ZERO, PlayerState.BUTTON_BLOCK, 0.0, true, params, DELTA)
	assert_true(state.blocking)
	assert_almost(state.stamina, 50.0 + 10 * 1.2 * 0.5, 0.0001)


func test_losing_gear_drops_stamina_to_the_new_cap() -> void:
	state.set_gear_stamina(20000, 0, params)
	state.stamina = state.max_stamina(params)
	state.set_gear_stamina(5000, 0, params)
	assert_almost(state.stamina, 105.0)
	state.stamina = 80.0
	state.set_gear_stamina(0, 0, params)
	assert_almost(state.stamina, 80.0, 0.0001, "below the cap: unchanged")


func test_setting_gear_stamina_is_a_server_event_only_when_it_changes() -> void:
	var events := state.server_events
	state.set_gear_stamina(0, 0, params)
	assert_eq(state.server_events, events, "no change: not an event")
	state.set_gear_stamina(4000, 50, params)
	assert_eq(state.server_events, events + 1)
	state.set_gear_stamina(4000, 50, params)
	assert_eq(state.server_events, events + 1)


func test_revive_and_class_change_fill_to_the_geared_cap() -> void:
	state.set_gear_stamina(8000, 0, params)
	state.stamina = 10.0
	state.revive(params)
	assert_almost(state.stamina, 108.0)
	state.stamina = 10.0
	state.reset_for_class_change(params)
	assert_almost(state.stamina, 108.0)


func test_round_trips_through_to_array_and_is_compared() -> void:
	state.set_gear_stamina(16800, 120, params)
	var data := state.to_array()
	var packed: PackedInt32Array = data[34]
	assert_eq(packed[PlayerState.PACKED_WING_HEADER - 2], 16800)
	assert_eq(packed[PlayerState.PACKED_WING_HEADER - 1], 120)
	var copy := PlayerState.from_array(data)
	assert_eq(copy.gear_stamina_milli, 16800)
	assert_eq(copy.gear_regen_pm, 120)
	assert_true(copy.matches(state))
	copy.gear_stamina_milli = 16000
	assert_false(copy.matches(state), "max stamina bonus is compared")
	copy.gear_stamina_milli = 16800
	copy.gear_regen_pm = 0
	assert_false(copy.matches(state), "regen bonus is compared")


func test_view_array_leaves_them_out() -> void:
	state.set_gear_stamina(16800, 120, params)
	var view := PlayerState.from_array(state.view_array())
	assert_eq(view.gear_stamina_milli, 0)
	assert_eq(view.gear_regen_pm, 0)


# --- Equipment totals ---

func _db() -> ItemDatabase:
	var db := ItemDatabase.new()
	db.gear = GearScore.new()
	var def := ItemDatabase.ItemDef.new()
	def.id = "jerkin"
	def.name = "Jerkin"
	def.slot = "chest"
	def.primary_stat = "armor"
	def.primary_base = 30.0
	db.items["jerkin"] = def
	for pair in [["endurance", "max_stamina"], ["recovery", "stamina_regen_pct"]]:
		var affix := ItemDatabase.AffixDef.new()
		affix.id = pair[0]
		affix.stat = pair[1]
		db.affixes[affix.id] = affix
	return db


func _jerkin(stamina: float, regen: float) -> Item:
	var item := Item.new()
	item.item_id = "jerkin"
	item.rarity = "rare"
	item.gear_score = 120
	item.primary_value = 30.0
	item.affixes["endurance"] = stamina
	item.affixes["recovery"] = regen
	return item


func test_equipment_stats_give_the_synced_values() -> void:
	var db := _db()
	var worn := Equipment.new()
	assert_eq(worn.stats(db, {}).stamina_milli(), 0)
	assert_eq(worn.stats(db, {}).stamina_regen_pm(), 0)
	worn.equip("chest", _jerkin(9.6, 0.072))
	worn.equip("legs", _jerkin(5.0004, 0.03))
	var stats := worn.stats(db, {})
	assert_eq(stats.stamina_milli(), 14600, "9.6 + 5.0004, rounded to thousandths")
	assert_eq(stats.stamina_regen_pm(), 102, "7.2% + 3%")
	var lines := stats.summary_lines()
	assert_true("+15 max stamina" in lines, "shown: %s" % [lines])
	assert_true("+10.2% stamina regen" in lines, "shown: %s" % [lines])
