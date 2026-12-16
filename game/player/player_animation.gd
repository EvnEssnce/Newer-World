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
## In the air: standing and running jumps.
const JUMP := "jump"
const JUMP_RUNNING := "jump_running"
## Abilities' moves ([ability_moves] in data/animations.cfg picks one per ability).
const THRUST := "thrust_two_hand"
const THRUST_SLASH := "thrust_slash"
const CROSS_SLASH := "cross_slash"
const THROW := "throw"
const LEAP := "leap_attack"
## A 360-degree spin with the weapon held out (Whirlwind Edge, Vortex, ...).
const SPIN := "spin_attack"
## A lunging one-handed stab (the Riposte counter, Perforate's thrusts).
const STAB := "stab_one_hand"
## A crouch, a long dive through the air and a combat landing (Vault).
const VAULT := "vault"
## An advancing two-handed stab, stepping in (Lunge).
const LUNGE := "lunge"
## A backhanded upward slash (Rising Cut).
const RISING_CUT := "rising_cut"
## A jump attack, both hands overhead, then a slam (Diving Strike).
const DIVE_STRIKE := "dive_strike"
## Down onto one knee and back up (Tripwire's placing).
const KNEEL_DOWN := "kneel_down"
const KNEEL_UP := "kneel_up"
## The recall cast: down onto both knees, kneeling (looped), standing back up.
const RECALL_DOWN := "recall_kneel_down"
const RECALL_LOOP := "recall_kneel_loop"
const RECALL_UP := "recall_kneel_up"
## Gathering (PlayerState.gather_anim: the section "gather_" + its
## GATHER_ANIMS name, whose `clip` defaults to that name): an axe chop (wood),
## an overhead strike (ore), kneeling to pull a plant (fiber); the recall cast
## kneels in the plant clip's opening ([gather_recall]).
const GATHER_CHOP := "gather_chop"
const GATHER_MINE := "gather_mine"
const GATHER_PICK := "gather_pick"
## Weapons' own guards ([weapon_blocks]).
const BLOCK_SPEAR := "block_spear"
const BLOCK_DUAL := "block_dual"
## Every clip, by the name it has in the shared library (and its file name
## in assets/animations/mixamo/).
const CLIPS: Array[String] = [IDLE, WALK, RUN, ROLL, LIGHT, HEAVY, BLOCK, STAGGER, DEATH,
		WALK_BACK, WALK_LEFT, WALK_RIGHT, RUN_BACK, RUN_LEFT, RUN_RIGHT, JUMP, JUMP_RUNNING,
		THRUST, THRUST_SLASH, CROSS_SLASH, THROW, LEAP, BLOCK_SPEAR, BLOCK_DUAL,
		SPIN, STAB, VAULT, GATHER_CHOP, GATHER_MINE, GATHER_PICK, LUNGE, RISING_CUT,
		DIVE_STRIKE, KNEEL_DOWN, KNEEL_UP, RECALL_DOWN, RECALL_LOOP, RECALL_UP]
## Clips that loop (the rest play once and hold their last frame).
const LOOPED: Array[String] = [IDLE, WALK, RUN, BLOCK,
		WALK_BACK, WALK_LEFT, WALK_RIGHT, RUN_BACK, RUN_LEFT, RUN_RIGHT, RECALL_LOOP]
## Clips whose hips never rise above where they start: the sim (or a leap's
## cosmetic lift) moves the body up, the clip only tucks the legs (Vault's
## dive: the launch lifts the body).
const HIPS_CAPPED: Array[String] = [JUMP, JUMP_RUNNING, LEAP, VAULT, DIVE_STRIKE]
## Clips whose hips are pinned over the origin, not over where they start: the
## recall's three clips play one after another, and kneeling moves the clip's
## hips half a metre forward (the looped one is pinned too).
const HIPS_CENTRED: Array[String] = [RECALL_DOWN, RECALL_LOOP, RECALL_UP]
## Clips that hold one long weapon in both hands: the spear points from the
## right hand through the left (Player._hold_weapons).
const TWO_HANDED: Array[String] = [THRUST, LUNGE, BLOCK_SPEAR]
## One-handed stabs: a long weapon (the spear: Perforate) points straight
## ahead from the hand instead of out of the fist (the clip's cocked wrist
## held it upright while the hand was back), so each stab slides it out
## level (Player._hold_weapons).
const LEVEL_THRUSTS: Array[String] = [STAB]
## The guards' clips (the shield block and the weapons' own).
const GUARDS: Array[String] = [BLOCK, BLOCK_SPEAR, BLOCK_DUAL]
## The jump clips (in the air, also under a swing on the move).
const JUMPS: Array[String] = [JUMP, JUMP_RUNNING]
## The guard's leg clips: [walk, run] for back, left and right.
const GUARD_CLIPS := {"back": [WALK_BACK, RUN_BACK], "left": [WALK_LEFT, RUN_LEFT],
		"right": [WALK_RIGHT, RUN_RIGHT]}
## The light and heavy attacks' moves, and an ability's move that is the guard
## (no clip of its own: Riposte, Shield Charge).
const LIGHT_MOVE := "light"
const HEAVY_MOVE := "heavy"
const GUARD_MOVE := "guard"
## An ability's move that is no swing at all: the body plays what it would
## without the attack (the jump in the air, idle or walking on the ground: Vault).
const NO_MOVE := "none"
## The ways the legs go relative to the facing, clockwise from ahead (guard_mix).
const WAYS: Array[String] = ["", "right", "back", "left"]

## The clip to show.
var clip := IDLE
## True: show exactly `time` (s into the clip). False: let the clip run on
## (a loop) at `speed`.
var seek := false
var time := 0.0
var speed := 1.0
## True when `clip` is an attack's move on the whole body (seeked): a new
## attack on the same clip blends in from the last pose shown
## (CharacterModel, `restarted`; the upper body's swings are `upper_seek`).
var swing := false
## A clip the upper body plays over `clip` ("" = none): the guard while
## walking, running or in the air with block held, or the attack's move
## (seeked) while attacking on the move.
var upper := ""
## Seconds into `upper` it shows (a swing; a weapon's own guard held still), or
## -1: it loops on from where it was.
var upper_time := -1.0
## True for a swing: the chest keeps the clip's own turn whatever the legs'
## hips do.
var upper_seek := false
## True when the attack plays over walking (or airborne) legs (pass it back to the next
## frame's pick: the switch back to the whole-body swing has hysteresis).
var attack_on_move := false
## The seeked upper-body move's span in its clip (s: start, end), for the hips'
## share of its turn ([attack_moving] hips_follow).
var upper_span := Vector2.ZERO
## The hips' share of that swing's turn (the move's own hips_follow, else
## [attack_moving] hips_follow).
var upper_follow := 0.4
## A second legs clip blended over `clip` ("" = none) by `legs_weight` (0..0.5):
## a guard or attack moving diagonally (forward and sideways, back and
## sideways) plays both clips, kept in step by their [foot_phases].
var legs_blend := ""
var legs_weight := 0.0
## Seconds the upper body takes to ease into this pick's `upper` (-1: the
## caller's usual blend): a Hold the Line poke's quick stab.
var upper_ease := -1.0
## Degrees the whole body pitches forward about its middle (a dive: Diving
## Strike, head first down its path). Player tilts the model by it.
var pitch := 0.0
## A gathering pose (PlayerState.gather_anim, any clip, standing at the node,
## or the recall kneel and its stand-up), not just a gathering clip (the light
## attack swings the chop's): the hands' weapons are put away
## (Player._animate_body).
var gathering := false
## Standing back up after a gathering pose that has one ([gather_<name>]
## out_clip: the recall kneel), drawn after the gather ended (stand_up).
var standing_up := false


