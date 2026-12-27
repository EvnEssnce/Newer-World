class_name PlayerState
extends RefCounted
## A player's simulated state besides position and velocity: stamina, dodge,
## attacks, abilities and their cooldowns, weapon loadout and swap, block,
## stagger, death, facing, statuses, Wing abilities, Ember and Rebirth. step()
## advances it one tick from one input (tests/test_ember_wings.gd covers the
## last three).
## No physics here, so it can be unit tested (tests/test_player_state.gd,
## tests/test_attacks.gd, tests/test_block.gd, tests/test_death_stagger.gd,
## tests/test_abilities.gd, tests/test_weapon_swap.gd, tests/test_status_sim.gd).
##
## The server sends this in every snapshot, and the client restores it when it
## reconciles, so everything that affects the simulation must live here.
##
## Blocked hits, stagger, death, respawn, parries (start_counter), an ability
## stopping on hit (end_active_window), loadout changes (set_loadout), statuses the
## server applies or removes (apply_status, take_on_hit_statuses, cleanse), forced
## movement (start_force), Wing loadout changes (set_wings), Ember gains
## (gain_ember) and Rebirth (start_rebirth, finish_rebirth) are applied by the
## server outside step() (the client can't predict them). Each one bumps
## server_events, so the client knows the resulting correction was expected. A
## self-buff from the player's own attack or ability (self_status), spending Ember
## on a Wing ability and Ember settling out of combat happen inside step(), so
## they're predicted.

## Jump, attack and block are set on every tick they're held; dodge, swap and
## the ability buttons only on the tick they're pressed. Tap attack = light (on
## release), hold = heavy.
const BUTTON_JUMP := 1
const BUTTON_DODGE := 2
const BUTTON_ATTACK := 4
const BUTTON_BLOCK := 8
const BUTTON_SWAP := 16
## Ability slots 1-3 (Q / E / R) are BUTTON_ABILITY_1 << slot.
const BUTTON_ABILITY_1 := 32
const BUTTON_ABILITY_2 := 64
const BUTTON_ABILITY_3 := 128
## Wing slots 1-2 (Z / C) are BUTTON_WING_1 << slot. Sent on press, buffered.
const BUTTON_WING_1 := 256
const BUTTON_WING_2 := 512
const ALL_BUTTONS := (BUTTON_JUMP | BUTTON_DODGE | BUTTON_ATTACK | BUTTON_BLOCK | BUTTON_SWAP
		| BUTTON_ABILITY_1 | BUTTON_ABILITY_2 | BUTTON_ABILITY_3 | BUTTON_WING_1 | BUTTON_WING_2)

const ATTACK_NONE := 0
const ATTACK_LIGHT := 1
const ATTACK_HEAVY := 2
## An ability from the equipped weapon's pool (see `ability`).
const ATTACK_ABILITY := 3
## A Wing ability: `ability` indexes the class's Wing pool (wings()).
const ATTACK_WING := 4

## Equipped weapons, and ability slots per weapon.
const WEAPON_SLOTS := 2
const ABILITY_SLOTS := 3
## Wing ability slots (the same whichever weapon is out).
const WING_SLOTS := 2

## attack_hold values besides a tick count.
const HOLD_RELEASED := -1
## The held press already became a heavy attack; nothing more until released.
const HOLD_SPENT := -2
## attack_cancel_phase(): not cancelable now / in the windup / in the recovery.
const CANCEL_NONE := 0
const CANCEL_WINDUP := 1
const CANCEL_RECOVERY := 2

var stamina := 0.0
## Ticks left before stamina regen starts again.
var stamina_regen_wait := 0
## Ticks since the current dodge started, or -1 when not dodging.
var dodge_tick := -1
## Ticks left after a roll ends before another dodge can start ([dodge] cooldown).
var dodge_cooldown := 0
## World-space XZ direction of the current dodge, normalized.
var dodge_dir := Vector2.ZERO
## Ticks a dodge press stays queued while a dodge isn't possible.
var dodge_buffer := 0
## Dodges started since last on the floor.
var air_dodges_used := 0
## Jumps made in the air since last on the floor (Second Wind's double jump).
var air_jumps_used := 0
## The jump button was held on the last step: a jump (ground or air) needs a
## fresh press (jump is sent on every tick it's held). Updated every step.
var jump_held := false
## This step's jump bit is a fresh press (held now, not on the last step). Set
## by step() before anything reads it; not synced (recomputed every step).
var jump_pressed := false
## ATTACK_* of the current attack.
var attack_type := ATTACK_NONE
## Ticks since the current attack started, or -1 when not attacking.
var attack_tick := -1
## Attack speed buffs (Rampage, StatusEffects.attack_speed): the fraction of a
## tick a light or heavy attack has gained so far (speed - 1 per tick). Each
## whole tick gained skips one windup or recovery tick (never a hit-window or
## projectile-release tick). Reset when the attack ends.
var attack_speed_carry := 0.0
## Counts attacks and abilities started, so a new one is told apart from the
## last even when both are the same kind (hit tracking, interpolation).
var attack_serial := 0
## Ticks the attack button has been held, or HOLD_RELEASED / HOLD_SPENT.
var attack_hold := HOLD_RELEASED
## Light combo (WeaponParams.light_chain, the Broadsword's 3 lights): the step
## (0-based) of the light attack running now, else of the next light: past 0
## only while combo_ticks runs. Kept in view_array() (which swing to draw).
var light_step := 0
## Ticks left in which a light continues the combo after a step ended
## (WeaponParams.combo_window_ticks + 1: the end tick itself takes a press
## buffered during the recovery). 0 = closed: the next light is step 0. A
## dodge, heavy, ability, Wing ability, block, swap, stagger, forced move,
## death, gear change or loadout change closes it (_reset_combo).
var combo_ticks := 0
## An attack waiting to start (pressed mid-attack or mid-roll), and ticks it stays queued.
var queued_attack := ATTACK_NONE
var queued_attack_ticks := 0
## The ability slot (0-2) of a queued ATTACK_ABILITY, or the Wing slot (0-1)
## of a queued ATTACK_WING.
var queued_ability_slot := -1
## Guarding this tick: block held, and not attacking, dodging, swapping or staggered.
var blocking := false
## Facing around Y. 0 faces -Z.
var yaw := 0.0
## Ticks left in a stagger (interrupted; can't act). Applied by the server.
var stagger_ticks := 0
## Down at 0 health: can't act and can't be hit. Applied and cleared by the server.
var dead := false
## Counts server-applied changes (stagger, death, respawn, parry, loadout...).
var server_events := 0
## Whether the body ended its last step on the floor. Kept here rather than read
## from CharacterBody3D.is_on_floor(), so a reconciling client restores it along
## with the position (otherwise a stale flag makes the replay diverge).
var on_floor := false

# Loadout. Set by the server (set_loadout), from the character's build.
## Equipped weapon ids, one per weapon slot. Empty (tests, or before the first
## snapshot) means PlayerParams.default_weapon.
var weapons := PackedStringArray()
## The weapon slot that's out (0 or 1).
var equipped := 0
## Per weapon slot, per ability slot (index weapon_slot * ABILITY_SLOTS + slot):
## an index into that weapon's ability pool, or -1 for an empty slot.
var ability_slots := PackedInt32Array()
## Ticks left on each ability's cooldown, index
## weapon_slot * WeaponParams.MAX_ABILITIES + pool index. Counts down for both
## weapons, holstered or not.
var cooldowns := PackedInt32Array()

# Ammo (a weapon with a magazine, WeaponParams.ammo > 0: Throwing Knives). Per
# weapon slot, following the weapon if it changes slot (set_loadout); timers
# keep running while it's holstered, like cooldowns.
## Shots used from the magazine (0 = full, so the default needs no params).
var ammo_spent := PackedInt32Array()
## Ticks until the magazine is full again (0 = not counting): reload_ticks once
## it's empty, refill_ticks after a throw that leaves some (restarted by every
## throw); a press it can't pay for shortens a refill to the reload time.
var ammo_timer := PackedInt32Array()
## Shots the current attack took when the magazine ran short of its ammo_cost
## (AttackParams.ammo_partial: a heavy with 1-2 knives left); 0 = paid in full.
## It throws that many (release_count). Synced with the ammo (to_array 36).
var attack_ammo := 0

# Weapon swap
## Ticks since the current swap started, or -1 when not swapping.
var swap_tick := -1
## Ticks a swap press stays queued while a swap isn't possible.
var swap_buffer := 0

# Equipping gear (started by the server: LootSystem)
## Ticks left of putting on or taking off a piece of gear, or of gathering a
## node (start_gather): walking only meanwhile; 0 = not busy.
## Like a swap: you can walk, but not attack, block, dodge, swap or use abilities.
var equip_left := 0
## Which gathering clip the body plays while equip_left runs a gather
## (GATHER_ANIMS index; 0 = none: equipping gear, crafting, idle). Set by the
## server with start_gather, cleared when the lock ends (in step(), on both
## sides) or is cancelled. Drawing only, but synced to everyone (others see
## the gather): index 20 of the packed header.
var gather_anim := 0
## The whole length (ticks) of the gather that gather_anim plays (start_gather's
## `ticks`; 0 with no gathering clip), so every machine can fit whole swings
## into it (PlayerAnimation.gather_speed). Set and cleared with gather_anim;
## synced to everyone: index 21 of the packed header.
var gather_ticks := 0

## gather_anim values by name (data/gathering.cfg `animation`, data/recall.cfg
## `animation`): index 0 is none. Append only (the index is synced).
const GATHER_ANIMS: Array[String] = ["", "chop", "mine", "pick", "recall", "fish", "kneel"]

