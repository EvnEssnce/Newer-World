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
## hit window. Rolls follow the dodge's progress the same way, and jumps the
## body's vertical speed.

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
## In the air: standing and running jumps.
const JUMP := "jump"
const JUMP_RUNNING := "jump_running"
## Abilities' moves ([ability_moves] in data/animations.cfg picks one per ability).
const THRUST := "thrust_two_hand"
const THRUST_SLASH := "thrust_slash"
const CROSS_SLASH := "cross_slash"
const THROW := "throw"
const LEAP := "leap_attack"
## Weapons' own guards ([weapon_blocks]).
const BLOCK_SPEAR := "block_spear"
const BLOCK_DUAL := "block_dual"
## Every clip, by the name it has in the shared library (and its file name
## in assets/animations/mixamo/).
const CLIPS: Array[String] = [IDLE, WALK, RUN, ROLL, LIGHT, HEAVY, BLOCK, STAGGER, DEATH,
		WALK_BACK, WALK_LEFT, WALK_RIGHT, RUN_BACK, RUN_LEFT, RUN_RIGHT, JUMP, JUMP_RUNNING,
		THRUST, THRUST_SLASH, CROSS_SLASH, THROW, LEAP, BLOCK_SPEAR, BLOCK_DUAL]
## Clips that loop (the rest play once and hold their last frame).
const LOOPED: Array[String] = [IDLE, WALK, RUN, BLOCK,
		WALK_BACK, WALK_LEFT, WALK_RIGHT, RUN_BACK, RUN_LEFT, RUN_RIGHT]
## Clips whose hips never rise above where they start: the sim (or a leap's
## cosmetic lift) moves the body up, the clip only tucks the legs.
const HIPS_CAPPED: Array[String] = [JUMP, JUMP_RUNNING, LEAP]
## Clips that hold one long weapon in both hands: the spear points from the
## right hand through the left (Player._hold_weapons).
const TWO_HANDED: Array[String] = [THRUST, BLOCK_SPEAR]
## The guard's leg clips: [walk, run] for back, left and right.
const GUARD_CLIPS := {"back": [WALK_BACK, RUN_BACK], "left": [WALK_LEFT, RUN_LEFT],
		"right": [WALK_RIGHT, RUN_RIGHT]}
## The light and heavy attacks' moves, and an ability's move that is the guard
## (no clip of its own: Riposte, Shield Charge).
const LIGHT_MOVE := "light"
const HEAVY_MOVE := "heavy"
const GUARD_MOVE := "guard"

## The clip to show.
var clip := IDLE
## True: show exactly `time` (s into the clip). False: let the clip run on
## (a loop) at `speed`.
var seek := false
var time := 0.0
var speed := 1.0
## A clip the upper body plays over `clip` ("" = none): the guard while
## walking or running with block held.
var upper := ""
## Seconds into `upper` it holds still at (a weapon's own guard), or -1: it
## loops on from where it was.
var upper_time := -1.0