## A part of a clip one attack plays: the windup plays start..hit.x, the hit
## windows hit.x..hit.y and the recovery hit.y..end (s into the clip; end < 0 =
## the clip's end).
class Move:
	var clip := HEAVY
	var start := 0.0
	var hit := Vector2.ZERO
	var end := -1.0
	## Several hit windows strike once each (Perforate): each window plays
	## hit.x..hit.y and the gap after it plays that back (window_time).
	var per_window := false
	## A flight (Vault, >= 0): from the windup's end to the recovery, the clip is
	## seeked by the drawn vertical speed instead of ticks: take-off at hit.x,
	## the top of the flight at air_top (s), touching down at hit.y (flight_time).
	var air_top := -1.0
	## A dive (Diving Strike): seeked by how far through its dash the leap is,
	## not the attack's windup and hit windows (dive_time): the take-off plays
	## start..hit.x, the dive holds hit.x, the slam plays hit.x..hit.y
	## (touching down as the dash ends), the recovery the rest.
	var dive := false
	## A second clip the recovery plays ("" = the move's own clip, hit.y..end):
	## `recovery` (s: from x to y into it). Tripwire kneels down in one clip and
	## stands up in another (move_clip).
	var recovery_clip := ""
	var recovery := Vector2.ZERO
	## A code-made spin (Vortex, Talon Spin; model_spin): whole turns the model
	## makes over the hit windows (0 = none), on top of the clip's own turn,
	## after winding back `spin_windback` radians over the windup.
	var spin_turns := 0.0
	var spin_windback := 0.0
	## Standing still too, the move plays as the anchored upper-body overlay
	## over the idle legs (the guard's when blocking), never the whole body:
	## a clip whose feet step and slide under its pinned hips (the Broadsword
	## combo's step 2, cross_slash).
	var upper_only := false
	## The hips' share of the move's turn on the upper body (0..1; < 0 = the
	## [attack_moving] hips_follow).
	var hips_follow := -1.0
	## A flurry (Frenzy, [move_<id>] window_moves): the moves its hit windows
	## cycle through, one swing each (window_move, cycle_time); empty = none.
	## The move's own clip and marks are the first one's.
	var window_cycle: Array[Move] = []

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
	## Blocking or attacking on the move: degrees around straight ahead, each
	## side and straight back within which only that way's clip plays (between
	## them the two neighbours blend by the angle).
	var pure_within := 10.0
	## Each legs clip's phase (0..1): where in its cycle the left foot is
	## mid-swing, by clip name (missing: 0).
	var foot_phases: Dictionary[String, float] = {}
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
	## The players' gravity (m/s^2, movement.cfg): a launch's take-off speed.
	var gravity := 18.0
	var air_delay := 0.15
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
	## Clips that never play on the upper body: they spin the whole body round
	## (a chest turning 360 degrees over walking legs twists the spine), so the
	## whole body plays them, moving or not, like a dash.
	var whole_body: Array[String] = []
	## The hips' share (0..1) of a swing's turn over walking legs (the chest
	## keeps the clip's own turn; the legs turn with the hips).
	var hips_follow := 0.4
	## Highest legs play speed (times the clip's own) under a dashing guard
	## ability (Shield Charge): the feet keep up with the dash.
	var dash_max_play_speed := 4.5
	## A dive (Move.dive, [dive]): degrees the body pitches forward down its
	## path; the fractions of the dash between which it tips over into it (x
	## to y; the arms are up by y), and from which it rights itself into the
	## slam (Move.dive's hit.x..hit.y) as the dash ends.
	var dive_pitch := 0.0
	var dive_tip := Vector2(0.3, 0.5)
	var dive_upright := 0.8
	## Seconds to blend out of a jump clip on landing.
	var land_blend := 0.15
	## Playback speed of the stagger clip from the moment a stagger starts.
	var stagger_speed := 1.0
	## Playback speed of the death clip (it stands a moment before falling).
	var death_speed := 1.0
	## Gathering poses by section ("gather_" + a GATHER_ANIMS name): the part
	## looped (x start, y end, s into the clip) and its play speed (z, times the
	## clip's own); the clip each plays (its `clip`, else the section's name).
	var gather_loops: Dictionary[String, Vector3] = {}
	var gather_clips: Dictionary[String, String] = {}
	## A section's way into its loop (played once as the gather starts: the
	## recall going down on its knees) and out of it (played once after the
	## gather ends, standing still: getting back up), by section.
	var gather_in: Dictionary[String, Part] = {}
	var gather_out: Dictionary[String, Part] = {}
	## Gathering clips by name: how many whole loops one gather plays (its
	## speed then follows that gather's length, PlayerState.gather_ticks;
	## 0 or missing = its own speed, gather_loops' z).
	var gather_swings: Dictionary[String, int] = {}
	## Seconds per sim tick (PlayerState.gather_ticks to seconds).
	var tick_seconds := 1.0 / 60.0
	## Seconds to crossfade into or out of a gathering clip.
	var gather_blend := 0.3
	## A new swing on the clip just shown ([attack_restart]): seconds it
	## blends in from the last pose shown, and how far back (s of clip time)
	## the clip must jump to count as a new swing.
	var restart_blend := 0.12
	var restart_min_jump := 0.15
	## A Hold the Line poke ([line_poke]): the stab clip's times (s) where it
	## starts (x), reaches out (y), starts back (z) and is back (w).
	var poke_clip := Vector4(0.2, 0.47, 0.9, 1.13)
	## The poke's own seconds: out (x), held at reach (y), back (z).
	var poke_times := Vector3(0.1, 0.06, 0.16)
	## Seconds the upper body eases from the guard into the poke.
	var poke_blend := 0.05
	## The spear guard's code correction ([block_spear]; CharacterModel.
	## straighten_spear_guard): degrees the chest leans forward of upright, the
	## hands on the level shaft (m, model space: x apart, y height over the
	## feet, z ahead of the body), and metres the shaft slides through them
	## toward its butt (Player._hold_weapons).
	var spear_guard_lean := 5.0
	var spear_guard_hands := Vector3(0.6, 1.2, 0.35)
	var spear_guard_slide := 0.35
	## Degrees above level the spear points while it is thrown ([move_throw]
	## spear_pitch: Javelin Cast, Player._hold_weapons).
	var throw_spear_pitch := 8.0
	## Weapons held in both hands whatever the clip ([two_hand], the
	## Juggernaut's): weapon model -> x the metres between the hands along the
	## handle (the left below the right), y the metres the weapon slides
	## through the right hand toward its butt (the right hand then holds it
	## nearer the head). CharacterModel.hold_handle, Player._hold_weapons.
	var two_hand: Dictionary[String, Vector2] = {}
	## Seconds the left hand takes onto or off the handle (and the hands into
	## or out of a carry pose).
	var two_hand_blend := 0.15
	## The carry poses (two_hand_carry) in the chest's frame (x right, y up, z
	## ahead): where the right fist holds the handle (m from the chest bone)
	## and the way the head points from it, standing ready (idle, walking,
	## running, jumping) and on guard.
	var two_hand_ready_hand := Vector3(0.15, -0.35, 0.35)
	var two_hand_ready_head := Vector3(0.35, 0.8, 0.45)
	var two_hand_guard_hand := Vector3(0.15, 0.0, 0.4)
	var two_hand_guard_head := Vector3(0.8, 0.55, 0.15)
	## The way the weapon's top (an axe's blade) faces in each carry pose.
	var two_hand_ready_edge := Vector3(0.0, 0.0, 1.0)
	var two_hand_guard_edge := Vector3(0.0, 0.0, 1.0)
	## Clip name -> length in seconds.
	var lengths: Dictionary[String, float] = {}

	func length(clip_name: String) -> float:
		return lengths.get(clip_name, 1.0)

	## Whether a clip plays as a gathering pose (a section's loop, or its way
	## in or out): blend_from crossfades out of it slower.
	func is_gather_clip(clip_name: String) -> bool:
		if gather_loops.has(clip_name) or gather_clips.values().has(clip_name):
			return true
		for parts: Dictionary[String, Part] in [gather_in, gather_out]:
			for part: Part in parts.values():
				if part.clip == clip_name:
					return true
		return false