# Build flags the server puts into the sim (CharacterBuild.apply_to_state)
## Bit per weapon slot: with that weapon out, light and heavy attacks don't
## slow walking (the Longbow's Skirmisher capstone, "free_draw").
var free_move_mask := 0
## Bit 1 + i: the Wing ability at pool index i has a second charge (Second
## Step: Ashstep). Bit 0 is unused (it was rolls, before Second Wind became a
## double jump).
var charge_mask := 0
## Which of those spare charges are ready now (same bits). A spare lets the thing
## be used again while its cooldown runs; it comes back when the cooldown is 0.
var spare_charges := 0
## Level bonus stats the sim needs (the class's [level_bonus], set by the
## server: set_level_bonus), in thousandths: faster walking, cheaper rolls,
## cheaper abilities (weapon and Wing).
var bonus_move_pm := 0
var bonus_dodge_cut_pm := 0
var bonus_ember_cut_pm := 0
## Gear stamina stats (Equipment.Stats' max_stamina and stamina_regen_pct, set
## by the server: set_gear_stamina): extra max stamina in thousandths of a
## point, faster stamina regen in thousandths. Read through max_stamina() and
## stamina_regen_per_tick(), never params directly.
var gear_stamina_milli := 0
var gear_regen_pm := 0
## Extra stamina regen while blocking, in thousandths (the Steady Hands perk;
## the server's, set_guard_regen).
var guard_regen_pm := 0
## Jumps allowed in the air before landing (the Ranger's Second Wind: 1; set by
## the server: set_air_jumps).
var air_jumps := 0
## The wing level: the tier of the worn Wing Enhancement (0 = none, 3 =
## Kindled), set by the server (set_wing_level). From movement.cfg [glide]
## min_wing_level up its wings carry the player (step_glide). Everyone sees it:
## each client draws every player's wing effect from it.
var wing_level := 0
## Gliding on this step (step_glide): PlayerMovement falls slowly and flies
## where the player steers. Drawn by everyone (the wings spread).
var gliding := false
## Ticks glided since last on the ground (movement.cfg [glide] duration is the
## most per time in the air).
var glide_spent := 0
## Ticks on the ground or in the air before the next glide; starts on landing
## after a glide.
var glide_cooldown := 0
## The player's decoy (Ember Double) is out: set by the server as it's placed
## and ends (set_decoy_active, a server event). Abilities with needs_decoy
## (Shadow Swap) can only start while it's true.
var decoy_active := false
## Drawing only: the aim pitch (whole degrees, up = positive) of the input
## just simulated while an aimed beam (AttackParams.aimed_beam) runs, else 0,
## so others draw the beam tilted where its user aims (Player._beam_line). Set
## the same way on both sides, but not compared in matches().
var beam_pitch := 0

# Abilities (attack_type == ATTACK_ABILITY)
## Index into the equipped weapon's ability pool, or -1.
var ability := -1
## World-space XZ direction of the ability's dash (its facing when it started,
## or the opposite for a backward dash like Vault). Its length is the fraction
## of the dash distance covered (below 1 only for a pitch-aimed dash).
var ability_dir := Vector2.ZERO

# Statuses (indices into PlayerParams.statuses)
## Buffs and debuffs, ticked down in step(). Slow and root change movement
## (PlayerMovement), stun staggers; damage effects are the server's business.
var statuses := StatusEffects.new()
## Output of the last step(), not state (so not in to_array): damage over time
## (bleed) due that tick. The server applies it; clients ignore it.
var status_damage := 0.0
## Output of the last step(), not state: healing over time (Pyre Heart) due
## that tick. The server applies it; clients ignore it.
var status_heal := 0.0
# Forced movement (knockback, pull, launch). Started by the server
# (start_force); PlayerMovement moves the body by it.
var force := ForcedMotion.new()

# Wings (set by the server with set_wings, from the character's build)
## The class whose Wing abilities these are (PlayerParams.wings key); "" = none.
var wing_set := ""
## Per Wing slot (Z, C): an index into the Wing pool, or -1 for an empty slot.
var wing_slots := PackedInt32Array()
## Ticks left on each Wing ability's cooldown, by pool index.
var wing_cooldowns := PackedInt32Array()

# Ember (the phoenix resource). Spending (Wing abilities) and settling toward
# the resting level happen in step(), so they're predicted; gains (damage dealt,
# damage taken, healing) are server events (gain_ember).
var ember := 0.0
## "In combat": ticks left since the server last reported this player dealing
## or taking damage (gain_ember with in_combat). Counted down in step(); Ember
## only settles toward its resting level once it reaches 0. Synced, so the
## client predicts the settling exactly.
var combat_ticks := 0

# Rebirth (server-decided; see can_rebirth)
## Ticks left in a Rebirth in progress (dead, rising where they fell), counted
## down in step(); 0 = done, waiting for the server to raise them; -1 = not
## rebirthing.
var rebirth_left := -1
## Ticks before the next Rebirth. Counts down in step() once the Rebirth that
## started it is over.
var rebirth_cooldown := 0
## Extra Rebirths that ignore the cooldown (still need the Ember). Nothing
## grants them yet: the Paladin's Phoenix Blessing will (grant_rebirth_charge).
var rebirth_charges := 0


func _init() -> void:
	ability_slots.resize(WEAPON_SLOTS * ABILITY_SLOTS)
	ability_slots.fill(-1)
	cooldowns.resize(WEAPON_SLOTS * WeaponParams.MAX_ABILITIES)
	cooldowns.fill(0)
	ammo_spent.resize(WEAPON_SLOTS)
	ammo_spent.fill(0)
	ammo_timer.resize(WEAPON_SLOTS)
	ammo_timer.fill(0)
	wing_slots.resize(WING_SLOTS)
	wing_slots.fill(-1)
	wing_cooldowns.resize(WeaponParams.MAX_ABILITIES)
	wing_cooldowns.fill(0)


## Advances one tick. move is the world-space XZ input (length <= 1); aim_yaw is
## the camera's facing: an attack starts facing it and keeps turning toward it
## (toward the crosshair's line at the attack's reach: AimRay.attack_facing).
## aim_pitch is the camera's pitch (radians, up = positive), for dashes aimed by
## it (AbilityParams.dash_aim_pitch).
func step(move: Vector2, buttons: int, aim_yaw: float, on_floor: bool, params: PlayerParams,
		delta: float, aim_pitch := 0.0) -> void:
	if on_floor:
		air_dodges_used = 0
		air_jumps_used = 0
		if glide_spent > 0:
			glide_spent = 0
			glide_cooldown = params.glide_cooldown_ticks
	if glide_cooldown > 0:
		glide_cooldown -= 1
	jump_pressed = buttons & BUTTON_JUMP != 0 and not jump_held
	jump_held = buttons & BUTTON_JUMP != 0
	for i in cooldowns.size():
		if cooldowns[i] > 0:
			cooldowns[i] -= 1
	for i in wing_cooldowns.size():
		if wing_cooldowns[i] > 0:
			wing_cooldowns[i] -= 1
	if combo_ticks > 0:
		combo_ticks -= 1
		if combo_ticks == 0:
			light_step = 0
	_step_ammo()
	_refill_charges()
	_step_ember_and_rebirth(params)
	status_damage = statuses.tick(params.statuses)
	status_heal = statuses.heal_due
	if dodge_cooldown > 0:
		dodge_cooldown -= 1
	if dodge_tick >= 0:
		dodge_tick += 1
		if dodge_tick >= params.dodge_ticks:
			dodge_tick = -1
			dodge_cooldown = params.dodge_cooldown_ticks
	if swap_tick >= 0:
		swap_tick += 1
		if swap_tick >= params.swap_ticks:
			swap_tick = -1
	if attack_tick >= 0:
		attack_tick += 1
		_step_attack_speed(params)
		# Vault (ends_on_landing): back on the floor after its launch, the
		# flight is over: on to the recovery (on_floor is the last step's).
		var landing := current_ability(params)
		if landing and landing.lands_into_recovery(attack_tick, on_floor):
			attack_tick = landing.recovery_start_tick()
		if attack_tick >= attack_params(params).total_ticks():
			var finished_light := light_step if attack_type == ATTACK_LIGHT else -1
			_end_attack()
			if finished_light >= 0:
				_open_combo(finished_light, params)
	if stagger_ticks > 0:
		stagger_ticks -= 1
	blocking = false
	if dead:
		return

	# Presses while staggered stay buffered and fire when the stagger ends.
	_handle_dodge_input(move, buttons, on_floor, params)
	_handle_swap_input(buttons, params)
	_handle_attack_input(move, buttons, aim_yaw, aim_pitch, on_floor, params)
	# Attacking and dodging take priority; holding block resumes the guard after.
	blocking = ((buttons & BUTTON_BLOCK) != 0 and can_act() and dodge_tick < 0
			and attack_tick < 0 and swap_tick < 0 and equip_left == 0)
	if blocking:
		_reset_combo()
	# After the inputs: on the step equipping ends nothing has started yet, so the
	# server can change the loadout right after it (Player.equip_finished).
	if equip_left > 0:
		equip_left -= 1
		if equip_left == 0:
			gather_anim = 0
			gather_ticks = 0

	beam_pitch = 0
	if attack_tick >= 0 and attack_params(params).aimed_beam:
		beam_pitch = roundi(rad_to_deg(aim_pitch))
	if attack_tick > 0:
		var facing := AimRay.attack_facing(aim_yaw, attack_params(params), params.aim)
		yaw = rotate_toward(yaw, facing, _attack_turn_speed(params) * delta)
	elif blocking:
		yaw = rotate_toward(yaw, aim_yaw, params.block_turn_speed * delta)

	if dodge_tick < 0:
		if stamina_regen_wait > 0:
			stamina_regen_wait -= 1
		else:
			var regen := stamina_regen_per_tick(params)
			if blocking:
				regen *= params.block_regen_multiplier * (1.0 + guard_regen_pm / 1000.0)
			stamina = minf(max_stamina(params), stamina + regen)
		if attack_tick < 0 and not blocking and can_act() and move.length_squared() > 0.01:
			yaw = rotate_toward(yaw, yaw_for_direction(move), params.turn_speed * delta)


## False while staggered, being moved (forced movement) or dead: no moving,
## dodging, attacking or jumping.
func can_act() -> bool:
	return not dead and stagger_ticks == 0 and not force.is_active()


func is_staggered() -> bool:
	return stagger_ticks > 0


## False while rooted: no walking, dodging, jumping or dashing.
func can_move(params: PlayerParams) -> bool:
	return statuses.can_move(params.statuses)


## Walking speed multiplier from slows (1.0 = none).
func status_move_multiplier(params: PlayerParams) -> float:
	return statuses.move_multiplier(params.statuses)


