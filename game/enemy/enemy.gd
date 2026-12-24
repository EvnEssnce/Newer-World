class_name Enemy
extends CharacterBody3D
## An enemy. Server: runs its EnemyBrain every tick, moves, owns health and
## death, and emits attack_stepped while its swing is live (World resolves the
## hits). Clients: draw it interpolated between snapshots, like other players.
## Not predicted, so its state doesn't need to live in PlayerState-style arrays.

## Server only: emitted after each tick in which its swing's hitbox is live.
signal attack_stepped(enemy: Enemy)
## Server only: its swing reached its projectile release tick (an [attack]
## with `projectile`): World throws it at the target.
signal projectile_released(enemy: Enemy)
## Server only: one of its [cast_<id>] zones is due (EnemyCasts): World puts
## the zone kind down at its feet.
signal zone_cast(enemy: Enemy, zone_kind: String)

## Must match the capsule in enemy.tscn. Used by player hit detection.
const BODY_RADIUS := 0.5
const BODY_HEIGHT := 2.2
const MAX_SNAPSHOTS := 30

# Placeholder visuals (cosmetic only; replaced by real models later). The
# kind's parts and colors are its EnemyLook (game/enemy/looks/<kind>_look.gd),
# which also holds the telegraph, hit flash and dead colours (EnemyLook.apply_tint).
const HIT_FLASH_MS := 150
const STAGGER_TILT := 0.4

## Negative, so it never collides with a peer id. Also its node name.
var enemy_id := 0
## Which data/enemy_<kind>.cfg it uses.
var kind := "husk"
## Its placement's gear score (World, from its marker's metadata/gear_score on
## both sides); -1 = its kind's own. params are scaled to it (EnemyParams.scaled_to).
var placed_gear_score := -1
## Its own name (a named enemy: World.placed_name, the marker's metadata/name,
## on both sides); "" = its kind's name. Only the label shows it.
var title := ""
## Server: the node name of the EnemySpawns marker that placed it (quest
## kill/quest_drop objectives' `marker` filter).
var marker_name := ""
var params: EnemyParams
## Its max health now: params.max_health, or more for a boss whose [group]
## health grew with the players fighting it. Clients copy it from snapshots.
var max_health := 0.0
## Its camp: where it wanders, returns to and respawns.
var home := Vector3.ZERO
## Server: the camp it fights with (its marker's metadata/camp; "" = alone).
## When one member starts fighting, World alerts the rest.
var camp := ""
## Server-authoritative; clients copy it from snapshots.
var health := 0.0
var dead := false

