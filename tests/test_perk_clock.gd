extends TestCase
## The perks that change play: PerkClock (cooldowns, fresh guards, Stoked
## targets, falling health), the PlayerState changes they make (stamina given
## back, cooldowns cut, blocking regen), and each status perk's numbers
## against its status.

var clock: PerkClock
var params: PlayerParams
var state: PlayerState


func before_each() -> void:
	clock = PerkClock.new()
	params = PlayerParams.new()
	params.turn_speed = TAU
	params.max_stamina = 100.0
	params.stamina_regen_per_tick = 1.0
	params.block_regen_multiplier = 0.5
	state = PlayerState.new()
	state.stamina = 50.0


func test_a_perk_waits_out_its_cooldown_per_player_and_perk() -> void:
	assert_true(clock.use(1, "a", 100, 60))
	assert_false(clock.use(1, "a", 159, 60))
	assert_true(clock.use(1, "b", 101, 60), "another perk")
	assert_true(clock.use(2, "a", 101, 60), "another player")
	assert_true(clock.use(1, "a", 160, 60))
	clock.forget(1)
	assert_true(clock.use(1, "a", 161, 60), "gone with the player")


func test_a_guard_is_fresh_only_just_after_it_goes_up() -> void:
	assert_true(clock.guard_is_fresh(1, 10, 5), "raised this very tick")
	for tick in range(10, 30):
		clock.note_guard(1, true, tick)
	assert_true(clock.guard_is_fresh(1, 15, 5))
	assert_false(clock.guard_is_fresh(1, 16, 5))
	clock.note_guard(1, false, 30)
	clock.note_guard(1, true, 31)
	assert_true(clock.guard_is_fresh(1, 33, 5), "raised again")


func test_stoked_follows_one_target() -> void:
	assert_eq(clock.stoke(1, -5, 100, 90), PerkClock.Stoke.ADD)
	assert_eq(clock.stoke(1, -5, 110, 90), PerkClock.Stoke.ADD)
	assert_eq(clock.stoke(1, -6, 110, 90), PerkClock.Stoke.IGNORE, "a swing through both")
	assert_eq(clock.stoke(1, -6, 200, 90), PerkClock.Stoke.RESTART)
	assert_eq(clock.stoke(1, -6, 210, 90), PerkClock.Stoke.ADD)
	clock.target_fell(-6)
	assert_eq(clock.stoke(1, -7, 211, 90), PerkClock.Stoke.RESTART, "at once after a kill")


func test_falling_below_a_threshold_counts_once() -> void:
	assert_false(clock.fell_below(1, 0.2, 0.3), "joined that low")
	assert_false(clock.fell_below(1, 0.5, 0.3))
	assert_true(clock.fell_below(1, 0.29, 0.3))
	assert_false(clock.fell_below(1, 0.1, 0.3))
	assert_false(clock.fell_below(1, 0.9, 0.3))
	assert_false(clock.fell_below(1, 0.0, 0.3), "defeated")


func test_stamina_given_back_stops_at_the_cap() -> void:
	var events := state.server_events
	state.refund_stamina(20.0, params)
	assert_almost(state.stamina, 70.0)
	assert_true(state.server_events != events, "a server event")
	state.refund_stamina(500.0, params)
	assert_almost(state.stamina, 100.0)


func test_guard_regen_only_helps_while_blocking() -> void:
	state.set_guard_regen(500)
	state.step(Vector2.ZERO, PlayerState.BUTTON_BLOCK, 0.0, true, params, 1.0 / 60.0)
	assert_true(state.blocking)
	assert_almost(state.stamina, 50.75, 0.0001)
	state.step(Vector2.ZERO, 0, 0.0, true, params, 1.0 / 60.0)
	assert_almost(state.stamina, 51.75, 0.0001)


func test_guard_regen_is_synced_to_its_owner_only() -> void:
	state.set_guard_regen(500)
	var copy := PlayerState.from_array(state.to_array())
	assert_eq(copy.guard_regen_pm, 500)
	assert_true(copy.matches(state))
	copy.guard_regen_pm = 0
	assert_false(copy.matches(state), "a different value needs a correction")
	var view := PlayerState.from_array(state.view_array())
	assert_eq(view.guard_regen_pm, 0)


func test_cutting_cooldowns() -> void:
	var second := WeaponParams.MAX_ABILITIES
	state.cooldowns[0] = 100
	state.cooldowns[1] = 300
	state.cooldowns[second] = 900
	assert_true(state.cut_longest_cooldown(90))
	assert_eq(state.cooldowns[1], 210, "the longest of the weapon out")
	assert_eq(state.cooldowns[second], 900, "not the other weapon's")
	assert_true(state.cut_ability_cooldowns(150))
	assert_eq(state.cooldowns[0], 0)
	assert_eq(state.cooldowns[1], 60)
	assert_eq(state.cooldowns[second], 750)
	state.cooldowns.fill(0)
	assert_false(state.cut_longest_cooldown(90), "nothing running")
	assert_false(state.cut_ability_cooldowns(90))


func test_far_multiplier() -> void:
	assert_almost(PerkDefs.far_multiplier(0.1, 12.0, 12.0), 1.0)
	assert_almost(PerkDefs.far_multiplier(0.1, 12.0, 12.5), 1.1)


## The perk's text states its status's numbers, so the two must agree.
func test_status_perks_say_what_their_status_does() -> void:
	var defs := StatusDefs.from_tuning()
	var checked := 0
	for perk: PerkDefs.PerkDef in PerkDefs.from_tuning().perks.values():
		if perk.status.is_empty() or perk.id == "hamstringer":
			continue
		var def := defs.get_def(defs.index_of(perk.status))
		assert_true(def != null, perk.id)
		var change := absf(def.damage_dealt) + absf(def.damage_taken) \
				+ absf(def.move_multiplier - 1.0)
		assert_almost(perk.amount, change, 0.0001, perk.id)
		checked += 1
	assert_true(checked > 0)