# --- Server-applied events ---

## Interrupts the current attack, ability, dodge or swap and stops the player
## acting for ticks. (An interrupted swap keeps the new weapon out.) Refused
## while dead or stagger immune (a stagger_immune status: Steadfast, Unbowed),
## and in hyper armor unless `through_armor` (a stun, Brace's counter).
func apply_stagger(ticks: int, params: PlayerParams, through_armor: bool = false) -> void:
	if ticks <= 0 or dead or statuses.stagger_immune(params.statuses):
		return
	if not through_armor and has_hyper_armor(params):
		return
	_end_attack()
	queued_attack = ATTACK_NONE
	dodge_tick = -1
	swap_tick = -1
	blocking = false
	stagger_ticks = maxi(stagger_ticks, ticks)
	server_events += 1


## A hit landed on this player's guard. Costs stamina instead of health (times
## the equipped weapon's block_stamina_multiplier and `multiplier`, the
## server's passive modifiers); breaks the guard (long stagger) if the attack
## always breaks blocks or the stamina runs out. Returns true on a guard break.
func take_blocked_hit(attack: AttackParams, params: PlayerParams, multiplier: float = 1.0) -> bool:
	var cost := attack.block_stamina_damage * weapon(params).block_stamina_multiplier * multiplier
	var broke := attack.breaks_block or stamina < cost
	stamina = maxf(0.0, stamina - cost)
	stamina_regen_wait = params.stamina_regen_delay_ticks
	server_events += 1
	if broke:
		blocking = false
		apply_stagger(params.guard_break_stagger_ticks, params)
	return broke


func kill() -> void:
	dead = true
	blocking = false
	_end_attack()
	queued_attack = ATTACK_NONE
	dodge_tick = -1
	dodge_buffer = 0
	swap_tick = -1
	swap_buffer = 0
	equip_left = 0
	gather_anim = 0
	gather_ticks = 0
	stagger_ticks = 0
	statuses.clear()
	force.stop()
	gliding = false
	server_events += 1


## Server: back from the dead (a respawn): full stamina, Ember back at its
## resting level, out of combat. finish_rebirth keeps the Ember instead.
func revive(params: PlayerParams) -> void:
	dead = false
	stamina = max_stamina(params)
	stamina_regen_wait = 0
	statuses.clear()
	ember = params.ember_resting
	combat_ticks = 0
	rebirth_left = -1
	_fill_ammo()
	server_events += 1


## A parry succeeded: starts the parry ability's counter, facing face_yaw (toward
## whoever was parried). Returns false if there's nothing to counter with.
func start_counter(params: PlayerParams, face_yaw: float) -> bool:
	var parry := current_ability(params)
	if parry == null or attack_type != ATTACK_ABILITY:
		return false
	var index := weapon(params).ability_index(parry.counter)
	if index < 0:
		return false
	attack_type = ATTACK_ABILITY
	ability = index
	attack_tick = 0
	attack_serial += 1
	yaw = face_yaw
	ability_dir = forward(yaw)
	server_events += 1
	return true


## The current attack hit what it was allowed to (AttackParams.max_targets):
## skips the rest of its hit windows (and any dash) to its recovery.
func end_active_window(params: PlayerParams) -> void:
	var attack := current_attack(params)
	if attack == null or attack_tick >= attack.recovery_start_tick():
		return
	attack_tick = attack.recovery_start_tick()
	server_events += 1


## Server: applies a status (index into params.statuses) from someone else,
## e.g. a debuff from a hit. duration_ticks -1 = the status's own. A stun also
## staggers for its duration (stun and stagger are one mechanic). Returns false
## if nothing was applied (dead, not a status, or immune: StatusEffects.refuses,
## a stun while stagger immune or any crowd control while CC immune). A taunt
## (forces_target) only does something on enemies.
func apply_status(params: PlayerParams, index: int, stacks: int = 1, duration_ticks: int = -1,
		source: int = 0, max_stacks: int = 0) -> bool:
	if dead or not statuses.apply(params.statuses, index, stacks, duration_ticks, source,
			max_stacks):
		return false
	server_events += 1
	var def := params.statuses.get_def(index)
	if def.stuns:
		apply_stagger(statuses.ticks_left(index), params, true)  # hyper armor doesn't stop stuns
	return true


## Server: this player landed a damaging hit. Returns the statuses it applies to
## the target from the player's own on-hit statuses ([index, stacks] each, e.g.
## Bloodlust's bleed), using up their stacks.
func take_on_hit_statuses(params: PlayerParams) -> Array[Vector2i]:
	var before := statuses.to_packed()
	var result := statuses.take_on_hit_statuses(params.statuses)
	if statuses.to_packed() != before:
		server_events += 1
	return result


## Server: removes one status (the Warden capstone uses up Hooked). A server
## event. Returns true if it was there.
func remove_status(index: int) -> bool:
	if not statuses.remove(index):
		return false
	server_events += 1
	return true


## Server: sets a status that mirrors server bookkeeping (embedded knives) to
## `stacks` stacks and ticks_left (0 stacks removes it). A server event if it
## changed. Ignored while dead (statuses were cleared).
func set_status_stacks(index: int, stacks: int, ticks_left: int, source: int = 0) -> void:
	if dead and stacks > 0:
		return
	if statuses.set_stacks(index, stacks, ticks_left, source):
		server_events += 1


## Server: removes every debuff (a cleanse). Removing a stun also ends its
## stagger. Returns how many were removed.
func cleanse(params: PlayerParams) -> int:
	var stunned := false
	for e in statuses.entries:
		var def := params.statuses.get_def(e.status)
		stunned = stunned or (def != null and def.stuns)
	var removed := statuses.remove_debuffs(params.statuses)
	if removed > 0:
		if stunned:
			stagger_ticks = 0
		server_events += 1
	return removed


## Inside the sim: an attack or ability with a self_status (Bloodlust) applies
## it to its user as it starts, so the client predicts it.
func _apply_self_status(attack: AttackParams, params: PlayerParams) -> void:
	if attack == null or attack.self_status.is_empty():
		return
	statuses.apply(params.statuses, params.statuses.index_of(attack.self_status),
			attack.self_status_stacks)
# --- Forced movement (the FORCE tag) ---

## Being pushed, pulled or launched: can't act until it ends.
func is_forced() -> bool:
	return force.is_active()


## Can't be pushed, pulled or launched. The one place forced movement asks, so
## other sources only change this. Today: a force_immune status (the
## Juggernaut's Braced, Steadfast, Unbowed) or hyper armor. Statuses are
## synced, but only the server applies force, so a refusal never needs predicting.
func is_force_immune(params: PlayerParams) -> bool:
	return statuses.force_immune(params.statuses) or has_hyper_armor(params)


## Hyper armor (AttackParams armor_start / armor_end: Greataxe and War Hammer
## heavies and big abilities): hit staggers and forced movement are refused;
## stuns, roots and damage still land. From the attack timeline, so it's
## deterministic and needs no synced field of its own.
func has_hyper_armor(params: PlayerParams) -> bool:
	if dead or attack_tick < 0:
		return false
	var a := attack_params(params)
	return a != null and a.has_hyper_armor(attack_tick)


## Server: moves this player `displacement` meters (world XZ) over `ticks`
## steps of `delta` seconds, launching it at launch_speed m/s (0 = no launch).
## Like a stagger it interrupts the current attack, ability, dodge, swap and
## guard, and the player can't act until it ends (presses made meanwhile stay
## buffered). Refused (false) while dead, in i-frames, or immune.
func start_force(params: PlayerParams, displacement: Vector2, ticks: int, launch_speed: float,
		delta: float) -> bool:
	if dead or ticks <= 0 or is_invulnerable(params) or is_force_immune(params):
		return false
	_end_attack()
	queued_attack = ATTACK_NONE
	dodge_tick = -1
	swap_tick = -1
	blocking = false
	force.start(displacement, ticks, launch_speed, delta)
	server_events += 1
	return true


## Loadout changes (weapons, slotted abilities) can't happen mid-attack,
## mid-ability, mid-swap or while equipping gear.
func can_change_loadout() -> bool:
	return attack_tick < 0 and swap_tick < 0 and equip_left == 0


## Server: starts putting on or taking off gear for `ticks` (the server applies
## the change when equip_left reaches 0). Refused (false) while dead or when
## the loadout can't change. A server event.
func start_equip(ticks: int) -> bool:
	if dead or ticks <= 0 or not can_change_loadout():
		return false
	equip_left = ticks
	gather_anim = 0
	gather_ticks = 0
	blocking = false
	_reset_combo()
	server_events += 1
	return true


func is_equipping() -> bool:
	return equip_left > 0


## Server: starts gathering a node (GatheringSystem) for `ticks`: the same
## walk-only lock as equipping (equip_left; Player.equip_finished when it runs
## out), but also refused mid-roll, staggered or being moved. A server event.
## `anim` (a GATHER_ANIMS index; 0 for crafting) is the clip the body plays
## meanwhile; `face_yaw` (not NAN) turns the body toward the node.
func start_gather(ticks: int, anim := 0, face_yaw := NAN) -> bool:
	if not can_act() or dodge_tick >= 0:
		return false
	if not start_equip(ticks):
		return false
	gather_anim = anim if anim > 0 and anim < GATHER_ANIMS.size() else 0
	gather_ticks = ticks if gather_anim > 0 else 0
	if not is_nan(face_yaw):
		yaw = face_yaw
	return true


## A GATHER_ANIMS index for a name ("" = none), or -1 if it isn't one.
static func gather_anim_index(anim_name: String) -> int:
	return GATHER_ANIMS.find(anim_name)


## Server: ends a gear change or gather early, without Player.equip_finished
## (GatheringSystem: left the node's range, hurt or staggered). A server event.
func cancel_equip() -> void:
	if equip_left > 0:
		equip_left = 0
		gather_anim = 0
		gather_ticks = 0
		server_events += 1


## Why the class can't change now (BuildService._request_class, a test tool),
## or "": alive, out of combat, and not mid-attack/ability/swap/gear change,
## roll, stagger or forced movement.
func class_change_error() -> String:
	if dead:
		return "You can't change class while defeated."
	if combat_ticks > 0:
		return "You can't change class in combat (wait %.0f s)." % ceilf(
				combat_ticks / float(Engine.physics_ticks_per_second))
	if not can_change_loadout() or dodge_tick >= 0 or not can_act():
		return "Finish what you're doing first."
	return ""


