extends TestCase
## The glide of level 3 (Kindled) wings: PlayerState decides when (holding jump
## while falling, the wing level, one budget per time in the air, a cooldown
## after landing), PlayerMovement flies it. Also the wing level itself and how
## Kindled wings stay out of drops until the story gives them. Fixed params.

const JUMP := PlayerState.BUTTON_JUMP
const DELTA := 1.0 / 60.0

var params: PlayerParams
var state: PlayerState
var root: int


func before_each() -> void:
	params = PlayerParams.new()
	params.move_speed = 6.0
	params.air_acceleration = 12.0
	params.gravity = 18.0
	params.jump_velocity = 5.5
	params.max_stamina = 100.0
	params.dodge_ticks = 20
	params.dodge_stamina_cost = 10.0
	params.max_air_dodges = 1
	params.glide_min_wing_level = 3
	params.glide_speed = 8.0
	params.glide_acceleration = 14.0
	params.glide_fall_speed = 1.2
	params.glide_braking = 40.0
	params.glide_start_fall_speed = 1.0
	params.glide_ticks = 30
	params.glide_cooldown_ticks = 10
	params.glide_in_combat = true
	var defs := StatusDefs.new()
	var def := StatusDef.new()
	def.id = "root"
	def.duration_ticks = 40
	def.max_stacks = 1
	def.category = StatusDef.CATEGORY_DEBUFF
	def.affects = StatusDef.AFFECTS_SIM
	def.stops_movement = true
	root = defs.add(def)
	params.statuses = defs
	state = PlayerState.new()
	state.stamina = params.max_stamina
	state.set_wing_level(3)


## One tick as PlayerMovement runs it. True if it glides.
func _tick(buttons: int, on_floor := false, vertical := -3.0) -> bool:
	state.step(Vector2.ZERO, buttons, 0.0, on_floor, params, DELTA)
	state.step_glide(buttons, on_floor, vertical, params)
	return state.gliding


func test_holding_jump_while_falling_glides() -> void:
	assert_false(_tick(JUMP, true), "not on the ground")
	assert_false(_tick(JUMP, false, 4.0), "not while rising")
	assert_false(_tick(JUMP, false, -0.5), "not before the fall starts")
	assert_true(_tick(JUMP, false, -1.0), "held through the top, now falling")
	assert_true(_tick(JUMP, false, -0.6), "a glide that began goes on")
	assert_false(_tick(0), "let go: falls")
	assert_true(_tick(JUMP), "pressed again in the same fall")


func test_only_with_level_3_wings() -> void:
	state.set_wing_level(2)
	assert_false(_tick(JUMP))
	state.set_wing_level(4)
	assert_true(_tick(JUMP), "better wings too")
	params.glide_min_wing_level = 0
	assert_false(_tick(JUMP), "0 turns gliding off")


func test_one_budget_per_time_in_the_air_then_a_cooldown() -> void:
	var glided := 0
	for i in 50:
		glided += 1 if _tick(JUMP) else 0
	assert_eq(glided, 30)
	_tick(0, true)
	assert_eq(state.glide_spent, 0, "landing gives the time back")
	assert_eq(state.glide_cooldown, 9, "after the cooldown (this tick counted)")
	assert_false(_tick(JUMP), "not yet")
	for i in 9:
		_tick(0)
	assert_true(_tick(JUMP), "ready again")


func test_landing_without_a_glide_costs_nothing() -> void:
	_tick(0)
	_tick(0, true)
	assert_eq(state.glide_cooldown, 0)


func test_not_while_doing_or_suffering_something_else() -> void:
	state.apply_status(params, root)
	assert_false(_tick(JUMP), "rooted")
	state.cleanse(params)
	state.equip_left = 5
	assert_false(_tick(JUMP), "putting on gear")
	state.equip_left = 0
	state.attack_type = PlayerState.ATTACK_LIGHT
	state.attack_tick = 0
	assert_false(state.can_glide(false, -3.0, params), "attacking")
	state.attack_type = PlayerState.ATTACK_NONE
	state.attack_tick = -1
	state.dodge_tick = 2
	assert_false(state.can_glide(false, -3.0, params), "rolling")
	state.dodge_tick = -1
	assert_true(state.can_glide(false, -3.0, params), "free again")
	state.gliding = true
	state.kill()
	assert_false(state.gliding, "dying ends it")
	assert_false(state.can_glide(false, -3.0, params))


func test_combat_can_forbid_it() -> void:
	state.combat_ticks = 100
	assert_true(_tick(JUMP), "allowed in combat by default")
	params.glide_in_combat = false
	assert_false(_tick(JUMP))


func test_a_double_jump_comes_first() -> void:
	state.set_air_jumps(1)
	_tick(0)
	assert_false(_tick(JUMP), "the fresh press is Second Wind's")
	assert_true(state.try_air_jump(false, params))
	assert_true(_tick(JUMP), "still held once it falls again: glide")


func test_wing_level_is_a_server_event() -> void:
	var events := state.server_events
	state.set_wing_level(3)
	assert_eq(state.server_events, events, "unchanged")
	state.set_wing_level(1)
	assert_eq(state.server_events, events + 1)


