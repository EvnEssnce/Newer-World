class_name ZoneSystem
extends Node3D
## Ground zones and summons over the network (the AREA and SUMMON tags). World
## adds one at World/Zones on the server and every client (RPCs are matched by
## node path). Zones are server state, never in snapshots and never in the
## predicted simulation: the server sends reliable events and clients only draw.
##
## Server: placed by an attack or ability reaching its zone_tick
## (Player.zone_placed: `zone` kind at the crosshair, at most `zone_distance` m
## away; or `zone_distance` m straight ahead with zone_aimed=false), by a
## projectile ending (`zone_on_impact`, where it stopped), or by a roll while a
## status with `roll_zone` is on (World._roll_zone; a `strip` kind is laid
## along the roll when it ends, Player.roll_ended). server_step ticks each one once
## per tick after players, enemies and projectiles: a pulse zone applies its
## effect (World.zone_effect: damage, healing, a status) to everything of its
## `affects` side standing in it; an armed trap fires on the first hostile in
## it, then re-arms or ends. Decoys stand in for their owner as enemies' target
## (World._enemy_targets). Walls get a collision box on WALL_LAYER, which only
## enemies collide with, and stop hostile projectiles (wall_hit).
## Events go to the clients World.event_recipients picks at placement (the
## owner, whoever sees it or is near), the same ones for all of a zone's events
## (Zone.recipients). After each snapshot (server_catch_up) a client that has
## since joined or come within range (Interest.late_recipients) is sent the
## zone as it is now and added to them; nobody gets one twice, and nobody gets
## a move/trigger/scale/end for a zone it wasn't sent. RPCs:
## _receive_zone(id, kind, position, yaw, ticks_left,
## size: a wall's (width, depth) for this placement, age: ticks since placed,
## armed_at: the age a trap (re-)arms at, -1 = the kind's, zone_scale),
## _receive_zone_moved(id, position), _receive_zone_triggered(id),
## _receive_zone_end(id).

## Zone kinds an enemy casts at its own feet (or, CASTER_REACH_AT_TARGET, at
## its target) -> the enemy kind (data/enemy_<kind>.cfg)
## whose look shows the cast (_tell_caster), and how far from the zone it may stand.
const CASTER_KINDS := {"warden_ward": "warden", "warden_frost": "warden",
		"rime_ring": "rime_warden", "rime_nova": "rime_warden"}
const CASTER_REACH := 2.0
## Zones laid at the caster's target, not its feet: how far the caster may be (m).
const CASTER_REACH_AT_TARGET := {"rime_ring": 40.0}
## Physics layer value of summoned walls (layer 5): enemies mask it, players
## and the world don't.
const WALL_LAYER := 16
## Meters above a placement point the ground snap starts from.
const SNAP_FROM := 1.0
## The same for an aimed zone clamped to its range (placed at the feet's
## height, so ground rising toward it needs a higher start).
const CLAMPED_SNAP_FROM := 4.0
## Client: the warning circles that lie along sloping ground (lying_on), how
## near the ground they must be placed for it, and the most they're raised (m).
const SLOPE_LOOKS := ["meteor", "burst"]
const ON_GROUND := 0.3
const MAX_RAISE := 0.6
## Client: frames the invisible warm-up looks stay in front of the camera.
const PREWARM_FRAMES := 3

var world: World
var players: Node3D
var enemies: Node3D

# Server
var _next_id := 1
var _active: Array[Zone] = []
var _walls: Dictionary[int, StaticBody3D] = {}
var _spawned := 0
var _pulses := 0
var _affected := 0
var _trap_triggers := 0
var _decoys := 0
var _walls_placed := 0
var _projectiles_stopped := 0
var _grown := 0
var _aimed := 0
var _strips := 0
var _late_sent := 0
# Server: peer id -> [strip zone kind, roll start, roll speed multiplier] of a
# roll in progress that lays a strip when it ends (server_roll_started).
var _rolls: Dictionary[int, Array] = {}
# Client: id -> [Zone (its own countdown), ZoneVisual]
var _shown: Dictionary[int, Array] = {}
# Client: the invisible warm-up looks (see _prewarm_step), and frames left
# before they go (-1 = not placed yet, 0 = done).
var _prewarm_node: Node3D
var _prewarm_frames := -1
# Client: the landing marker of the local player's aimed zone in its windup
# (_update_marker), and the zone kind it was built for.
var _marker: ZoneVisual
var _marker_kind := ""