## Server: a class change is a clean start, like a respawn without dying: full
## stamina, no statuses, Ember at its resting level, every cooldown (abilities,
## Wings, roll, Rebirth) and spare charge cleared, the first weapon out, nothing
## queued. A server event. The new build's apply_to_state comes after.
func reset_for_class_change(params: PlayerParams) -> void:
	stamina = max_stamina(params)
	stamina_regen_wait = 0
	statuses.clear()
	ember = params.ember_resting
	combat_ticks = 0
	cooldowns.fill(0)
	wing_cooldowns.fill(0)
	dodge_cooldown = 0
	dodge_buffer = 0
	air_dodges_used = 0
	air_jumps_used = 0
	rebirth_cooldown = 0
	rebirth_charges = 0
	spare_charges = 0
	equipped = 0
	blocking = false
	queued_attack = ATTACK_NONE
	queued_attack_ticks = 0
	queued_ability_slot = -1
	swap_buffer = 0
	attack_speed_carry = 0.0
	_reset_combo()
	_fill_ammo()
	server_events += 1


## Equips new_weapons (ids, one per weapon slot) with new_slots (see
## ability_slots). A weapon that stays equipped keeps its cooldowns and ammo,
## even if it moves to the other slot; a newly equipped one takes its entry in
## `restored` (weapon id → {"cooldowns": by pool index, "ammo_spent",
## "ammo_timer"}: the server's StowedWeapons.carry, a weapon put back), else
## starts full.
func set_loadout(new_weapons: PackedStringArray, new_slots: PackedInt32Array,
		restored: Dictionary = {}) -> void:
	var new_cooldowns := PackedInt32Array()
	new_cooldowns.resize(WEAPON_SLOTS * WeaponParams.MAX_ABILITIES)
	new_cooldowns.fill(0)
	var new_spent := PackedInt32Array([0, 0])
	var new_timer := PackedInt32Array([0, 0])
	for slot in mini(new_weapons.size(), WEAPON_SLOTS):
		var old_slot := weapons.find(new_weapons[slot])
		if old_slot < 0 or old_slot >= WEAPON_SLOTS:
			var back: Dictionary = restored.get(new_weapons[slot], {})
			if back.is_empty():
				continue
			var saved := PackedInt32Array(back.get("cooldowns", PackedInt32Array()))
			for i in mini(saved.size(), WeaponParams.MAX_ABILITIES):
				new_cooldowns[slot * WeaponParams.MAX_ABILITIES + i] = saved[i]
			new_spent[slot] = int(back.get("ammo_spent", 0))
			new_timer[slot] = int(back.get("ammo_timer", 0))
			continue
		for i in WeaponParams.MAX_ABILITIES:
			new_cooldowns[slot * WeaponParams.MAX_ABILITIES + i] = (
					cooldowns[old_slot * WeaponParams.MAX_ABILITIES + i])
		new_spent[slot] = ammo_spent[old_slot]
		new_timer[slot] = ammo_timer[old_slot]
	weapons = new_weapons.duplicate()
	ability_slots.fill(-1)
	for i in mini(new_slots.size(), ability_slots.size()):
		ability_slots[i] = new_slots[i]
	cooldowns = new_cooldowns
	ammo_spent = new_spent
	ammo_timer = new_timer
	if queued_attack == ATTACK_ABILITY:
		queued_attack = ATTACK_NONE
	_reset_combo()
	server_events += 1


# --- Wings ---

## Server: sets the Wing abilities: the class's pool (set_id, a PlayerParams.wings
## key) and new_slots (pool indices for Z and C, -1 = empty). Cooldowns stay
## (they're per pool index), so a respec can't reset them. Nothing happens (no
## server event) if that's already the Wing loadout.
func set_wings(set_id: String, new_slots: PackedInt32Array) -> void:
	var padded := new_slots.slice(0, WING_SLOTS)
	while padded.size() < WING_SLOTS:
		padded.append(-1)
	if set_id == wing_set and padded == wing_slots:
		return
	if set_id != wing_set:
		wing_cooldowns.fill(0)
	wing_set = set_id
	wing_slots.fill(-1)
	for i in mini(new_slots.size(), WING_SLOTS):
		wing_slots[i] = new_slots[i]
	if queued_attack == ATTACK_WING:
		queued_attack = ATTACK_NONE
	server_events += 1


func wings(params: PlayerParams) -> WingParams:
	return params.wing_set(wing_set)


## The Wing-pool index in Wing slot `slot` (0 = Z, 1 = C), or -1.
func wing_slot_ability(slot: int) -> int:
	return wing_slots[slot] if slot >= 0 and slot < wing_slots.size() else -1


## Ticks left on Wing ability `index` (pool index).
func wing_cooldown_left(index: int) -> int:
	return wing_cooldowns[index] if index >= 0 and index < wing_cooldowns.size() else 0


## Enough Ember for an ability's cost (ember_cost_of).
func can_afford(started: AbilityParams) -> bool:
	return started != null and ember >= ember_cost_of(started)


## An ability's ember_cost for this player (less with a Mage's level bonus).
func ember_cost_of(started: AbilityParams) -> float:
	return started.ember_cost * (1.0 - bonus_ember_cut_pm / 1000.0)


# --- Ember ---

## The most Ember this player can hold. The one place that reads the cap, so
## progression upgrades only change this.
func ember_cap(params: PlayerParams) -> float:
	return params.ember_cap


func in_combat() -> bool:
	return combat_ticks > 0


## Server: adds Ember (damage dealt or taken, healing), capped. in_combat: it
## came from dealing or taking damage, so the player is in combat for
## ember_combat_ticks (no settling). A server event. Ignored while dead.
func gain_ember(params: PlayerParams, amount: float, in_combat_now: bool = true) -> void:
	if dead or (amount <= 0.0 and not in_combat_now):
		return
	ember = clampf(ember + maxf(0.0, amount), 0.0, ember_cap(params))
	if in_combat_now:
		combat_ticks = params.ember_combat_ticks
	server_events += 1


## Inside step(): the combat timer, settling toward the resting level out of
## combat, and the Rebirth countdown and cooldown. Ember doesn't change while
## dead.
func _step_ember_and_rebirth(params: PlayerParams) -> void:
	if combat_ticks > 0:
		combat_ticks -= 1
	elif not dead:
		ember = move_toward(ember, params.ember_resting, params.ember_settle_per_tick)
	if rebirth_left > 0:
		rebirth_left -= 1
	elif rebirth_cooldown > 0 and not is_rebirthing():
		rebirth_cooldown -= 1


# --- Rebirth ---

## Ember needed to Rebirth. The one place for modifiers (the Paladin's "allies
## near you need 10 less Ember").
func rebirth_ember_needed(params: PlayerParams) -> float:
	return params.rebirth_threshold


## True if dying now would start a Rebirth: enough Ember, and Rebirth off
## cooldown or an extra charge (rebirth_charges) to use.
## discount: Ember the server lets off (a Paladin's Purifier passive nearby).
func can_rebirth(params: PlayerParams, discount := 0.0) -> bool:
	return (ember >= rebirth_ember_needed(params) - discount
			and (rebirth_cooldown == 0 or rebirth_charges > 0))


func is_rebirthing() -> bool:
	return dead and rebirth_left >= 0


## 0..1 through a Rebirth in progress, or -1.
func rebirth_progress(params: PlayerParams) -> float:
	if not is_rebirthing():
		return -1.0
	return 1.0 - rebirth_left / float(maxi(1, params.rebirth_ticks))


## Server, right after kill(): starts a Rebirth if can_rebirth. Spends the
## Ember; on cooldown it uses an extra charge instead (the cooldown is left
## alone), otherwise it starts the cooldown, which only counts down once the
## player has risen. Returns false (normal respawn) if not eligible.
func start_rebirth(params: PlayerParams, discount := 0.0) -> bool:
	if not dead or is_rebirthing() or not can_rebirth(params, discount):
		return false
	if rebirth_cooldown > 0:
		rebirth_charges -= 1
	else:
		rebirth_cooldown = params.rebirth_cooldown_ticks
	ember = maxf(0.0, ember - params.rebirth_cost)
	rebirth_left = params.rebirth_ticks
	server_events += 1
	return true


## True once a Rebirth's countdown has run out: the server raises the player.
func rebirth_done() -> bool:
	return is_rebirthing() and rebirth_left == 0


## Server: rises from a Rebirth (where they fell; the server sets the health,
## rebirth_health). Like revive, but keeps the Ember left after the cost.
func finish_rebirth(params: PlayerParams) -> void:
	var kept := ember
	revive(params)
	ember = kept


## Health on rising from a Rebirth.
static func rebirth_health(params: PlayerParams) -> float:
	return params.max_health * params.rebirth_health_fraction


## Server hook (the Paladin's Phoenix Blessing): extra Rebirths that ignore the
## cooldown.
func grant_rebirth_charge(count: int = 1) -> void:
	if count <= 0:
		return
	rebirth_charges += count
	server_events += 1


## Server: takes one extra Rebirth away (Phoenix Blessing's ran out unused).
func remove_rebirth_charge() -> void:
	if rebirth_charges <= 0:
		return
	rebirth_charges -= 1
	server_events += 1


## Server hook (the Paladin's Cleansing Flame): takes ticks off the Rebirth
## cooldown.
func reduce_rebirth_cooldown(ticks: int) -> void:
	if ticks <= 0 or rebirth_cooldown == 0:
		return
	rebirth_cooldown = maxi(0, rebirth_cooldown - ticks)
	server_events += 1


# --- Weapons ---

## The equipped weapon's id ("" with no loadout).
func weapon_id() -> String:
	return weapons[equipped] if equipped < weapons.size() else ""


func weapon(params: PlayerParams) -> WeaponParams:
	return params.weapon(weapon_id())


func can_swap() -> bool:
	return (can_act() and weapons.size() >= WEAPON_SLOTS and dodge_tick < 0
			and attack_tick < 0 and swap_tick < 0 and equip_left == 0)