## A part of a clip played once at a speed (a gathering pose's way in or out):
## from `start` to `end` (s into `clip`) at `speed` times the clip's own.
class Part:
	var clip := ""
	var start := 0.0
	var end := 0.0
	var speed := 1.0

	static func create(clip_name: String, from: float, to: float, play_speed: float) -> Part:
		var p := Part.new()
		p.clip = clip_name
		p.start = from
		p.end = to
		p.speed = play_speed
		return p

	## Seconds it takes.
	func duration() -> float:
		return maxf(end - start, 0.0) / maxf(speed, 0.001)

	## Seconds into its clip `elapsed` s after it began (held at its end).
	func time_at(elapsed: float) -> float:
		return minf(start + maxf(elapsed, 0.0) * speed, end)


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
		_tuned.pure_within = _value("guard_moves", "pure_within")
		for clip_name in Tuning.get_keys("animations", "foot_phases"):
			_tuned.foot_phases[clip_name] = _value("foot_phases", clip_name)
		for pair: Array in GUARD_CLIPS.values():
			for clip_name: String in pair:
				_tuned.guard_speeds[clip_name] = _value("guard_moves", clip_name)
		_tuned.attack_move_from = _value("attack_moving", "move_from")
		_tuned.attack_move_below = _value("attack_moving", "move_below")
		_tuned.upper_blend = _value("attack_moving", "upper_blend")
		for clip_name: String in _value("attack_moving", "whole_body"):
			if clip_name not in CLIPS:
				push_error("animations.cfg [attack_moving] whole_body: no clip %s" % clip_name)
			_tuned.whole_body.append(clip_name)
		_tuned.hips_follow = _value("attack_moving", "hips_follow")
		_tuned.dash_max_play_speed = _value("attack_moving", "dash_max_play_speed")
		_tuned.dive_pitch = _value("dive", "pitch")
		_tuned.dive_tip = Vector2(_value("dive", "tip_start"), _value("dive", "tip_end"))
		_tuned.dive_upright = _value("dive", "upright_from")
		_tuned.moves[LIGHT_MOVE] = _load_move("attack_light", LIGHT)
		_tuned.moves[HEAVY_MOVE] = _load_move("attack_heavy", HEAVY)
		# A light combo's later steps: [attack_light_2] = move "light_2", ...
		for section in Tuning.get_sections("animations"):
			if section.begins_with("attack_light_"):
				var step_move := _load_move(section, LIGHT)
				if step_move:
					_tuned.moves[section.trim_prefix("attack_")] = step_move
		var flurries: Array[String] = []
		for section in Tuning.get_sections("animations"):
			if not section.begins_with("move_"):
				continue
			if not (Tuning.get_optional("animations", section, "window_moves", []) as Array).is_empty():
				flurries.append(section)  # after every move it may name
				continue
			var move := _load_move(section, "")
			if move:
				_tuned.moves[section.trim_prefix("move_")] = move
		for section in flurries:
			var flurry := _load_flurry(section, _tuned.moves)
			if flurry:
				_tuned.moves[section.trim_prefix("move_")] = flurry
		for ability_id in Tuning.get_keys("animations", "ability_moves"):
			var move_id: String = _value("ability_moves", ability_id)
			if move_id not in [GUARD_MOVE, NO_MOVE] and not _tuned.moves.has(move_id):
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
		_tuned.land_blend = _value(JUMP, "land_blend")
		_tuned.jump_speed = Tuning.get_value("movement", "player", "jump_velocity")
		_tuned.gravity = Tuning.get_value("movement", "player", "gravity")
		_tuned.roll_span = Vector2(_value("roll", "start"), _value("roll", "end"))
		_tuned.roll_blend_out = _value("roll", "blend_out")
		for anim_name in PlayerState.GATHER_ANIMS:
			if anim_name.is_empty():
				continue
			var section := "gather_" + anim_name
			_tuned.gather_loops[section] = Vector3(_value(section, "start"), _value(section, "end"),
					_value(section, "speed"))
			var clip_name: String = Tuning.get_optional("animations", section, "clip", section)
			if clip_name not in CLIPS:
				push_error("animations.cfg [%s]: no clip %s" % [section, clip_name])
				clip_name = IDLE
			_tuned.gather_clips[section] = clip_name
			for way in ["in", "out"]:
				var part_clip: String = Tuning.get_optional("animations", section, way + "_clip", "")
				if part_clip.is_empty():
					continue
				if part_clip not in CLIPS:
					push_error("animations.cfg [%s] %s_clip: no clip %s" % [section, way, part_clip])
					continue
				var part := Part.create(part_clip, _value(section, way + "_start"),
						_value(section, way + "_end"), _value(section, way + "_speed"))
				if way == "in":
					_tuned.gather_in[section] = part
				else:
					_tuned.gather_out[section] = part
			_tuned.gather_swings[section] = int(Tuning.get_optional("animations", section, "swings", 0))
		_tuned.tick_seconds = 1.0 / float(Engine.physics_ticks_per_second)
		_tuned.gather_blend = _value("gather", "blend")
		_tuned.restart_blend = _value("attack_restart", "blend")
		_tuned.restart_min_jump = _value("attack_restart", "min_jump")
		_tuned.poke_clip = Vector4(_value("line_poke", "start"), _value("line_poke", "reach"),
				_value("line_poke", "back_from"), _value("line_poke", "end"))
		_tuned.poke_times = Vector3(_value("line_poke", "out_time"),
				_value("line_poke", "hold_time"), _value("line_poke", "back_time"))
		_tuned.poke_blend = _value("line_poke", "blend")
		_tuned.spear_guard_lean = _value(BLOCK_SPEAR, "chest_lean")
		_tuned.spear_guard_hands = Vector3(_value(BLOCK_SPEAR, "hands_apart"),
				_value(BLOCK_SPEAR, "hands_height"), _value(BLOCK_SPEAR, "hands_ahead"))
		_tuned.spear_guard_slide = _value(BLOCK_SPEAR, "shaft_slide")
		_tuned.throw_spear_pitch = _value("move_throw", "spear_pitch")
		_tuned.two_hand_blend = _value("two_hand", "blend")
		_tuned.two_hand_ready_hand = _value("two_hand", "ready_hand")
		_tuned.two_hand_ready_head = _value("two_hand", "ready_head")
		_tuned.two_hand_guard_hand = _value("two_hand", "guard_hand")
		_tuned.two_hand_guard_head = _value("two_hand", "guard_head")
		_tuned.two_hand_ready_edge = _value("two_hand", "ready_edge")
		_tuned.two_hand_guard_edge = _value("two_hand", "guard_edge")
		for model: String in _value("two_hand", "weapons"):
			var section := "two_hand_" + model
			_tuned.two_hand[model] = Vector2(_value(section, "hands_apart"), _value(section, "slide"))
		_tuned.stagger_speed = _value("stagger", "speed")
		_tuned.death_speed = _value("death", "speed")
	return _tuned


