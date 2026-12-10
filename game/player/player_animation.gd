class_name PlayerAnimation
extends RefCounted
## Which clip a player's model plays and where in it (client, drawing only).
## Built from the same drawn state Player._show uses (the predicted state for
## the local player, the interpolated one for others), so nothing here touches
## the sim. Pure: tests/test_player_animation.gd.
##
## Attack clips are seeked, not played: the attack's windup, hit windows and
## recovery (ticks from the weapon file) map onto the clip's own swing, marked
## by data/animations.cfg, so a tuning edit to an attack keeps the swing on its
## hit window. Rolls follow the dodge's progress the same way.
##
## Moving while attacking (or blocking, or in the air), the legs play their own
## clip and the swing (or guard) plays on the upper body (`upper`).

const IDLE := "idle"
const WALK := "walk"
const RUN := "run"
const ROLL := "roll"
const LIGHT := "attack_light"
const HEAVY := "attack_heavy"
const BLOCK := "block"
const STAGGER := "stagger"
const DEATH := "death"
## The legs' clips while blocking and moving other than forward (the guard's
## stance: Mixamo's sword-and-shield strafes).
const WALK_BACK := "walk_back"
const WALK_LEFT := "strafe_left"
const WALK_RIGHT := "strafe_right"
const RUN_BACK := "run_back"
const RUN_LEFT := "run_strafe_left"
const RUN_RIGHT := "run_strafe_right"
## Every clip, by the name it has in the shared library (and its file name
## in assets/animations/mixamo/).
const CLIPS: Array[String] = [IDLE, WALK, RUN, ROLL, LIGHT, HEAVY, BLOCK, STAGGER, DEATH,
		WALK_BACK, WALK_LEFT, WALK_RIGHT, RUN_BACK, RUN_LEFT, RUN_RIGHT, AIR]
## Clips that loop (the rest play once and hold their last frame).
const LOOPED: Array[String] = [IDLE, WALK, RUN, BLOCK,
		WALK_BACK, WALK_LEFT, WALK_RIGHT, RUN_BACK, RUN_LEFT, RUN_RIGHT]
## Airborne (a jump or a fall): the run clip's stride held as a leap (no jump
## clip yet). Its own name so changing to or from it crossfades.
const AIR := "air"
## Clips made from another clip's file (name -> the file's clip name).
const SOURCES := {AIR: RUN}
## The guard's leg clips: [walk, run] for back, left and right.
const GUARD_CLIPS := {"back": [WALK_BACK, RUN_BACK], "left": [WALK_LEFT, RUN_LEFT],
		"right": [WALK_RIGHT, RUN_RIGHT]}

## The clip to show.
var clip := IDLE
## True: show exactly `time` (s into the clip). False: let the clip run on
## (a loop) at `speed`.
var seek := false
var time := 0.0
var speed := 1.0
## A clip the upper body plays over `clip` ("" = none): the guard (looped)
## while walking or running with block held, or the attack's swing (seeked)
## while attacking on the move.
var upper := ""
## True: the upper body shows exactly `upper_time` (s into `upper`), and the
## chest keeps the clip's own turn whatever the legs' hips do (a swing).
## False: `upper` loops on.
var upper_seek := false
var upper_time := 0.0
## True when the attack plays over walking (or airborne) legs (pass it back to the next
## frame's pick: the switch back to the whole-body swing has hysteresis).
var attack_on_move := false