func is_swapping() -> bool:
	return swap_tick >= 0


func _handle_swap_input(buttons: int, params: PlayerParams) -> void:
	if buttons & BUTTON_SWAP:
		swap_buffer = params.swap_buffer_ticks + 1
	if swap_buffer <= 0:
		return
	swap_buffer -= 1
	if not can_swap():
		return
	swap_buffer = 0
	equipped = 1 - equipped
	swap_tick = 0
	_reset_combo()
	# A queued press was meant for the other weapon (Wing presses aren't).
	if queued_attack != ATTACK_WING:
		queued_attack = ATTACK_NONE


# --- Dodge ---

## A dodge can start when not already dodging or swapping, with enough stamina,
## on the floor or with an air dodge left, not rooted, and not mid-attack
## (except during recovery, which the dodge cancels).
func can_dodge(on_floor: bool, params: PlayerParams) -> bool:
	return (can_act() and can_move(params) and dodge_tick < 0
			and dodge_cooldown == 0
			and swap_tick < 0 and equip_left == 0
			and stamina >= dodge_cost(params)
			and (on_floor or air_dodges_used < params.max_air_dodges)
			and (attack_tick < 0 or _dodge_can_cancel(params)))


## A dodge can cut short a light/heavy attack's windup or recovery
## (attack_cancel_phase), any ability's recovery, and a channel_dodge
## ability (a multi-window channel: Frenzy, Searing Ray) once its first hit
## window has had a tick: the windows left are lost. The tick a window is
## already live on before the press still resolved (hits come after the step).
func _dodge_can_cancel(params: PlayerParams) -> bool:
	if attack_type == ATTACK_LIGHT or attack_type == ATTACK_HEAVY:
		return attack_cancel_phase(params) != CANCEL_NONE
	var a := current_ability(params)
	if a != null and a.channel_dodge and attack_tick > a.windup_ticks:
		return true
	return is_attack_recovering(params)


## True if spare charge `bit` (1 + i = Wing pool index i) is ready.
func has_spare_charge(bit: int) -> bool:
	return spare_charges & (1 << bit) != 0


## The Wing ability at pool index `index`'s charges for the HUD: x = how many it
## has (2 with a second charge, else 0: no indicator), y = how many are ready
## (its own, once its cooldown is 0, plus the spare).
func wing_charges(index: int) -> Vector2i:
	if index < 0 or charge_mask & (1 << (1 + index)) == 0:
		return Vector2i.ZERO
	var ready := (1 if wing_cooldown_left(index) == 0 else 0) + (1 if has_spare_charge(1 + index) else 0)
	return Vector2i(2, ready)


## Server: which things have a second charge (charge_mask bits); a server event
## when it changes. Spares for things that lost theirs go too.
func set_charge_mask(mask: int) -> void:
	if mask == charge_mask:
		return
	charge_mask = mask
	spare_charges &= mask
	server_events += 1


## Server: how many jumps the build allows in the air (Second Wind); a server
## event when it changes.
func set_air_jumps(count: int) -> void:
	if count == air_jumps:
		return
	air_jumps = count
	server_events += 1


## True if this step's jump press would be a jump in the air: off the floor, a
## fresh press (jump_pressed: not still held from the ground jump), an air jump
## left, and free to jump as on the ground (not dodging or attacking, not
## rooted, staggered, stunned, forced, dead or busy with gear/gathering).
func can_air_jump(on_floor: bool, params: PlayerParams) -> bool:
	return (not on_floor and jump_pressed and air_jumps_used < air_jumps
			and can_act() and can_move(params) and equip_left == 0
			and not is_dodging() and not is_attacking())


## PlayerMovement, after step(): uses an air jump if can_air_jump. True if it
## did (the caller sets the vertical speed).
func try_air_jump(on_floor: bool, params: PlayerParams) -> bool:
	if not can_air_jump(on_floor, params):
		return false
	air_jumps_used += 1
	return true


## Server: the worn Wing Enhancement's tier (wing_level); a server event when
## it changes.
func set_wing_level(level: int) -> void:
	if level == wing_level:
		return
	wing_level = level
	server_events += 1


## True if holding jump would carry the player on its wings now: wings of
## movement.cfg [glide] min_wing_level or better, in the air and falling faster
## than start_fall_speed (or gliding already), time left in the air, no
## cooldown, and doing nothing else (no attack, roll, guard or gear change; not
## rooted, staggered, moved or dead; in combat only if the tuning allows it).
func can_glide(on_floor: bool, vertical: float, params: PlayerParams) -> bool:
	return (params.glide_min_wing_level > 0 and wing_level >= params.glide_min_wing_level
			and not on_floor and glide_cooldown == 0 and glide_spent < params.glide_ticks
			and (gliding or vertical <= -params.glide_start_fall_speed)
			and (params.glide_in_combat or not in_combat())
			and can_act() and can_move(params) and equip_left == 0 and not blocking
			and not is_dodging() and not is_attacking())


## PlayerMovement, after step(), with the buttons it acts on: starts, goes on
## with or ends the glide. A press that would be a double jump (Second Wind)
## is the jump first; holding on glides once that jump falls again.
func step_glide(buttons: int, on_floor: bool, vertical: float, params: PlayerParams) -> void:
	gliding = (buttons & BUTTON_JUMP != 0 and can_glide(on_floor, vertical, params)
			and not can_air_jump(on_floor, params))
	if gliding:
		glide_spent += 1


## Every step: a thing with a second charge gets its spare back once its own
## cooldown is 0.
func _refill_charges() -> void:
	if charge_mask == 0:
		return
	for i in wing_cooldowns.size():
		var bit := 1 << (1 + i)
		if charge_mask & bit and wing_cooldowns[i] == 0:
			spare_charges |= bit


## Server: uses up one stack of a status (Fire Trail's rolls); a server event.
func use_status_stack(index: int) -> void:
	var e := statuses.find(index)
	if e == null:
		return
	e.stacks -= 1
	if e.stacks <= 0:
		statuses.remove(index)
	server_events += 1


## Server: weapon ability cooldowns (both weapons) cut by `fraction` of what's
## left (the Mage's Ascendant capstone); a server event if any changed.
func reduce_ability_cooldowns(fraction: float) -> void:
	var changed := false
	for i in cooldowns.size():
		if cooldowns[i] > 0:
			cooldowns[i] = roundi(cooldowns[i] * (1.0 - clampf(fraction, 0.0, 1.0)))
			changed = true
	if changed:
		server_events += 1


## Server: `ticks` off every running weapon ability cooldown, both weapons (the
## Backdraft perk). A server event if any was running (returns whether).
func cut_ability_cooldowns(ticks: int) -> bool:
	var changed := false
	for i in cooldowns.size():
		if cooldowns[i] > 0 and ticks > 0:
			cooldowns[i] = maxi(0, cooldowns[i] - ticks)
			changed = true
	if changed:
		server_events += 1
	return changed


## Server: `ticks` off the longest running ability cooldown of the weapon
## that's out (the Quickened perk). A server event if one was running (returns
## whether).
func cut_longest_cooldown(ticks: int) -> bool:
	var first := equipped * WeaponParams.MAX_ABILITIES
	var longest := first
	for i in range(first, first + WeaponParams.MAX_ABILITIES):
		if cooldowns[i] > cooldowns[longest]:
			longest = i
	if ticks <= 0 or cooldowns[longest] <= 0:
		return false
	cooldowns[longest] = maxi(0, cooldowns[longest] - ticks)
	server_events += 1
	return true


## Server: whether the player's decoy is out (decoy_active); a server event
## when it changes.
func set_decoy_active(active: bool) -> void:
	if active == decoy_active:
		return
	decoy_active = active
	server_events += 1


## Server: the player was moved somewhere else (Shadow Swap): a server event,
## so the client's prediction takes the new position without counting it.
func note_teleport() -> void:
	server_events += 1


## Stamina a roll costs now: [dodge] stamina_cost times the cheapest roll
## status (Tailwind).
func dodge_cost(params: PlayerParams) -> float:
	return (params.dodge_stamina_cost * statuses.dodge_cost_multiplier(params.statuses)
			* (1.0 - bonus_dodge_cut_pm / 1000.0))


## Server: the class's level bonus stats the sim needs, in thousandths (faster
## walking, cheaper rolls, cheaper abilities). A server event when it changes.
func set_level_bonus(move_pm: int, dodge_cut_pm: int, ember_cut_pm: int) -> void:
	if Vector3i(move_pm, dodge_cut_pm, ember_cut_pm) == Vector3i(bonus_move_pm,
			bonus_dodge_cut_pm, bonus_ember_cut_pm):
		return
	bonus_move_pm = move_pm
	bonus_dodge_cut_pm = dodge_cut_pm
	bonus_ember_cut_pm = ember_cut_pm
	server_events += 1


## Max stamina: [stamina] max plus gear (the one place that reads it).
func max_stamina(params: PlayerParams) -> float:
	return params.max_stamina + gear_stamina_milli / 1000.0


## Stamina regained per tick (before blocking's multiplier): [stamina]
## regen_per_second plus gear's regen percent.
func stamina_regen_per_tick(params: PlayerParams) -> float:
	return params.stamina_regen_per_tick * (1.0 + gear_regen_pm / 1000.0)


## Stamina as a fraction of max_stamina (0..1).
func stamina_fraction(params: PlayerParams) -> float:
	return stamina / maxf(max_stamina(params), 0.001)


## Server: gear's stamina stats (Equipment.Stats max_stamina, in thousandths of
## a point, and stamina_regen_pct, in thousandths). Stamina above the new max
## drops to it. A server event when it changes.
func set_gear_stamina(stamina_milli: int, regen_pm: int, params: PlayerParams) -> void:
	if stamina_milli == gear_stamina_milli and regen_pm == gear_regen_pm:
		return
	gear_stamina_milli = stamina_milli
	gear_regen_pm = regen_pm
	stamina = minf(stamina, max_stamina(params))
	server_events += 1


## Server: extra stamina regen while blocking, in thousandths (the Steady Hands
## perk). A server event when it changes.
func set_guard_regen(regen_pm: int) -> void:
	if regen_pm == guard_regen_pm:
		return
	guard_regen_pm = regen_pm
	server_events += 1


