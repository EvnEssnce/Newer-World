class_name BossShield
extends RefCounted
## A boss's shield tied to living adds (data/enemy_<kind>.cfg [shield]; the
## Rime Warden and its Gloamwardens, design/quests.md 2.5 / "The Thaw"): while
## any of its warders lives (an enemy of `warder_kind` in the boss's camp), the
## boss takes no damage, staggers, pushes or crowd control. The definition is
## Def (EnemyParams.shield); this object is one boss's "broken or not". Server
## rules, pure and unit tested (tests/test_boss_shield.gd).
##
## The rule (`step`): warded = not broken and a warder lives. Once every warder
## is dead while the boss is fighting (not IDLE), the shield is broken and
## stays down for the rest of that fight, even when the warders respawn. When
## the boss is IDLE again (it walked home after a leash, respawned or never
## fought), the shield re-arms: any living warder wards it again.


## One kind's [shield] section.
class Def:
	extends RefCounted
	## The enemy kind (data/enemy_<kind>.cfg) whose members of the boss's camp ward it.
	var warder_kind := ""
	## The status (data/status_effects.cfg) the server keeps on it while warded:
	## what clients draw (its marker ring and status line) and its immunities.
	var status := ""
	## A feed line to the players fighting it when the shield breaks ("" = none).
	var break_text := ""


## Broken in this fight (every warder fell while it fought).
var broken := false


## The [shield] section of `file`, or null when it has none (or names no warder).
static func from_tuning(file: String) -> Def:
	if not Tuning.has_value(file, "shield", "warder_kind"):
		return null
	var def := Def.new()
	def.warder_kind = str(Tuning.get_value(file, "shield", "warder_kind"))
	def.status = str(Tuning.get_optional(file, "shield", "status", ""))
	def.break_text = str(Tuning.get_optional(file, "shield", "break_text", ""))
	return def if not def.warder_kind.is_empty() else null


## Problems with a [shield] section (EnemyParams.validate). `kind_exists` and
## `status_exists` take an id and say whether it is defined.
static func problems(def: Def, kind_exists: Callable, status_exists: Callable) -> PackedStringArray:
	var result := PackedStringArray()
	if def == null:
		return result
	if not kind_exists.call(def.warder_kind):
		result.append("[shield] unknown warder_kind '%s'" % def.warder_kind)
	if def.status.is_empty():
		result.append("[shield] needs a status (what clients see)")
	elif not status_exists.call(def.status):
		result.append("[shield] unknown status '%s'" % def.status)
	return result


## One tick: `warders_alive` = how many of its warders live, `idle` = the boss
## isn't fighting (EnemyBrain IDLE). Returns whether it is warded now.
func step(warders_alive: int, idle: bool) -> bool:
	if idle:
		broken = false
	elif warders_alive <= 0:
		broken = true
	return not broken and warders_alive > 0


## Whether `step` just broke it: it was warded last tick and isn't now while
## fighting (the feed line's moment).
static func just_broke(was_warded: bool, warded: bool, idle: bool) -> bool:
	return was_warded and not warded and not idle