## data/animations.cfg plus each clip's length (seconds, read from the clip).
class Timing:
	var idle_below := 0.3
	var run_from := 3.5
	var walk_clip_speed := 1.5
	var run_clip_speed := 4.5
	var min_play_speed := 0.6
	var max_play_speed := 1.6
	var blend := 0.12
	## Blocking: degrees off the facing within which the legs walk forward, and
	## beyond which they walk backward (sideways in between).
	var forward_within := 50.0
	var back_beyond := 130.0
	## The guard's leg clips' own foot speeds (m/s), by clip name.
	var guard_speeds: Dictionary[String, float] = {}
	## Seconds into the clip where its swing's hit window starts (x) and ends (y).
	var light_hit := Vector2(0.4, 0.6)
	var heavy_hit := Vector2(0.8, 1.1)
	## The part of the roll clip played over one dodge: start (x), end (y), s.
	var roll_span := Vector2(0.0, 1.0)
	## Seconds to blend out of a roll into the next clip.
	var roll_blend_out := 0.25
	## Attacking on the move: the legs walk or run under the swing from this
	## ground speed (m/s), and go back to the whole-body swing below
	## `attack_move_below` (lower: no flicker around one threshold).
	var attack_move_from := 0.8
	var attack_move_below := 0.5
	## Seconds the swing eases onto or off the upper body.
	var upper_blend := 0.15
	## Airborne: seconds off the ground before the leap pose shows (steps and
	## bumps stay on the legs' clip), the part of its clip it plays (start x,
	## end y, s) over `air_play` s and then holds, and the landing's blend (s).
	var air_after := 0.12
	var air_span := Vector2(0.2, 0.3)
	var air_play := 0.5
	var land_blend := 0.15
	## Playback speed of the stagger clip from the moment a stagger starts.
	var stagger_speed := 1.0
	## Playback speed of the death clip (it stands a moment before falling).
	var death_speed := 1.0
	## Clip name -> length in seconds.
	var lengths: Dictionary[String, float] = {}

	func length(clip_name: String) -> float:
		return lengths.get(clip_name, 1.0)


static var _tuned: Timing
static var _tuned_version := -1


## The live tuning (rebuilt when Tuning.version moves); `lengths` is filled
## in by whoever owns the clips (CharacterModel).
static func tuned() -> Timing:
	if _tuned == null or _tuned_version != Tuning.version:
		var lengths: Dictionary[String, float] = {}
		if _tuned:
			lengths = _tuned.lengths
		_tuned_version = Tuning.version
		_tuned = Timing.new()
		_tuned.lengths = lengths
		_tuned.idle_below = Tuning.get_value("animations", "locomotion", "idle_below")
		_tuned.run_from = Tuning.get_value("animations", "locomotion", "run_from")
		_tuned.walk_clip_speed = Tuning.get_value("animations", "locomotion", "walk_clip_speed")
		_tuned.run_clip_speed = Tuning.get_value("animations", "locomotion", "run_clip_speed")
		_tuned.min_play_speed = Tuning.get_value("animations", "locomotion", "min_play_speed")
		_tuned.max_play_speed = Tuning.get_value("animations", "locomotion", "max_play_speed")
		_tuned.blend = Tuning.get_value("animations", "locomotion", "blend")
		_tuned.forward_within = Tuning.get_value("animations", "guard_moves", "forward_within")
		_tuned.back_beyond = Tuning.get_value("animations", "guard_moves", "back_beyond")
		for pair: Array in GUARD_CLIPS.values():
			for clip_name: String in pair:
				_tuned.guard_speeds[clip_name] = Tuning.get_value("animations", "guard_moves",
						clip_name)
		_tuned.light_hit = Vector2(Tuning.get_value("animations", "attack_light", "hit_start"),
				Tuning.get_value("animations", "attack_light", "hit_end"))
		_tuned.heavy_hit = Vector2(Tuning.get_value("animations", "attack_heavy", "hit_start"),
				Tuning.get_value("animations", "attack_heavy", "hit_end"))
		_tuned.attack_move_from = Tuning.get_value("animations", "attack_moving", "move_from")
		_tuned.attack_move_below = Tuning.get_value("animations", "attack_moving", "move_below")
		_tuned.upper_blend = Tuning.get_value("animations", "attack_moving", "upper_blend")
		_tuned.air_after = Tuning.get_value("animations", "air", "after")
		_tuned.air_span = Vector2(Tuning.get_value("animations", "air", "start"),
				Tuning.get_value("animations", "air", "end"))
		_tuned.air_play = Tuning.get_value("animations", "air", "play_time")
		_tuned.land_blend = Tuning.get_value("animations", "air", "land_blend")
		_tuned.roll_span = Vector2(Tuning.get_value("animations", "roll", "start"),
				Tuning.get_value("animations", "roll", "end"))
		_tuned.roll_blend_out = Tuning.get_value("animations", "roll", "blend_out")
		_tuned.stagger_speed = Tuning.get_value("animations", "stagger", "speed")
		_tuned.death_speed = Tuning.get_value("animations", "death", "speed")
	return _tuned