## Server: gives back stamina a blocked hit just cost (the Second Breath perk).
## A server event.
func refund_stamina(amount: float, params: PlayerParams) -> void:
	if amount <= 0.0 or dead:
		return
	stamina = minf(max_stamina(params), stamina + amount)
	server_events += 1


## Walking speed multiplier from the level bonus (1 = none).
func bonus_move_multiplier() -> float:
	return 1.0 + bonus_move_pm / 1000.0


## Server: which weapon slots' light and heavy attacks don't slow walking
## (bit per slot). A server event when it changes.
func set_free_move(mask: int) -> void:
	if mask == free_move_mask:
		return
	free_move_mask = mask
	server_events += 1


## True while a light or heavy attack is out with a weapon whose attacks don't
## slow walking (free_move_mask).
func moves_freely() -> bool:
	return ((attack_type == ATTACK_LIGHT or attack_type == ATTACK_HEAVY)
			and free_move_mask & (1 << equipped) != 0)


func is_dodging() -> bool:
	return dodge_tick >= 0


func is_invulnerable(params: PlayerParams) -> bool:
	if dodge_tick >= params.iframe_start_tick and dodge_tick < params.iframe_end_tick:
		return true
	# Abilities with i-frames (Vault).
	var a := current_ability(params)
	return a != null and a.has_iframes(attack_tick)


## 0..1 through the current dodge, or -1 when not dodging.
func dodge_progress(params: PlayerParams) -> float:
	return dodge_tick / float(params.dodge_ticks) if dodge_tick >= 0 else -1.0


func _handle_dodge_input(move: Vector2, buttons: int, on_floor: bool, params: PlayerParams) -> void:
	if buttons & BUTTON_DODGE:
		dodge_buffer = params.dodge_buffer_ticks + 1
	if dodge_buffer <= 0:
		return
	dodge_buffer -= 1
	if not can_dodge(on_floor, params):
		return
	_cancel_attack(params)  # also starts a light combo over
	queued_attack = ATTACK_NONE
	dodge_tick = 0
	dodge_buffer = 0
	stamina -= dodge_cost(params)
	stamina_regen_wait = params.stamina_regen_delay_ticks
	if not on_floor:
		air_dodges_used += 1
	if move.length_squared() <= 0.01:
		# No movement input: roll the way the character faces.
		dodge_dir = forward(yaw)
	else:
		dodge_dir = move.normalized()
		yaw = yaw_for_direction(dodge_dir)


# --- Attacks and abilities ---

func can_attack() -> bool:
	return can_act() and dodge_tick < 0 and attack_tick < 0 and swap_tick < 0 and equip_left == 0


## True during light/heavy attacks and abilities.
func is_attacking() -> bool:
	return attack_tick >= 0


## True during weapon abilities and Wing abilities.
func is_using_ability() -> bool:
	return attack_tick >= 0 and (attack_type == ATTACK_ABILITY or attack_type == ATTACK_WING)


func is_using_wing() -> bool:
	return attack_tick >= 0 and attack_type == ATTACK_WING


## The params of attack_type (and `ability`) with the equipped weapon (or the
## Wing pool), whether or not it's running. Null for ATTACK_NONE.
func attack_params(params: PlayerParams) -> AttackParams:
	if attack_type == ATTACK_ABILITY:
		return weapon(params).ability(ability)
	if attack_type == ATTACK_WING:
		return wings(params).ability(ability)
	return weapon(params).attack(attack_type, light_step)


## The current attack's (or ability's) params, or null when not attacking.
func current_attack(params: PlayerParams) -> AttackParams:
	return attack_params(params) if attack_tick >= 0 else null


## The current weapon or Wing ability's params, or null when not using one.
func current_ability(params: PlayerParams) -> AbilityParams:
	return attack_params(params) as AbilityParams if is_using_ability() else null


## True while the current attack's hitbox is live.
func is_attack_active(params: PlayerParams) -> bool:
	return attack_window(params) >= 0


## The current attack's live hit window (0-based), or -1.
func attack_window(params: PlayerParams) -> int:
	var attack := current_attack(params)
	if attack == null or attack.shape == AttackParams.SHAPE_NONE:
		return -1
	return attack.window_at(attack_tick)


func is_attack_recovering(params: PlayerParams) -> bool:
	var attack := current_attack(params)
	return attack != null and attack_tick >= attack.recovery_start_tick()


## Animation canceling: where the current light/heavy attack is.
## CANCEL_WINDUP before its committed part (the first hit window, projectile
## release or zone placement): a dodge or ability press ends it, nothing done.
## CANCEL_RECOVERY after the last of them: the press skips the rest.
## CANCEL_NONE in between (presses stay buffered, so a hit is never half
## canceled), or when not in a light/heavy attack (abilities keep their rules).
func attack_cancel_phase(params: PlayerParams) -> int:
	if attack_tick < 0 or (attack_type != ATTACK_LIGHT and attack_type != ATTACK_HEAVY):
		return CANCEL_NONE
	var attack := attack_params(params)
	var first := attack.windup_ticks
	var after := attack.recovery_start_tick()
	var throws := not attack.projectile.is_empty() or not attack.zone.is_empty()
	if attack.shape == AttackParams.SHAPE_NONE and throws:
		# No hitbox (a throw): only the release/placement is committed.
		first = attack.total_ticks()
		after = 0
	if not attack.projectile.is_empty():
		first = mini(first, attack.projectile_tick)
		after = maxi(after, attack.projectile_tick + 1)
	if not attack.zone.is_empty():
		first = mini(first, attack.zone_tick)
		after = maxi(after, attack.zone_tick + 1)
	if attack_tick < first:
		return CANCEL_WINDUP
	if attack_tick >= after:
		return CANCEL_RECOVERY
	return CANCEL_NONE


## Ends the current attack for a dodge or ability that cuts it short. A
## light/heavy canceled in its windup threw nothing, so its ammo_cost goes back
## in the magazine.
func _cancel_attack(params: PlayerParams) -> void:
	if attack_cancel_phase(params) == CANCEL_WINDUP:
		var cost := attack_ammo if attack_ammo > 0 else attack_params(params).ammo_cost
		if cost > 0 and weapon(params).ammo > 0:
			ammo_spent[equipped] = maxi(0, ammo_spent[equipped] - cost)
			if ammo_spent[equipped] == 0:
				ammo_timer[equipped] = 0
	_end_attack()


## True if an ability press now may cut the current light/heavy attack short
## (its windup or recovery), the same conditions as can_attack() otherwise.
func _ability_can_cancel(params: PlayerParams) -> bool:
	return (can_act() and dodge_tick < 0 and swap_tick < 0 and equip_left == 0
			and attack_cancel_phase(params) != CANCEL_NONE)


## True during a parry ability's parry window.
func is_parrying(params: PlayerParams) -> bool:
	var a := current_ability(params)
	return a != null and a.is_parry() and a.window_at(attack_tick) >= 0


## True while the current ability moves the player (see AbilityParams.is_dashing).
func is_dashing(params: PlayerParams) -> bool:
	var a := current_ability(params)
	return a != null and a.is_dashing(attack_tick)


## The ability-pool index in ability slot `slot` of the equipped weapon, or -1.
func slot_ability(slot: int) -> int:
	return ability_slots[equipped * ABILITY_SLOTS + slot]


## Ticks left on the equipped weapon's ability `index`.
func cooldown_left(index: int) -> int:
	return cooldowns[equipped * WeaponParams.MAX_ABILITIES + index]


func _handle_attack_input(move: Vector2, buttons: int, aim_yaw: float, aim_pitch: float,
		grounded: bool, params: PlayerParams) -> void:
	var w := weapon(params)
	var requested := ATTACK_NONE
	if buttons & BUTTON_ATTACK:
		if attack_hold == HOLD_RELEASED:
			attack_hold = 0
		elif attack_hold >= 0:
			attack_hold += 1
		if attack_hold >= w.heavy_hold_ticks:
			requested = ATTACK_HEAVY
			attack_hold = HOLD_SPENT
	else:
		if attack_hold >= 0:
			requested = ATTACK_LIGHT  # released before it became a heavy
		attack_hold = HOLD_RELEASED

	if requested != ATTACK_NONE:
		queued_attack = requested
		queued_attack_ticks = w.attack_buffer_ticks + 1
	for slot in ABILITY_SLOTS:
		if buttons & (BUTTON_ABILITY_1 << slot):
			queued_attack = ATTACK_ABILITY
			queued_ability_slot = slot
			queued_attack_ticks = params.ability_buffer_ticks + 1
	for slot in WING_SLOTS:
		if buttons & (BUTTON_WING_1 << slot):
			queued_attack = ATTACK_WING
			queued_ability_slot = slot
			queued_attack_ticks = params.ability_buffer_ticks + 1
	if queued_attack == ATTACK_NONE:
		return
	queued_attack_ticks -= 1
	# Animation canceling: an ability press in a light/heavy attack's windup or
	# recovery ends it and starts at once (attack_cancel_phase).
	var cancel := attack_tick >= 0 and _ability_can_cancel(params)
	if queued_attack == ATTACK_ABILITY:
		var index := slot_ability(queued_ability_slot)
		if w.ability(index) == null:
			queued_attack = ATTACK_NONE  # empty slot
			return
		if ((can_attack() or cancel) and cooldown_left(index) == 0 and can_afford(w.ability(index))
				and not statuses.silenced(params.statuses)
				and not _held_back(w.ability(index), grounded, params)):
			if cancel:
				_cancel_attack(params)
			if _pay_ammo(w.ability(index), params):
				_start_ability(index, aim_yaw, aim_pitch, params, move)
				queued_attack = ATTACK_NONE
				return
	elif queued_attack == ATTACK_WING:
		# Not enough Ember (or on cooldown): stays buffered, so Ember the server
		# grants within the buffer still lets it start.
		var wing_index := wing_slot_ability(queued_ability_slot)
		var wing := wings(params).ability(wing_index)
		if wing == null:
			queued_attack = ATTACK_NONE  # empty slot
			return
		if ((can_attack() or cancel)
				and (wing_cooldowns[wing_index] == 0 or has_spare_charge(1 + wing_index))
				and can_afford(wing) and not statuses.silenced(params.statuses)
				and not _held_back(wing, grounded, params)):
			if cancel:
				_cancel_attack(params)
			_start_ability(wing_index, aim_yaw, aim_pitch, params, move, true)
			queued_attack = ATTACK_NONE
			return
	elif can_attack() and _pay_ammo(w.attack(queued_attack, light_step), params):
		# Too few shots in the magazine: the press stays buffered.
		if queued_attack == ATTACK_LIGHT:
			combo_ticks = 0  # light_step is this light's step (0 unless the combo is open)
		else:
			_reset_combo()
		attack_type = queued_attack
		attack_tick = 0
		attack_serial += 1
		yaw = AimRay.attack_facing(aim_yaw, attack_params(params), params.aim)
		queued_attack = ATTACK_NONE
		_apply_self_status(attack_params(params), params)
		return
	if queued_attack_ticks <= 0:
		queued_attack = ATTACK_NONE