# Server
var brain := EnemyBrain.new()
## The walkable area its brain paths on (World/EnemyNav); set by World before
## it's added. null = walks straight (and kinds without [navigation]).
var navigation: EnemyNavigation = null
var respawn_at_tick := -1
## Players the current swing has already been resolved against (see Player).
var attack_results: Dictionary[int, bool] = {}
## Server: the current swing misses (decided as it starts, from blind statuses).
var swing_misses := false
## Peer ids of the players who damaged it since it (re)spawned or healed at
## home: they each get a loot roll and XP when it dies. Each maps weapon id
## (the weapon out when the damage landed, "" for a Wing ability) -> damage
## dealt with it (the mastery XP split).
var damaged_by: Dictionary[int, Dictionary] = {}
## A knockback, pull or launch in progress (start_force).
var force := ForcedMotion.new()
## Server: its zone casts' timers (params.casts).
var casts := EnemyCasts.new()
## Server: which of its boss phases (params.phases) have fired; re-armed on a
## reset, when it walks home healed and on respawn.
var phases := BossPhases.new()
## Server: for an add (called by a boss phase; BossPhases.add_id), the boss's
## enemy id; 0 = an ordinary enemy. Adds never respawn: World removes them.
var boss_id := 0
## Server: for an add, the tick it leaves on its own (-1 = never), and once dead
## the tick its body is removed.
var despawn_at_tick := -1
## Server: a defend event's wave enemy (World.spawn_event_enemy): never
## respawns; its body is removed `corpse_ticks` after it falls (despawn_at_tick).
var temporary := false
var corpse_ticks := 180
## Server: for an add, whether it gives its kind's loot, XP and quest credit.
var gives_rewards := true
## Server: a boss's shield (params.shield, BossShield: broken this fight or
## not), and whether it is warded now (World._step_boss_shields): a warded
## enemy takes no damage (World._shielded_hit).
var shield := BossShield.new()
var warded := false
## Server: a boss's heat (params.heat, BossHeat): how long this fight has lasted.
var heat := BossHeat.new()
## Server: a boss's progress through its wing gates (params.wing_gates,
## BossWingGates), or null; World._step_wing_gates runs it.
var gates: BossWingGates = null
## Server: where it was placed (home moves with it to a perch).
var _placed_home := Vector3.ZERO
## Server: a flight under way (fly_to): ticks since it left, -1 = none.
var _flight_tick := -1
var _flight_from := Vector3.ZERO
var _flight_to := Vector3.ZERO
var _aloft_ticks := 0
## Server: the player whose knockback is moving it and who has the Tempest
## Wings capstone (a wall hit stuns), or 0.
var wall_stun_source := 0
## Ticks since it last took damage, up to params.reset_ticks (see _reset).
var _ticks_since_damage := 0
var _rng := RandomNumberGenerator.new()
var _gravity := 0.0
## Server: below this height it fell off the map (data/navigation.cfg [enemies]).
var _fall_reset_height := -20.0
## Server: times it fell off the map and was put back at its camp.
var fall_resets := 0

# Statuses (server; clients get a copy in snapshots for the label)
## Buffs and debuffs, indices into status_defs. Slow and root change its
## steering, stun staggers its brain, the rest change damage.
var statuses := StatusEffects.new()
## Client: the statuses from the latest snapshot (set_statuses), for its look.
var drawn_statuses := StatusEffects.new()
var status_defs := StatusDefs.current()
## Damage over time (bleed) due from this tick's server_step, before its
## damage_taken multiplier. World applies it.
var status_damage := 0.0

# Client
var _snapshots: Array[Array] = []  # [server_time, pos, yaw, mode, attack_tick, dead]
## Client: its brain mode (EnemyBrain.Mode) as drawn, from the interpolated
## snapshot (the maps draw a fighting enemy apart: MapIcons.enemy_fighting).
var drawn_mode: int = EnemyBrain.Mode.IDLE
## The last sample interpolate() dropped (before _snapshots[0]): with it, a
## body past its newest sample carries on (SnapshotGap).
var _dropped: Array = []
## Client: eases it to where it really is after a gap in its snapshots (set by World).
var glide: RemoteGlide = null
var _status_text := ""
## Client: seconds (Time) it was first drawn dead (-1 = alive): its name label
## goes out a while after (defeated_label_alpha()).
var _dead_since := -1.0
## Client: it has been drawn alive (a body already lying there when it came
## into view shows no label).
var _seen_alive := false
## Client: how far the local player is from it (m), set by World every frame:
## its label only shows close by (near_label_alpha()).
var viewer_distance := 0.0
var _material: StandardMaterial3D
var _look: EnemyLook
var _hitbox_material: StandardMaterial3D
var _hit_flash_until := 0
## The local player's damage on it (the dummy's readout; params.reset_ticks > 0).
var _meter: DamageMeter
var _meter_text := ""
## A mark's ring around the body (StatusMarker; Sapped), from the snapshot statuses.
var _marker: StatusMarker
## The ring's height and radius as fractions of the look's label height (m).
const MARKER_HEIGHT_FRACTION := 0.5
const MARKER_RADIUS_FRACTION := 0.3
const MARKER_MIN_RADIUS := 0.65
## Tipped back while launched upward, eased back on landing (LaunchPose).
var _launch := LaunchPose.new()
var _launch_at_ms := -1
## How far down (m) the ground is looked for under a launched body.
const LAUNCH_GROUND_PROBE := 30.0

## Client: fading in as it came into view, or out as a ghost after it left
## (World, ViewFade); null = fully shown. Drawing only.
var view_fade: ViewFade = null

