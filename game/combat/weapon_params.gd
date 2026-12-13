class_name WeaponParams
extends RefCounted
## One weapon's tuning in simulation units, from data/weapon_<id>.cfg: its light
## and heavy attacks and its ability pool. Tests build their own.

## Abilities per weapon, at most. PlayerState keeps a cooldown per pool entry.
const MAX_ABILITIES := 8
## Light combo steps per weapon, at most ([light] plus [light_2] ... [light_<N>]).
const MAX_LIGHT_STEPS := 5

var id := ""
var display_name := ""
## Placeholder model to draw ("sword_shield", "dual_axes"). Cosmetic only.
var model := ""
## The light attack: a light combo's first step.
var light_attack: AttackParams
## A light combo's later steps ([light_2], [light_3]... in the weapon file):
## light_chain[0] is step 2. Empty = no combo, every light is light_attack.
var light_chain: Array[AttackParams] = []
## Ticks after a combo step's recovery ends in which a light still starts the
## next step ([light_combo] window; a press buffered during the recovery always
## does). 0 without a chain.
var combo_window_ticks := 0
var heavy_attack: AttackParams
var attack_buffer_ticks := 0
## Radians per second the facing tracks the aim during an attack.
var attack_turn_speed := 0.0
## Ticks the attack button must be held for a heavy attack.
var heavy_hold_ticks := 0
## Multiplies the stamina a blocked hit costs while this weapon is out.
var block_stamina_multiplier := 1.0
## The ability pool; PlayerState refers to abilities by index into it.
var abilities: Array[AbilityParams] = []
## Magazine (Throwing Knives): shots it holds, 0 = no magazine (attacks'
## ammo_cost is ignored). reload_ticks: once empty, ticks until it's full again;
## refill_ticks: after a throw that leaves some, ticks without another until
## it's full again. PlayerState.ammo_spent / ammo_timer track it per weapon slot.
var ammo := 0
var reload_ticks := 0
var refill_ticks := 0


## The params for PlayerState.ATTACK_LIGHT (combo step `light_step`, 0-based)
## / ATTACK_HEAVY, or null.
func attack(attack_type: int, light_step := 0) -> AttackParams:
	match attack_type:
		PlayerState.ATTACK_LIGHT:
			return light(light_step)
		PlayerState.ATTACK_HEAVY:
			return heavy_attack
	return null


## Light combo step `step` (0 = the first, light_attack); past the last, the last.
func light(step: int) -> AttackParams:
	if step <= 0 or light_chain.is_empty():
		return light_attack
	return light_chain[mini(step, light_chain.size()) - 1]


## Steps in the light combo: 1 = no combo.
func light_steps() -> int:
	return 1 + light_chain.size()


func ability(index: int) -> AbilityParams:
	return abilities[index] if index >= 0 and index < abilities.size() else null


func ability_index(ability_id: String) -> int:
	for i in abilities.size():
		if abilities[i].id == ability_id:
			return i
	return -1


static func from_tuning(weapon_id: String, tps: float) -> WeaponParams:
	var file := "weapon_" + weapon_id
	var w := WeaponParams.new()
	w.id = weapon_id
	w.display_name = Tuning.get_value(file, "weapon", "name")
	w.model = Tuning.get_value(file, "weapon", "model")
	w.block_stamina_multiplier = Tuning.get_value(file, "weapon", "block_stamina_multiplier")
	w.light_attack = AttackParams.from_tuning(file, "light", tps)
	w.heavy_attack = AttackParams.from_tuning(file, "heavy", tps)
	var sections := Tuning.get_sections(file)
	while ("light_%d" % (w.light_steps() + 1)) in sections:
		if w.light_steps() >= MAX_LIGHT_STEPS:
			push_error("%s.cfg: more than %d light combo steps" % [file, MAX_LIGHT_STEPS])
			break
		w.light_chain.append(AttackParams.from_tuning(file, "light_%d" % (w.light_steps() + 1), tps))
	if not w.light_chain.is_empty():
		w.combo_window_ticks = maxi(0, roundi(Tuning.get_value(file, "light_combo", "window") * tps))
	w.attack_buffer_ticks = roundi(Tuning.get_value(file, "attacks", "buffer") * tps)
	w.attack_turn_speed = deg_to_rad(Tuning.get_value(file, "attacks", "turn_speed"))
	w.heavy_hold_ticks = roundi(Tuning.get_value(file, "attacks", "heavy_hold_time") * tps)
	w.ammo = Tuning.get_optional(file, "weapon", "ammo", 0)
	if w.ammo > 0:
		w.reload_ticks = maxi(1, roundi(Tuning.get_value(file, "weapon", "reload_time") * tps))
		w.refill_ticks = maxi(1, roundi(Tuning.get_value(file, "weapon", "refill_delay") * tps))
	var ability_ids: Array = Tuning.get_value(file, "weapon", "abilities")
	for ability_id: String in ability_ids:
		if w.abilities.size() >= MAX_ABILITIES:
			push_error("%s.cfg: more than %d abilities" % [file, MAX_ABILITIES])
			break
		w.abilities.append(AbilityParams.ability_from_tuning(file, ability_id, tps))
	for a: AttackParams in [w.light_attack, w.heavy_attack] + w.light_chain + w.abilities:
		if w.ammo > 0 and a.ammo_cost > w.ammo:
			push_error("%s.cfg: an ammo_cost above [weapon] ammo can never be paid" % file)
	return w