func _physics_process(_delta: float) -> void:
	if not multiplayer.is_server():
		for id: int in _shown:
			var zone: Zone = _shown[id][0]
			zone.step()
		_update_marker()


func _process(delta: float) -> void:
	if multiplayer.is_server():
		return
	if _prewarm_frames != 0:
		_prewarm_step()
	var tps := float(Engine.physics_ticks_per_second)
	for id: int in _shown:
		var zone: Zone = _shown[id][0]
		(_shown[id][1] as ZoneVisual).update(maxf(0.0, zone.ticks_left / tps),
				zone.age >= zone.armed_at, delta)


# --- Server ---

## Server: places a zone of `kind` owned by `owner_id` on the ground below
## `at` (the snap starts `snap_from` m above it), facing `yaw`; a wall's box
## `size` (width, depth) if given, else the kind's; `power` multiplies its
## damage and healing (Zone.power). Returns it, or null for an
## unknown kind.
func server_spawn(kind: String, owner_id: int, at: Vector3, yaw: float,
		size := Vector2.ZERO, snap_from := SNAP_FROM, power := 1.0) -> Zone:
	var p := ZoneParams.get_kind(kind)
	if p == null:
		push_error("ZoneSystem: unknown zone kind \"%s\"" % kind)
		return null
	var zone := Zone.new(p, _ground_below(at, snap_from), yaw, owner_id,
			world.trap_rearms(owner_id, p))
	zone.power = power
	if size != Vector2.ZERO:
		zone.width = size.x
		zone.depth = size.y
	zone.id = _next_id
	_next_id += 1
	_active.append(zone)
	_spawned += 1
	if p.decoy:
		_decoys += 1
		world.sync_decoy_flag(owner_id)
	if p.wall and p.solid:
		if p.blocks_enemies:
			_add_wall_body(zone)
		_walls_placed += 1
	# Its owner, whoever sees the owner and whoever is near enough
	# (World.event_recipients), fixed now for every later event.
	zone.recipients = world.event_recipients([owner_id], zone.position, zone.reach())
	for peer_id in zone.recipients:
		_send_zone(peer_id, zone)
	if world.is_verbose():
		print("[server] peer %d places %s #%d at %s" % [owner_id, kind, zone.id, zone.position])
	return zone


## Server: a player's attack or ability reached its zone_tick: places its
## `zone`, facing the player's facing. Aimed (AttackParams.zone_aimed with a
## zone_distance): at the crosshair (aimed_target), at most zone_distance m
## away. Otherwise zone_distance m straight ahead (Shield Wall, Sheltering
## Wings, Tripwire; 0 = at the feet).
func server_place_for_attack(player: Player, attack: AttackParams) -> void:
	var yaw := player.state.yaw
	var power := (player.damage_multiplier(attack)
			* player.state.statuses.damage_dealt_multiplier(player.params.statuses))
	if is_aimed(attack):
		var target := aimed_target(player, attack)
		server_spawn(attack.zone, player.peer_id, target[0], yaw, Vector2.ZERO, target[1], power)
		_aimed += 1
		return
	var ahead := Vector3(-sin(yaw), 0.0, -cos(yaw)) * attack.zone_distance
	server_spawn(attack.zone, player.peer_id, player.global_position + ahead, yaw,
			Vector2.ZERO, SNAP_FROM, power)


## True if `attack` places its zone at the crosshair.
static func is_aimed(attack: AttackParams) -> bool:
	return not attack.zone.is_empty() and attack.zone_aimed and attack.zone_distance > 0.0


## Where `player`'s aimed zone lands (before the ground snap) and how far above
## it the snap starts: [point, snap_from]. Uses World.aim_point (the last
## simulated input's aim), so the server and the local client's marker agree.
## Physics step only.
func aimed_target(player: Player, attack: AttackParams) -> Array:
	var ray := player.aim_ray()
	var aim := world.aim_point(player)
	var hit := not aim.is_equal_approx(ray.point_at(AimRay.tuned().max_distance))
	var point := Zone.aimed_target(player.global_position, ray, aim, hit, player.last_aim_yaw,
			attack.zone_distance)
	# A clamped point sits at the feet's height: snap from higher up so a rising
	# slope ahead still catches it.
	var clamped := not hit or point.distance_to(aim) > Zone.AIM_BACKOFF * 2.0
	return [point, CLAMPED_SNAP_FROM if clamped else SNAP_FROM]


