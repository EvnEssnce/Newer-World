extends TestCase
## StowedWeapons: a weapon taken out of the loadout and put back keeps its
## ability cooldowns and magazine, less the ticks since (no reset by swapping
## weapons out and back); a weapon never equipped starts ready; a class change
## forgets. Fixed params, built by hand.

const MAX := WeaponParams.MAX_ABILITIES

var state: PlayerState
var stowed: StowedWeapons


func before_each() -> void:
	state = PlayerState.new()
	stowed = StowedWeapons.new()
	state.set_loadout(PackedStringArray(["sword", "spear"]), PackedInt32Array([0, -1, -1, 0, -1, -1]))


## Puts `weapons` into the state as BuildService.apply_build does, at tick `now`.
func _equip(weapons: Array, now: int) -> void:
	var w := PackedStringArray(weapons)
	state.set_loadout(w, PackedInt32Array([0, -1, -1, 0, -1, -1]), stowed.carry(state, w, now))


func test_counted_down_floors_at_zero() -> void:
	var out := StowedWeapons.counted_down(
			{"cooldowns": PackedInt32Array([100, 30, 0]), "ammo_spent": 0, "ammo_timer": 0}, 40)
	assert_eq(out.cooldowns, PackedInt32Array([60, 0, 0]))


func test_counted_down_ignores_negative_elapsed() -> void:
	var out := StowedWeapons.counted_down({"cooldowns": PackedInt32Array([10])}, -5)
	assert_eq(out.cooldowns, PackedInt32Array([10]))


func test_counted_down_refills_a_magazine_whose_timer_ran_out() -> void:
	var entry := {"cooldowns": PackedInt32Array(), "ammo_spent": 3, "ammo_timer": 20}
	var partway := StowedWeapons.counted_down(entry, 5)
	assert_eq(partway.ammo_spent, 3)
	assert_eq(partway.ammo_timer, 15)
	var done := StowedWeapons.counted_down(entry, 20)
	assert_eq(done.ammo_spent, 0)
	assert_eq(done.ammo_timer, 0)


func test_a_weapon_put_back_keeps_its_cooldowns_less_the_time_away() -> void:
	state.cooldowns[0] = 300  # sword, ability 0
	state.cooldowns[1] = 50   # sword, ability 1
	_equip(["axes", "spear"], 1000)
	assert_eq(state.cooldowns[0], 0, "axes never equipped: ready")
	assert_true(stowed.has("sword"))
	_equip(["sword", "spear"], 1100)
	assert_eq(state.cooldowns[0], 200, "300 less 100 ticks away")
	assert_eq(state.cooldowns[1], 0, "ran out while stowed")
	assert_false(stowed.has("sword"), "back in the loadout: no longer stowed")


func test_a_weapon_put_back_into_the_other_slot() -> void:
	state.cooldowns[MAX + 2] = 120  # spear (slot 1), ability 2
	_equip(["sword", "axes"], 0)
	_equip(["spear", "sword"], 20)
	assert_eq(state.cooldowns[2], 100, "restored into slot 0")


func test_restore_is_part_of_the_loadout_server_event() -> void:
	state.cooldowns[0] = 300
	_equip(["axes", "spear"], 0)
	var events := state.server_events
	_equip(["sword", "spear"], 10)
	assert_eq(state.server_events, events + 1)
	assert_eq(state.cooldowns[0], 290)


func test_a_staying_weapon_keeps_its_live_cooldowns() -> void:
	state.cooldowns[MAX] = 80  # spear stays
	_equip(["axes", "spear"], 0)
	assert_eq(state.cooldowns[MAX], 80, "not counted down by the stow clock")


func test_ammo_follows_the_weapon() -> void:
	state.ammo_spent[0] = 4
	state.ammo_timer[0] = 60
	_equip(["axes", "spear"], 0)
	assert_eq(state.ammo_spent[0], 0, "axes: full")
	_equip(["sword", "spear"], 25)
	assert_eq(state.ammo_spent[0], 4)
	assert_eq(state.ammo_timer[0], 35)


func test_clear_forgets_everything() -> void:
	state.cooldowns[0] = 300
	_equip(["axes", "spear"], 0)
	stowed.clear()
	_equip(["sword", "spear"], 10)
	assert_eq(state.cooldowns[0], 0, "a class change is a clean start")
