class_name ProjectileSystem
extends Node3D
## Projectiles over the network (the PROJ tag). World adds one at
## World/Projectiles on the server and on every client (RPCs are matched by node
## path). Projectiles are server state, never in snapshots (they'd blow the
## packet size): the server sends reliable events instead and clients fly a copy
## with the same math (Projectile).
##
## Server: Player.projectile_released (the firing attack reached its
## projectile_tick, in the predicted timeline) → server_fire throws them from
## the thrower's server position toward its aim point (World.aim_point: the
## crosshair, rebuilt from that tick's input aim; pitch included unless the kind
## has aim_pitch=false). server_step flies every one once
## per tick, after the players and enemies: walls by a ray against layer 1,
## targets by sweeping the step's segment against player and enemy capsules
## (Projectile.sweep_capsule), nearest first. Hits go through World's melee
## rules (World.resolve_strike / strike_enemy): allies are ignored and it flies
## on, i-frames evade (it flies on, and can still hit them later on that leg), a
## guard or a Riposte facing where it came from blocks or parries it (stopping
## it if stopped_by_guard), statuses and force on HIT_DAMAGED, Ember as usual.
## Each target is hit once per projectile (once per leg for a boomerang). A
## knife whose attack `embeds` stays in what it damaged (EmbeddedKnives, shown as
## a status) until Recall rips it out (server_recall); a miss just ends.
## Events go to the clients picked at the throw (_send_spawn: the thrower, whoever
## sees it or is near its flight), the same ones for all its events:
## _receive_spawn(id, kind, owner, origin, velocity, tick) and
## _receive_event(id, type, age, position): TURN (a returning one turned back,
## from its timer, a wall or its pierce) or END_* (where it stopped).
##
## Clients: one copy per projectile. Other players' (and unmatched) ones run on
## the render clock, like remote players: age = render tick - spawn tick, so
## they leave the thrower's drawn hand (drawn interpolation_delay in the past)
## and events are applied at the age they happened. The local player's own
## throws appear at once from its prediction (client_fire, a cosmetic copy on
## its own clock); the server's spawn then confirms the oldest unconfirmed copy
## of that kind, whose later events apply as soon as they arrive. A returning
## copy steers toward where this client draws the thrower: hits are server-only,
## so a small difference in the return path is harmless.

const EVENT_TURN := 0  # otherwise an event's type is a Projectile.END_* reason
## The server changed its course (Ricochet, Seeker Spark): position + velocity
## (+ whether it was a bounce). Clients draw a homing correction gliding onto
## the new path (smooth_redirect, network.cfg [client] redirect_*); bounces snap.
const EVENT_REDIRECT := 5
## Homing: a redirect is sent once it has turned this much (radians) since the
## last one, so clients' copies stay close.
const HOMING_SYNC_ANGLE := 0.07
## Ticks an unconfirmed cosmetic copy is drawn while it waits for the
## server's spawn (a throw the server never made: a misprediction).
const UNCONFIRMED_TICKS := 30
## Ticks a copy is kept (hidden) for the server: an unconfirmed one for its
## spawn (a late spawn, a ping spike, would otherwise find nothing to confirm
## and draw the throw a second time from the hand), one that ended on its own
## (its flight ran out first) for the server's end event (its impact).
const KEEP_TICKS := 120
## Meters back along a projectile's path that a guard, parry or knockback
## treats as where it came from.
const SOURCE_BACKOFF := 2.0

## World/Players and World/Enemies, and World itself. Set by World before
## adding this node.
var world: World
var players: Node3D
var enemies: Node3D

# Server
var _next_id := 1
var _active: Array[Projectile] = []
var _fired := 0
var _hits_players := 0
var _hits_enemies := 0
var _ally_hits := 0
var _ally_ignored := 0
var _ended := {}  # Projectile.END_* -> count
## Embedded projectiles (AttackParams.embeds: knives in targets, for Recall), one
## table per status index (StatusDefs) that shows them.
var _embedded: Dictionary[int, EmbeddedKnives] = {}
## Knives embedded, ripped out by Recall, and dropped (cleanse, death, cap,
## time) since the start. SUMMARY assassin.
var embedded_count := 0
var recalled_count := 0
var _bounces := 0
## Enemy throws (owner = an enemy id < 0) and their hits on players: counted
## apart from players' (SUMMARY enemy_kinds), so the players' checks stay theirs.
var _enemy_fired := 0
var _enemy_hits := 0
var _redirects := 0
# Client
var _flying: Array[Flying] = []
var _by_id: Dictionary[int, Flying] = {}
var _spawns_seen := 0
var _cosmetic_fired := 0
var _impacts := 0
# Client: invisible warm-up looks (ProjectileVisual.prewarm_looks) and frames
# left before they go (-1 = not placed yet, 0 = done).
var _prewarm_node: Node3D
var _prewarm_frames := -1
const PREWARM_FRAMES := 3