## True if ability `a` can't start now for a reason of its own, like an
## unaffordable one (the press stays buffered; no cooldown or Ember spent): a
## teleport while rooted (Blink, Ashstep), needs_decoy without the decoy out
## (Shadow Swap), or a launch_from_ground one (Vault) in the air or rooted, so
## a press in the air fires on landing within the buffer. `grounded`: on the
## floor as of the last step (step()'s on_floor).
func _held_back(a: AbilityParams, grounded: bool, params: PlayerParams) -> bool:
	return ((a.is_teleport() and not can_move(params)) or (a.needs_decoy and not decoy_active)
			or (a.launch_from_ground and not (grounded and can_move(params))))


## True if ability `a` could start now as far as _held_back goes (for the HUD
## and the bot).
func ability_ready_for(a: AbilityParams, params: PlayerParams) -> bool:
	return a != null and not _held_back(a, on_floor, params)


## move: this step's movement input (world XZ), for dashes that follow it.
## wing: index is into the Wing pool (a Wing ability) instead of the weapon's.
## Starts its cooldown and spends its Ember cost.
func _start_ability(index: int, aim_yaw: float, aim_pitch: float, params: PlayerParams,
		move := Vector2.ZERO, wing := false) -> void:
	_reset_combo()
	attack_type = ATTACK_WING if wing else ATTACK_ABILITY
	ability = index
	attack_tick = 0
	attack_serial += 1
	var started := attack_params(params) as AbilityParams
	# Toward the crosshair's line at its reach (the shoulder camera's offset).
	yaw = AimRay.attack_facing(aim_yaw, started, params.aim)
	# A backward dash moves away from where the ability faces; an input dash
	# (Vault) goes the way you're moving, or backward with no input (forward
	# with dash_input_forward: Blink, Ashstep).
	ability_dir = -forward(yaw) if started.dash_backward else forward(yaw)
	if started.dash_from_input:
		ability_dir = dash_input_direction(move, yaw, started.dash_input_forward)
		# Face the way it goes (its turn_speed 0 keeps it there for the vault).
		yaw = yaw_for_direction(ability_dir)
	# A pitch-aimed dash (Crashing Leap) keeps its fraction of the distance in
	# the length of ability_dir, which PlayerMovement doesn't normalize.
	ability_dir *= started.dash_fraction(aim_pitch)
	if wing:
		if wing_cooldowns[index] > 0:
			spare_charges &= ~(1 << (1 + index))  # a spare charge: the cooldown runs on
		else:
			wing_cooldowns[index] = started.cooldown_ticks
	else:
		cooldowns[equipped * WeaponParams.MAX_ABILITIES + index] = started.cooldown_ticks
	ember = maxf(0.0, ember - ember_cost_of(started))
	_apply_self_status(started, params)


## The weapon in weapon slot `slot` (the default weapon if none).
func weapon_in_slot(params: PlayerParams, slot: int) -> WeaponParams:
	return params.weapon(weapons[slot] if slot < weapons.size() else "")


## Shots left in the magazine of the weapon in `slot` (-1 = the one that's
## out). 0 for a weapon without one.
func ammo_left(params: PlayerParams, slot := -1) -> int:
	if slot < 0:
		slot = equipped
	return maxi(0, weapon_in_slot(params, slot).ammo - ammo_spent[slot])


## Inside step(): if `attack` can be paid for from the magazine of the weapon
## that's out, takes its ammo_cost and (re)starts the timer: the reload if it's
## now empty, else the refill. Returns false (nothing spent) if there aren't
## enough shots; then a refill still to come is shortened to the reload time.
## Always true for a weapon without a magazine or an attack that costs nothing.
## An ammo_partial attack with fewer shots left (at least one) takes them all
## (attack_ammo = how many) and starts the reload.
func _pay_ammo(attack: AttackParams, params: PlayerParams) -> bool:
	var w := weapon(params)
	if attack == null or w.ammo <= 0 or attack.ammo_cost <= 0:
		return true
	var left := ammo_left(params)
	if left < attack.ammo_cost and left > 0 and attack.ammo_partial:
		attack_ammo = left
		ammo_spent[equipped] = w.ammo
		ammo_timer[equipped] = w.reload_ticks
		return true
	if left < attack.ammo_cost:
		if ammo_timer[equipped] == 0 or ammo_timer[equipped] > w.reload_ticks:
			ammo_timer[equipped] = w.reload_ticks
		return false
	ammo_spent[equipped] += attack.ammo_cost
	ammo_timer[equipped] = w.reload_ticks if ammo_left(params) <= 0 else w.refill_ticks
	return true


## Inside step(): magazine timers count down for both weapons; at 0 the
## magazine is full.
func _step_ammo() -> void:
	for slot in WEAPON_SLOTS:
		if ammo_timer[slot] > 0:
			ammo_timer[slot] -= 1
			if ammo_timer[slot] == 0:
				ammo_spent[slot] = 0


func _fill_ammo() -> void:
	ammo_spent.fill(0)
	ammo_timer.fill(0)


func _attack_turn_speed(params: PlayerParams) -> float:
	var a := current_ability(params)
	return a.turn_speed if a else weapon(params).attack_turn_speed


## A light combo step (0-based) ended at its own end: the next light within
## the window is the next step; after the last, the combo starts over.
func _open_combo(finished_step: int, params: PlayerParams) -> void:
	var w := weapon(params)
	if finished_step + 1 < w.light_steps():
		light_step = finished_step + 1
		combo_ticks = w.combo_window_ticks + 1
	else:
		_reset_combo()


## The next light is the combo's first step.
func _reset_combo() -> void:
	light_step = 0
	combo_ticks = 0


## Ends the current attack (any way). A light combo goes back to its first
## step unless _open_combo opens the next.
func _end_attack() -> void:
	attack_tick = -1
	attack_type = ATTACK_NONE
	ability = -1
	attack_speed_carry = 0.0
	attack_ammo = 0
	_reset_combo()


## How many projectiles the current attack releases: its projectile_count, or
## one per shot it took when the magazine ran short (attack_ammo). The server's
## throw and the local cosmetic copy both use it, so they match.
func release_count(params: PlayerParams) -> int:
	var attack := current_attack(params)
	if attack == null:
		return 0
	return mini(attack.projectile_count, attack_ammo) if attack_ammo > 0 else attack.projectile_count


## Attack speed buffs (Rampage): a light or heavy attack (not abilities) gains
## (speed - 1) of a tick per tick while the buff's stamina condition holds; a
## whole tick gained skips the tick just reached, but only if it's a windup or
## recovery tick (not from the first hit window to the last, not a projectile
## release), so every hit window tick still happens and only the phases around
## them get shorter. Otherwise
## the gain waits for the next such tick.
func _step_attack_speed(params: PlayerParams) -> void:
	if attack_type != ATTACK_LIGHT and attack_type != ATTACK_HEAVY:
		return
	var speed := statuses.attack_speed(params.statuses, stamina_fraction(params))
	if speed <= 1.0:
		return
	attack_speed_carry += speed - 1.0
	if attack_speed_carry < 1.0:
		return
	var attack := attack_params(params)
	var windup_or_recovery := (attack_tick < attack.windup_ticks
			or attack_tick >= attack.recovery_start_tick())
	if not windup_or_recovery or attack.releases_projectile_at(attack_tick):
		return
	attack_speed_carry -= 1.0
	attack_tick += 1


## An input dash's direction: the way the movement input points, or with no
## input backward from the facing (Vault), or forward with no_input_forward.
static func dash_input_direction(move: Vector2, facing: float, no_input_forward: bool) -> Vector2:
	if move.length() > 0.1:
		return move.normalized()
	return forward(facing) if no_input_forward else -forward(facing)


## If this (later) view of a player shows its current ability's teleport
## happened since `before` (an earlier view of it), how many ticks ago;
## else -1. Clients use it to snap remote players across the gap.
func ticks_since_teleport(before: PlayerState, params: PlayerParams) -> int:
	var a := current_ability(params)
	if a == null or not a.is_teleport() or attack_tick < a.teleport_tick:
		return -1
	if (before != null and before.attack_serial == attack_serial
			and before.attack_tick >= a.teleport_tick):
		return -1  # it had already happened
	return attack_tick - a.teleport_tick


## The yaw that faces a world-space XZ direction.
static func yaw_for_direction(direction: Vector2) -> float:
	# Godot models face -Z, so forward is (-sin(yaw), -cos(yaw)).
	return atan2(-direction.x, -direction.y)


## The world-space XZ direction a yaw faces.
static func forward(facing: float) -> Vector2:
	return Vector2(-sin(facing), -cos(facing))


# --- Network / reconciliation ---

func to_array() -> Array:
	return [stamina, stamina_regen_wait, dodge_tick, dodge_dir, dodge_buffer, yaw,
			air_dodges_used, attack_type, attack_tick, queued_attack, queued_attack_ticks,
			stagger_ticks, dead, server_events, attack_hold, blocking, on_floor,
			weapons.duplicate(), equipped, ability_slots.duplicate(), cooldowns.duplicate(),
			swap_tick, swap_buffer, ability, ability_dir, queued_ability_slot, attack_serial,
			statuses.to_packed(), force.velocity, force.ticks, force.launch, dodge_cooldown,
			ember, wing_set, _pack_ember_wings(), attack_speed_carry,
			ammo_spent + ammo_timer + PackedInt32Array([attack_ammo])]