## Server: a roll started while a status with this strip `kind` as its
## roll_zone is up (World._roll_zone): remembered until it ends.
func server_roll_started(player: Player, kind: String) -> void:
	if _rolls.has(player.peer_id):
		server_roll_ended(player)  # back to back: the last one ended where this began
	var speed := player.state.statuses.dodge_speed_multiplier(player.params.statuses)
	_rolls[player.peer_id] = [kind, player.roll_start, speed]


## Server: Player.roll_ended: lays the strip of a roll that had one along it,
## from where it started to where the player is now (walls cut a roll short).
func server_roll_ended(player: Player) -> void:
	if not _rolls.has(player.peer_id):
		return
	var roll: Array = _rolls[player.peer_id]
	_rolls.erase(player.peer_id)
	var p := ZoneParams.get_kind(roll[0])
	var end := player.global_position
	if roll[0] == "" or p == null:
		return
	var strip := Zone.strip_between(roll[1], end)
	if strip[2] > p.max_length:
		return  # moved by something other than the roll (respawn)
	var size := Zone.strip_size(p, strip[2], roll[2])
	server_spawn(roll[0], player.peer_id, strip[0], strip[1], size)
	_strips += 1


## Server: every zone one tick (after players, enemies and projectiles).
func server_step() -> void:
	for zone: Zone in _active.duplicate():
		var pulse := zone.step()
		if pulse:
			_pulses += 1
			var owner_inside := false
			for target in _targets_in(zone):
				world.zone_effect(zone, target)
				_affected += 1
				owner_inside = owner_inside or (target is Player and (target as Player).peer_id == zone.owner_id)
			if zone.params.owner_heal > 0.0 and not owner_inside:
				world.zone_owner_heal(zone)
			_grow(zone)
		elif zone.is_armed():
			var first := _first_target_in(zone)
			if first:
				world.zone_effect(zone, first)
				_affected += 1
				_trap_triggers += 1
				zone.trigger()
				for peer_id in world.connected_of(zone.recipients):
					_receive_zone_triggered.rpc_id(peer_id, zone.id)
		if zone.ended:
			_end(zone)


## Server: after each snapshot (World, with the views just updated): every
## live zone goes, as it is now, to the clients that would get it if it were
## placed now but weren't told (a joiner, a client that walked within range or
## now sees its owner); they get its later events too. Clients that left drop
## out of its recipients.
func server_catch_up() -> void:
	if _active.is_empty():
		return
	var sends := Zone.catch_up(_active, world.interest(), world.event_viewers())
	for send in sends:
		var zone: Zone = send[0]
		_send_zone(send[1], zone)
		if world.is_verbose():
			print("[server] late %s #%d to peer %d (%d ticks left)" % [zone.params.id,
					zone.id, send[1], zone.ticks_left])
	_late_sent += sends.size()
	world.note_events(sends.size(), 0)


func _send_zone(peer_id: int, zone: Zone) -> void:
	_receive_zone.rpc_id(peer_id, zone.id, zone.params.id, zone.position, zone.yaw,
			zone.ticks_left, Vector2(zone.width, zone.depth), zone.age, zone.armed_at, zone.scale)


## Server: the live zones of `kind` standing on `point` (Sanctified Ground's
## Judgment capstone).
func zones_at(point: Vector3, kind: String) -> Array[Zone]:
	var result: Array[Zone] = []
	for zone in _active:
		if zone.params.id == kind and not zone.ended and zone.contains(point):
			result.append(zone)
	return result


## Server: the newest live decoy `peer_id` placed, or null.
func decoy_for(peer_id: int) -> Zone:
	for i in range(_active.size() - 1, -1, -1):
		var zone := _active[i]
		if zone.params.decoy and zone.owner_id == peer_id and not zone.ended:
			return zone
	return null


## Server: moves a zone (Shadow Swap moves a decoy) and tells every client.
func server_move(zone: Zone, to: Vector3) -> void:
	zone.position = to
	for peer_id in world.connected_of(zone.recipients):
		_receive_zone_moved.rpc_id(peer_id, zone.id, to)


## Server: [fraction (0..1) along a -> b where a projectile of `radius` thrown
## by owner_id first meets a wall that isn't its own side's, that Zone], or
## [-1, null].
func wall_hit(a: Vector3, b: Vector3, radius: float, owner_id: int) -> Array:
	var best := -1.0
	var hit: Zone = null
	for zone in _active:
		if not zone.params.solid or world.are_allies(zone.owner_id, owner_id):
			continue
		var t := zone.blocks_segment(a, b, radius)
		if t >= 0.0 and (best < 0.0 or t < best):
			best = t
			hit = zone
	return [best, hit]