## A client's copy of one projectile.
class Flying:
	var flight: Projectile
	var visual: ProjectileVisual
	## Server tick it was thrown (render-clock copies).
	var spawn_tick := 0
	## The local player's own throw: one step per physics tick from its release.
	var local_clock := false
	## The server's spawn arrived (has an id).
	var confirmed := true
	## [age, type, position], applied once the copy has flown that far.
	var events: Array[Array] = []
	var end_age := -1
	var end_position := Vector3.ZERO
	## The server's END_* reason (ProjectileImpact.style_for).
	var end_type := 0
	## Physics ticks since this copy was made, and since its flight ended on
	## its own (-1 = flying).
	var life := 0
	var ended_at := -1
	## Bursts drawn so far (its bounces): seeds the next one.
	var bursts := 0
	## Drawn offset after a server course correction (a homing redirect): the
	## look glides onto the corrected path; the flight itself is exact.
	var smoothing: CorrectionSmoothing


func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		_client_step(delta)


# --- Server ---

## Server: `player`'s current attack just reached its release tick: throws its
## projectiles from its server position toward its aim point.
func server_fire(player: Player) -> void:
	server_fire_attack(player, player.state.current_attack(player.params),
			player.state.release_count(player.params))


## Server: throws `attack`'s projectiles from `player`'s server position toward
## its aim point (server_fire, or a server-side throw outside the predicted timeline:
## the Earthshaker capstone's aftershock). The clients near it get the spawn; the
## thrower's own client has no cosmetic copy waiting for a server-side throw,
## so it draws it on the render clock like anyone else's. `count`: how many
## (-1 = its projectile_count; fewer for a short magazine, PlayerState.release_count).
func server_fire_attack(player: Player, attack: AttackParams, count := -1) -> void:
	var p := ProjectileParams.get_kind(attack.projectile) if attack else null
	if p == null:
		return
	# Longbow / Crossbow capstones: [damage factor, pierce at least].
	var mods := world.release_mods(player, attack)
	var scale := (player.damage_multiplier(attack)
			* player.state.statuses.damage_dealt_multiplier(player.params.statuses) * mods.x)
	var yaw := player.state.yaw
	var from := Projectile.release_point(p, player.global_position, yaw)
	var aimed := aimed_direction(player, from)
	if count < 0:
		count = attack.projectile_count
	for i in count:
		var proj := Projectile.new(p, from, Projectile.launch_velocity_along(p, aimed,
				spread_offset(i, count, attack.projectile_spread), yaw))
		proj.id = _next_id
		_next_id += 1
		proj.owner_id = player.peer_id
		proj.attack = attack
		proj.damage_scale = scale
		proj.pierce_left = maxi(proj.pierce_left, roundi(mods.y))
		proj.execute = player.execute_bonus()
		_active.append(proj)
		_fired += 1
		_send_spawn(proj, from)
		if world.is_verbose():
			print("[server] peer %d throws %s #%d" % [player.peer_id, p.id, proj.id])


## Server: throws `attack`'s projectile(s) owned by `player` from `origin` along
## `yaw`, with damage_scale already worked out (a reflection: Sheltering Wings).
func server_fire_from(player: Player, attack: AttackParams, origin: Vector3, yaw: float,
		damage_scale: float) -> void:
	var p := ProjectileParams.get_kind(attack.projectile) if attack else null
	if p == null:
		return
	var proj := Projectile.new(p, origin, Projectile.launch_velocity_for(p, yaw, 0.0))
	proj.id = _next_id
	_next_id += 1
	proj.owner_id = player.peer_id
	proj.attack = attack
	proj.damage_scale = damage_scale
	_active.append(proj)
	_fired += 1
	_send_spawn(proj, origin)


## Server: an enemy's `attack` reached its release: its projectile(s) fly from
## its hands toward `aim_at` (World._on_enemy_projectile), fanned like a
## player's. Owned by the enemy's id (< 0): they hit players only (never
## enemies), with the attack's damage x its damage-dealt statuses.
func server_fire_enemy(enemy: Enemy, attack: AttackParams, aim_at: Vector3) -> void:
	var p := ProjectileParams.get_kind(attack.projectile) if attack else null
	if p == null:
		return
	var yaw := enemy.brain.yaw
	var from := Projectile.release_point(p, enemy.global_position, yaw)
	var aimed := (aim_at - from).normalized()
	var scale := enemy.statuses.damage_dealt_multiplier(enemy.status_defs)
	for i in attack.projectile_count:
		var proj := Projectile.new(p, from, Projectile.launch_velocity_along(p, aimed,
				spread_offset(i, attack.projectile_count, attack.projectile_spread), yaw))
		proj.id = _next_id
		_next_id += 1
		proj.owner_id = enemy.enemy_id
		proj.attack = attack
		proj.damage_scale = scale
		_active.append(proj)
		_enemy_fired += 1
		_send_spawn(proj, from)
		if world.is_verbose():
			print("[server] enemy %d throws %s #%d" % [enemy.enemy_id, p.id, proj.id])