static func _value(section: String, key: String) -> Variant:
	return Tuning.get_value("animations", section, key)


## A move from its animations.cfg section: `clip` (else `default_clip`),
## `start` (else 0), `hit_start`, `hit_end`, `end` (else -1: the clip's end)
## and the optional per_window, air_top, dive, recovery_clip (with
## recovery_start, recovery_end), spin_turns, spin_windback, upper_only,
## hips_follow. Null (logged) for
## a clip that isn't in CLIPS.
static func _load_move(section: String, default_clip: String) -> Move:
	var clip_name: String = Tuning.get_optional("animations", section, "clip", default_clip)
	if clip_name not in CLIPS:
		push_error("animations.cfg [%s]: no clip %s" % [section, clip_name])
		return null
	var move := Move.create(clip_name, Tuning.get_optional("animations", section, "start", 0.0),
			Vector2(_value(section, "hit_start"), _value(section, "hit_end")),
			Tuning.get_optional("animations", section, "end", -1.0))
	move.per_window = Tuning.get_optional("animations", section, "per_window", false)
	move.air_top = Tuning.get_optional("animations", section, "air_top", -1.0)
	move.dive = Tuning.get_optional("animations", section, "dive", false)
	var recovery_clip: String = Tuning.get_optional("animations", section, "recovery_clip", "")
	if recovery_clip != "":
		if recovery_clip not in CLIPS:
			push_error("animations.cfg [%s] recovery_clip: no clip %s" % [section, recovery_clip])
		else:
			move.recovery_clip = recovery_clip
			move.recovery = Vector2(_value(section, "recovery_start"),
					_value(section, "recovery_end"))
	move.spin_turns = Tuning.get_optional("animations", section, "spin_turns", 0.0)
	move.spin_windback = deg_to_rad(
			Tuning.get_optional("animations", section, "spin_windback", 0.0))
	move.upper_only = Tuning.get_optional("animations", section, "upper_only", false)
	move.hips_follow = Tuning.get_optional("animations", section, "hips_follow", -1.0)
	return move


## A flurry from its animations.cfg section: `window_moves` (move ids, cycled
## one per hit window; their recovery clips and flights aren't used), and the
## optional upper_only and hips_follow. Null (logged) when it names a move
## that isn't in `moves`.
static func _load_flurry(section: String, moves: Dictionary[String, Move]) -> Move:
	var cycle: Array[Move] = []
	for move_id: String in _value(section, "window_moves"):
		if not moves.has(move_id):
			push_error("animations.cfg [%s] window_moves: no move %s" % [section, move_id])
			return null
		cycle.append(moves[move_id])
	var first := cycle[0]
	var flurry := Move.create(first.clip, first.start, first.hit, first.end)
	flurry.window_cycle = cycle
	flurry.upper_only = Tuning.get_optional("animations", section, "upper_only", false)
	flurry.hips_follow = Tuning.get_optional("animations", section, "hips_follow", -1.0)
	return flurry