## A part of a clip one attack plays: the windup plays start..hit.x, the hit
## windows hit.x..hit.y and the recovery hit.y..end (s into the clip; end < 0 =
## the clip's end).
class Move:
	var clip := HEAVY
	var start := 0.0
	var hit := Vector2.ZERO
	var end := -1.0

	static func create(clip_name: String, from: float, hit_span: Vector2, to: float) -> Move:
		var m := Move.new()
		m.clip = clip_name
		m.start = from
		m.hit = hit_span
		m.end = to
		return m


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
	## Moves by id: "light", "heavy" and every [move_<id>].
	var moves: Dictionary[String, Move] = {}
	## Ability id -> move id ("guard" = the block); unlisted abilities play "heavy".
	var ability_moves: Dictionary[String, String] = {}
	## Weapon id -> its own guard clip (held still at block_holds[clip]).
	var weapon_blocks: Dictionary[String, String] = {}
	var block_holds: Dictionary[String, float] = {}
	## The part of each jump clip played in the air: x at take-off, y coming down
	## as fast as it went up (s into the clip), by clip name.
	var jump_spans: Dictionary[String, Vector2] = {}
	## A jump's take-off speed (m/s, movement.cfg) and how long a fall (not a
	## jump) is in the air before it shows the jump clip.
	var jump_speed := 5.5
	var air_delay := 0.15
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
		_tuned.idle_below = _value("locomotion", "idle_below")
		_tuned.run_from = _value("locomotion", "run_from")
		_tuned.walk_clip_speed = _value("locomotion", "walk_clip_speed")
		_tuned.run_clip_speed = _value("locomotion", "run_clip_speed")
		_tuned.min_play_speed = _value("locomotion", "min_play_speed")
		_tuned.max_play_speed = _value("locomotion", "max_play_speed")
		_tuned.blend = _value("locomotion", "blend")
		_tuned.forward_within = _value("guard_moves", "forward_within")
		_tuned.back_beyond = _value("guard_moves", "back_beyond")
		for pair: Array in GUARD_CLIPS.values():
			for clip_name: String in pair:
				_tuned.guard_speeds[clip_name] = _value("guard_moves", clip_name)
		_tuned.moves[LIGHT_MOVE] = Move.create(LIGHT, 0.0, Vector2(
				_value("attack_light", "hit_start"), _value("attack_light", "hit_end")), -1.0)
		_tuned.moves[HEAVY_MOVE] = Move.create(HEAVY, 0.0, Vector2(
				_value("attack_heavy", "hit_start"), _value("attack_heavy", "hit_end")), -1.0)
		for section in Tuning.get_sections("animations"):
			if not section.begins_with("move_"):
				continue
			var clip_name: String = _value(section, "clip")
			if clip_name not in CLIPS:
				push_error("animations.cfg [%s]: no clip %s" % [section, clip_name])
				continue
			_tuned.moves[section.trim_prefix("move_")] = Move.create(clip_name,
					_value(section, "start"),
					Vector2(_value(section, "hit_start"), _value(section, "hit_end")),
					_value(section, "end"))
		for ability_id in Tuning.get_keys("animations", "ability_moves"):
			var move_id: String = _value("ability_moves", ability_id)
			if move_id != GUARD_MOVE and not _tuned.moves.has(move_id):
				push_error("animations.cfg [ability_moves] %s: no move %s" % [ability_id, move_id])
				continue
			_tuned.ability_moves[ability_id] = move_id
		for weapon_id in Tuning.get_keys("animations", "weapon_blocks"):
			var clip_name: String = _value("weapon_blocks", weapon_id)
			if clip_name not in CLIPS:
				push_error("animations.cfg [weapon_blocks] %s: no clip %s" % [weapon_id, clip_name])
				continue
			_tuned.weapon_blocks[weapon_id] = clip_name
			_tuned.block_holds[clip_name] = _value(clip_name, "hold")
		for clip_name in [JUMP, JUMP_RUNNING]:
			_tuned.jump_spans[clip_name] = Vector2(_value(clip_name, "start"),
					_value(clip_name, "end"))
		_tuned.air_delay = _value(JUMP, "air_delay")
		_tuned.jump_speed = Tuning.get_value("movement", "player", "jump_velocity")
		_tuned.roll_span = Vector2(_value("roll", "start"), _value("roll", "end"))
		_tuned.roll_blend_out = _value("roll", "blend_out")
		_tuned.stagger_speed = _value("stagger", "speed")
		_tuned.death_speed = _value("death", "speed")
	return _tuned


static func _value(section: String, key: String) -> Variant:
	return Tuning.get_value("animations", section, key)