## The unit direction from `from` (a release point) toward `player`'s aim point
## (World.aim_point), the same on the server and in the thrower's cosmetic copy.
func aimed_direction(player: Player, from: Vector3) -> Vector3:
	return AimRay.launch_direction(from, world.aim_point(player), player.aim_ray().direction,
			AimRay.tuned().min_ahead)


## Yaw offset of projectile i of count, fanned evenly over spread radians.
static func spread_offset(i: int, count: int, spread: float) -> float:
	if count <= 1:
		return 0.0
	return lerpf(-spread / 2.0, spread / 2.0, float(i) / (count - 1))


## Server: flies every projectile one tick and resolves what it hit.
func server_step(delta: float) -> void:
	for proj: Projectile in _active.duplicate():
		var was_returning := proj.returning
		var bounces_before := proj.bounces_left
		if proj.params.homing_turn > 0.0 and not proj.returning:
			_home(proj, delta)
		proj.step(delta, _return_target(proj.owner_id, proj))
		_collide(proj)
		if proj.returning != was_returning:
			_send_event(proj, EVENT_TURN)
		if proj.redirected and proj.ended == Projectile.END_NONE:
			proj.redirected = false
			proj.turned_since_sync = 0.0
			_send_redirect(proj, proj.bounces_left != bounces_before)
		if proj.ended != Projectile.END_NONE:
			if proj.attack and not proj.attack.zone_on_impact.is_empty():
				world.zones.server_spawn(proj.attack.zone_on_impact, proj.owner_id, proj.position,
						PlayerState.yaw_for_direction(Vector2(proj.velocity.x, proj.velocity.z)))
			_send_event(proj, proj.ended)
			_ended[proj.ended] = _ended.get(proj.ended, 0) + 1
			_active.erase(proj)
	_step_embedded()


## Where a returning projectile steers: its thrower's hands, or where it was
## thrown from if the thrower is gone or dead.
func _return_target(owner_id: int, proj: Projectile) -> Vector3:
	var thrower := players.get_node_or_null(str(owner_id)) as Player
	if thrower == null:
		return proj.origin
	var dead := thrower.state.dead if (multiplayer.is_server() or thrower.is_local) else thrower.view_state.dead
	if dead:
		return proj.origin
	return thrower.global_position + Vector3.UP * proj.params.release_height


## Server: this step's segment against the world and every target, nearest
## first, until the projectile stops or turns back.
func _collide(proj: Projectile) -> void:
	if not proj.params.hits:
		return  # cosmetic (Recall's knives flying home)
	var a := proj.prev_position
	var b := proj.position
	var leg_returning := proj.returning
	var limit := 1.0
	var wall_point := b
	if proj.params.walls and not proj.returning and not a.is_equal_approx(b):
		var query := PhysicsRayQueryParameters3D.create(a, b, 1)
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			wall_point = hit.position
			limit = a.distance_to(wall_point) / a.distance_to(b)
	# Summoned walls (Shield Wall) stop hostile projectiles, even returning ones.
	var summoned: Zone = null
	if not a.is_equal_approx(b):
		var wall := world.zones.wall_hit(a, b, proj.params.hit_radius, proj.owner_id)
		var t: float = wall[0]
		if t >= 0.0 and t < limit:
			limit = t
			wall_point = a.lerp(b, t)
			summoned = wall[1]
			world.zones.note_projectile_stopped()
	var candidates: Array[Array] = []  # [fraction, Player or Enemy]
	var radius := proj.params.hit_radius
	for target: Player in players.get_children():
		if target.peer_id == proj.owner_id or target.state.dead or not proj.can_hit(target.peer_id):
			continue
		var s := Projectile.sweep_capsule(a, b, radius, target.global_position,
				Player.BODY_RADIUS, Player.BODY_HEIGHT)
		if s >= 0.0 and s <= limit:
			candidates.append([s, target])
	for enemy: Enemy in enemies.get_children():
		if proj.owner_id < 0 or enemy.dead or not proj.can_hit(enemy.enemy_id):
			continue
		var s := Projectile.sweep_capsule(a, b, radius, enemy.global_position,
				Enemy.BODY_RADIUS, Enemy.BODY_HEIGHT)
		if s >= 0.0 and s <= limit:
			candidates.append([s, enemy])
	candidates.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
	for candidate in candidates:
		var at := a.lerp(b, candidate[0])
		var keeps_going := true
		if candidate[1] is Player:
			keeps_going = _hit_player(proj, candidate[1], at)
		else:
			keeps_going = _hit_enemy(proj, candidate[1], at)
		if not keeps_going or proj.returning != leg_returning:
			proj.position = at
			return
	if limit < 1.0:
		proj.hit_wall(wall_point)
		if summoned:
			world.reflect_projectile(summoned, proj, wall_point)


