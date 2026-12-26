class_name BossHeat
extends RefCounted
## A boss's heat (data/enemy_<kind>.cfg [heat]; Old Cinderhide): while it
## fights, everyone on its threat table within `radius` is burned every
## `interval`, wherever they stand and whatever they dodge. Armor stops part of
## it, it grows the longer the fight lasts, and it is stronger on each player the
## more of them fight near it (Evan, 2026-12-26). So a lone player needs armor
## (to last) and a good weapon (to finish in time). The definition is
## Def (EnemyParams.heat); this object is one boss's clock. Server rules, pure
## and unit tested (tests/test_boss_heat.gd); World._step_boss_heat applies it.


## One kind's [heat] section.
class Def:
	extends RefCounted
	## Damage of one burn at the start of a fight, before armor, to a lone player.
	var damage := 0.0
	## Ticks between burns (the first comes one interval into the fight).
	var interval_ticks := 60
	## Fraction of `damage` added per second of the fight.
	var growth_per_second := 0.0
	## Horizontal reach from the boss (m).
	var radius := 0.0
	## Fraction of the damage added for each fighter past the first.
	var growth_per_player := 0.0
	## The gear score armor is weighed against (GearScore.mitigation).
	var gear_score := 100
	## A feed line to each player the first time it burns them in a fight ("" = none).
	var text := ""


	## One burn's damage to each of `fighters` players, `seconds` into the fight,
	## before armor.
	func damage_at(seconds: float, fighters: int) -> float:
		return (damage * (1.0 + growth_per_second * maxf(0.0, seconds))
				* (1.0 + growth_per_player * maxi(0, fighters - 1)))


## Ticks this fight has lasted.
var ticks := 0
## Peer ids it has burned in this fight (who already got the feed line).
var warned: Dictionary[int, bool] = {}


## The [heat] section of `file`, or null when it has none (or its damage is 0).
static func from_tuning(file: String, tps: float) -> Def:
	if not Tuning.has_value(file, "heat", "damage"):
		return null
	var def := Def.new()
	def.damage = Tuning.get_value(file, "heat", "damage")
	def.interval_ticks = maxi(1, roundi(Tuning.get_value(file, "heat", "interval") * tps))
	def.growth_per_second = Tuning.get_value(file, "heat", "growth_per_second")
	def.radius = Tuning.get_value(file, "heat", "radius")
	def.growth_per_player = Tuning.get_value(file, "heat", "growth_per_player")
	def.gear_score = Tuning.get_value(file, "heat", "gear_score")
	def.text = Tuning.get_optional(file, "heat", "text", "")
	return def if def.damage != 0.0 else null


## Problems with a [heat] section (EnemyParams.validate).
static func problems(def: Def) -> PackedStringArray:
	var result := PackedStringArray()
	if def == null:
		return result
	if def.damage < 0.0:
		result.append("[heat] damage must be 0 or more")
	if def.radius <= 0.0:
		result.append("[heat] radius must be above 0")
	if def.growth_per_second < 0.0 or def.growth_per_player < 0.0:
		result.append("[heat] growth_per_second and growth_per_player must be 0 or more")
	return result


## One tick; `fighting` = the boss is in a fight (not dead, idle or walking
## home). Returns whether a burn is due now. Out of a fight the clock restarts.
func step(def: Def, fighting: bool) -> bool:
	if not fighting:
		ticks = 0
		warned.clear()
		return false
	ticks += 1
	return ticks % def.interval_ticks == 0