@onready var _model: Node3D = $Model
@onready var _body_pivot: Node3D = $Model/BodyPivot
@onready var _club_pivot: Node3D = $Model/BodyPivot/ClubPivot
@onready var _hitbox_debug: MeshInstance3D = $Model/HitboxDebug
@onready var _name_label: Label3D = $NameLabel


func _ready() -> void:
	params = EnemyParams.for_kind(kind)
	if placed_gear_score >= 0:
		params = params.scaled_to(placed_gear_score)
	_gravity = PlayerParams.current().gravity
	max_health = params.max_health
	if multiplayer.is_server():
		health = max_health
		brain.wander_point = home
		_placed_home = home
		if params.wing_gates != null:
			gates = BossWingGates.new()
			gates.reset(params.wing_gates)
		_fall_reset_height = Tuning.get_value("navigation", "enemies", "fall_reset_height")
		_give_path()
		_rng.randomize()
		_name_label.visible = false
		return
	_material = StandardMaterial3D.new()
	var body := $Model/BodyPivot/Body as MeshInstance3D
	body.material_override = _material
	_look = EnemyLook.for_kind(kind)
	_look.model = _model
	_look.body_pivot = _body_pivot
	_look.body = body
	_look.club_pivot = _club_pivot
	_look.eyes = $Model/BodyPivot/Eyes
	_look.params = params
	_club_pivot.visible = false
	_material.albedo_color = _look.base_color()
	_look.tint_material(_material)
	# The eyes' and club's materials are shared by every enemy (enemy.tscn): each
	# gets its own copy so its tint is its own.
	for part: MeshInstance3D in [_look.eyes, $Model/BodyPivot/ClubPivot/Club]:
		var own := (part.mesh.surface_get_material(0) as StandardMaterial3D).duplicate()
		part.material_override = own
		_look.tint_material(own)
	_look.build()
	# A view fade turns these to alpha and back: their shaders in both modes
	# are kept for the run (once per kind), or each fade rebuilt them (a hitch).
	FadePrewarm.keep("enemy:" + kind, _look.tinted_materials())
	_name_label.position.y = _look.label_height()
	# A mark's ring (Sapped) around the body's middle, sized to the look.
	_marker = StatusMarker.new()
	add_child(_marker)
	_marker.setup(_look.label_height() * MARKER_HEIGHT_FRACTION,
			maxf(MARKER_MIN_RADIUS, _look.label_height() * MARKER_RADIUS_FRACTION))
	_hitbox_material = StandardMaterial3D.new()
	_hitbox_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_hitbox_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_hitbox_debug.material_override = _hitbox_material
	if params.reset_ticks > 0:
		_meter = DamageMeter.new(params.reset_ticks / float(Engine.physics_ticks_per_second))
	_update_label()


# --- Server ---

## targets maps the peer id of every living player to their position.
func server_step(targets: Dictionary, delta: float) -> void:
	if dead:
		return
	status_damage = statuses.tick(status_defs)
	if is_flying():
		_step_flight()
		return
	brain.forced_target = statuses.forced_target(status_defs)
	if brain.path != null:
		brain.path.version = navigation.version
	var desired := brain.step(global_position, home, targets, params, delta, _rng)
	if brain.attack_tick == 0:
		attack_results.clear()
		# Blinded (Dazzled, Flare): this swing may miss everyone.
		swing_misses = randf() < statuses.blind_amount(status_defs)
	if params.attack.releases_projectile_at(brain.attack_tick):
		projectile_released.emit(self)
	if not params.casts.is_empty():
		_step_casts(targets)
	desired = _stay_on_perch(_apply_status_movement(desired), targets.get(brain.target_id, home))
	velocity.x = desired.x
	velocity.z = desired.y
	velocity.y = 0.0 if is_on_floor() else velocity.y - _gravity * delta
	_apply_force_step()
	move_and_slide()
	if global_position.y < _fall_reset_height:
		fall_resets += 1
		respawn()  # fell off the map: back at its camp, full health
		return
	if brain.arrived_home:
		damaged_by.clear()
		heal_full()
		phases.reset()
	if params.reset_ticks > 0 and _ticks_since_damage < params.reset_ticks:
		_ticks_since_damage += 1
		if _ticks_since_damage == params.reset_ticks:
			_reset()
	if brain.is_attack_active(params):
		attack_stepped.emit(self)