## Where the projectile came from (for guards, parries and knockback): a point
## back along its path from `at`, and the yaw it flies along.
func _source(proj: Projectile, at: Vector3) -> Array:
	var dir := proj.velocity.normalized()
	var flat := Vector2(dir.x, dir.z)
	var yaw := PlayerState.yaw_for_direction(flat) if not flat.is_zero_approx() else 0.0
	return [at - dir * SOURCE_BACKOFF, yaw]


## Server: resolves a hit on a player. Returns false if it stopped (or turned).
func _hit_player(proj: Projectile, target: Player, at: Vector3) -> bool:
	if world.deflects(target, proj.owner_id):
		proj.hit_wall(at)  # deflected (Spinning Staves): stops, no damage
		return false
	return _maybe_bounce(proj, at, _resolve_player_hit(proj, target, at))


func _resolve_player_hit(proj: Projectile, target: Player, at: Vector3) -> bool:
	var source := _source(proj, at)
	var allied := world.are_allies(proj.owner_id, target.peer_id)
	var result := world.resolve_strike(proj.owner_id, source[0], source[1], proj.attack,
			proj.results, target, proj.damage_scale, proj.execute)
	if allied:
		if result >= 0:
			_ally_hits += 1
		else:
			_ally_ignored += 1
	if result < 0:
		return true  # an ally: flies on
	if proj.owner_id < 0:  # an enemy's
		if result == World.HIT_EVADED:
			return true
		_enemy_hits += 1
		if result == World.HIT_DAMAGED:
			var no_on_hit: Array[Vector2i] = []
			world._give_hit_statuses(proj.owner_id, proj.attack, no_on_hit, target)
		return proj.register_hit(target.peer_id,
				result == World.HIT_BLOCKED or result == World.HIT_PARRIED)
	world.note_projectile_hit(proj.attack is AbilityParams, true)
	if result == World.HIT_EVADED:
		return true
	_hits_players += 1
	if result == World.HIT_DAMAGED:
		world._give_hit_statuses(proj.owner_id, proj.attack, _on_hit_for(proj), target)
		_embed(proj, target.peer_id)
	return proj.register_hit(target.peer_id,
			result == World.HIT_BLOCKED or result == World.HIT_PARRIED)


## Server: resolves a hit on an enemy. Returns false if it stopped (or turned).
func _hit_enemy(proj: Projectile, enemy: Enemy, at: Vector3) -> bool:
	var source := _source(proj, at)
	_hits_enemies += 1
	world.note_projectile_hit(proj.attack is AbilityParams, false)
	var keeps_going := proj.register_hit(enemy.enemy_id, false)
	if not world.strike_enemy(proj.owner_id, source[0], source[1], proj.attack, enemy,
			proj.damage_scale, _on_hit_for.bind(proj), proj.execute):
		_embed(proj, enemy.enemy_id)
	return _maybe_bounce(proj, at, keeps_going)


## Ricochet: a hit stopped a projectile with bounces left: it flies on toward
## the nearest living hostile it hasn't hit within bounce_range of `at`.
## Returns keeps_going (false either way after a bounce: the step ends there).
func _maybe_bounce(proj: Projectile, at: Vector3, keeps_going: bool) -> bool:
	if keeps_going or proj.ended != Projectile.END_HIT or proj.bounces_left <= 0:
		return keeps_going
	var next := _nearest_hostile(proj, at, proj.params.bounce_range, Vector2.ZERO)
	if next:
		proj.position = at
		proj.bounce_to(next.global_position + Vector3.UP * 1.0)
		_bounces += 1
	return false


## Seeker Spark: steers toward the nearest living hostile in front within
## homing_range.
func _home(proj: Projectile, delta: float) -> void:
	var target := _nearest_hostile(proj, proj.position, proj.params.homing_range,
			Vector2(proj.velocity.x, proj.velocity.z))
	if target == null:
		return
	proj.steer_toward(target.global_position + Vector3.UP * 1.0, delta)
	if proj.turned_since_sync >= HOMING_SYNC_ANGLE:
		proj.redirected = true