## The clip and its time for one drawn frame. `attack`/`attack_tick` and
## `dodge_progress` as Player._show gets them (attack null / tick -1 when not
## attacking; progress -1 when not rolling); `ground_velocity` the horizontal
## velocity (m/s) relative to the drawn facing: x to its right, y ahead;
## `vertical_speed` its drawn vertical speed (m/s, up = positive); `air_time`
## seconds since the drawn body left the floor (-1 on the floor);
## `dead_time` / `stagger_time` seconds since the drawn death / stagger began;
## `rise` 0..1 as a Rebirth stands the body back up; `attack_on_move` the
## previous frame's pick's; `gather_time` seconds since the drawn gather
## (view.gather_anim) began; `poke_elapsed` seconds since the drawn body's
## last Hold the Line poke began (-1: none; poke_time); `stand_anim` the
## gathering pose (a GATHER_ANIMS index) the drawn body was kneeling in when
## its gather ended `stand_elapsed` s ago (0 / -1: none; stand_up).
static func pick(view: PlayerState, attack: AttackParams, attack_tick: float,
		dodge_progress: float, ground_velocity: Vector2, vertical_speed: float, air_time: float,
		dead_time: float, stagger_time: float, rise: float, t: Timing,
		attack_on_move := false, gather_time := 0.0, poke_elapsed := -1.0,
		stand_anim := 0, stand_elapsed := -1.0) -> PlayerAnimation:
	var a := PlayerAnimation.new()
	# A poke shows only over the guard: an attack (or roll, stagger, death,
	# gathering: the branches before the guard's) wins.
	var poke := poke_time(poke_elapsed, t) if attack == null or attack_tick < 0.0 else -1.0
	var ground_speed := ground_velocity.length()
	var airborne := air_time >= 0.0 and (air_time >= t.air_delay
			or vertical_speed > t.jump_speed * 0.5)
	var guarding := view.blocking
	var move: Move = null
	if attack != null and attack_tick >= 0.0:
		var move_id := move_of(view, attack, t)
		if move_id == GUARD_MOVE:
			guarding = true
		elif move_id != NO_MOVE:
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
		var shown := window_move(attack, attack_tick, move)
		var move_clip_now := move_clip(attack, attack_tick, move)
		var time := move_time(attack, attack_tick, move, t.length(move_clip_now), vertical_speed, t)
		var ability := attack as AbilityParams
		if move.dive and ability:
			a.pitch = dive_pitch(attack_tick, ability, t)
		# A flight (Vault's dive) is the whole body's, like a dash.
		var on_move := move.air_top < 0.0 and not move.dive and swings_on_the_move(attack,
				ground_speed, attack_on_move, airborne, t, move.clip)
		if on_move or upper_only(attack, move, t):
			if on_move and airborne:
				# The move plays on the upper body over the jump clip...
				a._jump_legs(ground_speed, vertical_speed, t)
			elif on_move:
				# ...or over walking or running legs (the way the body moves:
				# it faces the aim while attacking)...
				a._move_legs(ground_velocity, true, t)
			elif guarding:
				# ...or, standing (upper_only), over the guard's legs...
				a.clip = guard
				_hold(a, guard, t)
			else:
				# ...or the idle's: the feet stay planted.
				a.clip = IDLE
			a.upper = move_clip_now
			a.upper_seek = true
			a.upper_time = time
			a.upper_span = Vector2(shown.start, shown.end if shown.end >= 0.0 else t.length(shown.clip))
			a.upper_follow = move.hips_follow if move.hips_follow >= 0.0 else t.hips_follow
			a.attack_on_move = on_move
		else:
			a.clip = move_clip_now
			a.seek = true
			a.time = time
			a.swing = true
	elif gather_section(view, t) != "" and not airborne and ground_speed < t.idle_below:
		# Gathering, standing at the node (walking within its range plays the
		# walk; the lock goes on), or kneeling for a recall.
		var pose := gather_pose(gather_section(view, t), gather_time,
				view.gather_ticks * t.tick_seconds, t)
		a.clip = pose[0]
		a.seek = true
		a.time = pose[1]
		a.gathering = true
	elif (not stand_up(stand_anim, stand_elapsed, t).is_empty() and not airborne
			and not guarding and ground_speed < t.idle_below):
		# Getting up from the recall kneel (the gather is over), standing still:
		# moving, jumping, blocking or anything before here cuts it short.
		var pose := stand_up(stand_anim, stand_elapsed, t)
		a.clip = pose[0]
		a.seek = true
		a.time = pose[1]
		a.gathering = true
		a.standing_up = true
	elif airborne:
		a._jump_legs(ground_speed, vertical_speed, t)
		if guarding:
			a.upper = guard
			a.upper_time = t.block_holds.get(guard, -1.0)
			a._poke_over_guard(poke, t)
	elif guarding and ground_speed < t.idle_below:
		a.clip = guard
		_hold(a, guard, t)
		a._poke_over_guard(poke, t)
	elif guarding:
		# The legs walk the way the body moves (it faces the aim); the arms
		# keep the guard up.
		a._move_legs(ground_velocity, true, t)
		if attack != null:
			# A dashing guard ability (Shield Charge): the feet keep up.
			a.speed = clampf(ground_speed / a._foot_speed(t), t.min_play_speed,
					maxf(t.max_play_speed, t.dash_max_play_speed))
		a.upper = guard
		a.upper_time = t.block_holds.get(guard, -1.0)
		a._poke_over_guard(poke, t)
	elif ground_speed < t.idle_below:
		a.clip = IDLE
	else:
		a._move_legs(ground_velocity, false, t)
	return a


## A Hold the Line poke `poke` s into the stab clip (poke_time; < 0: none) on
## the upper body in place of the guard, eased in over [line_poke] blend; the
## guard comes back when it ends.
func _poke_over_guard(poke: float, t: Timing) -> void:
	if poke < 0.0:
		return
	upper = STAB
	upper_seek = true
	upper_time = poke
	upper_span = Vector2(t.poke_clip.x, t.poke_clip.w)
	upper_ease = t.poke_blend


## Seconds into the stab clip a Hold the Line poke shows `elapsed` s after it
## began: the thrust (clip start..reach over out_time), held at reach
## (hold_time), back (clip back_from..end over back_time); -1 before it or
## once it's over. Pure.
static func poke_time(elapsed: float, t: Timing) -> float:
	var times := t.poke_times
	if elapsed < 0.0 or elapsed >= times.x + times.y + times.z:
		return -1.0
	if elapsed < times.x:
		return lerpf(t.poke_clip.x, t.poke_clip.y, elapsed / times.x)
	if elapsed < times.x + times.y:
		return t.poke_clip.y
	return lerpf(t.poke_clip.z, t.poke_clip.w, (elapsed - times.x - times.y) / times.z)


## Whether a swing showing `clip_name` at `at` (s) started over on the clip the
## last frame showed at `prev_time` (`prev_clip`; "" = no swing then, or now:
## `clip` ""): the same clip, jumped back more than `min_jump` s (back-to-back
## heavies, an ability twice, two Hold the Line pokes). A swing never runs
## back that fast on its own (Perforate's pull-backs and a Rebirth's death
## play back smoothly). Pure.
static func restarted(prev_clip: String, prev_time: float, clip_name: String, at: float,
		min_jump: float) -> bool:
	return clip_name != "" and clip_name == prev_clip and at < prev_time - maxf(min_jump, 0.0)


## How much of the new swing shows (0..1) `elapsed` s after it restarted, over
## `blend` s from the last pose shown (linear, like the clips' crossfades). Pure.
static func restart_weight(elapsed: float, blend: float) -> float:
	if blend <= 0.0:
		return 1.0
	return clampf(elapsed / blend, 0.0, 1.0)


## Whether an attack plays over walking legs at `ground_speed` (m/s):
## from attack_move_from, and down to attack_move_below once it does
## (`before`); or over the jump clip while `airborne`. Never an ability that
## moves its user (a dash, a leap, a teleport: Lunge steps in with its own
## feet), nor a move whose clip spins the body round or kneels (`clip` in
## [attack_moving] whole_body): the whole body plays the move through it.
static func swings_on_the_move(attack: AttackParams, ground_speed: float, before: bool,
		airborne: bool, t: Timing, clip_name := "") -> bool:
	var ability := attack as AbilityParams
	if ability and ability.moves_user():
		return false
	if clip_name in t.whole_body:
		return false
	return airborne or ground_speed >= (t.attack_move_below if before else t.attack_move_from)


## Whether a move plays on the upper body standing still too (Move.upper_only):
## never an ability that moves its user, a flight, a dive or a whole_body clip.
static func upper_only(attack: AttackParams, move: Move, t: Timing) -> bool:
	if not move.upper_only or move.air_top >= 0.0 or move.dive or move.clip in t.whole_body:
		return false
	var ability := attack as AbilityParams
	return not (ability and ability.moves_user())


## The jump clip for the drawn vertical speed (running or standing by ground
## speed).
func _jump_legs(ground_speed: float, vertical_speed: float, t: Timing) -> void:
	clip = JUMP_RUNNING if ground_speed >= t.run_from else JUMP
	seek = true
	time = jump_time(vertical_speed, t.jump_spans.get(clip, Vector2(0.0, 1.0)), t.jump_speed)


