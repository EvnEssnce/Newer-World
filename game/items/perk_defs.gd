class_name PerkDefs
extends RefCounted
## Gear perks (data/perks.cfg): effects, not stats, at most one per item, rolled
## from a pool by the item's slot with a chance per rarity (roll). Pure apart
## from loading; the server applies the built ones (World, through
## Player.perk). Tests build their own and fill `perks` / `chances` by hand.

const SECTION_PREFIX := "perk_"
## The perks the game applies (World; steady_hands through
## PlayerState.set_guard_regen). validate() refuses a perk marked built that
## isn't one of these.
const IMPLEMENTED: PackedStringArray = ["kindling", "splinters", "ashen_step", "hamstringer",
		"executioner", "ember_ward", "foragers_eye", "second_breath", "steady_hands", "quickened",
		"changeover", "stoked", "hearthlight", "far_sight", "banked_fire", "slipstream",
		"ashrunner", "backdraft", "rising_heat"]


class PerkDef:
	var id := ""
	var name := ""
	## Item slots (ItemDatabase.SLOTS) it can roll on.
	var slots: PackedStringArray = []
	## false = not in the game yet: never rolls.
	var built := true
	## Relative weight among the perks of one slot.
	var weight := 1.0
	## Shown on the item, with {amount}, {amount_pct}, {threshold_pct},
	## {duration}, {cooldown}, {distance} filled in (text()).
	var description := ""
	var amount := 0.0
	var threshold := 0.0
	## Seconds.
	var duration := 0.0
	## Seconds before it can work again for the same player (PerkClock); 0 = none.
	var cooldown := 0.0
	## Meters.
	var distance := 0.0
	## A status id (data/status_effects.cfg), for perks that apply one.
	var status := ""

	## The description with its numbers: "+10% damage to targets under 30% health."
	func text() -> String:
		return description.format({
			"amount": _number(amount),
			"amount_pct": _number(amount * 100.0) + "%",
			"threshold_pct": _number(threshold * 100.0) + "%",
			"duration": _number(duration),
			"cooldown": _number(cooldown),
			"distance": _number(distance),
		})

	static func _number(value: float) -> String:
		return str(roundi(value)) if is_equal_approx(value, roundf(value)) else "%.1f" % value


## Perk id -> definition, in file order.
var perks: Dictionary[String, PerkDef] = {}
## Rarity id -> chance (0-1) of a perk; missing = 0.
var chances: Dictionary[String, float] = {}
## The colour perk lines are drawn in.
var color := Color(1.0, 0.78, 0.35)

static var _current: PerkDefs
static var _current_version := -1


## The game's perks, loaded once (again when Tuning.version moves).
static func current() -> PerkDefs:
	if _current == null or _current_version != Tuning.version:
		_current_version = Tuning.version
		_current = from_tuning()
		for problem in _current.validate():
			push_error("Perk data: " + problem)
	return _current


static func from_tuning() -> PerkDefs:
	var defs := PerkDefs.new()
	if not Tuning.has_file("perks"):
		return defs
	for key in Tuning.get_keys("perks", "roll"):
		if key == "color":
			defs.color = Tuning.get_value("perks", "roll", key)
		else:
			defs.chances[key] = float(Tuning.get_value("perks", "roll", key))
	for section in Tuning.get_sections("perks"):
		if not section.begins_with(SECTION_PREFIX):
			continue
		var perk := PerkDef.new()
		perk.id = section.trim_prefix(SECTION_PREFIX)
		perk.name = Tuning.get_value("perks", section, "name")
		perk.slots = PackedStringArray(Tuning.get_value("perks", section, "slots"))
		perk.built = Tuning.get_optional("perks", section, "built", true)
		perk.weight = Tuning.get_optional("perks", section, "weight", 1.0)
		perk.description = Tuning.get_optional("perks", section, "description", "")
		perk.amount = Tuning.get_optional("perks", section, "amount", 0.0)
		perk.threshold = Tuning.get_optional("perks", section, "threshold", 0.0)
		perk.duration = Tuning.get_optional("perks", section, "duration", 0.0)
		perk.cooldown = Tuning.get_optional("perks", section, "cooldown", 0.0)
		perk.distance = Tuning.get_optional("perks", section, "distance", 0.0)
		perk.status = Tuning.get_optional("perks", section, "status", "")
		defs.perks[perk.id] = perk
	return defs