## The nearest living enemy, or player not allied with the projectile's owner,
## within `radius` of `from` that it hasn't hit, and (with a non-zero heading)
## within 90 degrees of it. Null if none.
func _nearest_hostile(proj: Projectile, from: Vector3, radius: float, heading: Vector2) -> Node3D:
	var best: Node3D = null
	var best_d := radius
	var candidates: Array[Node3D] = []
	for enemy: Enemy in enemies.get_children():
		if not enemy.dead and proj.can_hit(enemy.enemy_id):
			candidates.append(enemy)
	for player: Player in players.get_children():
		if (not player.state.dead and player.peer_id != proj.owner_id and proj.can_hit(player.peer_id)
				and not world.are_allies(proj.owner_id, player.peer_id)
				and not world.town_blocks_pvp(proj.owner_id, player.peer_id)):
			candidates.append(player)
	for c in candidates:
		var to := c.global_position - from
		var d := to.length()
		if d > best_d:
			continue
		if not heading.is_zero_approx() and absf(heading.angle_to(Vector2(to.x, to.z))) > PI / 2.0:
			continue
		best = c
		best_d = d
	return best


## Server: Recall (attack.recalls). Rips out every projectile `player` has
## embedded as that status: each target is struck once with the attack's
## damage times its knives (World.resolve_strike / strike_enemy from the
## player's position: allies never, a guard facing the player blocks), then
## one cosmetic attack.recall_projectile per knife flies from it back to the
## player. Uses the knives up.
func server_recall(player: Player, attack: AttackParams) -> void:
	var index := StatusDefs.current().index_of(attack.recalls)
	var table: EmbeddedKnives = _embedded.get(index)
	if table == null:
		return
	var scale := (player.damage_multiplier(attack)
			* player.state.statuses.damage_dealt_multiplier(player.params.statuses))
	var torn := table.take(player.peer_id)
	for target_id in torn:
		var count: int = torn[target_id]
		_sync_embedded(index, target_id)
		var target := _target_node(target_id)
		if target == null or _target_dead(target):
			continue
		recalled_count += count
		var from := target.global_position + Vector3.UP * 1.0
		if target is Player:
			var results: Dictionary[int, bool] = {}
			var result := world.resolve_strike(player.peer_id, player.global_position, player.state.yaw,
					attack, results, target, scale * count, player.execute_bonus())
			# The thrower's on-hit statuses (Venom Coat): one charge per target struck.
			if result == World.HIT_DAMAGED:
				world._give_hit_statuses(player.peer_id, attack,
						player.state.take_on_hit_statuses(player.params), target)
		else:
			world.strike_enemy(player.peer_id, player.global_position, player.state.yaw, attack,
					target, scale * count,
					func() -> Array[Vector2i]: return player.state.take_on_hit_statuses(player.params),
					player.execute_bonus())
		if attack.recall_projectile.is_empty():
			continue
		var home := attack.copy()
		home.projectile = attack.recall_projectile
		var to := Vector2(player.global_position.x - from.x, player.global_position.z - from.z)
		var yaw := PlayerState.yaw_for_direction(to) if not to.is_zero_approx() else 0.0
		for i in count:
			# Fanned a little so several knives read as several.
			server_fire_from(player, home, from, yaw + spread_offset(i, count, 0.6), 0.0)
	if world.is_verbose() and not torn.is_empty():
		print("[server] peer %d recalls knives from %s" % [player.peer_id, torn])


## Server: an embedding projectile (its attack's `embeds` status) damaged
## target_id: a knife stays in it (pushing out the thrower's oldest past the cap).
func _embed(proj: Projectile, target_id: int) -> void:
	if proj.attack == null or proj.attack.embeds.is_empty():
		return
	var defs := StatusDefs.current()
	var index := defs.index_of(proj.attack.embeds)
	var def := defs.get_def(index)
	if def == null:
		return
	if not _embedded.has(index):
		_embedded[index] = EmbeddedKnives.new(def.max_stacks, def.duration_ticks)
	var table := _embedded[index]
	var pushed_out := table.add(proj.owner_id, target_id, world.server_tick())
	embedded_count += 1
	if pushed_out != 0 and pushed_out != target_id:
		_sync_embedded(index, pushed_out)
	_sync_embedded(index, target_id)


## Server, every tick: knives whose time ran out fall out, and knives in a
## target that's gone, dead, or lost the status (a cleanse, a class change) are
## dropped.
func _step_embedded() -> void:
	var now := world.server_tick()
	for index in _embedded:
		var table := _embedded[index]
		for target_id in table.expire(now):
			_sync_embedded(index, target_id)
		for target_id in table.targets():
			var target := _target_node(target_id)
			if target == null or _target_dead(target) or not _statuses_of(target).has(index):
				table.drop_target(target_id)


