class_name BossPhases
extends RefCounted
## A boss's phases: at a fraction of its max health it calls adds, temporary
## enemies that join its fight (data/enemy_<kind>.cfg [phase_<n>] sections;
## Old Cinderhide). The definitions live in EnemyParams.phases; this object is
## one boss's "which phases have fired" (each fires once, re-armed when the
## boss resets, walks home healed or respawns). Also the adds' enemy ids, which
## encode the boss and phase so every machine knows an add's gear score with
## nothing extra in snapshots. Server rules, pure and unit tested
## (tests/test_boss_phases.gd).

## Add ids are -(ADD_ID_BASE + boss index * 1000 + phase * 100 + slot): far
## below any marker id (-1, -2, ... one per EnemySpawns marker).
const ADD_ID_BASE := 100000
## At most this many phases per boss and adds per phase (the id's digits).
const MAX_PHASES := 10
const MAX_ADDS := 100


## One [phase_<n>] section.
class Phase:
	extends RefCounted
	var id := ""
	## Fires once when health first drops to or below this fraction of max (0..1).
	var at_health := 0.5
	## The enemy kind it calls (data/enemy_<kind>.cfg); "" = calls none.
	var add_kind := ""
	var add_count := 0
	## Adds appear on a circle this far (m) around the boss.
	var add_radius := 4.0
	## The adds' gear score (-1 = their kind's own).
	var add_gear_score := -1
	## Ticks before a living add leaves on its own (0 = never).
	var add_lifetime_ticks := 0
	## Ticks a dead add lies there before it's removed.
	var add_corpse_ticks := 180
	## true = an add gives its kind's loot, XP and quest credit; false = none.
	var add_rewards := false
	## A feed line to the players fighting it as it fires ("" = none).
	var text := ""


## Which phases (by index) have fired.
var _fired := PackedByteArray()


## Every [phase_<n>] section of `file`, in file order.
static func from_tuning(file: String, tps: float) -> Array[Phase]:
	var result: Array[Phase] = []
	for section in Tuning.get_sections(file):
		if not section.begins_with("phase_"):
			continue
		var phase := Phase.new()
		phase.id = section.trim_prefix("phase_")
		phase.at_health = float(Tuning.get_value(file, section, "at_health"))
		phase.add_kind = str(Tuning.get_optional(file, section, "add_kind", ""))
		phase.add_count = int(Tuning.get_optional(file, section, "add_count", 0))
		phase.add_radius = float(Tuning.get_optional(file, section, "add_radius", 4.0))
		phase.add_gear_score = int(Tuning.get_optional(file, section, "add_gear_score", -1))
		phase.add_lifetime_ticks = maxi(0, roundi(float(Tuning.get_optional(file, section, "add_lifetime", 0.0)) * tps))
		phase.add_corpse_ticks = maxi(1, roundi(float(Tuning.get_optional(file, section, "add_corpse_time", 3.0)) * tps))
		phase.add_rewards = bool(Tuning.get_optional(file, section, "add_rewards", false))
		phase.text = str(Tuning.get_optional(file, section, "text", ""))
		result.append(phase)
	return result


## Problems with a kind's phases (EnemyParams.validate). `kind_known`: whether
## an enemy kind has a data file (left invalid: not checked).
static func problems(phases: Array[Phase], kind_known: Callable = Callable()) -> PackedStringArray:
	var result := PackedStringArray()
	if phases.size() > MAX_PHASES:
		result.append("at most %d phases" % MAX_PHASES)
	for phase in phases:
		var where := "phase_" + phase.id
		if phase.at_health <= 0.0 or phase.at_health >= 1.0:
			result.append("%s: at_health must be above 0 and below 1" % where)
		if phase.add_count < 0 or phase.add_count >= MAX_ADDS:
			result.append("%s: add_count must be 0 to %d" % [where, MAX_ADDS - 1])
		if phase.add_count > 0 and phase.add_kind.is_empty():
			result.append("%s: add_count without an add_kind" % where)
		if not phase.add_kind.is_empty() and kind_known.is_valid() and not kind_known.call(phase.add_kind):
			result.append("%s: unknown add_kind '%s'" % [where, phase.add_kind])
		if phase.add_radius < 0.0:
			result.append("%s: add_radius can't be negative" % where)
	return result


## The phases (indices, in order) that fire now that health is at
## `health_fraction` of max: each one not fired yet whose at_health it is at
## or below. A big hit can fire several at once.
func step(phases: Array[Phase], health_fraction: float) -> PackedInt32Array:
	var result := PackedInt32Array()
	if _fired.size() != phases.size():
		_fired.resize(phases.size())
		_fired.fill(0)
	for i in phases.size():
		if _fired[i] == 0 and health_fraction <= phases[i].at_health:
			_fired[i] = 1
			result.append(i)
	return result


## Every phase may fire again (the boss reset, healed at home or respawned).
func reset() -> void:
	_fired.fill(0)


## Whether phase i has fired.
func has_fired(i: int) -> bool:
	return i < _fired.size() and _fired[i] != 0


## The enemy id of add `slot` of phase `phase` of the boss `boss_id` (a marker
## id: -1, -2, ...).
static func add_id(boss_id: int, phase: int, slot: int) -> int:
	return -(ADD_ID_BASE + (-boss_id - 1) * 1000 + phase * 100 + slot)


static func is_add_id(enemy_id: int) -> bool:
	return enemy_id <= -ADD_ID_BASE and not DefendEvent.is_event_id(enemy_id)


## The boss id (a marker id) an add id belongs to, or 0 for a non-add.
static func boss_of(enemy_id: int) -> int:
	if not is_add_id(enemy_id):
		return 0
	return -(((-enemy_id) - ADD_ID_BASE) / 1000) - 1


## The phase index an add id belongs to, or -1 for a non-add.
static func phase_of(enemy_id: int) -> int:
	if not is_add_id(enemy_id):
		return -1
	return (((-enemy_id) - ADD_ID_BASE) % 1000) / 100


## Where `count` adds stand around the boss: offsets (x, z, m) evenly on a
## circle of `radius`, the first at angle `start` (radians). Server only (not
## predicted, so trig is fine).
static func add_offsets(count: int, radius: float, start: float = 0.0) -> PackedVector2Array:
	var result := PackedVector2Array()
	for i in count:
		var angle := start + TAU * i / maxf(1.0, float(count))
		result.append(Vector2(cos(angle), sin(angle)) * radius)
	return result