## Server: a projectile stopped at a wall (counted for the summary).
func note_projectile_stopped() -> void:
	_projectiles_stopped += 1


func print_summary() -> void:
	print("SUMMARY zones spawned=%d pulses=%d affected=%d trap_triggers=%d decoys=%d walls=%d projectiles_stopped=%d grown=%d aimed=%d strips=%d late_sent=%d" % [
			_spawned, _pulses, _affected, _trap_triggers, _decoys, _walls_placed,
			_projectiles_stopped, _grown, _aimed, _strips, _late_sent])


func _end(zone: Zone) -> void:
	_active.erase(zone)
	if _walls.has(zone.id):
		_walls[zone.id].queue_free()
		_walls.erase(zone.id)
		if world.enemy_navigation:
			world.enemy_navigation.remove_wall(zone.id)
	if zone.params.decoy:
		world.on_decoy_ended(zone)
	for peer_id in world.connected_of(zone.recipients):
		_receive_zone_end.rpc_id(peer_id, zone.id)


## Living players of the zone's `affects` side and (hostile zones) living
## enemies standing in it (a wall counts their bodies: Zone.contains).
func _targets_in(zone: Zone) -> Array[Node3D]:
	var result: Array[Node3D] = []
	var affects := zone.params.affects
	for player: Player in players.get_children():
		if player.state.dead or not zone.contains(player.global_position, Player.BODY_RADIUS):
			continue
		if not reaches(affects, zone.owner_id, player.peer_id, world.are_allies(zone.owner_id, player.peer_id)):
			continue
		# No PvP in towns: a player's harmful zone leaves a protected stranger
		# be (a trap isn't set off by one either).
		if affects != ZoneParams.AFFECTS_ALLY and world.town_blocks_pvp(zone.owner_id, player.peer_id):
			continue
		result.append(player)
	if reaches(affects, zone.owner_id, -1, false):
		for enemy: Enemy in enemies.get_children():
			if not enemy.dead and zone.contains(enemy.global_position, Enemy.BODY_RADIUS):
				result.append(enemy)
	return result


## Whether a zone of `affects` owned by owner_id reaches target_id (a peer id,
## or any enemy id < 0); allied: owner and target are on one side
## (World.are_allies, for two players). A player's "hostile" zone reaches
## enemies and players outside its party, its "ally" one its party; an enemy's
## zone (the Gloamwarden's casts) counts the enemies as its side, so its
## "hostile" one reaches players only and its "ally" one enemies only. "both"
## reaches everyone. Pure.
static func reaches(affects: String, owner_id: int, target_id: int, allied: bool) -> bool:
	if affects == ZoneParams.AFFECTS_BOTH:
		return true
	var hostile := affects == ZoneParams.AFFECTS_HOSTILE
	if owner_id < 0:
		return (target_id < 0) != hostile
	if target_id < 0:
		return hostile
	return allied != hostile


## A trap's target: the first of its `affects` side standing in it (enemies
## first for a hostile one), or null.
func _first_target_in(zone: Zone) -> Node3D:
	var targets := _targets_in(zone)
	for target in targets:
		if target is Enemy:
			return target
	return targets[0] if not targets.is_empty() else null


## Conflagration: a pulse zone whose owner has "zone_grow" for its status grows
## (World.zone_growth: [per pulse, at most]); clients are told its new scale.
func _grow(zone: Zone) -> void:
	var growth := world.zone_growth(zone)
	if growth.x <= 0.0 or zone.scale >= growth.y:
		return
	zone.scale = minf(growth.y, zone.scale + growth.x)
	_grown += 1
	for peer_id in world.connected_of(zone.recipients):
		_receive_zone_scaled.rpc_id(peer_id, zone.id, zone.scale)


func _add_wall_body(zone: Zone) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = WALL_LAYER
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(zone.width, zone.params.height, zone.depth)
	shape.shape = box
	body.add_child(shape)
	add_child(body)
	body.global_position = zone.position + Vector3.UP * zone.params.height / 2.0
	body.rotation.y = zone.yaw
	_walls[zone.id] = body
	# Enemies path around it (re-baked in the background).
	if world.enemy_navigation:
		world.enemy_navigation.add_wall(zone.id, zone.position, zone.yaw, box.size)


