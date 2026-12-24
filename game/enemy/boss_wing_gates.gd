class_name BossWingGates
extends RefCounted
## A boss that can't be beaten without Wing abilities (data/enemy_<kind>.cfg
## [wing_gates]; the Ashwing Matriarch, Act 3's 3.5). Every gate opens to any
## Wing ability of any class, so nobody needs a particular one, and one player
## opens it for everybody. Four gates, in order; each can be left out:
##
## 1. Lights: it circles out of reach (ALOFT) until every wing light of its
##    camp burns (WingLights: a Wing ability used beside each), then it lands.
## 2. Ward: on the ground it takes no damage until a Wing ability used within
##    `reach` tears its ward open for `open_ticks`; then the ward closes again.
## 3. Gap: at `gap_at` of its health (weapons take it no lower first) it flies to its next perch, warded again.
##    Only a glide crosses to it.
## 4. Finish: weapons can't take it below `finish_at` of its health. There it
##    is FINISHING: no hit harms it, and one last Wing ability ends it.
##
## Gates 2 and 4 need wings of `wing_level` (PlayerState.wing_level); lights
## have their own level (data/wing_lights.cfg).
##
## The definition is Def (EnemyParams.wing_gates); this object is one boss's
## progress. Server rules, pure and unit tested (tests/test_boss_wing_gates.gd).
## World._step_wing_gates runs it, World._on_wing_started feeds it. Clients see
## the statuses it names (each a ring and a line under the boss's health).

## A target this far (m) under its perch has fallen off it.
const PERCH_DROP := 1.5

enum Stage { ALOFT, GROUNDED, FINISHING }

## What a Wing ability near it did (wing_used).
const NOTHING := ""
const TOO_WEAK := "too_weak"
const TORN := "torn"
const FINISHED := "finished"
## What step() reports, once each.
const LANDED := "landed"
const WARD_CLOSED := "ward_closed"
const GAP := "gap"
const LAST_CORES := "last_cores"


## One kind's [wing_gates] section.
class Def:
	extends RefCounted
	## Wing level that tears the ward and ends it.
	var wing_level := 3
	## How near (m, horizontal) a Wing ability must start.
	var reach := 15.0
	## Starts aloft until its camp's wing lights burn.
	var lights := false
	## Its height (m) while aloft, the circle's radius (m) and seconds per turn.
	var aloft_height := 7.0
	var aloft_radius := 6.0
	var aloft_period := 9.0
	## Ticks to land, take off or cross to a perch.
	var flight_ticks := 60
	## Ticks a torn ward stays open; 0 = no ward.
	var open_ticks := 0
	## Health fraction at which it flies to its next perch; 0 = never.
	var gap_at := 0.0
	## Health fraction weapons can't take it below; 0 = no last gate.
	var finish_at := 0.0
	## It never walks farther than this (m) from where it landed.
	var roam_radius := 0.0
	## Every player it fights farther than this (m) from it, for
	## abandon_ticks: the fight is over and it starts again.
	var abandon_range := 60.0
	var abandon_ticks := 300
	## Stage -> status id kept on it: "aloft", "ward", "torn", "finish".
	var statuses: Dictionary[String, String] = {}
	## Event -> feed line: LANDED, TORN, WARD_CLOSED, GAP, LAST_CORES,
	## FINISHED, TOO_WEAK.
	var texts: Dictionary[String, String] = {}


var stage := Stage.GROUNDED
## Ticks the torn ward stays open; 0 = closed.
var torn_left := 0
var gap_crossed := false
## Ticks it has been on the ground with nobody to fight.
var _alone := 0


## The [wing_gates] section of `file`, or null.
static func from_tuning(file: String, tps: float) -> Def:
	if not Tuning.has_value(file, "wing_gates", "wing_level"):
		return null
	var value := func(key: String) -> Variant: return Tuning.get_value(file, "wing_gates", key)
	var def := Def.new()
	def.wing_level = value.call("wing_level")
	def.reach = value.call("reach")
	def.lights = value.call("lights")
	def.aloft_height = value.call("aloft_height")
	def.aloft_radius = value.call("aloft_radius")
	def.aloft_period = value.call("aloft_period")
	def.flight_ticks = roundi(float(value.call("flight_time")) * tps)
	def.open_ticks = roundi(float(value.call("open_time")) * tps)
	def.gap_at = value.call("gap_at_health")
	def.finish_at = value.call("finish_at_health")
	def.roam_radius = value.call("roam_radius")
	def.abandon_range = value.call("abandon_range")
	def.abandon_ticks = roundi(float(value.call("abandon_time")) * tps)
	for key in ["aloft", "ward", "torn", "finish"]:
		def.statuses[key] = str(value.call(key + "_status"))
	for key in [LANDED, TORN, WARD_CLOSED, GAP, LAST_CORES, FINISHED, TOO_WEAK]:
		def.texts[key] = str(Tuning.get_optional(file, "wing_gates", key + "_text", ""))
	return def