## Applies a player's hit (or damage over time): damage, threat for the
## attacker (a peer id; others are ignored) and stagger unless it's immune
## (a stagger_immune status). weapon_id: the attacker's weapon to credit with
## the damage (damaged_by). Returns true if it killed the enemy.
func take_hit(damage: float, stagger_ticks: int, attacker_id: int, weapon_id := "") -> bool:
	if damage > 0.0 and attacker_id > 0:
		if not damaged_by.has(attacker_id):
			join_group(damaged_by.size() + 1)
		var by_weapon: Dictionary = damaged_by.get_or_add(attacker_id, {})
		by_weapon[weapon_id] = by_weapon.get(weapon_id, 0.0) + minf(damage, health)
	health = maxf(0.0, health - damage)
	_ticks_since_damage = 0
	if health <= 0.0:
		dead = true
		velocity = Vector3.ZERO
		statuses.clear()
		force.stop()
		return true
	brain.add_threat(attacker_id, damage * params.threat_per_damage, params)
	if not statuses.stagger_immune(status_defs):
		stagger(roundi(stagger_ticks * params.stagger_multiplier))
	return false


## Server: a boss's swing under way (windup to the end of its recovery) that
## nothing may cut short (params.uninterruptible).
func is_swing_protected() -> bool:
	return params.uninterruptible and brain.is_attacking()


## Server: a player's stagger, stun or push stops it acting for `ticks`.
## Refused (false) in a protected swing.
func stagger(ticks: int) -> bool:
	if is_swing_protected():
		return false
	brain.stagger(ticks)
	return true


## Server: `fighters` players are in this fight now: its health and max health
## grow together (EnemyParams.max_health_for), so the fraction left stays the same.
func join_group(fighters: int) -> void:
	var grown := params.max_health_for(fighters)
	if grown == max_health:
		return
	health *= grown / max_health
	max_health = grown


## Server: full health for a fresh fight (its kind's own max again).
func heal_full() -> void:
	max_health = params.max_health
	health = max_health


## Server: healer_id healed target_id by `amount`: if it has threat on the
## healed player, the healer gains threat (per point healed).
func on_heal(target_id: int, healer_id: int, amount: float) -> void:
	if not dead and brain.threat.has(target_id):
		brain.add_threat(healer_id, amount * params.threat_per_heal, params)


## Server: applies a status (index into status_defs) from source. A stun
## staggers the brain for its duration (the same STAGGERED state as a hit
## stagger); a taunt (forces_target) puts the source at the top of its threat
## (the target itself is forced in server_step while it lasts). Refused
## (false) while dead or immune (StatusEffects.refuses), and a stun in a
## protected swing.
func apply_status(index: int, stacks: int, duration_ticks: int, source: int,
		max_stacks: int = 0) -> bool:
	var def := status_defs.get_def(index)
	if def != null and def.stuns and is_swing_protected():
		return false
	if dead or not statuses.apply(status_defs, index, stacks, duration_ticks, source, max_stacks):
		return false
	if def.stuns:
		brain.stagger(statuses.ticks_left(index))
	if def.forces_target:
		brain.taunt(source, params)
	return true


## Its zone casts (EnemyCasts): only while it fights (chasing, swinging or
## staggered with a target), and not while staggered or stunned.
func _step_casts(targets: Dictionary) -> void:
	var mode := brain.mode
	var in_combat := (mode == EnemyBrain.Mode.CHASE or mode == EnemyBrain.Mode.ATTACK
			or mode == EnemyBrain.Mode.STAGGERED) and brain.target_id != 0
	var distance := INF
	if targets.has(brain.target_id):
		var to: Vector3 = targets[brain.target_id] - global_position
		distance = Vector2(to.x, to.z).length()
	for zone_kind in casts.step(params.casts, in_combat, mode != EnemyBrain.Mode.STAGGERED, distance):
		zone_cast.emit(self, zone_kind)