## The ground straight below `from` (or `from` if there's none within 50 m),
## searching from `snap_from` m above it.
func _ground_below(from: Vector3, snap_from := SNAP_FROM) -> Vector3:
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(from + Vector3.UP * snap_from,
			from + Vector3.DOWN * 50.0, 1)
	var hit := space.intersect_ray(query)
	return hit["position"] if not hit.is_empty() else from


# --- Client ---

## Client: a flat circle of `radius` at `at` tilted to lie along the ground
## (`height`: ground height by x, z), and raised just enough that the slope
## hides none of its edge: a warning circle half under a hillside warns nobody.
## Level where `at` isn't on the ground (on a crate, at a pond's surface). Pure.
static func lying_on(height: Callable, at: Vector3, radius: float) -> Transform3D:
	if absf(at.y - float(height.call(at.x, at.z))) > ON_GROUND:
		return Transform3D(Basis.IDENTITY, at)
	var edge := PackedVector3Array()
	for i in 8:
		var angle := TAU * i / 8.0
		var x := at.x + cos(angle) * radius
		var z := at.z + sin(angle) * radius
		edge.append(Vector3(x, height.call(x, z), z) - at)
	# The plane through the edge points that fits best: over evenly spread
	# points on a circle, its slopes are these sums.
	var slope := Vector2.ZERO
	for p in edge:
		slope += Vector2(p.x, p.z) * p.y / (4.0 * radius * radius)
	var up := Vector3(-slope.x, 1.0, -slope.y).normalized()
	var right := Vector3(1.0, slope.x, 0.0).normalized()
	var raise := 0.0
	for p in edge:
		raise = maxf(raise, p.y - slope.dot(Vector2(p.x, p.z)))
	return Transform3D(Basis(right, up, right.cross(up)), at + Vector3.UP * minf(raise, MAX_RAISE))


## Client: where a zone's look at `at` (on the ground, as placed) is drawn:
## at the water surface when `at` is on a pond's or stream's bed, so a disc,
## cloud, trap, orb, rain or strip isn't hidden under the water (WaterLevel).
## Walls (Shield Wall, Sheltering Wings, Flame Wall) and decoys stand on the
## bed, as the server has them. Drawing only: the zone's area is unchanged.
func drawn_at(p: ZoneParams, at: Vector3) -> Vector3:
	if p.wall or p.decoy:
		return at
	var terrain: Array = WaterLevel.terrain_of(world)
	return WaterLevel.lift_point(terrain[0], terrain[1], at)


## Client: while the local player holds an aimed zone ability's key to aim
## (World.held_aimed_attack) or the ability is in its windup (before its
## zone_time), a faint outline of the zone's size where it will land, from
## the same aim math as the server (aimed_target); it follows the crosshair. Only
## a preview: the server places the real one with its own aim.
func _update_marker() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var player: Player = null
	for p: Player in players.get_children():
		if p.is_local:
			player = p
	var attack: AttackParams = null
	var held_aim := false
	if player and not player.state.dead:
		var current := player.state.current_attack(player.params)
		if current and is_aimed(current) and player.state.attack_tick < current.zone_tick:
			attack = current
		else:
			var held := world.held_aimed_attack()  # its key held to aim (AimHold)
			if held and is_aimed(held):
				attack = held
				held_aim = true
	if attack == null:
		if _marker:
			_marker.visible = false
		return
	var params := ZoneParams.get_kind(attack.zone)
	if params == null:
		return
	if _marker == null or _marker_kind != attack.zone:
		if _marker:
			_marker.queue_free()
		_marker = ZoneVisual.new()
		_marker.setup_marker(params)
		add_child(_marker)
		_marker_kind = attack.zone
	var target := aimed_target(player, attack)
	_marker.global_position = drawn_at(params, _ground_below(target[0], target[1]))
	# Not attacking yet while held: the facing it will cast with is the aim's.
	_marker.rotation.y = player.last_aim_yaw if held_aim else player.state.yaw
	_marker.visible = true


