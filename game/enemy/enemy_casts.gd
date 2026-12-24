class_name EnemyCasts
extends RefCounted
## An enemy's zone casts: areas it puts down at its feet (or its target's:
## `at`) while it fights
## (data/enemy_<kind>.cfg [cast_<id>] sections; data/zones.cfg for the zone
## kinds). The Gloamwarden's campmate ward and frost pulse (design/enemies.md).
## The definitions live in EnemyParams.casts; this object is one enemy's
## timers. Server only, pure and unit tested.

## Cast it whenever its cooldown is ready while fighting.
const WHEN_IN_COMBAT := "in_combat"
## Cast it only when its target is within `range` m (horizontally).
const WHEN_TARGET_NEAR := "target_near"
## Placed at its own feet (the default).
const AT_SELF := "self"
## Placed at its target's feet as enemies see it (a decoy counts): the Rime
## Warden's frost rings, a telegraphed circle to step out of.
const AT_TARGET := "target"
## One at the feet of every player it fights (its threat table), so a boss
## keeps a whole group moving: Old Cinderhide's eruptions. Players standing
## together share one (`apart`).
const AT_EVERYONE := "everyone"


## One [cast_<id>] section.
class Cast:
	extends RefCounted
	var id := ""
	## The zone kind it places (data/zones.cfg [zone_<kind>]).
	var zone := ""
	var when := WHEN_IN_COMBAT
	## For WHEN_TARGET_NEAR: how near its target must be (m).
	var reach := 0.0
	## Ticks from one cast to the next.
	var cooldown_ticks := 60
	## Ticks from the start of a fight to the first cast.
	var first_ticks := 0
	## Where it lands: AT_SELF, AT_TARGET or AT_EVERYONE.
	var at := AT_SELF


## Ticks until each cast is ready (index = the cast's).
var _left := PackedInt32Array()
var _fighting := false


## Every [cast_<id>] section of `file`, in file order.
static func from_tuning(file: String, tps: float) -> Array[Cast]:
	var result: Array[Cast] = []
	for section in Tuning.get_sections(file):
		if not section.begins_with("cast_"):
			continue
		var cast := Cast.new()
		cast.id = section.trim_prefix("cast_")
		cast.zone = Tuning.get_value(file, section, "zone")
		cast.when = Tuning.get_optional(file, section, "when", WHEN_IN_COMBAT)
		cast.reach = maxf(0.0, Tuning.get_optional(file, section, "range", 0.0))
		cast.cooldown_ticks = maxi(1, roundi(float(Tuning.get_value(file, section, "cooldown")) * tps))
		cast.first_ticks = maxi(0, roundi(float(Tuning.get_optional(file, section, "first_after", 0.0)) * tps))
		cast.at = str(Tuning.get_optional(file, section, "at", AT_SELF))
		result.append(cast)
	return result


## Problems with a kind's casts (EnemyParams.validate).
static func problems(casts: Array[Cast]) -> PackedStringArray:
	var result := PackedStringArray()
	for cast in casts:
		if ZoneParams.get_kind(cast.zone) == null:
			result.append("cast_%s: unknown zone '%s'" % [cast.id, cast.zone])
		if cast.when != WHEN_IN_COMBAT and cast.when != WHEN_TARGET_NEAR:
			result.append("cast_%s: when must be \"%s\" or \"%s\"" % [cast.id, WHEN_IN_COMBAT, WHEN_TARGET_NEAR])
		elif cast.when == WHEN_TARGET_NEAR and cast.reach <= 0.0:
			result.append("cast_%s: target_near needs a range above 0" % cast.id)
		if cast.at not in [AT_SELF, AT_TARGET, AT_EVERYONE]:
			result.append("cast_%s: at must be \"%s\", \"%s\" or \"%s\"" % [
					cast.id, AT_SELF, AT_TARGET, AT_EVERYONE])
	return result


## One tick. in_combat: it's fighting (chasing or swinging at a target, or
## staggered in a fight); out of combat every timer goes back to its
## first_after. able: it may cast this tick (not staggered or stunned).
## target_distance: horizontal m to its target (INF = none). Returns the zone
## kinds to place now, in file order; each cast's cooldown starts as it does.
func step(casts: Array[Cast], in_combat: bool, able: bool, target_distance: float) -> PackedStringArray:
	var result := PackedStringArray()
	if _left.size() != casts.size():
		_left.resize(casts.size())
		_fighting = false
	if not in_combat:
		_fighting = false
		return result
	if not _fighting:
		_fighting = true
		for i in casts.size():
			_left[i] = casts[i].first_ticks
	for i in casts.size():
		if _left[i] > 0:
			_left[i] -= 1
	if not able:
		return result
	for i in casts.size():
		var cast := casts[i]
		if _left[i] > 0:
			continue
		if cast.when == WHEN_TARGET_NEAR and target_distance > cast.reach:
			continue
		result.append(cast.zone)
		_left[i] = cast.cooldown_ticks
	return result


## Ticks until cast i is ready (tests, debugging).
func ticks_left(i: int) -> int:
	return _left[i] if i < _left.size() else 0


## Where a cast of `zone_kind` lands (the first of `casts` placing it):
## its `at`, or AT_SELF when there is none.
static func placement(casts: Array[Cast], zone_kind: String) -> String:
	for cast in casts:
		if cast.zone == zone_kind:
			return cast.at
	return AT_SELF


## `spots` without those within `radius` m (horizontally) of an earlier one
## kept: a player already inside someone else's circle doesn't get a second.
static func apart(spots: PackedVector3Array, radius: float) -> PackedVector3Array:
	var kept := PackedVector3Array()
	for spot in spots:
		var free := true
		for other in kept:
			if Vector2(spot.x - other.x, spot.z - other.z).length() <= radius:
				free = false
				break
		if free:
			kept.append(spot)
	return kept