## The legs' clip and play speed for moving at `velocity` (relative to the
## facing): walk or run by speed; `facing_aim` (blocking, attacking: the body
## faces the aim, not where it goes) picks the backward or sideways clips, and
## between two of them blends the nearer two (`legs_blend`).
func _move_legs(velocity: Vector2, facing_aim: bool, t: Timing) -> void:
	var ground_speed := velocity.length()
	var running := ground_speed >= t.run_from
	clip = RUN if running else WALK
	legs_blend = ""
	legs_weight = 0.0
	if facing_aim:
		var mix := guard_mix(velocity, t)
		clip = legs_clip(mix[0], running)
		if mix[2] > 0.0:
			legs_blend = legs_clip(mix[1], running)
			legs_weight = mix[2]
	speed = clampf(ground_speed / _foot_speed(t), t.min_play_speed, t.max_play_speed)


## The legs' foot speed (m/s) at play speed 1: `clip`'s, blended with
## `legs_blend`'s by its weight.
func _foot_speed(t: Timing) -> float:
	var main := _clip_foot_speed(clip, t)
	if legs_blend == "":
		return main
	return lerpf(main, _clip_foot_speed(legs_blend, t), legs_weight)


static func _clip_foot_speed(clip_name: String, t: Timing) -> float:
	if clip_name == WALK:
		return t.walk_clip_speed
	if clip_name == RUN:
		return t.run_clip_speed
	return t.guard_speeds.get(clip_name, 1.0)


## A way's ("" ahead, "back", "left", "right") walk or run clip.
static func legs_clip(way: String, running: bool) -> String:
	if way == "":
		return RUN if running else WALK
	return GUARD_CLIPS[way][1 if running else 0]


## The move an attack plays: "light" (a light combo's step N > 1: "light_N",
## [attack_light_N], when it has one), "heavy", or an ability's from
## [ability_moves] ("heavy" when it isn't listed; "guard" = the block; "none" = no move).
static func move_of(view: PlayerState, attack: AttackParams, t: Timing) -> String:
	if view.attack_type == PlayerState.ATTACK_LIGHT:
		var step_move := "%s_%d" % [LIGHT_MOVE, view.light_step + 1]
		return step_move if view.light_step > 0 and t.moves.has(step_move) else LIGHT_MOVE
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


## Which ways the legs go for a velocity relative to the facing (x right, y
## ahead), as [main way, other way, other's weight 0..0.5]: ways are ""
## (ahead), "right", "back", "left", 90 degrees apart. Within pure_within
## degrees of one way only it plays (weight 0); between, the two neighbours
## blend by the angle (W+D: ahead and right half each), the nearer as main.
static func guard_mix(velocity: Vector2, t: Timing) -> Array:
	var angle := fposmod(rad_to_deg(atan2(velocity.x, velocity.y)), 360.0)
	var sector := mini(floori(angle / 90.0), 3)
	var within := angle - sector * 90.0
	var pure := clampf(t.pure_within, 0.0, 44.0)
	var toward := clampf((within - pure) / (90.0 - 2.0 * pure), 0.0, 1.0)
	var a := WAYS[sector]
	var b := WAYS[(sector + 1) % 4]
	if toward > 0.5:
		return [b, a, 1.0 - toward]
	return [a, b, toward]


## Seconds into the legs clip `to` (of length `to_length`) in step with `from`
## at `from_time` (length `from_length`): the same point of the stride, by
## their [foot_phases]. Pure.
static func in_step(from: String, from_time: float, from_length: float, to: String,
		to_length: float, t: Timing) -> float:
	if from_length <= 0.0 or to_length <= 0.0:
		return 0.0
	var phase: float = from_time / from_length - t.foot_phases.get(from, 0.0)
	return fposmod(phase + t.foot_phases.get(to, 0.0), 1.0) * to_length


## Whether a clip is a legs cycle kept in step with the others ([foot_phases]).
static func is_stride(clip_name: String, t: Timing) -> bool:
	return t.foot_phases.has(clip_name)


## The [gather_*] section for view.gather_anim, or "" (none, or no tuning
## for it).
static func gather_section(view: PlayerState, t: Timing) -> String:
	return section_of(view.gather_anim, t)


## The [gather_*] section of a GATHER_ANIMS index, or "" (none, or no tuning).
static func section_of(anim: int, t: Timing) -> String:
	if anim <= 0 or anim >= PlayerState.GATHER_ANIMS.size():
		return ""
	var section := "gather_" + PlayerState.GATHER_ANIMS[anim]
	return section if t.gather_loops.has(section) else ""


## [clip, seconds into it] of a gathering pose `elapsed` s after the gather
## began: its way in first if it has one (Timing.gather_in: the recall going
## down on its knees), then its loop (gather_loop_time; with swings, fitted
## into what is left of the gather's `length` s). Pure.
static func gather_pose(section: String, elapsed: float, length: float, t: Timing) -> Array:
	var into: Part = t.gather_in.get(section)
	if into:
		if elapsed < into.duration():
			return [into.clip, into.time_at(elapsed)]
		elapsed -= into.duration()
		length = maxf(length - into.duration(), 0.0)
	var loop: Vector3 = t.gather_loops[section]
	return [t.gather_clips.get(section, section), gather_loop_time(elapsed, loop,
			gather_speed(loop, t.gather_swings.get(section, 0), length))]


## [clip, seconds into it] of getting up `elapsed` s after the gathering pose
## `anim` (a GATHER_ANIMS index) ended (Timing.gather_out: the recall kneel's
## stand-up), or [] (none, not started, or over: the body plays on as usual).
## Pure.
static func stand_up(anim: int, elapsed: float, t: Timing) -> Array:
	var out: Part = t.gather_out.get(section_of(anim, t))
	if out == null or elapsed < 0.0 or elapsed >= out.duration():
		return []
	return [out.clip, out.time_at(elapsed)]


## The clip view.gather_anim plays, or "" (gather_section).
static func gather_clip(view: PlayerState, t: Timing) -> String:
	var section := gather_section(view, t)
	return t.gather_clips.get(section, section) if section != "" else ""


## Seconds into a gathering clip `elapsed` s after the gather began: from
## loop.x, at loop.z times the clip's speed, wrapping back to loop.x at loop.y
## (the chop and the strike loop for as long as the gather lasts). `speed`
## (default loop.z) times the clip's speed. Pure.
static func gather_loop_time(elapsed: float, loop: Vector3, speed := -1.0) -> float:
	var span := loop.y - loop.x
	if span <= 0.0:
		return loop.x
	return loop.x + fposmod(maxf(elapsed, 0.0) * (loop.z if speed < 0.0 else speed), span)


## The play speed that fits `swings` whole loops of `loop` (x start, y end)
## into a gather of `length` s (tradeskill levels and class passives make it
## shorter, so the swings speed up). `swings` 0 or no length: loop.z, the
## clip's own speed. Pure.
static func gather_speed(loop: Vector3, swings: int, length: float) -> float:
	var span := loop.y - loop.x
	if swings <= 0 or length <= 0.0 or span <= 0.0:
		return loop.z
	return swings * span / length