## Slows scale its steering; a root stops it (it can still turn and swing).
func _apply_status_movement(desired: Vector2) -> Vector2:
	if not statuses.can_move(status_defs):
		return Vector2.ZERO
	return desired * statuses.move_multiplier(status_defs)


# --- Wing gates (server) ---

## In the air, out of reach: circling until its lights burn, or on its way
## down, up or across to a perch.
func is_flying() -> bool:
	return gates != null and (_flight_tick >= 0 or gates.stage == BossWingGates.Stage.ALOFT)


## On its way somewhere (fly_to), not circling.
func in_flight() -> bool:
	return _flight_tick >= 0


## Flies to `spot`, dropping whatever it was doing.
func fly_to(spot: Vector3) -> void:
	_flight_from = global_position
	_flight_to = spot
	_flight_tick = 0
	velocity = Vector3.ZERO
	force.stop()
	if brain.mode != EnemyBrain.Mode.IDLE:
		brain.stagger(1)  # ends a swing


## Its fight is over with nobody left in it: healed, back where it was
## placed (up in the air again if it starts there), every gate shut.
func end_fight() -> void:
	damaged_by.clear()
	heal_full()
	phases.reset()
	statuses.clear()
	home = _placed_home
	casts = EnemyCasts.new()
	brain = EnemyBrain.new()
	brain.wander_point = home
	_give_path()
	gates.reset(params.wing_gates)
	_aloft_ticks = 0
	fly_to(_aloft_point() if gates.stage == BossWingGates.Stage.ALOFT else home)


func _aloft_point() -> Vector3:
	return BossWingGates.aloft_point(params.wing_gates, home, _aloft_ticks,
			Engine.physics_ticks_per_second)


func _step_flight() -> void:
	var before := global_position
	if _flight_tick >= 0:
		_flight_tick += 1
		global_position = BossWingGates.flight_point(_flight_from, _flight_to,
				_flight_tick / float(params.wing_gates.flight_ticks))
		if _flight_tick >= params.wing_gates.flight_ticks:
			_flight_tick = -1
	else:
		_aloft_ticks += 1
		global_position = _aloft_point()
	var moved := Vector2(global_position.x - before.x, global_position.z - before.z)
	if moved.length() > 0.01:
		brain.yaw = PlayerState.yaw_for_direction(moved)


## A boss with wing gates never walks off its perch: past roam_radius from
## home only the way back is open to it. While its target can't be reached from
## there (across the gap, down in it) it waits in the middle, so whoever glides
## over has room to land.
func _stay_on_perch(desired: Vector2, target: Vector3) -> Vector2:
	if gates == null:
		return desired
	if gates.stage != BossWingGates.Stage.ALOFT and not BossWingGates.reaches(
			params.wing_gates, home, target, params.attack_range):
		var back := Vector2(home.x - global_position.x, home.z - global_position.z)
		return back.normalized() * params.move_speed if back.length() > 0.5 else Vector2.ZERO
	var out := Vector2(global_position.x - home.x, global_position.z - home.z)
	if out.length() < params.wing_gates.roam_radius:
		return desired
	out = out.normalized()
	return desired - out * maxf(0.0, desired.dot(out))


func respawn() -> void:
	dead = false
	statuses.clear()
	home = _placed_home
	if gates != null:
		gates.reset(params.wing_gates)
		_flight_tick = -1
		_aloft_ticks = 0
	damaged_by.clear()
	heal_full()
	global_position = home
	velocity = Vector3.ZERO
	force.stop()
	var old := brain
	casts = EnemyCasts.new()
	phases.reset()
	brain = EnemyBrain.new()
	brain.target_switches = old.target_switches
	brain.flees = old.flees
	brain.corners = old.corners
	brain.wander_point = home
	_give_path()
	respawn_at_tick = -1
	_ticks_since_damage = 0


