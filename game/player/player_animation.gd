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
		WALK_BACK, WALK_LEFT, WALK_RIGHT, RUN_BACK, RUN_LEFT, RUN_RIGHT]
## Clips that loop (the rest play once and hold their last frame).
const LOOPED: Array[String] = [IDLE, WALK, RUN, BLOCK,
		WALK_BACK, WALK_LEFT, WALK_RIGHT, RUN_BACK, RUN_LEFT, RUN_RIGHT]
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
## A looped clip the upper body plays over `clip` ("" = none): the guard while
## walking or running with block held.
var upper := ""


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
## `rise` 0..1 as a Rebirth stands the body back up.
static func pick(view: PlayerState, attack: AttackParams, attack_tick: float,
		dodge_progress: float, ground_velocity: Vector2, dead_time: float, stagger_time: float,
		rise: float, t: Timing) -> PlayerAnimation:
	var a := PlayerAnimation.new()
	var ground_speed := ground_velocity.length()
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
		a.clip = LIGHT if light else HEAVY
		a.seek = true
		a.time = attack_time(attack, attack_tick, t.light_hit if light else t.heavy_hit,
				t.length(a.clip))
	elif view.blocking and ground_speed < t.idle_below:
		a.clip = BLOCK
	elif ground_speed < t.idle_below:
		a.clip = IDLE
	elif ground_speed < t.run_from:
		a.clip = WALK
		a.speed = clampf(ground_speed / t.walk_clip_speed, t.min_play_speed, t.max_play_speed)
	else:
		a.clip = RUN
		a.speed = clampf(ground_speed / t.run_clip_speed, t.min_play_speed, t.max_play_speed)
	if view.blocking and a.clip in [WALK, RUN]:
		# The legs walk the way the body moves (it faces the aim); the arms
		# keep the guard up.
		var side := guard_direction(ground_velocity, t)
		if side != "":
			var running := a.clip == RUN
			a.clip = GUARD_CLIPS[side][1 if running else 0]
			a.speed = clampf(ground_speed / t.guard_speeds.get(a.clip, 1.0),
					t.min_play_speed, t.max_play_speed)
		a.upper = BLOCK
	return a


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
	return t.roll_blend_out if from == ROLL and clip != ROLL else t.blend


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