## The clip and its time for one drawn frame. `attack`/`attack_tick` and
## `dodge_progress` as Player._show gets them (attack null / tick -1 when not
## attacking; progress -1 when not rolling); `ground_velocity` the horizontal
## velocity (m/s) relative to the drawn facing: x to its right, y ahead;
## `dead_time` / `stagger_time` seconds since the drawn death / stagger began;
## `rise` 0..1 as a Rebirth stands the body back up; `attack_on_move` the
## previous frame's pick's; `air_time` seconds since the drawn body left the
## ground (PlayerState.on_floor; negative on the ground).
static func pick(view: PlayerState, attack: AttackParams, attack_tick: float,
		dodge_progress: float, ground_velocity: Vector2, dead_time: float, stagger_time: float,
		rise: float, t: Timing, attack_on_move := false, air_time := -1.0) -> PlayerAnimation:
	var a := PlayerAnimation.new()
	var ground_speed := ground_velocity.length()
	var airborne := air_time >= t.air_after
	if view.dead:
		a.clip = DEATH
		a.seek = true
		var length := t.length(DEATH)
		# Falls over, lies at the clip's end, and a Rebirth plays it backwards.
		a.time = length * (1.0 - rise) if rise > 0.0 else minf(dead_time * t.death_speed, length)
	elif dodge_progress >= 0.0:
		a.clip = ROLL
		a.seek = true
		a.time = lerpf(t.roll_span.x, t.roll_span.y, clampf(dodge_progress, 0.0, 1.0))
	elif view.is_staggered() or view.is_forced():
		a.clip = STAGGER
		a.seek = true
		a.time = minf(stagger_time * t.stagger_speed, t.length(STAGGER))
	elif attack != null and attack_tick >= 0.0:
		var light := view.attack_type == PlayerState.ATTACK_LIGHT
		var swing := LIGHT if light else HEAVY
		var time := attack_time(attack, attack_tick, t.light_hit if light else t.heavy_hit,
				t.length(swing))
		if swings_on_the_move(attack, ground_speed, attack_on_move, airborne, t):
			# The legs walk or run (the way the body moves: it faces the aim
			# while attacking), or leap in the air, and the swing plays on the
			# upper body.
			if airborne:
				a._air_legs(air_time, t)
			else:
				a._move_legs(ground_velocity, true, t)
			a.upper = swing
			a.upper_seek = true
			a.upper_time = time
			a.attack_on_move = true
		else:
			a.clip = swing
			a.seek = true
			a.time = time
	elif airborne:
		a._air_legs(air_time, t)
		if view.blocking:
			a.upper = BLOCK
	elif view.blocking and ground_speed < t.idle_below:
		a.clip = BLOCK
	elif view.blocking:
		# The legs walk the way the body moves (it faces the aim); the arms
		# keep the guard up.
		a._move_legs(ground_velocity, true, t)
		a.upper = BLOCK
	elif ground_speed < t.idle_below:
		a.clip = IDLE
	else:
		a._move_legs(ground_velocity, false, t)
	return a


## Whether an attack plays over walking legs at `ground_speed` (m/s):
## from attack_move_from, and down to attack_move_below once it does
## (`before`); or over the leap pose while `airborne`. Never an ability that
## moves its user (a dash, a leap, a teleport): the whole body plays the swing
## through it.
static func swings_on_the_move(attack: AttackParams, ground_speed: float, before: bool,
		airborne: bool, t: Timing) -> bool:
	var ability := attack as AbilityParams
	if ability and ability.moves_user():
		return false
	return airborne or ground_speed >= (t.attack_move_below if before else t.attack_move_from)


