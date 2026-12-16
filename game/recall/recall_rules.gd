class_name RecallRules
extends RefCounted
## Recall to the nearest town (RecallSystem): which town, when a recall may
## start, what stops one under way, and the cooldown's text. Pure, unit tested.

const NO_TOWN := "There's no town to recall to here."
const DEFEATED := "You can't recall while defeated."
const IN_COMBAT := "Can't recall in combat."
const BUSY := "Finish what you're doing first."
const INTERRUPTED := "Recall interrupted."
const HIT := "Recall interrupted: you were hit."
const COMBAT_STARTED := "Recall interrupted: you're in combat."
const MOVED := "Recall cancelled: you moved."


## Of `towns`, the index of the one nearest `from` (horizontally; the first on
## a tie); -1 if there are none.
static func nearest_town(towns: PackedVector3Array, from: Vector3) -> int:
	var best := -1
	var best_distance := INF
	for i in towns.size():
		var d := Vector2(towns[i].x - from.x, towns[i].z - from.z).length_squared()
		if d < best_distance:
			best_distance = d
			best = i
	return best


## Why a player in `state` can't start a recall now, or "". `has_town`: the map
## has a town; `cooldown_left`: ticks until the last recall's cooldown ends;
## `busy`: another action holds the player (a recall already under way, too);
## `needs_out_of_combat`: recall.cfg [recall] out_of_combat.
static func start_error(state: PlayerState, has_town: bool, cooldown_left: int,
		ticks_per_second: int, busy: bool, needs_out_of_combat: bool) -> String:
	if not has_town:
		return NO_TOWN
	if state.dead:
		return DEFEATED
	if cooldown_left > 0:
		return "Recall ready in %s." % time_text(cooldown_left, ticks_per_second)
	if needs_out_of_combat and state.combat_ticks > 0:
		return IN_COMBAT
	if (busy or state.is_equipping() or not state.can_act() or state.is_attacking()
			or state.dodge_tick >= 0 or state.swap_tick >= 0):
		return BUSY
	return ""


## Why a recall under way stops now, or "" while it goes on. `health_at_start`:
## the player's health when it started; `move`/`buttons`: its last simulated
## input (CraftProgress.is_moving: a recall means standing still).
## `lock_running`: the cast's lock (PlayerState.equip_left) still runs (false
## on the step it ran out, when the recall is about to finish).
static func interruption(state: PlayerState, health: float, health_at_start: float,
		move: Vector2, buttons: int, needs_out_of_combat: bool, lock_running := true) -> String:
	if state.dead or (lock_running and not state.is_equipping()) or not state.can_act():
		return INTERRUPTED
	if health < health_at_start:
		return HIT
	if needs_out_of_combat and state.combat_ticks > 0:
		return COMBAT_STARTED
	if CraftProgress.is_moving(move, buttons):
		return MOVED
	return ""


## "3:12" (minutes:seconds, rounded up so it never says 0:00 while waiting).
static func time_text(ticks: int, ticks_per_second: int) -> String:
	var seconds := ceili(maxf(0.0, float(ticks)) / float(maxi(1, ticks_per_second)))
	return "%d:%02d" % [seconds / 60, seconds % 60]


## The HUD's Recall line: "[B] Recall 3:12" while `seconds_left` (> 0) runs,
## else "" (no line while Recall is ready; Evan, 2026-12-16). `key` = the
## bound key's label.
static func hud_text(key: String, seconds_left: float) -> String:
	if seconds_left <= 0.0:
		return ""
	return "[%s] Recall %s" % [key, time_text(ceili(seconds_left * 1000.0), 1000)]


## Client: seconds left at `now_msec` for a cooldown the server said had
## `seconds` left when it arrived at `received_msec` (0 once it's over).
static func seconds_left(seconds: float, received_msec: int, now_msec: int) -> float:
	return maxf(0.0, seconds - float(now_msec - received_msec) / 1000.0)


## Ticks of cooldown left at tick `now` for a recall that becomes ready at
## `ready_at` (0 once it's ready).
static func cooldown_left(ready_at: int, now: int) -> int:
	return maxi(0, ready_at - now)


## Where a recall to `town` lands: `radius` m out at `angle` (radians), on the
## town's level ground (a town marker stands on level ground, like a spawn point).
static func arrival(town: Vector3, angle: float, radius: float) -> Vector3:
	return town + Vector3(cos(angle), 0.0, sin(angle)) * radius