## Server: lets the brain walk around obstacles, if its kind paths.
func _give_path() -> void:
	if params.paths and navigation != null:
		brain.path = navigation.new_path(params)


## Server: params.reset_ticks without taking damage (the training dummy):
## back to full health and its spot, forgetting who hit it (like a Husk that
## walks home). Statuses run out on their own.
func _reset() -> void:
	damaged_by.clear()
	heal_full()
	global_position = home
	velocity = Vector3.ZERO
	force.stop()
	wall_stun_source = 0
	phases.reset()


# --- Forced movement (server) ---

## Can't be pushed, pulled or launched: a force_immune status (for heavy
## enemies and bosses later, like PlayerState.is_force_immune).
func is_force_immune() -> bool:
	return statuses.force_immune(status_defs)


## Moves this enemy `displacement` meters (world XZ) over `ticks` steps of
## `delta` seconds, launching it at launch_speed m/s (0 = none). Its brain is
## staggered for as long, so steering and swings pause (a swing is interrupted).
## Refused (false) while dead, immune or in a protected swing.
func start_force(displacement: Vector2, ticks: int, launch_speed: float, delta: float) -> bool:
	if dead or ticks <= 0 or is_force_immune() or is_swing_protected():
		return false
	force.start(displacement, ticks, launch_speed, delta)
	brain.stagger(ticks)
	return true


## Overrides this step's horizontal velocity (and the vertical one on a
## launch's first step) while being moved.
func _apply_force_step() -> void:
	if not force.is_active():
		return
	var push := force.step_velocity()
	velocity.x = push.x
	velocity.z = push.y
	var launch := force.take_launch()
	if launch > 0.0:
		velocity.y = launch


## Yaw as a 32-bit float and health rounded up to whole points (clients only
## draw them: ~10 bytes less per enemy in every snapshot). A boss grown by its
## group (join_group) adds its max health at the end.
func get_snapshot() -> Array:
	var entry := [enemy_id, kind, global_position, PackedFloat32Array([brain.yaw])[0], brain.mode,
			brain.attack_tick, ceilf(health), dead, statuses.to_packed()]
	if max_health != params.max_health:
		entry.append(ceilf(max_health))
	return entry


# --- Client ---

func push_snapshot(server_time: float, pos: Vector3, yaw: float, mode: int, attack_tick: int,
		is_dead: bool) -> void:
	if _snapshots.is_empty():
		global_position = pos
	_snapshots.append([server_time, pos, yaw, mode, attack_tick, is_dead])
	if _snapshots.size() > MAX_SNAPSHOTS:
		_snapshots.pop_front()


## The server time of its newest snapshot sample.
func newest_sample() -> float:
	return _snapshots[-1][0] if not _snapshots.is_empty() else INF


## `max_ahead`: seconds it may be drawn past its newest sample, carrying on at
## its last velocity if under `max_speed` m/s (a skipped or lost snapshot:
## SnapshotGap).
func interpolate(render_time: float, max_ahead := 0.0, max_speed := 0.0) -> void:
	if _snapshots.is_empty():
		return
	while _snapshots.size() >= 2 and _snapshots[1][0] <= render_time:
		_dropped = _snapshots.pop_front()
	var from: Array = _snapshots[0]
	var pos: Vector3 = from[1]
	var yaw: float = from[2]
	var attack_tick := float(from[4])
	if _snapshots.size() >= 2 and render_time > from[0]:
		var to: Array = _snapshots[1]
		var weight: float = (render_time - from[0]) / (to[0] - from[0])
		pos = from[1].lerp(to[1], weight)
		yaw = lerp_angle(from[2], to[2], weight)
		if from[4] >= 0 and to[4] > from[4]:
			attack_tick = lerpf(from[4], to[4], weight)
	elif render_time > from[0] and not from[5]:
		attack_tick = SnapshotGap.attack_tick(from[0], attack_tick, render_time, max_ahead,
				params.attack.total_ticks(), Engine.physics_ticks_per_second)
		if not _dropped.is_empty():
			pos = SnapshotGap.position(from[0], from[1],
					SnapshotGap.velocity(_dropped[0], _dropped[1], from[0], from[1]), render_time, max_ahead, max_speed)
	if glide:
		pos = glide.step(pos, render_time, newest_sample())
	global_position = pos
	dead = from[5]
	drawn_mode = from[3]
	_show(yaw, from[3] == EnemyBrain.Mode.STAGGERED, attack_tick)
	_update_meter()