func get_perk(id: String) -> PerkDef:
	return perks.get(id)


func has_perk(id: String) -> bool:
	return perks.has(id)


## Built perks that can roll on an item slot, in file order.
func pool_for(slot: String) -> Array[PerkDef]:
	var pool: Array[PerkDef] = []
	for perk: PerkDef in perks.values():
		if perk.built and perk.weight > 0.0 and slot in perk.slots:
			pool.append(perk)
	return pool


## The perk an item of `slot` and `rarity` rolls: "" (no chance, an empty
## pool, or the chance missed), else one of pool_for(slot) by weight. Draws
## nothing from rng when there's no chance or no pool.
func roll(slot: String, rarity: String, rng: RandomNumberGenerator) -> String:
	var chance: float = chances.get(rarity, 0.0)
	var pool := pool_for(slot)
	if chance <= 0.0 or pool.is_empty():
		return ""
	if chance < 1.0 and rng.randf() >= chance:
		return ""
	var weights := {}
	for perk in pool:
		weights[perk.id] = perk.weight
	return LootRoller.pick_weighted(weights, rng)


## "Executioner: +10% damage to targets under 30% health.", or "" for no perk
## (or an unknown one).
func line(id: String) -> String:
	var perk := get_perk(id)
	if perk == null:
		return ""
	return "%s: %s" % [perk.name, perk.text()]


## Problems with the file. rarity_ids / status_ids: the known ones (empty =
## not checked).
func validate(rarity_ids := PackedStringArray(), status_ids := PackedStringArray()) -> PackedStringArray:
	var problems := PackedStringArray()
	for rarity: String in chances:
		if chances[rarity] < 0.0 or chances[rarity] > 1.0:
			problems.append("perks.cfg [roll] %s must be 0-1" % rarity)
		if not rarity_ids.is_empty() and rarity not in rarity_ids:
			problems.append("perks.cfg [roll] names unknown rarity '%s'" % rarity)
	for perk: PerkDef in perks.values():
		if perk.name.is_empty():
			problems.append("perk '%s' needs a name" % perk.id)
		if perk.slots.is_empty():
			problems.append("perk '%s' needs at least one slot" % perk.id)
		for slot in perk.slots:
			if slot not in ItemDatabase.SLOTS:
				problems.append("perk '%s' has unknown slot '%s'" % [perk.id, slot])
		if perk.weight < 0.0:
			problems.append("perk '%s' needs a weight >= 0" % perk.id)
		if perk.built and perk.id not in IMPLEMENTED:
			problems.append("perk '%s' is marked built but the game doesn't apply it" % perk.id)
		if perk.threshold < 0.0 or perk.threshold > 1.0:
			problems.append("perk '%s' threshold must be 0-1" % perk.id)
		if perk.amount < 0.0 or perk.duration < 0.0 or perk.cooldown < 0.0 or perk.distance < 0.0:
			problems.append("perk '%s' numbers must be >= 0" % perk.id)
		if perk.text().contains("{"):
			problems.append("perk '%s' description has an unknown {placeholder}" % perk.id)
		if not perk.status.is_empty() and not status_ids.is_empty() and perk.status not in status_ids:
			problems.append("perk '%s' names unknown status '%s'" % [perk.id, perk.status])
	return problems


# --- Effect maths (pure; World applies them) ---

## Executioner: the damage factor on a hit at the target's health fraction:
## 1 + amount below threshold, else 1.
static func execute_multiplier(amount: float, threshold: float, health_fraction: float) -> float:
	return 1.0 + amount if health_fraction < threshold else 1.0


## Forager's Eye: the gather time factor for a cut of `amount` (0.1 = 10% less).
static func gather_multiplier(amount: float) -> float:
	return clampf(1.0 - amount, 0.0, 1.0)


## Splinters: the damage dealt back for a blocked hit that would have done
## `unblocked_damage` without the guard.
static func splinter_damage(amount: float, unblocked_damage: float) -> float:
	return maxf(0.0, amount * unblocked_damage)


## Ashen Step: the heal for an evade.
static func evade_heal(amount: float, max_health: float) -> float:
	return maxf(0.0, amount * max_health)


## Far Sight: the damage factor on a target `away` meters off.
static func far_multiplier(amount: float, distance: float, away: float) -> float:
	return 1.0 + amount if away > distance else 1.0