## Problems with a [wing_gates] section (EnemyParams.validate).
## `status_exists` takes a status id. `leash`: the kind's leash_range.
static func problems(def: Def, status_exists: Callable, leash: float) -> PackedStringArray:
	var result := PackedStringArray()
	if def == null:
		return result
	if def.reach <= 0.0:
		result.append("[wing_gates] reach must be above 0")
	if def.flight_ticks <= 0 or def.aloft_period <= 0.0:
		result.append("[wing_gates] flight_time and aloft_period must be above 0")
	if def.gap_at < 0.0 or def.gap_at >= 1.0 or def.finish_at < 0.0 or def.finish_at >= 1.0:
		result.append("[wing_gates] gap_at_health and finish_at_health must be 0 to below 1")
	if def.gap_at > 0.0 and def.finish_at >= def.gap_at:
		result.append("[wing_gates] finish_at_health must be below gap_at_health")
	if def.roam_radius <= 0.0 or def.roam_radius >= leash:
		result.append("[wing_gates] roam_radius must be above 0 and below leash_range")
	if def.abandon_range <= def.roam_radius:
		result.append("[wing_gates] abandon_range must be beyond roam_radius")
	for key: String in def.statuses:
		if not status_exists.call(def.statuses[key]):
			result.append("[wing_gates] unknown %s_status '%s'" % [key, def.statuses[key]])
	return result


## Back to the start: spawned, respawned or its fight is over.
func reset(def: Def) -> void:
	stage = Stage.ALOFT if def.lights else Stage.GROUNDED
	torn_left = 0
	gap_crossed = false
	_alone = 0


## One tick. `lit` = all its lights burn, `health` = its health fraction.
## Returns what happened (LANDED, WARD_CLOSED, GAP, LAST_CORES).
func step(def: Def, lit: bool, health: float) -> PackedStringArray:
	var events := PackedStringArray()
	match stage:
		Stage.ALOFT:
			if lit:
				stage = Stage.GROUNDED
				_alone = 0
				events.append(LANDED)
		Stage.GROUNDED:
			if def.finish_at > 0.0 and health <= def.finish_at:
				stage = Stage.FINISHING
				torn_left = 0
				gap_crossed = true
				events.append(LAST_CORES)
			elif def.gap_at > 0.0 and not gap_crossed and health <= def.gap_at:
				gap_crossed = true
				torn_left = 0
				events.append(GAP)
			elif torn_left > 0:
				torn_left -= 1
				if torn_left == 0:
					events.append(WARD_CLOSED)
	return events


## True once nobody has fought it for abandon_ticks since it landed. `fought` =
## a player on its threat table is within abandon_range.
func abandoned(def: Def, fought: bool) -> bool:
	if stage == Stage.ALOFT or fought:
		_alone = 0
		return false
	_alone += 1
	return _alone >= def.abandon_ticks


## A player with wings of `level` used a Wing ability `distance` m away.
func wing_used(def: Def, level: int, distance: float) -> String:
	if stage == Stage.ALOFT or distance > def.reach:
		return NOTHING
	var finishing := stage == Stage.FINISHING
	if not finishing and def.open_ticks <= 0:
		return NOTHING
	if level < def.wing_level:
		return TOO_WEAK
	if finishing:
		return FINISHED
	torn_left = def.open_ticks
	return TORN


## Whether hits do nothing to it now.
func warded(def: Def) -> bool:
	return stage != Stage.GROUNDED or (def.open_ticks > 0 and torn_left == 0)


## `damage` cut so weapons leave it at the next gate's health at least: no
## burst of damage skips one.
func capped_damage(def: Def, damage: float, health: float, max_health: float) -> float:
	var gate := def.finish_at if gap_crossed else maxf(def.gap_at, def.finish_at)
	return minf(damage, maxf(0.0, health - gate * max_health)) if gate > 0.0 else damage


## Whether a target can be hit by one that stays within roam_radius of `home`:
## near enough, and not down in the gap.
static func reaches(def: Def, home: Vector3, target: Vector3, attack_range: float) -> bool:
	return (target.y > home.y - PERCH_DROP
			and Vector2(target.x - home.x, target.z - home.z).length() <= def.roam_radius + attack_range)


## The status it should carry now ("" = none).
func status(def: Def) -> String:
	match stage:
		Stage.ALOFT:
			return def.statuses.get("aloft", "")
		Stage.FINISHING:
			return def.statuses.get("finish", "")
	if def.open_ticks <= 0:
		return ""
	return def.statuses.get("torn" if torn_left > 0 else "ward", "")


## Where it flies while aloft, `ticks` after it took off, around `home`.
static func aloft_point(def: Def, home: Vector3, ticks: int, tps: float) -> Vector3:
	var angle := ticks / tps / def.aloft_period * TAU
	return home + Vector3(cos(angle) * def.aloft_radius, def.aloft_height, sin(angle) * def.aloft_radius)


## Where it is on a flight between two spots, `t` 0..1: an arc over the
## higher of them (straight down for a landing).
static func flight_point(from: Vector3, to: Vector3, t: float) -> Vector3:
	var eased := smoothstep(0.0, 1.0, t)
	var flat := Vector2(to.x - from.x, to.z - from.z).length()
	return from.lerp(to, eased) + Vector3.UP * sin(eased * PI) * flat * 0.2