## Server: sets target_id's status `index` to the knives in it (removed at 0),
## lasting until the last one falls out.
func _sync_embedded(index: int, target_id: int) -> void:
	var target := _target_node(target_id)
	if target == null:
		return
	var table := _embedded[index]
	var count := table.count_in(target_id)
	var ticks := table.last_expiry(target_id) - world.server_tick()
	if target is Player:
		(target as Player).state.set_status_stacks(index, count, ticks)
	else:
		(target as Enemy).statuses.set_stacks(index, count, ticks)


## A player (peer id > 0) or enemy (id < 0) by id, or null.
func _target_node(target_id: int) -> Node3D:
	if target_id > 0:
		return players.get_node_or_null(str(target_id)) as Node3D
	return enemies.get_node_or_null(str(target_id)) as Node3D


func _target_dead(target: Node3D) -> bool:
	return (target as Player).state.dead if target is Player else (target as Enemy).dead


func _statuses_of(target: Node3D) -> StatusEffects:
	return (target as Player).state.statuses if target is Player else (target as Enemy).statuses


## `bounce`: a Ricochet bounce (clients snap to it) rather than a homing turn
## (clients glide onto it).
func _send_redirect(proj: Projectile, bounce: bool) -> void:
	_redirects += 1
	for peer_id in world.connected_of(proj.recipients):
		_receive_redirect.rpc_id(peer_id, proj.id, proj.age, proj.position, proj.velocity, bounce)


## The thrower's on-hit statuses (Bloodlust's bleed) for a damaging hit: taken
## (using up a charge) on the projectile's first damaging hit, then shared.
func _on_hit_for(proj: Projectile) -> Array[Vector2i]:
	if not proj.on_hit_taken:
		proj.on_hit_taken = true
		var thrower := world._player_by_id(proj.owner_id)
		if thrower and not thrower.state.dead:
			proj.on_hit = thrower.state.take_on_hit_statuses(thrower.params)
	return proj.on_hit


func _send_event(proj: Projectile, type: int) -> void:
	if world.is_verbose() and type != EVENT_TURN:
		print("[server] projectile #%d ended (%d) at %s" % [proj.id, type, proj.position])
	for peer_id in world.connected_of(proj.recipients):
		_receive_event.rpc_id(peer_id, proj.id, type, proj.age, proj.position)


## Server: tells the clients that should see it about a new projectile thrown
## from `from`: those that see its thrower (the thrower itself always: it
## confirms its cosmetic copy) or are within the interest event radius of
## `from` plus how far it can fly (flight_reach). Fixed now: its later events
## go to the same clients (Projectile.recipients).
func _send_spawn(proj: Projectile, from: Vector3) -> void:
	proj.recipients = world.event_recipients([proj.owner_id], from, flight_reach(proj.params,
			Engine.physics_ticks_per_second, Tuning.get_value("network", "interest", "flight_reach_max")))
	for peer_id in proj.recipients:
		_receive_spawn.rpc_id(peer_id, proj.id, proj.params.id, proj.owner_id, from, proj.velocity,
				world.server_tick())


## How far (m) a projectile of kind `p` can get from where it was thrown: its
## speed x lifetime, at most `cap` (0 or less = no cap).
static func flight_reach(p: ProjectileParams, tps: float, cap: float) -> float:
	var reach := p.speed * p.lifetime_ticks / tps
	return minf(reach, cap) if cap > 0.0 else reach


## "enemy_projectiles=N enemy_projectile_hits=N" for World's SUMMARY enemy_kinds.
func enemy_summary() -> String:
	return "enemy_projectiles=%d enemy_projectile_hits=%d" % [_enemy_fired, _enemy_hits]


func print_summary() -> void:
	print("SUMMARY projectiles fired=%d hits=%d on_players=%d on_enemies=%d ally_hits=%d ally_ignored=%d stopped=%d walls=%d caught=%d expired=%d bounces=%d recalled=%d redirects=%d" % [
			_fired, _hits_players + _hits_enemies, _hits_players, _hits_enemies, _ally_hits,
			_ally_ignored, _ended.get(Projectile.END_HIT, 0), _ended.get(Projectile.END_WALL, 0),
			_ended.get(Projectile.END_CAUGHT, 0), _ended.get(Projectile.END_EXPIRED, 0),
			_bounces, recalled_count, _redirects])


# --- Client ---

## Client: the local player's predicted attack released its projectiles: a
## cosmetic copy of each right away, until the server's spawn confirms it.
func client_fire(player: Player) -> void:
	var attack := player.state.current_attack(player.params)
	var p := ProjectileParams.get_kind(attack.projectile) if attack else null
	if p == null:
		return
	var yaw := player.state.yaw
	var from := Projectile.release_point(p, player.global_position, yaw)
	var aimed := aimed_direction(player, from)
	var count := player.state.release_count(player.params)
	for i in count:
		var f := _add_flying(p, from, Projectile.launch_velocity_along(p, aimed,
				spread_offset(i, count, attack.projectile_spread), yaw), player.peer_id)
		f.local_clock = true
		f.confirmed = false
		_cosmetic_fired += 1
	if world.is_verbose():
		# The --screenshot-dir frame number, to find the throw in the frames.
		print("[client] throws %s (frame %d)" % [p.id, Time.get_ticks_msec() / 250])