## Seconds the drawn gather has already run when the body first shows it:
## the owner's predicted state knows (gather_ticks less equip_left: the
## gather started on the server a round trip before the snapshot that told
## it); others' views have no equip_left and start it as drawn (0). Pure.
static func gather_started_ago(view: PlayerState, tick_seconds: float) -> float:
	if view.gather_anim <= 0 or view.equip_left <= 0 or view.gather_ticks < view.equip_left:
		return 0.0
	return (view.gather_ticks - view.equip_left) * tick_seconds


## Whether this pick holds a two-handed weapon ([two_hand]) with both hands:
## not while it puts the weapons away (gathering, the recall kneel), rolls,
## staggers (or is pushed) or lies dead, where the clips' left arm tucks,
## flails or falls (the weapon stays in the right hand). Pure.
func holds_with_both_hands() -> bool:
	if gathering or standing_up:
		return false
	return clip not in [ROLL, STAGGER, DEATH]


## The carry pose a two-handed weapon takes over this pick's arms: "" in a
## swing (an attack's move, on the whole body or the upper body: the hands
## follow the clip's swing), "guard" while the guard shows (standing, moving
## or in the air), else "ready" (idle, walking, running, jumping: the clips'
## arms hang or swing one-handed there). Pure.
func two_hand_carry() -> String:
	if (seek and swing) or upper_seek:
		return ""
	if clip in GUARDS or upper in GUARDS:
		return "guard"
	return "ready"


## Seconds to crossfade from the clip `from` into this pick's
## (`from_gathering`: whether `from` played as a gathering pose, not as a swing).
func blend_from(from: String, t: Timing, from_gathering := true) -> float:
	if (clip != from) and (gathering or (from_gathering and t.is_gather_clip(from))):
		return t.gather_blend
	if from == ROLL and clip != ROLL:
		return t.roll_blend_out
	if from in JUMPS and clip not in JUMPS:
		return t.land_blend
	return t.blend

## The ticks (from the attack's start) its strike covers: the first hit
## window's start to the last's end (also a parry's window: Riposte); for an
## attack without a hitbox, the tick its projectile or zone goes out (else the
## end of its windup).
static func strike_ticks(attack: AttackParams) -> Vector2:
	var ability := attack as AbilityParams
	if attack.shape != AttackParams.SHAPE_NONE or (ability and ability.is_parry()):
		return Vector2(attack.windup_ticks, attack.recovery_start_tick())
	var at := attack.windup_ticks
	if not attack.projectile.is_empty():
		at = attack.projectile_tick
	elif not attack.zone.is_empty():
		at = attack.zone_tick
	at = clampi(at, 0, attack.total_ticks())
	return Vector2(at, at)


## The clip a move shows at `tick` of `attack`: its recovery clip once the
## strike is over, if it has one (Tripwire stands up in another clip), else
## its own.
static func move_clip(attack: AttackParams, tick: float, move: Move) -> String:
	if not move.window_cycle.is_empty():
		return window_move(attack, tick, move).clip
	if move.recovery_clip != "" and tick >= strike_ticks(attack).y:
		return move.recovery_clip
	return move.clip


## Seconds into a move's clip for `tick` of `attack`: the windup plays the
## move from its start up to its hit window, the strike plays the hit window,
## the recovery plays the rest up to the move's end (or, with a recovery
## clip, that clip's recovery span), each stretched or squeezed to fit.
## `length`: the clip's that shows (move_clip).
static func attack_time(attack: AttackParams, tick: float, move: Move, length: float) -> float:
	var from := move.hit.y
	var end := move.end if move.end >= 0.0 else length
	if move.recovery_clip != "":
		from = move.recovery.x
		end = move.recovery.y
	var strike := strike_ticks(attack)
	var total := float(attack.total_ticks())
	var time := 0.0
	if tick < strike.x:
		time = lerpf(move.start, move.hit.x, tick / strike.x)
	elif tick < strike.y:
		time = lerpf(move.hit.x, move.hit.y, (tick - strike.x) / (strike.y - strike.x))
	elif total > strike.y:
		time = lerpf(from, end, (tick - strike.y) / (total - strike.y))
	else:
		time = end
	return clampf(time, 0.0, length)


## Seconds into a move's clip for `tick` of `attack`, by the move's own rule:
## a dive (move.dive) follows the leap's phase (dive_time), a flight
## (move.air_top) follows the drawn `vertical_speed` (m/s) while in the air
## (flight_time), a per-window move strikes once per hit window (window_time),
## anything else attack_time.
static func move_time(attack: AttackParams, tick: float, move: Move, length: float,
		vertical_speed: float, t: Timing) -> float:
	var strike := strike_ticks(attack)
	if not move.window_cycle.is_empty():
		var shown := window_move(attack, tick, move)
		if tick >= strike.x and tick < strike.y:
			return clampf(cycle_time(attack, tick, shown), 0.0, length)
		return attack_time(attack, tick, shown, length)
	if move.dive and attack is AbilityParams and (attack as AbilityParams).dash_speed > 0.0:
		return dive_time(attack as AbilityParams, tick, move, length, t)
	if move.air_top >= 0.0:
		var landed := float(attack.recovery_start_tick())
		if tick >= strike.x and tick < landed:
			var ability := attack as AbilityParams
			var takeoff := t.jump_speed
			if ability and ability.launch_height > 0.0:
				takeoff = AbilityParams.launch_speed_for(ability.launch_height, t.gravity)
			return clampf(flight_time(vertical_speed, takeoff, move), 0.0, length)
		if tick >= landed:
			var end := move.end if move.end >= 0.0 else length
			var total := float(attack.total_ticks())
			var after := (tick - landed) / (total - landed) if total > landed else 1.0
			return clampf(lerpf(move.hit.y, end, clampf(after, 0.0, 1.0)), 0.0, length)
	if move.per_window and attack.windows > 1 and tick >= strike.x and tick < strike.y:
		return clampf(window_time(attack, tick, move), 0.0, length)
	return attack_time(attack, tick, move, length)


## Radians the whole model turns (about its up axis, added to the facing) at
## `tick` of `attack` playing `move`: none unless the move has spin_turns (the
## code-made spin: Vortex, Talon Spin). It winds back spin_windback over the
## windup, then turns spin_turns whole turns the other way (clockwise seen
## from above) over the hit windows, and stays there (a whole turn = facing
## ahead again) through the recovery. Pure.
static func model_spin(attack: AttackParams, tick: float, move: Move) -> float:
	if move == null or move.spin_turns <= 0.0 or tick < 0.0:
		return 0.0
	var strike := strike_ticks(attack)
	var back := move.spin_windback
	if tick < strike.x:
		return back * tick / maxf(strike.x, 1.0)
	var span := maxf(strike.y - strike.x, 1.0)
	return back - (back + TAU * move.spin_turns) * minf(1.0, (tick - strike.x) / span)