func test_survives_the_snapshot_round_trip() -> void:
	_tick(JUMP)
	state.glide_cooldown = 7
	var copy := PlayerState.from_array(state.to_array())
	assert_eq([copy.wing_level, copy.gliding, copy.glide_spent, copy.glide_cooldown], [3, true, 1, 7])
	assert_true(copy.matches(state))
	copy.glide_spent = 2
	assert_false(copy.matches(state), "compared after a snapshot")
	var view := PlayerState.from_array(state.view_array())
	assert_eq(view.wing_level, 3, "others see the wings' level")
	assert_true(view.gliding, "and the glide")
	assert_eq([view.glide_spent, view.glide_cooldown], [0, 0], "the rest is the owner's")


# --- PlayerMovement ---

## Steps a body in empty space, moving -Z. [distance flown, drop, speeds].
func _fly(ticks: int, buttons: int, level := 3, start_fall := 6.0) -> Dictionary:
	var body := CharacterBody3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(body)
	body.velocity = Vector3(0.0, -start_fall, -6.0)
	var s := PlayerState.new()
	s.stamina = params.max_stamina
	s.wing_level = level
	for i in ticks:
		PlayerMovement.step(body, s, Vector2(0, -1), buttons, 0.0, params, DELTA)
	var result := {"far": -body.position.z, "drop": -body.position.y, "velocity": body.velocity}
	body.free()
	return result


func test_a_glide_sinks_slowly_and_carries_far() -> void:
	params.glide_ticks = 120
	var flown := _fly(120, JUMP)
	assert_almost(flown["velocity"].y, -1.2, 0.001)
	assert_almost(flown["velocity"].z, -8.0, 0.001)
	assert_true(flown["far"] > 15.0, "%.1f m" % flown["far"])
	assert_true(flown["drop"] < 3.2, "%.1f m down" % flown["drop"])
	var fallen := _fly(120, JUMP, 2)
	assert_true(fallen["drop"] > 20.0, "without the wings it just falls")


func test_glide_fall_brakes_a_fast_fall_and_never_lifts() -> void:
	assert_almost(PlayerMovement.glide_fall(-10.0, -10.3, params, 0.1), -6.0, 0.0001, "braked")
	assert_almost(PlayerMovement.glide_fall(-2.0, -2.3, params, 0.1), -1.2, 0.0001, "to the sink speed")
	assert_almost(PlayerMovement.glide_fall(-1.0, -1.1, params, 0.1), -1.1, 0.0001, "a slow fall just falls")


# --- Wing level and drops ---

func test_wing_level_is_the_worn_items_tier() -> void:
	var def := ItemDatabase.ItemDef.new()
	def.tier = 2
	assert_eq(LootRules.wing_level(null), 0)
	assert_eq(LootRules.wing_level(def), 2)
	assert_eq(LootRules.wing_level(def, 3), 3, "the test switch lifts it")
	def.tier = 4
	assert_eq(LootRules.wing_level(def, 3), 4, "never lowers it")


func test_kindled_wings_wait_for_their_quest() -> void:
	var kept := {LootRules.KIND_WINGS: 3}
	assert_eq(LootRules.player_tiers(3, {}, {}, 2)[LootRules.KIND_WINGS], 2, "capped")
	assert_eq(LootRules.player_tiers(3, {}, {}, 2)[LootRules.KIND_WEAPON], 3, "other gear isn't")
	assert_eq(LootRules.player_tiers(1, kept, {}, 2)[LootRules.KIND_WINGS], 2, "nor by an old save")
	assert_eq(LootRules.player_tiers(1, {}, {}, 2, 3)[LootRules.KIND_WINGS], 3, "the quest opens it")
	assert_eq(LootRules.player_tiers(3, {}, {}, 0)[LootRules.KIND_WINGS], 3, "0 = no cap")
	var defs := QuestDefs.new()
	defs.add_quest("temper", "Temper").unlocks_wing_tier = 3
	defs.add_quest("other", "Other")
	assert_eq(LootRules.wing_quest_tier(PackedStringArray(["other"]), defs), 1)
	assert_eq(LootRules.wing_quest_tier(PackedStringArray(["temper"]), defs), 3)


## The real data: Kindled wings glide, and nothing on today's quests drops them.
func test_real_data() -> void:
	var real := PlayerParams.from_tuning()
	assert_eq(real.glide_min_wing_level, 3)
	var db := ItemDatabase.current()
	for id in ["kindled_plumes", "kindled_pinions", "kindled_vanes", "kindled_quills", "kindled_flares",
			"kindled_halos"]:
		assert_true(LootRules.wing_level(db.items.get(id)) >= real.glide_min_wing_level, id)
	var defs := QuestDefs.current()
	var all := PackedStringArray(defs.order)
	assert_eq(LootRules.wing_quest_tier(all, defs), 1, "no quest gives them yet")
	assert_eq(LootRules.player_tiers(LootRules.quest_tier(all, defs), {}, {},
			Tuning.get_value("loot", "unlock", "wings_cap"))[LootRules.KIND_WINGS], 2)