@rpc("authority", "call_remote", "reliable")
func _receive_spawn(id: int, kind: String, owner_id: int, origin: Vector3, velocity: Vector3,
		tick: int) -> void:
	_spawns_seen += 1
	var p := ProjectileParams.get_kind(kind)
	if p == null:
		return
	if owner_id == multiplayer.get_unique_id():
		for f in _flying:
			if not f.confirmed and f.flight.params == p:
				f.confirmed = true
				f.flight.id = id
				if f.ended_at >= 0:
					f.ended_at = f.life  # now waits for its end event
				_by_id[id] = f
				return
	var f := _add_flying(p, origin, velocity, owner_id)
	f.flight.id = id
	f.spawn_tick = tick
	_by_id[id] = f


@rpc("authority", "call_remote", "reliable")
func _receive_redirect(id: int, age: int, position_: Vector3, velocity: Vector3,
		bounce: bool) -> void:
	var f: Flying = _by_id.get(id)
	if f:
		f.events.append([age, EVENT_REDIRECT, position_, velocity, bounce])


@rpc("authority", "call_remote", "reliable")
func _receive_event(id: int, type: int, age: int, position: Vector3) -> void:
	var f: Flying = _by_id.get(id)
	if f:
		f.events.append([age, type, position])


func _add_flying(p: ProjectileParams, from: Vector3, velocity: Vector3, owner_id: int) -> Flying:
	var f := Flying.new()
	f.flight = Projectile.new(p, from, velocity)
	f.flight.owner_id = owner_id
	f.smoothing = CorrectionSmoothing.new(
			Tuning.get_value("network", "client", "redirect_smoothing"),
			Tuning.get_value("network", "client", "redirect_snap_distance"))
	f.visual = ProjectileVisual.new()
	var owner_player: Player
	if p.id == "boomerang_axe":
		owner_player = players.get_node_or_null(str(owner_id)) as Player
	f.visual.setup(p, owner_player.axe_tier() if owner_player else "iron")
	f.visual.visible = false
	add_child(f.visual)
	_flying.append(f)
	return f


func _client_step(delta: float) -> void:
	var render_tick := world.render_tick()
	for f: Flying in _flying.duplicate():
		var target_age := f.flight.age + 1
		if not f.local_clock:
			if render_tick < 0.0:
				continue
			target_age = floori(render_tick) - f.spawn_tick
		_apply_events(f, delta)
		while f.flight.age < target_age and f.flight.ended == Projectile.END_NONE:
			if f.end_age >= 0 and f.flight.age >= f.end_age:
				break
			f.flight.step(delta, _return_target(f.flight.owner_id, f.flight))
			_apply_events(f, delta)
		f.life += 1
		if f.end_age >= 0 and f.flight.age >= f.end_age:
			# The server's end: its impact, once (the copy goes with it).
			_impact(f, f.end_type, f.end_position, f.flight.velocity, 0)
			_remove(f)
			continue
		if f.flight.ended == Projectile.END_NONE:
			f.ended_at = -1
		elif f.ended_at < 0:
			f.ended_at = f.life
		var waited := f.life - f.ended_at if f.ended_at >= 0 else 0
		if waited > KEEP_TICKS or (not f.confirmed and f.life > KEEP_TICKS):
			_remove(f)


## Applies the server's events the copy has reached. A late one (the local
## player's own copy runs ahead) rewinds to it and flies the difference again.
func _apply_events(f: Flying, delta: float) -> void:
	while not f.events.is_empty() and f.events[0][0] <= f.flight.age:
		var event: Array = f.events.pop_front()
		var age: int = event[0]
		if event[1] == EVENT_REDIRECT:
			# A bounce or homing turn: rewind to it and fly the difference again.
			var was_at := f.flight.position
			if event[4]:
				f.bursts += 1
				_impact(f, ProjectileImpact.EVENT_BOUNCE, event[2], f.flight.velocity, f.bursts)
			var since := f.flight.age - age
			f.flight.age = age
			f.flight.position = event[2]
			f.flight.prev_position = event[2]
			f.flight.velocity = event[3]
			f.flight.ended = Projectile.END_NONE
			for i in since:
				f.flight.step(delta, _return_target(f.flight.owner_id, f.flight))
			smooth_redirect(f.smoothing, f.flight.position - was_at, event[4])
			continue
		if event[1] != EVENT_TURN:
			f.end_age = age
			f.end_position = event[2]
			f.end_type = event[1]
			continue
		var late := f.flight.age - age
		f.flight.age = age
		f.flight.position = event[2]
		f.flight.prev_position = event[2]
		if not f.flight.returning:
			f.flight.start_return()
		f.flight.ended = Projectile.END_NONE
		for i in late:
			f.flight.step(delta, _return_target(f.flight.owner_id, f.flight))