## The model's code-made spin (model_spin) for the drawn attack, by its move.
static func spin_for(view: PlayerState, attack: AttackParams, attack_tick: float,
		t: Timing) -> float:
	if attack == null or attack_tick < 0.0:
		return 0.0
	return model_spin(attack, attack_tick, t.moves.get(move_of(view, attack, t)))


## Seconds into a flight move's clip (Move.air_top) for the drawn vertical
## speed: rising at `takeoff` m/s is the take-off (hit.x), level the top
## (air_top), falling as fast the touch-down (hit.y), held there for a longer
## fall. Like jump_time, so a vault that lands early (on a ledge) is still
## coming down when it lands, and one that falls farther holds the landing
## pose. Pure.
static func flight_time(vertical_speed: float, takeoff: float, move: Move) -> float:
	var v := maxf(takeoff, 0.001)
	if vertical_speed >= 0.0:
		return lerpf(move.air_top, move.hit.x, clampf(vertical_speed / v, 0.0, 1.0))
	return lerpf(move.air_top, move.hit.y, clampf(-vertical_speed / v, 0.0, 1.0))


## Seconds into a per-window move's clip (Move.per_window) for `tick` inside
## the strike of an attack with several hit windows: each window's live ticks
## play hit.x..hit.y (one stab per window), the gap up to the next window
## plays it back to hit.x (pulling back for the next); the last window ends at
## hit.y and the recovery goes on from there. Windows with no gap (active as
## long as the interval) strike over the first half and pull back over the
## second. Pure.
static func window_time(attack: AttackParams, tick: float, move: Move) -> float:
	var interval := float(maxi(attack.window_interval_ticks, 1))
	var active := float(maxi(attack.active_ticks, 1))
	var since := maxf(tick - attack.windup_ticks, 0.0)
	var window := mini(floori(since / interval), attack.windows - 1)
	var within := since - window * interval
	if window == attack.windows - 1:
		return lerpf(move.hit.x, move.hit.y, clampf(within / active, 0.0, 1.0))
	var forward := active if active < interval else interval * 0.5
	if within < forward:
		return lerpf(move.hit.x, move.hit.y, within / forward)
	return lerpf(move.hit.y, move.hit.x, clampf((within - forward) / (interval - forward), 0.0, 1.0))


## Ticks of each hit window that strike: its live ticks, or the first half of
## the interval when windows follow with no gap (as window_time).
static func _window_strike(attack: AttackParams) -> float:
	var interval := float(maxi(attack.window_interval_ticks, 1))
	var active := float(maxi(attack.active_ticks, 1))
	return active if active < interval else interval * 0.5


## Which hit window (0-based) a flurry shows at `tick` of `attack`: the windup
## the first's, each window its own and the gap before it (the swing winding
## up), the recovery the last's. Pure.
static func window_index(attack: AttackParams, tick: float) -> int:
	var since := tick - attack.windup_ticks
	if since < 0.0 or attack.windows <= 1:
		return 0
	var interval := float(maxi(attack.window_interval_ticks, 1))
	var window := floori(since / interval)
	if window >= attack.windows - 1:
		return attack.windows - 1
	if since - window * interval >= _window_strike(attack):
		window += 1
	return window


## The move a flurry (Move.window_cycle: Frenzy) shows at `tick` of `attack`:
## its cycle's, by window_index, round again past its end; any other move is
## itself. Pure.
static func window_move(attack: AttackParams, tick: float, move: Move) -> Move:
	if move == null or move.window_cycle.is_empty():
		return move
	return move.window_cycle[window_index(attack, tick) % move.window_cycle.size()]


## Seconds into the clip of `shown` (window_move) for `tick` inside a flurry's
## strike: each window's striking ticks play its move's hit.x..hit.y, the gap
## before it plays that move's windup (start..hit.x) squeezed in; the last
## window ends at hit.y and the recovery goes on from there (attack_time).
## Pure.
static func cycle_time(attack: AttackParams, tick: float, shown: Move) -> float:
	var interval := float(maxi(attack.window_interval_ticks, 1))
	var strike := _window_strike(attack)
	var since := maxf(tick - attack.windup_ticks, 0.0)
	var window := mini(floori(since / interval), attack.windows - 1)
	var within := since - window * interval
	if window == attack.windows - 1:
		var active := float(maxi(attack.active_ticks, 1))
		return lerpf(shown.hit.x, shown.hit.y, clampf(within / active, 0.0, 1.0))
	if within < strike:
		return lerpf(shown.hit.x, shown.hit.y, within / strike)
	return lerpf(shown.start, shown.hit.x,
			clampf((within - strike) / maxf(interval - strike, 1.0), 0.0, 1.0))


## How far through a leap's dash (0..1) `tick` of `ability` is.
static func dash_phase(ability: AbilityParams, tick: float) -> float:
	var span := float(ability.dash_end_tick - ability.dash_start_tick)
	if span <= 0.0:
		return 1.0
	return (tick - ability.dash_start_tick) / span


## Seconds into a dive move's clip (Move.dive) for `tick` of `ability` (a
## leap: Diving Strike), by how far through its dash it is: before the dash,
## start; up to t.dive_tip.y of it, start..hit.x (the take-off, the arms going
## up); then held at hit.x (diving, arms leading) until t.dive_upright; from
## there to the dash's end hit.x..hit.y (righting itself into the slam,
## touching down as the dash ends); after it the recovery, hit.y..end. Pure.
static func dive_time(ability: AbilityParams, tick: float, move: Move, length: float,
		t: Timing) -> float:
	var end := move.end if move.end >= 0.0 else length
	var phase := dash_phase(ability, tick)
	var arms_up := clampf(t.dive_tip.y, 0.01, 1.0)
	var upright := clampf(t.dive_upright, arms_up, 0.99)
	var time := end
	if phase < 0.0:
		time = move.start
	elif phase < arms_up:
		time = lerpf(move.start, move.hit.x, phase / arms_up)
	elif phase < upright:
		time = move.hit.x
	elif phase < 1.0:
		time = lerpf(move.hit.x, move.hit.y, (phase - upright) / (1.0 - upright))
	else:
		var landing := float(ability.dash_end_tick)
		var total := float(ability.total_ticks())
		if total > landing:
			time = lerpf(move.hit.y, end, clampf((tick - landing) / (total - landing), 0.0, 1.0))
	return clampf(time, 0.0, length)


## Degrees the body pitches forward at `tick` of a dive (Move.dive), by how
## far through its dash it is: upright, tipping over to t.dive_pitch from
## t.dive_tip.x to t.dive_tip.y (over the top of the leap), held down the
## dive, and righting itself from t.dive_upright to the dash's end (the slam
## lands upright). Pure.
static func dive_pitch(tick: float, ability: AbilityParams, t: Timing) -> float:
	var phase := dash_phase(ability, tick)
	if phase <= 0.0 or phase >= 1.0:
		return 0.0
	var weight := smoothstep(t.dive_tip.x, maxf(t.dive_tip.y, t.dive_tip.x + 0.001), phase)
	if phase > t.dive_upright:
		weight = minf(weight, 1.0 - smoothstep(t.dive_upright, 1.0, phase))
	return t.dive_pitch * weight
