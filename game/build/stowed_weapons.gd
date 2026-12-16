class_name StowedWeapons
extends RefCounted
## Server: the ability cooldowns and magazine of each weapon taken out of the
## loadout, so a weapon put back (the K panel's weapon pickers, a weapon item
## equipped) comes back with what it left with, less the ticks since. Without
## it, swapping a weapon out and back reset its cooldowns (an exploit). One per
## Player (`Player.stowed`), keyed by weapon id; a class change forgets it
## (`Player.reset_class_state`). Never synced: what it restores reaches the
## client inside PlayerState.set_loadout's server event. Pure, unit tested
## (tests/test_stowed_weapons.gd).

## weapon id → {"tick": server tick it left, "cooldowns": PackedInt32Array
## (MAX_ABILITIES, by pool index), "ammo_spent": int, "ammo_timer": int}.
var _stowed: Dictionary = {}


## Before `state` takes `new_weapons`: remembers every weapon leaving the
## loadout (as of tick `now`) and returns what set_loadout's `restored`
## argument takes for every weapon coming back (weapon id → {"cooldowns",
## "ammo_spent", "ammo_timer"}, already counted down to `now`). A weapon never
## stowed before isn't in it (it starts ready).
func carry(state: PlayerState, new_weapons: PackedStringArray, now: int) -> Dictionary:
	var restored := {}
	for weapon_id in new_weapons:
		if weapon_id.is_empty() or weapon_id in state.weapons or not _stowed.has(weapon_id):
			continue
		var entry: Dictionary = _stowed[weapon_id]
		restored[weapon_id] = counted_down(entry, now - int(entry.tick))
		_stowed.erase(weapon_id)
	for slot in mini(state.weapons.size(), PlayerState.WEAPON_SLOTS):
		var weapon_id := state.weapons[slot]
		if weapon_id.is_empty() or weapon_id in new_weapons:
			continue
		var base := slot * WeaponParams.MAX_ABILITIES
		_stowed[weapon_id] = {
			"tick": now,
			"cooldowns": state.cooldowns.slice(base, base + WeaponParams.MAX_ABILITIES),
			"ammo_spent": state.ammo_spent[slot],
			"ammo_timer": state.ammo_timer[slot],
		}
	return restored


## Forgets every stowed weapon (a class change: a clean start).
func clear() -> void:
	_stowed.clear()


func has(weapon_id: String) -> bool:
	return _stowed.has(weapon_id)


## A stowed entry after `elapsed` ticks: each cooldown less elapsed, floored at
## 0; the magazine's timer the same, and a timer that ran out refills it (as
## PlayerState._step_ammo does). Pure.
static func counted_down(entry: Dictionary, elapsed: int) -> Dictionary:
	elapsed = maxi(0, elapsed)
	var cooldowns := PackedInt32Array(entry.get("cooldowns", PackedInt32Array()))
	for i in cooldowns.size():
		cooldowns[i] = maxi(0, cooldowns[i] - elapsed)
	var spent := int(entry.get("ammo_spent", 0))
	var timer := int(entry.get("ammo_timer", 0))
	if timer > 0:
		timer = maxi(0, timer - elapsed)
		if timer == 0:
			spent = 0
	return {"cooldowns": cooldowns, "ammo_spent": spent, "ammo_timer": timer}