## A server redirect moved a client copy's position by `jump`: a homing turn's
## small correction is drawn gliding onto the new path (the look stays where
## it was and catches up; a jump over the snap distance snaps); a bounce is a
## real sharp turn, so it snaps (gliding would cut the corner). Pure.
static func smooth_redirect(smoothing: CorrectionSmoothing, jump: Vector3, bounce: bool) -> void:
	if bounce:
		smoothing.offset = Vector3.ZERO
	else:
		smoothing.add_jump(jump)


## Client: the impact burst of `event_type` (Projectile.END_* or
## ProjectileImpact.EVENT_BOUNCE) at `at`, if the kind has one there. Only
## from a server event a copy reached (never a copy's own end), so once each.
func _impact(f: Flying, event_type: int, at: Vector3, velocity: Vector3, burst: int) -> void:
	var p := f.flight.params
	var style := ProjectileImpact.style_for(p, event_type)
	if style == ProjectileImpact.NONE:
		return
	var look := ProjectileImpactVisual.new()
	look.setup(style, p, at, velocity, ProjectileImpact.seed_for(f.flight.id, burst),
			ProjectileImpact.tuned())
	add_child(look)
	if style == ProjectileImpact.DUST:
		Sfx.play_at("impact_wall", at)
	_impacts += 1


## A copy is drawn while it flies, unless it's the local player's and the
## server hasn't confirmed it within UNCONFIRMED_TICKS.
static func is_drawn(flying: bool, confirmed: bool, life: int) -> bool:
	return flying and (confirmed or life <= UNCONFIRMED_TICKS)


func _remove(f: Flying) -> void:
	_flying.erase(f)
	if _by_id.get(f.flight.id) == f:
		_by_id.erase(f.flight.id)
	f.visual.queue_free()


func _process(delta: float) -> void:
	if multiplayer.is_server():
		return
	if _prewarm_frames != 0:
		_prewarm_step()
	var render_tick := world.render_tick()
	var axe_throwers := {}  # owner peer id -> true
	for f in _flying:
		var flight := f.flight
		var fraction := Engine.get_physics_interpolation_fraction()
		var offset := f.smoothing.step(delta)
		if not is_drawn(flight.ended == Projectile.END_NONE, f.confirmed, f.life):
			f.visual.visible = false
			continue
		if not f.local_clock:
			var exact := render_tick - f.spawn_tick
			if render_tick < 0.0 or exact < 0.0:
				f.visual.visible = false
				continue
			fraction = clampf(exact - (flight.age - 1), 0.0, 1.0)
		f.visual.visible = true
		f.visual.show_at(flight.prev_position.lerp(flight.position, fraction) + offset,
				flight.velocity)
		if flight.params.visual == ProjectileParams.VISUAL_AXE:
			axe_throwers[flight.owner_id] = true
	# A thrown axe leaves its thrower's hand until it's caught or ends.
	for player: Player in players.get_children():
		player.set_axe_thrown(axe_throwers.has(player.peer_id))


## Client: draws an invisible copy of every projectile look just in front of the
## camera for PREWARM_FRAMES frames once a camera exists, then removes them, so
## the first throw doesn't compile their shaders mid-fight (as
## ZoneSystem._prewarm_step does for zones).
func _prewarm_step() -> void:
	if _prewarm_frames > 0:
		_prewarm_frames -= 1
		if _prewarm_frames == 0 and is_instance_valid(_prewarm_node):
			_prewarm_node.queue_free()
		return
	if DisplayServer.get_name() == "headless":
		_prewarm_frames = 0
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	_prewarm_node = ProjectileVisual.prewarm_looks()
	_prewarm_node.add_child(ProjectileImpactVisual.prewarm_looks())
	# The leaps' landing dust (Player._landing_dust) shares this warm-up.
	_prewarm_node.add_child(LandingDustVisual.prewarm_look())
	_prewarm_node.position = Vector3(0.0, 0.0, -4.0)
	_prewarm_node.scale = Vector3.ONE * 0.2
	camera.add_child(_prewarm_node)
	_prewarm_frames = PREWARM_FRAMES


func print_client_summary() -> void:
	print("SUMMARY client=%d projectiles_seen=%d cosmetic=%d impacts=%d" % [
			multiplayer.get_unique_id(), _spawns_seen, _cosmetic_fired, _impacts])