## Client: as soon as there's a camera, shows one fully transparent copy of
## every zone look (one per `visual`) and of the beam look just in front of it for PREWARM_FRAMES
## frames, then removes them. Drawing them makes the GPU compile their
## materials' shaders while the world loads instead of on the first cast (a
## first Shield Wall froze the game while its shader compiled: ~0.15 s on a
## fast PC, about 1 s reported). Godot keeps compiled shaders in user://, so
## this mostly matters on a cold shader cache (new install, Godot update).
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
	_prewarm_node = Node3D.new()
	_prewarm_node.position = Vector3(0.0, 0.0, -4.0)
	_prewarm_node.scale = Vector3.ONE * 0.2
	camera.add_child(_prewarm_node)
	var looks := {}
	for p in ZoneParams.all_kinds():
		if looks.has(p.visual):
			continue
		looks[p.visual] = true
		var visual := ZoneVisual.new()
		visual.setup(p, 0.0)
		visual.update(0.0, true, 0.0)  # 0 s left: faded out, alpha 0
		_prewarm_node.add_child(visual)
	# The beam attacks' look too (BeamVisual: one shader for all its parts).
	var beam := BeamVisual.new()
	_prewarm_node.add_child(beam)
	beam.show_invisible()
	_prewarm_frames = PREWARM_FRAMES


@rpc("authority", "call_remote", "reliable")
func _receive_zone(id: int, kind: String, position_: Vector3, yaw: float, ticks_left: int,
		size: Vector2, age := 0, armed_at := -1, zone_scale := 1.0) -> void:
	var p := ZoneParams.get_kind(kind)
	if p == null or _shown.has(id):
		return
	var zone := Zone.new(p, position_, yaw, 0)
	zone.ticks_left = ticks_left
	zone.width = size.x
	zone.depth = size.y
	# A late copy (server_catch_up): how far along it is, a trap's arming, its growth.
	zone.age = age
	if armed_at >= 0:
		zone.armed_at = armed_at
	zone.scale = zone_scale
	var visual := ZoneVisual.new()
	visual.setup(p, yaw, size)
	add_child(visual)
	visual.global_position = drawn_at(p, position_)
	if p.visual in SLOPE_LOOKS and world.map and world.map.terrain:
		var pose := lying_on(world.map.ground_height, visual.global_position, p.radius * zone_scale)
		visual.global_position = pose.origin
		visual.global_basis = pose.basis
	visual.scale = Vector3(zone_scale, 1.0, zone_scale)
	_shown[id] = [zone, visual]
	Sfx.zone(p, visual, age)
	_tell_caster(kind, position_, age)
	if world.is_verbose():
		# The --screenshot-dir frame number, to find the zone in the frames.
		print("[client] zone %s at %s size %s (frame %d)" % [kind, position_, size,
				Time.get_ticks_msec() / 250])


## Client: an enemy's own zone cast (an [enemy] caster's kind in
## CASTER_KINDS) lands at its feet; the zone doesn't say who cast it, so the
## nearest enemy of that kind within CASTER_REACH m is told (its look may show
## the cast). `age` is in ticks (a late copy arrives part-way through).
func _tell_caster(kind: String, at: Vector3, age: int) -> void:
	if not CASTER_KINDS.has(kind):
		return
	var nearest: Enemy = null
	var best: float = CASTER_REACH_AT_TARGET.get(kind, CASTER_REACH)
	for node in world.enemy_nodes():
		var enemy := node as Enemy
		if enemy == null or enemy.kind != CASTER_KINDS[kind] or enemy.dead:
			continue
		var d := Vector2(enemy.global_position.x - at.x, enemy.global_position.z - at.z).length()
		if d < best:
			best = d
			nearest = enemy
	if nearest:
		nearest.zone_cast_seen(kind, float(age) / Engine.physics_ticks_per_second, at)


@rpc("authority", "call_remote", "reliable")
func _receive_zone_moved(id: int, to: Vector3) -> void:
	if _shown.has(id):
		(_shown[id][0] as Zone).position = to
		(_shown[id][1] as ZoneVisual).global_position = drawn_at(
				(_shown[id][0] as Zone).params, to)


@rpc("authority", "call_remote", "reliable")
func _receive_zone_scaled(id: int, new_scale: float) -> void:
	if _shown.has(id):
		(_shown[id][0] as Zone).scale = new_scale
		(_shown[id][1] as ZoneVisual).scale = Vector3(new_scale, 1.0, new_scale)


@rpc("authority", "call_remote", "reliable")
func _receive_zone_triggered(id: int) -> void:
	if _shown.has(id):
		var zone: Zone = _shown[id][0]
		zone.armed_at = zone.age + maxi(1, zone.params.arm_ticks)
		Sfx.zone_triggered(zone.params.id, (_shown[id][1] as Node3D).global_position)


@rpc("authority", "call_remote", "reliable")
func _receive_zone_end(id: int) -> void:
	if _shown.has(id):
		(_shown[id][1] as Node).queue_free()
		_shown.erase(id)
