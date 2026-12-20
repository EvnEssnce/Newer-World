class_name DefendEvent
extends RefCounted
## A "defend a spot" quest event (data/quests.cfg [defend_<id>], a `defend`
## objective's target): started at a quest interactable (its `at`), it runs
## `duration` s while waves of enemies (kind, count, gear score, when) come at
## the spot; it is won when the time runs out with a defender inside `radius`
## m of the spot, and failed when no living defender has been inside for
## `leave_grace` s, or at once when the only defenders inside are defeated.
## A defender = a player whose quests have that defend objective open.
##
## This class is the pure part: the definition (Def, from_tuning, problems),
## one running event's clock (step: which waves are due, won or failed) and
## the wave enemies' ids, which encode the spot and the wave so every machine
## knows a wave enemy's gear score with nothing extra in snapshots (like
## BossPhases.add_id). DefendSystem (World/Defend) runs it on the server.
## Unit tested (tests/test_defend_event.gd).

const SECTION_PREFIX := "defend_"

## step() results.
const RUNNING := 0
const WON := 1
## No living defender inside for leave_grace.
const FAILED_LEFT := 2
## The defenders inside were all defeated.
const FAILED_FELL := 3

## Wave enemy ids are -(ID_BASE + spot index * 1000 + wave * 100 + slot): below
## every marker id and every boss add id (BossPhases.ADD_ID_BASE).
const ID_BASE := 1000000
const MAX_WAVES := 10
const MAX_PER_WAVE := 100


## One wave: `count` enemies of `kind` at `gear_score` (-1 = the kind's own),
## `at_ticks` after the start.
class Wave:
	extends RefCounted
	var at_ticks := 0
	var kind := ""
	var count := 1
	var gear_score := -1


## One [defend_<id>] section.
class Def:
	extends RefCounted
	var id := ""
	## The quest interactable (metadata/id) it starts at and is centred on.
	var at := ""
	var duration_ticks := 3600
	## Meters (horizontal) from the spot a defender must stay within.
	var radius := 12.0
	## Ticks with no living defender inside before it fails.
	var leave_grace_ticks := 300
	## Meters from the spot the wave enemies appear.
	var spawn_distance := 16.0
	var waves: Array[Wave] = []
	## Whether wave enemies give their kind's loot, XP and quest credit.
	var rewards := false
	## Ticks a defeated wave enemy lies there before it's removed.
	var corpse_ticks := 180
	## Feed lines: as it starts, when it's won, failed by leaving, by falling.
	var start_text := ""
	var won_text := ""
	var left_text := ""
	var fell_text := ""


var def: Def
## Ticks since it started.
var elapsed := 0
## Ticks in a row with no living defender inside.
var outside := 0
## The next wave (index into def.waves) not yet sent.
var next_wave := 0
var result := RUNNING


func _init(definition: Def = null) -> void:
	def = definition


## Every [defend_<id>] section of `file` (data/quests.cfg), by id.
static func from_tuning(file: String, tps: float) -> Dictionary[String, Def]:
	var result: Dictionary[String, Def] = {}
	if not Tuning.has_file(file):
		return result
	for section in Tuning.get_sections(file):
		if not section.begins_with(SECTION_PREFIX):
			continue
		var d := Def.new()
		d.id = section.trim_prefix(SECTION_PREFIX)
		d.at = str(Tuning.get_value(file, section, "at"))
		d.duration_ticks = maxi(1, roundi(float(Tuning.get_value(file, section, "duration")) * tps))
		d.radius = float(Tuning.get_value(file, section, "radius"))
		d.leave_grace_ticks = maxi(0, roundi(float(Tuning.get_value(file, section, "leave_grace")) * tps))
		d.spawn_distance = float(Tuning.get_value(file, section, "spawn_distance"))
		d.rewards = bool(Tuning.get_optional(file, section, "rewards", false))
		d.corpse_ticks = maxi(1, roundi(float(Tuning.get_optional(file, section, "corpse_time", 3.0)) * tps))
		d.start_text = str(Tuning.get_optional(file, section, "start_text", ""))
		d.won_text = str(Tuning.get_optional(file, section, "won_text", ""))
		d.left_text = str(Tuning.get_optional(file, section, "left_text", ""))
		d.fell_text = str(Tuning.get_optional(file, section, "fell_text", ""))
		for entry: Variant in Tuning.get_value(file, section, "waves"):
			d.waves.append(wave_from_dict(entry if entry is Dictionary else {}, tps))
		result[d.id] = d
	return result