## The clip and its time for one drawn frame. `attack`/`attack_tick` and
## `dodge_progress` as Player._show gets them (attack null / tick -1 when not
## attacking; progress -1 when not rolling); `ground_velocity` the horizontal
## velocity (m/s) relative to the drawn facing: x to its right, y ahead;
## `vertical_speed` its drawn vertical speed (m/s, up = positive); `air_time`
## seconds since the drawn body left the floor (-1 on the floor);
## `dead_time` / `stagger_time` seconds since the drawn death / stagger began;
## `rise` 0..1 as a Rebirth stands the body back up.
static func pick(view: PlayerState, attack: AttackParams, attack_tick: float,
		dodge_progress: float, ground_velocity: Vector2, vertical_speed: float, air_time: float,
		dead_time: float, stagger_time: float, rise: float, t: Timing) -> PlayerAnimation:
	var a := PlayerAnimation.new()
	var ground_speed := ground_velocity.length()
	var guarding := view.blocking
	var move: Move = null
	if attack != null and attack_tick >= 0.0:
		var move_id := move_of(view, attack, t)
		if move_id == GUARD_MOVE:
			guarding = true
		else:
			move = t.moves.get(move_id, t.moves.get(HEAVY_MOVE))
	var guard := guard_clip(view, t)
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
	elif move != null:
		a.clip = move.clip
		a.seek = true
		a.time = attack_time(attack, attack_tick, move, t.length(a.clip))
	elif air_time >= 0.0 and (air_time >= t.air_delay or vertical_speed > t.jump_speed * 0.5):
		a.clip = JUMP_RUNNING if ground_speed >= t.run_from else JUMP
		a.seek = true
		a.time = jump_time(vertical_speed, t.jump_spans.get(a.clip, Vector2(0.0, 1.0)),
				t.jump_speed)
	elif guarding and ground_speed < t.idle_below:
		a.clip = guard
		_hold(a, guard, t)
	elif ground_speed < t.idle_below:
		a.clip = IDLE
	elif ground_speed < t.run_from:
		a.clip = WALK
		a.speed = clampf(ground_speed / t.walk_clip_speed, t.min_play_speed, t.max_play_speed)
	else:
		a.clip = RUN
		a.speed = clampf(ground_speed / t.run_clip_speed, t.min_play_speed, t.max_play_speed)
	if guarding and a.clip in [WALK, RUN]:
		# The legs walk the way the body moves (it faces the aim); the arms
		# keep the guard up.
		var side := guard_direction(ground_velocity, t)
		if side != "":
			var running := a.clip == RUN
			a.clip = GUARD_CLIPS[side][1 if running else 0]
			a.speed = clampf(ground_speed / t.guard_speeds.get(a.clip, 1.0),
					t.min_play_speed, t.max_play_speed)
		a.upper = guard
		a.upper_time = t.block_holds.get(guard, -1.0)
	return a


## The move an attack plays: "light", "heavy", or an ability's from
## [ability_moves] ("heavy" when it isn't listed; "guard" = the block).
static func move_of(view: PlayerState, attack: AttackParams, t: Timing) -> String:
	if view.attack_type == PlayerState.ATTACK_LIGHT:
		return LIGHT_MOVE
	var ability := attack as AbilityParams
	if ability and view.attack_type != PlayerState.ATTACK_HEAVY:
		return t.ability_moves.get(ability.id, HEAVY_MOVE)
	return HEAVY_MOVE


## The guard's clip for the weapon that's out: its own ([weapon_blocks]) or the
## shield block.
static func guard_clip(view: PlayerState, t: Timing) -> String:
	if view.equipped >= 0 and view.equipped < view.weapons.size():
		return t.weapon_blocks.get(view.weapons[view.equipped], BLOCK)
	return BLOCK


## A guard clip with a hold time is shown still at it; the shield block loops.
static func _hold(a: PlayerAnimation, guard: String, t: Timing) -> void:
	if t.block_holds.has(guard):
		a.seek = true
		a.time = t.block_holds[guard]


## Seconds into a jump clip for a vertical speed: take-off (rising at
## `jump_speed`) at span.x, the top of the jump halfway, coming down as fast at
## span.y (held there for a longer fall).
static func jump_time(vertical_speed: float, span: Vector2, jump_speed: float) -> float:
	var phase := clampf(0.5 - vertical_speed / (2.0 * maxf(jump_speed, 0.001)), 0.0, 1.0)
	return lerpf(span.x, span.y, phase)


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


## Seconds into a move's clip for `tick` of `attack`: the windup plays the
## move from its start up to its hit window, the strike plays the hit window,
## the recovery plays the rest up to the move's end, each stretched or
## squeezed to fit.
static func attack_time(attack: AttackParams, tick: float, move: Move, length: float) -> float:
	var end := move.end if move.end >= 0.0 else length
	var strike := strike_ticks(attack)
	var total := float(attack.total_ticks())
	var time := 0.0
	if tick < strike.x:
		time = lerpf(move.start, move.hit.x, tick / strike.x)
	elif tick < strike.y:
		time = lerpf(move.hit.x, move.hit.y, (tick - strike.x) / (strike.y - strike.x))
	elif total > strike.y:
		time = lerpf(move.hit.y, end, (tick - strike.y) / (total - strike.y))
	else:
		time = end
	return clampf(time, 0.0, length)