static func from_array(data: Array) -> PlayerState:
	var s := PlayerState.new()
	s.stamina = data[0]
	s.stamina_regen_wait = data[1]
	s.dodge_tick = data[2]
	s.dodge_dir = data[3]
	s.dodge_buffer = data[4]
	s.yaw = data[5]
	s.air_dodges_used = data[6]
	s.attack_type = data[7]
	s.attack_tick = data[8]
	s.queued_attack = data[9]
	s.queued_attack_ticks = data[10]
	s.stagger_ticks = data[11]
	s.dead = data[12]
	s.server_events = data[13]
	s.attack_hold = data[14]
	s.blocking = data[15]
	s.on_floor = data[16]
	s.weapons = (data[17] as PackedStringArray).duplicate()
	s.equipped = data[18]
	s.ability_slots = (data[19] as PackedInt32Array).duplicate()
	s.cooldowns = (data[20] as PackedInt32Array).duplicate()
	s.swap_tick = data[21]
	s.swap_buffer = data[22]
	s.ability = data[23]
	s.ability_dir = data[24]
	s.queued_ability_slot = data[25]
	s.attack_serial = data[26]
	s.statuses = StatusEffects.from_packed(data[27])
	s.force.velocity = data[28]
	s.force.ticks = data[29]
	s.force.launch = data[30]
	s.dodge_cooldown = data[31]
	s.ember = data[32]
	s.wing_set = data[33]
	s._unpack_ember_wings(data[34])
	s.attack_speed_carry = data[35]
	# 36: ammo, [spent per weapon slot..., timer per weapon slot..., attack_ammo].
	var ammo: PackedInt32Array = data[36]
	s.ammo_spent = ammo.slice(0, WEAPON_SLOTS)
	s.ammo_timer = ammo.slice(WEAPON_SLOTS, WEAPON_SLOTS * 2)
	s.attack_ammo = ammo[WEAPON_SLOTS * 2]
	return s


## to_array() index 34, one PackedInt32Array to keep snapshots small:
## [combat_ticks, rebirth_left, rebirth_cooldown, rebirth_charges, Z slot,
## C slot, equip_left, free_move_mask, charge_mask, spare_charges,
## decoy_active (0/1), beam_pitch, bonus_move_pm, bonus_dodge_cut_pm,
## bonus_ember_cut_pm, air_jumps, air_jumps_used, jump_held (0/1),
## gear_stamina_milli, gear_regen_pm, gather_anim, gather_ticks, light_step,
## combo_ticks (owner-only), wing_level, gliding (0/1), glide_spent and
## glide_cooldown (both owner-only), guard_regen_pm (owner-only), then Wing cooldowns by pool index, without
## trailing zeros].
const PACKED_WING_HEADER := 29


func _pack_ember_wings() -> PackedInt32Array:
	var packed := PackedInt32Array([combat_ticks, rebirth_left, rebirth_cooldown, rebirth_charges,
			wing_slots[0], wing_slots[1], equip_left, free_move_mask, charge_mask, spare_charges,
			1 if decoy_active else 0, beam_pitch, bonus_move_pm, bonus_dodge_cut_pm, bonus_ember_cut_pm,
			air_jumps, air_jumps_used, 1 if jump_held else 0, gear_stamina_milli, gear_regen_pm,
			gather_anim, gather_ticks, light_step, combo_ticks,
			wing_level, 1 if gliding else 0, glide_spent, glide_cooldown, guard_regen_pm])
	var last := wing_cooldowns.size() - 1
	while last >= 0 and wing_cooldowns[last] == 0:
		last -= 1
	packed.append_array(wing_cooldowns.slice(0, last + 1))
	return packed


func _unpack_ember_wings(packed: PackedInt32Array) -> void:
	combat_ticks = packed[0]
	rebirth_left = packed[1]
	rebirth_cooldown = packed[2]
	rebirth_charges = packed[3]
	wing_slots[0] = packed[4]
	wing_slots[1] = packed[5]
	equip_left = packed[6]
	free_move_mask = packed[7]
	charge_mask = packed[8]
	spare_charges = packed[9]
	decoy_active = packed[10] != 0
	beam_pitch = packed[11]
	bonus_move_pm = packed[12]
	bonus_dodge_cut_pm = packed[13]
	bonus_ember_cut_pm = packed[14]
	air_jumps = packed[15]
	air_jumps_used = packed[16]
	jump_held = packed[17] != 0
	gear_stamina_milli = packed[18]
	gear_regen_pm = packed[19]
	gather_anim = packed[20]
	gather_ticks = packed[21]
	light_step = packed[22]
	combo_ticks = packed[23]
	wing_level = packed[24]
	gliding = packed[25] != 0
	glide_spent = packed[26]
	glide_cooldown = packed[27]
	guard_regen_pm = packed[28]
	wing_cooldowns.fill(0)
	for i in mini(packed.size() - PACKED_WING_HEADER, wing_cooldowns.size()):
		wing_cooldowns[i] = packed[PACKED_WING_HEADER + i]


## What other players get in snapshots instead of to_array(): the same layout,
## but what only the owner needs (to predict and for its HUD: stamina, buffers,
## held presses, ability slots and cooldowns, Ember, Rebirth cooldown and
## charges, attack speed carry, the push's velocity, gear equip time, build
## flags (free movement, Wing charges, air jumps), glide time and cooldown, gear stamina stats, the held jump button, the decoy flag, the magazine and a
## short throw's count) is left at its default,
## which costs a byte or two in NetCodec, and keeps them private. Everything
## drawing reads stays: attack and ability timeline, dodge, block, swap,
## stagger, death and Rebirth progress, forced-movement ticks, statuses, weapons
## and Wing set, facing, the gathering clip (gather_anim, gather_ticks),
## the wing level and the glide. A new field is sent unless it's added here.
func view_array() -> Array:
	var view := copy()
	view.stamina = 0.0
	view.stamina_regen_wait = 0
	view.dodge_buffer = 0
	view.dodge_cooldown = 0
	view.air_dodges_used = 0
	view.queued_attack = ATTACK_NONE
	view.queued_attack_ticks = 0
	view.queued_ability_slot = -1
	view.attack_hold = HOLD_RELEASED
	view.combo_ticks = 0
	view.attack_speed_carry = 0.0
	view.server_events = 0
	view.ability_slots.fill(-1)
	view.cooldowns.fill(0)
	view.swap_buffer = 0
	view.force.velocity = Vector2.ZERO
	view.force.launch = 0.0
	view.ember = 0.0
	view.combat_ticks = 0
	view.rebirth_cooldown = 0
	view.rebirth_charges = 0
	view.wing_slots.fill(-1)
	view.wing_cooldowns.fill(0)
	view.equip_left = 0
	view.free_move_mask = 0
	view.charge_mask = 0
	view.spare_charges = 0
	view.decoy_active = false
	view.bonus_move_pm = 0
	view.bonus_dodge_cut_pm = 0
	view.bonus_ember_cut_pm = 0
	view.gear_stamina_milli = 0
	view.gear_regen_pm = 0
	view.guard_regen_pm = 0
	view.air_jumps = 0
	view.glide_spent = 0
	view.glide_cooldown = 0
	view.jump_held = false
	view._fill_ammo()
	view.attack_ammo = 0
	return view.to_array()


func copy() -> PlayerState:
	return from_array(to_array())


## True if other is the same state, allowing for float rounding.
func matches(other: PlayerState) -> bool:
	return (absf(stamina - other.stamina) < 0.001
			and stamina_regen_wait == other.stamina_regen_wait
			and dodge_tick == other.dodge_tick
			and dodge_cooldown == other.dodge_cooldown
			and dodge_buffer == other.dodge_buffer
			and air_dodges_used == other.air_dodges_used
			and attack_type == other.attack_type
			and attack_tick == other.attack_tick
			and absf(attack_speed_carry - other.attack_speed_carry) < 0.001
			and queued_attack == other.queued_attack
			and queued_attack_ticks == other.queued_attack_ticks
			and stagger_ticks == other.stagger_ticks
			and dead == other.dead
			and server_events == other.server_events
			and attack_hold == other.attack_hold
			and light_step == other.light_step and combo_ticks == other.combo_ticks
			and blocking == other.blocking
			and on_floor == other.on_floor
			and weapons == other.weapons
			and equipped == other.equipped
			and ability_slots == other.ability_slots
			and cooldowns == other.cooldowns
			and ammo_spent == other.ammo_spent and ammo_timer == other.ammo_timer
			and attack_ammo == other.attack_ammo and decoy_active == other.decoy_active
			and swap_tick == other.swap_tick
			and equip_left == other.equip_left and gather_anim == other.gather_anim
			and gather_ticks == other.gather_ticks
			and free_move_mask == other.free_move_mask
			and charge_mask == other.charge_mask and spare_charges == other.spare_charges
			and bonus_move_pm == other.bonus_move_pm and bonus_dodge_cut_pm == other.bonus_dodge_cut_pm
			and bonus_ember_cut_pm == other.bonus_ember_cut_pm
			and gear_stamina_milli == other.gear_stamina_milli and gear_regen_pm == other.gear_regen_pm
			and guard_regen_pm == other.guard_regen_pm
			and air_jumps == other.air_jumps and air_jumps_used == other.air_jumps_used
			and jump_held == other.jump_held
			and wing_level == other.wing_level and gliding == other.gliding
			and glide_spent == other.glide_spent and glide_cooldown == other.glide_cooldown
			and swap_buffer == other.swap_buffer
			and ability == other.ability
			and queued_ability_slot == other.queued_ability_slot
			and attack_serial == other.attack_serial
			and statuses.to_packed() == other.statuses.to_packed()
			and force.matches(other.force)
			and absf(ember - other.ember) < 0.001
			and combat_ticks == other.combat_ticks
			and wing_set == other.wing_set
			and wing_slots == other.wing_slots
			and wing_cooldowns == other.wing_cooldowns
			and rebirth_left == other.rebirth_left
			and rebirth_cooldown == other.rebirth_cooldown
			and rebirth_charges == other.rebirth_charges)