## The leap pose, `air_time` s after leaving the ground.
func _air_legs(air_time: float, t: Timing) -> void:
	clip = AIR
	seek = true
	time = lerpf(t.air_span.x, t.air_span.y,
			clampf((air_time - t.air_after) / maxf(t.air_play, 0.001), 0.0, 1.0))


## The legs' clip and play speed for moving at `velocity` (relative to the
## facing): walk or run by speed; `facing_aim` (blocking, attacking: the body
## faces the aim, not where it goes) picks the backward or sideways clips.
func _move_legs(velocity: Vector2, facing_aim: bool, t: Timing) -> void:
	var ground_speed := velocity.length()
	var running := ground_speed >= t.run_from
	clip = RUN if running else WALK
	var foot_speed := t.run_clip_speed if running else t.walk_clip_speed
	var side := guard_direction(velocity, t) if facing_aim else ""
	if side != "":
		clip = GUARD_CLIPS[side][1 if running else 0]
		foot_speed = t.guard_speeds.get(clip, 1.0)
	speed = clampf(ground_speed / foot_speed, t.min_play_speed, t.max_play_speed)


## A world horizontal velocity (X, Z) relative to a body facing `yaw` (models
## face -Z): x to its right, y ahead.
static func facing_velocity(world: Vector2, yaw: float) -> Vector2:
	return Vector2(world.x * cos(yaw) - world.y * sin(yaw),
			-world.x * sin(yaw) - world.y * cos(yaw))


## Which way the legs go for a velocity relative to the facing (x right, y
## ahead): "" forward (within forward_within degrees), "back" (beyond
## back_beyond), else "left" or "right".
static func guard_direction(velocity: Vector2, t: Timing) -> String:
	var off := absf(rad_to_deg(atan2(velocity.x, velocity.y)))
	if off <= t.forward_within:
		return ""
	if off >= t.back_beyond:
		return "back"
	return "right" if velocity.x > 0.0 else "left"


## Seconds to crossfade from the clip `from` into this pick's.
func blend_from(from: String, t: Timing) -> float:
	if from == ROLL and clip != ROLL:
		return t.roll_blend_out
	if from == AIR and clip != AIR:
		return t.land_blend
	return t.blend

## The ticks (from the attack's start) its strike covers: the first hit
## window's start to the last's end; for an attack without a hitbox, the tick
## its projectile or zone goes out (else the end of its windup).
static func strike_ticks(attack: AttackParams) -> Vector2:
	if attack.shape != AttackParams.SHAPE_NONE:
		return Vector2(attack.windup_ticks, attack.recovery_start_tick())
	var at := attack.windup_ticks
	if not attack.projectile.is_empty():
		at = attack.projectile_tick
	elif not attack.zone.is_empty():
		at = attack.zone_tick
	at = clampi(at, 0, attack.total_ticks())
	return Vector2(at, at)


## Seconds into a swing clip for `tick` of `attack`: the windup plays the clip
## up to its hit window (`hit`: start, end, s), the strike plays the hit window,
## the recovery plays the rest, each stretched or squeezed to fit.
static func attack_time(attack: AttackParams, tick: float, hit: Vector2, length: float) -> float:
	var strike := strike_ticks(attack)
	var total := float(attack.total_ticks())
	var time := 0.0
	if tick < strike.x:
		time = hit.x * tick / strike.x
	elif tick < strike.y:
		time = lerpf(hit.x, hit.y, (tick - strike.x) / (strike.y - strike.x))
	elif total > strike.y:
		time = lerpf(hit.y, length, (tick - strike.y) / (total - strike.y))
	else:
		time = length
	return clampf(time, 0.0, length)