## Client: the DPS line, refreshed every frame while a fight runs (its length
## grows), only rebuilding the label when the text changes.
func _update_meter() -> void:
	if _meter == null or not _meter.has_fight():
		return
	var now := Time.get_ticks_msec() / 1000.0
	var text: String = "You: %d dmg  %d DPS  %.1f s%s" % [roundi(_meter.total), roundi(_meter.dps(now)),
			_meter.duration(now), "" if _meter.is_active(now) else "  (done)"]
	if text != _meter_text:
		_meter_text = text
		_update_label()


## Client: the name label's share of its alpha now: 1 alive, going out
## data/hud.cfg [enemy_label] defeated_seconds after it died.
func _label_alpha(now: float) -> float:
	if not dead:
		_dead_since = -1.0
		_seen_alive = true
		return 1.0
	if not _seen_alive:
		return 0.0
	if _dead_since < 0.0:
		_dead_since = now
	return defeated_label_alpha(now - _dead_since,
			float(Tuning.get_value("hud", "enemy_label", "defeated_seconds")),
			float(Tuning.get_value("hud", "enemy_label", "fade_seconds")))


## Client: the name label's share of its alpha for the local player's distance. A damage
## readout being filled (the training dummy's) shows from anywhere.
func _distance_alpha(now: float) -> float:
	if _meter and _meter.is_active(now):
		return 1.0
	return near_label_alpha(viewer_distance,
			float(Tuning.get_value("hud", "enemy_label", "show_distance")),
			float(Tuning.get_value("hud", "enemy_label", "distance_fade")))


## An enemy's label seen from `distance` m: nothing from `show_distance` on,
## fading in over the last `fade` m of it. Pure.
static func near_label_alpha(distance: float, show_distance: float, fade: float) -> float:
	if distance >= show_distance:
		return 0.0
	return clampf((show_distance - distance) / fade, 0.0, 1.0) if fade > 0.0 else 1.0


## A dead enemy's label `since` seconds after it died: shown, then fading over
## the last `fade` of its `shown_for` seconds, then gone. Pure.
static func defeated_label_alpha(since: float, shown_for: float, fade: float) -> float:
	if since >= shown_for:
		return 0.0
	return clampf((shown_for - since) / fade, 0.0, 1.0) if fade > 0.0 else 1.0


func set_health(value: float) -> void:
	if value == health:
		return
	health = value
	_update_label()


## Client: the local player dealt `damage` to it (result: World.HIT_*).
## Counted on the DPS readout, if it has one.
func record_my_damage(damage: float, result: int) -> void:
	if _meter and result in [World.HIT_DAMAGED, World.HIT_CRITICAL, World.HIT_DEFEATED,
			World.HIT_STATUS_DAMAGE]:
		_meter.add(damage, Time.get_ticks_msec() / 1000.0)


func show_hit(damage: float, result: int) -> void:
	HitFeedback.spawn_label(self, _look.label_height() + 0.1, damage, result)
	if HitFeedback.flashes(result):
		_hit_flash_until = Time.get_ticks_msec() + HIT_FLASH_MS


## Client: the statuses from the latest snapshot (StatusEffects.to_packed()),
## shown as a line under its health.
func set_statuses(data: PackedInt32Array) -> void:
	var drawn := StatusEffects.from_packed(data)
	drawn_statuses = drawn
	if _marker:
		_marker.show_for(drawn, status_defs)
	var text := drawn.summary(status_defs)
	if text == _status_text:
		return
	_status_text = text
	_update_label()