static func wave_from_dict(data: Dictionary, tps: float) -> Wave:
	var wave := Wave.new()
	wave.at_ticks = maxi(0, roundi(float(data.get("at", 0.0)) * tps))
	wave.kind = str(data.get("kind", ""))
	wave.count = int(data.get("count", 1))
	wave.gear_score = int(data.get("gear_score", -1))
	return wave


## What's wrong with `d` ([] = fine). `kind_known(kind) -> bool` checks wave
## kinds when valid.
static func problems(d: Def, kind_known: Callable = Callable()) -> PackedStringArray:
	var out := PackedStringArray()
	var where := "[%s%s]" % [SECTION_PREFIX, d.id]
	if d.at.is_empty():
		out.append("%s has no `at` interactable" % where)
	if d.radius <= 0.0:
		out.append("%s radius must be above 0" % where)
	if d.spawn_distance <= 0.0:
		out.append("%s spawn_distance must be above 0" % where)
	if d.waves.is_empty():
		out.append("%s has no waves" % where)
	if d.waves.size() > MAX_WAVES:
		out.append("%s has more than %d waves" % [where, MAX_WAVES])
	var last := -1
	for i in d.waves.size():
		var wave := d.waves[i]
		if wave.kind.is_empty():
			out.append("%s wave %d has no kind" % [where, i + 1])
		elif kind_known.is_valid() and not kind_known.call(wave.kind):
			out.append("%s wave %d: unknown kind '%s'" % [where, i + 1, wave.kind])
		if wave.count < 1 or wave.count >= MAX_PER_WAVE:
			out.append("%s wave %d count must be 1 to %d" % [where, i + 1, MAX_PER_WAVE - 1])
		if wave.at_ticks >= d.duration_ticks:
			out.append("%s wave %d comes after the defence ends" % [where, i + 1])
		if wave.at_ticks < last:
			out.append("%s waves must be in time order" % where)
		last = wave.at_ticks
	return out


## One tick of a running event. `alive_inside` / `dead_inside`: defenders
## within the radius now, living and defeated. Returns the waves (indices)
## due this tick; `result` says whether it's over. Nothing happens once over.
func step(alive_inside: int, dead_inside: int) -> PackedInt32Array:
	var due := PackedInt32Array()
	if result != RUNNING:
		return due
	if alive_inside > 0:
		outside = 0
	elif dead_inside > 0:
		result = FAILED_FELL
		return due
	else:
		outside += 1
		if outside > def.leave_grace_ticks:
			result = FAILED_LEFT
			return due
	while next_wave < def.waves.size() and def.waves[next_wave].at_ticks <= elapsed:
		due.append(next_wave)
		next_wave += 1
	elapsed += 1
	if elapsed >= def.duration_ticks:
		result = WON
	return due


## Whole seconds left (rounded up), for the tracker.
func seconds_left(tps: float) -> int:
	return ceili(maxi(0, def.duration_ticks - elapsed) / tps)


## Whole seconds left before leaving fails it (rounded up); -1 while a
## defender is inside.
func grace_left(tps: float) -> int:
	if outside <= 0:
		return -1
	return ceili(maxi(0, def.leave_grace_ticks - outside) / tps)


## The tracker's text for a running event: "52 s to hold" or, with nobody
## inside, "back to the spot: 3 s".
static func status_text(seconds: int, grace: int) -> String:
	if grace >= 0:
		return "return within %d s!" % grace
	return "%d s to hold" % seconds


## The enemy id of wave enemy `slot` of wave `wave` at the event spot with
## index `spot` (the interactable's index among the map's Interactables).
static func enemy_id(spot: int, wave: int, slot: int) -> int:
	return -(ID_BASE + spot * 1000 + wave * 100 + slot)


static func is_event_id(id: int) -> bool:
	return id <= -ID_BASE


## The spot index an event enemy id names, or -1.
static func spot_of(id: int) -> int:
	if not is_event_id(id):
		return -1
	return ((-id) - ID_BASE) / 1000


## The wave index an event enemy id names, or -1.
static func wave_of(id: int) -> int:
	if not is_event_id(id):
		return -1
	return (((-id) - ID_BASE) % 1000) / 100


## The definition whose `at` is interactable `spot_id`, or null.
static func def_at(defs: Dictionary, spot_id: String) -> Def:
	for d: Def in defs.values():
		if d.at == spot_id:
			return d
	return null


## Where `count` enemies of a wave appear: (x, z) offsets on a circle of
## `distance` m round the spot, starting at angle `start` (radians), spread
## over a half circle so they come from one side. Server only (trig is fine).
static func spawn_offsets(count: int, distance: float, start: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in count:
		var angle := start + (PI * (i + 0.5) / maxf(1.0, float(count)) if count > 1 else 0.0)
		out.append(Vector2(cos(angle), sin(angle)) * distance)
	return out