## Client: one of this enemy's zone casts (`zone_kind`) landed `age` seconds
## ago at `at`; its look may show it (the Gloamwarden's raised hand, the Rime
## Warden's falling shard).
func zone_cast_seen(zone_kind: String, age: float, at := Vector3.ZERO) -> void:
	if _look:
		_look.zone_cast_seen(zone_kind, age, at)


func _update_label() -> void:
	var status := "Defeated" if health <= 0.0 else str(ceili(health))
	var shown := title if not title.is_empty() else params.display_name
	if not params.stationary:
		shown += "  GS %d" % params.gear_score
	_name_label.text = "%s\n%s" % [shown, status]
	if not _status_text.is_empty():
		_name_label.text += "\n" + _status_text
	if not _meter_text.is_empty():
		_name_label.text += "\n" + _meter_text


## The body's lean back (radians): the stagger lean, or the launch pose
## while staggered high above the ground (a forced move with height: Rising
## Cut) and while easing back after it lands. Height from a ray down to the
## world under the drawn position, cast only while staggered or easing.
func _tilt(staggered: bool) -> float:
	var rest := STAGGER_TILT if staggered else 0.0
	var now := Time.get_ticks_msec()
	var delta := 0.0 if _launch_at_ms < 0 else (now - _launch_at_ms) / 1000.0
	_launch_at_ms = now
	if not staggered and not _launch.launched:
		return rest
	var height := 0.0
	if is_inside_tree():
		var from := global_position + Vector3.UP * 0.1
		var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * LAUNCH_GROUND_PROBE, 1)
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			height = global_position.y - (hit.position as Vector3).y
	return _launch.step(delta, staggered, height, rest, LaunchPose.tuned())


## Client: a body lying on the ground that is no enemy of the server's (a
## quest's fallen Husk, QuestMarks): call every frame.
func show_as_body() -> void:
	dead = true
	_show(rotation.y, false, -1.0)


## attack_tick is fractional for smooth swings; -1 when not swinging.
func _show(yaw: float, staggered: bool, attack_tick: float) -> void:
	_model.rotation.y = yaw
	if dead:
		_launch.reset()  # dying mid-air: the dead pose wins
		_look.dead_pose()
	else:
		_body_pivot.position.y = BODY_HEIGHT / 2.0
		_body_pivot.rotation = Vector3(_tilt(staggered), 0.0, 0.0)

	var attack := params.attack
	var windup := float(attack.windup_ticks)
	var strike_end := windup + attack.active_ticks
	var telegraph := 0.0
	if not dead:
		telegraph = _look.windup_fraction(attack_tick)
		_look.pose(attack_tick)

	_hitbox_debug.visible = Player.show_hitboxes and attack_tick >= 0.0 and not dead
	if _hitbox_debug.visible:
		if attack.shape == AttackParams.SHAPE_RADIAL:  # the square around its circle
			(_hitbox_debug.mesh as BoxMesh).size = Vector3(
					attack.hitbox_range * 2.0, attack.hitbox_height, attack.hitbox_range * 2.0)
			_hitbox_debug.position = Vector3(0.0, attack.hitbox_height / 2.0, 0.0)
		else:
			(_hitbox_debug.mesh as BoxMesh).size = Vector3(
					attack.hitbox_width, attack.hitbox_height, attack.hitbox_range)
			_hitbox_debug.position = Vector3(0.0, attack.hitbox_height / 2.0, -attack.hitbox_range / 2.0)
		_hitbox_debug.visible = attack.shape != AttackParams.SHAPE_NONE
		# Under the model, which a look may scale: draw it at the real size.
		_hitbox_debug.scale = Vector3.ONE / _model.scale
		_hitbox_debug.position /= _model.scale
		var active := attack_tick >= windup and attack_tick < strike_end
		_hitbox_material.albedo_color = Color(1.0, 0.2, 0.2, 0.45 if active else 0.1)

	var alpha := ViewFade.times(1.0, view_fade)
	var now := Time.get_ticks_msec() / 1000.0
	Player.fade_label(_name_label, alpha * _label_alpha(now) * _distance_alpha(now))
	_look.apply_tint(telegraph, Time.get_ticks_msec() < _hit_flash_until, dead, alpha)
