class_name GatheringSystem
extends Node
## Gathering nodes over the network. World adds one at World/Gathering on the
## server and on every client (RPCs are matched by node path). The nodes come
## from the Marker3D children of World/Map/GatherNodes (metadata/kind = a
## [node_<kind>] of data/gathering.cfg), so every machine builds the same list
## (a node's id = its index) and only availability travels.
##
## Server: owns each node's charges and respawn timer (GatherNode). F next to a
## node (LootSystem's interact key: loot in reach is picked up first,
## GatherNode.interact_choice) sends _request_gather(node id); the server checks
## it (alive, in range of its own position, node available, bag room, not busy:
## PlayerState.start_gather refuses mid-attack/ability/swap/roll/gear change or
## staggered) and starts the walk-only lock (equip_left, a server event, so
## prediction stays exact). Leaving range, being hurt, staggered, moved or
## defeated cancels it (PlayerState.cancel_equip). When it runs out
## (Player.equip_finished) the resources go into the bag as stacks
## (LootSystem.give_resources), the node loses a charge, and `gathered` fires.
## Never in snapshots: reliable _receive_node_state on a change, and every
## node's state to a player as they join (_receive_all_nodes).
## Client: draws the nodes (GatherNodeVisual, tinted by tier); LootSystem shows
## the prompt (greyed with the level for a node above yours) and the progress bar.
##
## Levels: a node kind's `level` (data/gathering.cfg) is the gathering skill
## level it needs; the server refuses below it ("Needs Mining 40."). A --bot gathers once per cycle while circling (bot_move).
##
## Skinning (Skinning, pure rules): a dead enemy whose kind has [skinning] in
## its enemy file is a body every player with kill credit may skin once with F
## (on_enemy_killed, from World._damage_enemy): server -> each of them
## _receive_skinnable(enemy id, true), and false once they skinned it or it's
## gone (respawned); client -> server _request_skin(enemy id). The same lock,
## busy bar, cancels, bonus yield, time multiplier and `gathered` signal as a
## node (node kind = the enemy kind, skill = its [skinning] skill), so XP,
## character XP and quest gathers follow. In _active an enemy id (negative)
## stands where a node id (>= 0) would.
##
## Tradeskill hooks (server; set by whoever builds tradeskills):
##   signal gathered(peer_id, skill_id, node_kind, amount) after each gather.
##   time_multiplier_hook: Callable(peer_id: int, skill_id: String) -> float,
##     multiplies the node's gather time (unset = 1.0).
##   yield_bonus_hook: Callable(peer_id: int, skill_id: String) -> int, extra
##     resources per gather (unset = 0).

## Server, after every successful gather (amount = what went into the bag).
signal gathered(peer_id: int, skill_id: String, node_kind: String, amount: int)

## Client: nodes checked per frame for their near or far model (300 nodes: all
## of them about 4 times a second at 60 FPS).
const VISUALS_PER_FRAME := 20
## Bot: looks for a node this close during its circling phase (m; it brings
## the materials for its trip to the Forge, CraftingSystem.bot_trip)...
const BOT_SEARCH := 8.0
## ...until this phase (s; then it only finishes the walk to one it chose)...
const BOT_START_BY := 6.8
## ...and gives up on gathering this cycle if it hasn't asked by this phase (s:
## a 0.3 s smoke-test gather still ends before the 7.6 respec)...
const BOT_ASK_BY := 7.2
## ...and asks from within this fraction of the node's range.
const BOT_REACH := 0.6
## Bot: stands still this long after asking, until the lock shows up (ms).
const BOT_WAIT_MS := 500
## Bot: asks at most this many times a cycle (a refused ask is tried again).
const BOT_TRIES := 3
## Bot: gives up on the run's first gather (bot_first_move) after this long (s).
const BOT_FIRST_TIMEOUT := 6.0

## A locked node's prompt (below its kind's gathering level): greyed.
const LOCKED_PROMPT_COLOR := Color(0.6, 0.6, 0.62)

## World/Players and World/Loot. Set by World before adding this node.
var players: Node3D
var loot: LootSystem
## World/Tradeskills: the gatherer's level for a node's `level` (the server's
## copy of each player; a client's `local`). Set by World; unset = level 1.
var tradeskills: TradeskillSystem
## World/Map/GatherNodes (the level's markers). Set by World.
var markers: Node
## World/Enemies (the bodies to skin). Set by World.
var enemies: Node
## See the header.
var time_multiplier_hook: Callable
var yield_bonus_hook: Callable

var nodes: Array[GatherNode] = []
var _is_client := false
## Kind id -> reach (m), for GatherNode.pick.
var _reach_of := {}
## Skinnable enemy kind -> reach (m), for Skinning.pick.
var _skin_reach_of := {}
# Server
var _tick := 0
var _rng := RandomNumberGenerator.new()
## The depleted nodes, waiting to grow back.
var _empty: Array[GatherNode] = []
var _verbose := false
## Peer -> [node id, health when last checked].
var _active: Dictionary[int, Array] = {}
var _started := 0
var _gathers := 0
var _resources := 0
var _cancelled := 0
var _refused := 0
var _depleted := 0
var _respawned := 0
## Skinnable bodies by enemy id, and the skinning counters (SUMMARY gathering).
var _bodies: Dictionary[int, Skinning.Body] = {}
var _skins := 0
var _skin_started := 0
var _skin_refused := 0
var _hides := 0
var _bodies_made := 0
# Client
var _visuals: Array[GatherNodeVisual] = []
## The next one to check for its near or far model (_process).
var _next_visual := 0
var _requests := 0
var _updates_seen := 0
## Client: enemy ids of the bodies the server says we may skin.
var _skinnable: Dictionary[int, bool] = {}
var _skin_requests := 0
var _bot := false
var _bot_cycle := -1
var _bot_node := -1
var _bot_done := false
var _bot_asked_msec := -1
## Bot: the lock showed up after its last request, and requests this cycle.
var _bot_saw_lock := false
var _bot_tries := 0
## Bot (--verbose): said this cycle that no node is near.
var _bot_logged := false
## Bot: the run's first gather (bot_first_move) is over, and when it began (ms).
var _bot_first_over := false
var _bot_first_msec := -1


func _ready() -> void:
	_build_nodes()
	if multiplayer.is_server():
		_rng.randomize()
		_verbose = LaunchArgs.has_flag("verbose")
		Net.player_left.connect(_on_peer_left)
	else:
		_is_client = true
		_bot = LaunchArgs.has_flag("bot")
		for node in nodes:
			var visual := GatherNodeVisual.new()
			add_child(visual)
			visual.global_position = node.position
			visual.rotation.y = fposmod(node.position.x * 1.7 + node.position.z * 0.9, TAU)
			var params := GatherNodeParams.get_kind(node.kind)
			visual.setup(params.visual, params.tier)
			_visuals.append(visual)


func _on_peer_left(peer: int) -> void:
	_active.erase(peer)
	for body: Skinning.Body in _bodies.values():
		body.allowed.erase(peer)


func _build_nodes() -> void:
	var db := ItemDatabase.current()
	var skills := TradeskillDefs.current()
	for p in GatherNodeParams.all_kinds():
		_reach_of[p.id] = p.reach
		for problem in p.validate(db, skills):
			push_error("Gathering data: " + problem)
	for kind in Skinning.skinnable_kinds():
		var p := Skinning.params_for(kind)
		_skin_reach_of[kind] = p.reach
		for problem in p.validate(db, skills):
			push_error("Skinning data (enemy_%s.cfg [skinning]): %s" % [kind, problem])
	if markers == null:
		return
	for marker in markers.get_children():
		if not marker is Marker3D:
			continue
		var kind := str(marker.get_meta("kind", ""))
		var params := GatherNodeParams.get_kind(kind)
		if params == null:
			push_error("Gathering: marker %s has unknown kind '%s'" % [marker.name, kind])
			continue
		nodes.append(GatherNode.new(nodes.size(), kind, (marker as Marker3D).global_position, params.charges))
	_build_colliders()


## Every node kind with a collider (data/gathering.cfg collider_radius) blocks
## as a hex prism on layer 1 (players, enemies, projectiles, aiming, and the
## enemies' navmesh, baked after this), on the server and every client: the
## same shapes everywhere for prediction. Always there, depleted or not.
## Trees (animation "chop") get a body of their own: the camera passes them
## (CameraPass).
func _build_colliders() -> void:
	var body: StaticBody3D = null
	var trunks: StaticBody3D = null
	for node in nodes:
		var params := GatherNodeParams.get_kind(node.kind)
		var collider := params.collider_at(node.position)
		if collider.is_empty():
			continue
		var shape := CollisionShape3D.new()
		shape.shape = collider[0]
		shape.position = collider[1]
		if params.animation == "chop":
			if trunks == null:
				trunks = CameraPass.body("Trunks")
				add_child(trunks)
			trunks.add_child(shape)
			continue
		if body == null:
			body = StaticBody3D.new()
			body.name = "Colliders"
			add_child(body)
		body.add_child(shape)


## Client: a few nodes a frame pick their near or far model, so a map's
## hundreds of nodes don't each run a script every frame.
func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null or _visuals.is_empty():
		return
	for i in mini(VISUALS_PER_FRAME, _visuals.size()):
		_next_visual = (_next_visual + 1) % _visuals.size()
		_visuals[_next_visual].update_distance(camera.global_position)


func _physics_process(_delta: float) -> void:
	if _is_client:
		return
	_tick += 1
	for i in range(_empty.size() - 1, -1, -1):
		var node := _empty[i]
		if node.step(_tick, GatherNodeParams.get_kind(node.kind)):
			_empty.remove_at(i)
			_respawned += 1
			_broadcast_state(node)
	_prune_bodies()
	for peer: int in _active.keys():
		var player := players.get_node_or_null(str(peer)) as Player
		if player == null:
			_active.erase(peer)
			continue
		var reason := _interruption(player, _active[peer])
		if reason.is_empty():
			_active[peer][1] = player.health
			continue
		_active.erase(peer)
		_cancelled += 1
		player.state.cancel_equip()
		loot.notify_action(peer, reason)
		if _verbose:
			print("[server] gathering: %d interrupted (%s)" % [peer, reason])


# --- Server ---

## A player joined: every node's availability (1 = can be gathered).
func add_player(peer: int) -> void:
	if nodes.is_empty():
		return  # an empty byte array would arrive as no argument at all
	var states := PackedByteArray()
	for node in nodes:
		states.append(1 if node.is_available() else 0)
	_receive_all_nodes.rpc_id(peer, states)


@rpc("any_peer", "call_remote", "reliable")
func _request_gather(node_id: int) -> void:
	if _is_client:
		return
	var peer := multiplayer.get_remote_sender_id()
	var player := players.get_node_or_null(str(peer)) as Player
	if player == null:
		return
	var error := _gather_error(player, node_id)
	if error.is_empty():
		var node := nodes[node_id]
		var params := GatherNodeParams.get_kind(node.kind)
		var ticks := params.ticks_for(_time_multiplier(peer, params.tradeskill))
		var to_node := Vector2(node.position.x - player.global_position.x,
				node.position.z - player.global_position.z)
		var face := PlayerState.yaw_for_direction(to_node) if to_node.length() > 0.01 else NAN
		if player.state.start_gather(ticks, params.gather_anim(), face):
			_active[peer] = [node_id, player.health]
			_started += 1
			loot.show_busy_bar(peer, "Gathering %s" % params.name, ticks)
		else:
			error = "Finish what you're doing first."
	if not error.is_empty():
		_refused += 1
		loot.notify_action(peer, error)
		if _verbose:
			print("[server] gathering: %d refused node %d (%s)" % [peer, node_id, error])


## Why `player` can't start gathering node `node_id` now; "" if it can (the
## sim's own rules, PlayerState.start_gather, come after).
func _gather_error(player: Player, node_id: int) -> String:
	if node_id < 0 or node_id >= nodes.size():
		return "There's nothing to gather there."
	if player.state.dead:
		return "You can't gather while defeated."
	if _active.has(player.peer_id) or player.state.is_equipping():
		return "Finish what you're doing first."
	var node := nodes[node_id]
	var params := GatherNodeParams.get_kind(node.kind)
	if not node.is_available():
		return "The %s is used up." % params.name
	if not node.in_reach(player.global_position, params.reach + GatherNodeParams.range_tolerance()):
		return "Too far from the %s." % params.name
	var level_error := params.level_error(_server_level(player.peer_id, params.tradeskill),
			TradeskillDefs.current().display_name(params.tradeskill))
	if not level_error.is_empty():
		return level_error
	if loot.resource_room(player.peer_id, params.resource) <= 0:
		return "Your inventory is full."
	return ""


## "" while the gather can go on, else why it stopped.
func _interruption(player: Player, active: Array) -> String:
	if active[0] < 0:
		var body: Skinning.Body = _bodies.get(active[0])
		var kind_params := Skinning.params_for(body.kind) if body else null
		if kind_params == null:
			return "Skinning interrupted: the body is gone."
		return Skinning.interruption(body, kind_params, player.global_position,
				GatherNodeParams.range_tolerance(), player.state.dead,
				player.state.is_equipping() and player.state.can_act(), player.health < active[1])
	var node := nodes[active[0]]
	var params := GatherNodeParams.get_kind(node.kind)
	if player.state.dead or not player.state.is_equipping() or not player.state.can_act():
		return "Gathering interrupted."
	if player.health < active[1]:
		return "Gathering interrupted: you were hit."
	if not node.is_available():
		return "The %s is used up." % params.name
	if not node.in_reach(player.global_position, params.reach + GatherNodeParams.range_tolerance()):
		return "You moved away from the %s." % params.name
	return ""


## Server (Player.equip_finished): the gather time ran out. The resources go in
## the bag, the node loses a charge (depleted at 0), and `gathered` fires.
func finish_gather(player: Player) -> void:
	var peer := player.peer_id
	if not _active.has(peer):
		return
	if _active[peer][0] < 0:
		_finish_skin(player, _active[peer][0])
		return
	var node := nodes[_active[peer][0]]
	_active.erase(peer)
	var params := GatherNodeParams.get_kind(node.kind)
	if not node.is_available():
		loot.notify_action(peer, "The %s is used up." % params.name)
		return
	var amount := params.roll_yield(_rng, _yield_bonus(peer, params.tradeskill))
	var added := loot.give_resources(peer, params.resource, amount)
	if added <= 0:
		return  # bag full: the node keeps its charge
	node.take(_tick, params)
	if not node.is_available():
		_empty.append(node)
		_depleted += 1
		_broadcast_state(node)
	_gathers += 1
	_resources += added
	if _verbose:
		print("[server] gathering: %d gathered %d %s from node %d (%d left)" % [
				peer, added, params.resource, node.id, node.charges_left])
	gathered.emit(peer, params.tradeskill, node.kind, added)


## Server: a player's level in a gathering skill.
func _server_level(peer: int, skill: String) -> int:
	return tradeskills.level(peer, skill) if tradeskills else Tradeskills.START_LEVEL


func _time_multiplier(peer: int, skill: String) -> float:
	return float(time_multiplier_hook.call(peer, skill)) if time_multiplier_hook.is_valid() else 1.0


func _yield_bonus(peer: int, skill: String) -> int:
	return int(yield_bonus_hook.call(peer, skill)) if yield_bonus_hook.is_valid() else 0


func _broadcast_state(node: GatherNode) -> void:
	var peers := multiplayer.get_peers()
	for player: Player in players.get_children():
		if player.peer_id in peers:
			_receive_node_state.rpc_id(player.peer_id, node.id, node.is_available())


func print_summary() -> void:
	print("SUMMARY gathering gathers=%d resources=%d started=%d cancelled=%d refused=%d depleted=%d respawned=%d nodes=%d skins=%d skin_started=%d skin_refused=%d hides=%d bodies=%d" % [
			_gathers, _resources, _started, _cancelled, _refused, _depleted, _respawned, nodes.size(),
			_skins, _skin_started, _skin_refused, _hides, _bodies_made])


# --- Skinning (server) ---

## World._damage_enemy: `enemy` died (with rewards). If its kind can be
## skinned, its body is kept for everyone with kill credit, and they're told.
func on_enemy_killed(enemy: Enemy) -> void:
	if _is_client:
		return
	var params := Skinning.params_for(enemy.kind)
	var body := Skinning.body_for(enemy.enemy_id, enemy.kind, enemy.global_position,
			enemy.damaged_by.keys(), params)
	if body == null:
		return
	_bodies[enemy.enemy_id] = body
	_bodies_made += 1
	for peer: int in body.allowed:
		_tell_skinnable(peer, enemy.enemy_id, true)


## Bodies whose enemy came back (or went away) can't be skinned any more.
func _prune_bodies() -> void:
	if _bodies.is_empty():
		return
	for id: int in _bodies.keys():
		var enemy := enemies.get_node_or_null(str(id)) as Enemy if enemies else null
		if enemy != null and enemy.dead and not _bodies[id].allowed.is_empty():
			continue
		for peer: int in _bodies[id].allowed:
			_tell_skinnable(peer, id, false)
		_bodies.erase(id)


func _tell_skinnable(peer: int, enemy_id: int, yes: bool) -> void:
	if peer in multiplayer.get_peers():
		_receive_skinnable.rpc_id(peer, enemy_id, yes)


@rpc("any_peer", "call_remote", "reliable")
func _request_skin(enemy_id: int) -> void:
	if _is_client:
		return
	var peer := multiplayer.get_remote_sender_id()
	var player := players.get_node_or_null(str(peer)) as Player
	if player == null:
		return
	var body: Skinning.Body = _bodies.get(enemy_id)
	var params := Skinning.params_for(body.kind) if body else null
	var error := Skinning.start_error(body, params, peer, player.global_position,
			GatherNodeParams.range_tolerance(), player.state.dead,
			_active.has(peer) or player.state.is_equipping(),
			_server_level(peer, params.tradeskill) if params else 0,
			TradeskillDefs.current().display_name(params.tradeskill) if params else "",
			loot.resource_room(peer, params.resource) if params else 0)
	if error.is_empty():
		var ticks := params.ticks_for(_time_multiplier(peer, params.tradeskill))
		var to_body := Vector2(body.position.x - player.global_position.x,
				body.position.z - player.global_position.z)
		var face := PlayerState.yaw_for_direction(to_body) if to_body.length() > 0.01 else NAN
		if player.state.start_gather(ticks, params.gather_anim(), face):
			_active[peer] = [enemy_id, player.health]
			_skin_started += 1
			loot.show_busy_bar(peer, "Skinning %s" % params.name, ticks)
		else:
			error = "Finish what you're doing first."
	if not error.is_empty():
		_skin_refused += 1
		loot.notify_action(peer, error)
		if _verbose:
			print("[server] gathering: %d refused skinning %d (%s)" % [peer, enemy_id, error])


## The skinning lock ran out: the item into the bag, the body skinned for
## this player, `gathered` (node kind = the enemy kind).
func _finish_skin(player: Player, enemy_id: int) -> void:
	var peer := player.peer_id
	_active.erase(peer)
	var body: Skinning.Body = _bodies.get(enemy_id)
	var params := Skinning.params_for(body.kind) if body else null
	if params == null or not body.can_skin(peer):
		loot.notify_action(peer, "There's nothing left to skin.")
		return
	var amount := params.roll_yield(_rng, _yield_bonus(peer, params.tradeskill))
	var added := loot.give_resources(peer, params.resource, amount)
	if added <= 0:
		return  # bag full: it can be skinned again
	body.take(peer)
	_tell_skinnable(peer, enemy_id, false)
	_skins += 1
	_hides += added
	if _verbose:
		print("[server] gathering: %d skinned %d %s from enemy %d" % [peer, added, params.resource, enemy_id])
	gathered.emit(peer, params.tradeskill, body.kind, added)


# --- Client ---

@rpc("authority", "call_remote", "reliable")
func _receive_all_nodes(states: PackedByteArray) -> void:
	for i in mini(states.size(), nodes.size()):
		_set_available(i, states[i] != 0)


@rpc("authority", "call_remote", "reliable")
func _receive_node_state(node_id: int, available: bool) -> void:
	if node_id >= 0 and node_id < nodes.size():
		_updates_seen += 1
		_set_available(node_id, available)
		if not available:
			Sfx.node_emptied(nodes[node_id])


func _set_available(node_id: int, available: bool) -> void:
	nodes[node_id].charges_left = 1 if available else 0
	if node_id < _visuals.size():
		_visuals[node_id].set_available(available)


@rpc("authority", "call_remote", "reliable")
func _receive_skinnable(enemy_id: int, yes: bool) -> void:
	if yes:
		_skinnable[enemy_id] = true
	else:
		_skinnable.erase(enemy_id)


## Client: the body F would skin for `local` (one the server said we may
## skin, drawn dead, in reach, nearest the crosshair): its enemy id, or 0.
func target_body(local: Player) -> int:
	if local == null or local.state.dead or _skinnable.is_empty() or enemies == null:
		return 0
	var bodies: Array[Skinning.Body] = []
	for id: int in _skinnable:
		var enemy := enemies.get_node_or_null(str(id)) as Enemy
		if enemy != null and enemy.dead:
			var body := Skinning.Body.new(id, enemy.kind, enemy.global_position)
			bodies.append(body)
	var ray := local.aim_ray()
	return Skinning.pick(bodies, _skin_reach_of, local.global_position, ray.origin, ray.direction)


func request_skin(enemy_id: int) -> void:
	_skin_requests += 1
	_request_skin.rpc_id(1, enemy_id)


## Client: the node F would gather for `local` (in reach, nearest the
## crosshair), or -1.
func target_node(local: Player) -> int:
	if local == null or local.state.dead:
		return -1
	var ray := local.aim_ray()
	return GatherNode.pick(nodes, _reach_of, local.global_position, ray.origin, ray.direction)


## Client: "[F] Mine Rustvein Deposit" for the node F would gather, or "";
## a node above your level: "Gloomsteel Vein: needs Mining 40" (prompt_locked).
func prompt_text(local: Player) -> String:
	var node_id := target_node(local)
	if node_id < 0:
		var body_id := target_body(local)
		var enemy := enemies.get_node_or_null(str(body_id)) as Enemy if body_id != 0 else null
		var skin := Skinning.params_for(enemy.kind) if enemy else null
		if skin == null:
			return ""
		if not skin.can_gather(local_level(skin.tradeskill)):
			return "%s: needs %s %d" % [skin.name,
					TradeskillDefs.current().display_name(skin.tradeskill), skin.level]
		return "[%s] %s %s" % [InputActions.key_label(&"pickup"), skin.action, skin.name]
	var params := GatherNodeParams.get_kind(nodes[node_id].kind)
	if not params.can_gather(local_level(params.tradeskill)):
		return "%s: needs %s %d" % [params.name,
				TradeskillDefs.current().display_name(params.tradeskill), params.level]
	return "[%s] %s %s" % [InputActions.key_label(&"pickup"), params.action, params.name]


## Client: whether the node F means is above your level (its prompt is greyed).
func prompt_locked(local: Player) -> bool:
	var node_id := target_node(local)
	return node_id >= 0 and locked_level(node_id) > 0


## Client: the level node `node_id` needs when it's above yours, else 0 (the
## maps leave it out until you have it: MapSource.node_shown).
func locked_level(node_id: int) -> int:
	var params := GatherNodeParams.get_kind(nodes[node_id].kind)
	if params == null or params.can_gather(local_level(params.tradeskill)):
		return 0
	return params.level


## Client: your level in a gathering skill, as the server last sent it.
func local_level(skill: String) -> int:
	return tradeskills.local.level(skill) if tradeskills and tradeskills.local else Tradeskills.START_LEVEL


func request_gather(node_id: int) -> void:
	_requests += 1
	_request_gather.rpc_id(1, node_id)


## Bot (World._bot_input, circling phase): once a cycle, walks to an available
## node within BOT_SEARCH m and gathers it, standing still while it does.
## Returns the move to use, or null to circle as usual.
func bot_move(local: Player, phase: float, cycle: int) -> Variant:
	if cycle != _bot_cycle:
		_bot_cycle = cycle
		_bot_node = -1
		_bot_done = false
		_bot_asked_msec = -1
		_bot_saw_lock = false
		_bot_tries = 0
		_bot_logged = false
	if bot_busy(local):
		return Vector2.ZERO
	# Gathered (bot_busy set _bot_done), or refused (the server's copy was still
	# finishing a swing): ask again, at most BOT_TRIES times a cycle.
	if _bot_done or local.state.dead or phase >= BOT_ASK_BY or _bot_tries >= BOT_TRIES:
		if (phase >= BOT_ASK_BY and _bot_node >= 0 and _bot_tries == 0 and not _bot_logged
				and LaunchArgs.has_flag("verbose")):
			_bot_logged = true
			print("[client] gathering: didn't reach node %d in time (%.1f m, equipping %s, loadout %s) (frame %d)" % [
					_bot_node, local.global_position.distance_to(nodes[_bot_node].position),
					local.state.is_equipping(), local.state.can_change_loadout(), Time.get_ticks_msec() / 250])
		return null
	if _bot_node < 0 or not nodes[_bot_node].is_available():
		_bot_node = -1
		if phase >= BOT_START_BY:
			return null
		# Looked for every tick until BOT_START_BY (its circling can bring one in reach).
		_bot_node = _nearest_available(local.global_position, BOT_SEARCH)
		if _bot_node < 0:
			if not _bot_logged and LaunchArgs.has_flag("verbose"):
				_bot_logged = true
				var nearest := _nearest_available(local.global_position, INF)
				print("[client] gathering: no node within %.0f m (nearest %.1f m) (frame %d)" % [BOT_SEARCH,
						local.global_position.distance_to(nodes[nearest].position) if nearest >= 0 else -1.0,
						Time.get_ticks_msec() / 250])
			return null
	return _bot_walk_and_ask(local)


## Bot (World._bot_input, right after joining, at any phase): the run's first
## gather, from the nearest available node however far (the spawn circle is
## next to them), so the gathering check and the Forge trip never hang on a node
## being near during a circling phase. World presses nothing meanwhile. Over
## once it gathered (or was interrupted), after BOT_TRIES asks or
## BOT_FIRST_TIMEOUT s; then bot_move's once-a-cycle gathers go on as before.
## Returns the move to use, or null once it's over (or while dead).
func bot_first_move(local: Player) -> Variant:
	if _bot_first_over:
		return null
	var now := Time.get_ticks_msec()
	if _bot_first_msec < 0:
		_bot_first_msec = now
	if bot_busy(local):
		return Vector2.ZERO
	if (_bot_done or _bot_tries >= BOT_TRIES
			or now - _bot_first_msec > BOT_FIRST_TIMEOUT * 1000.0):
		_bot_first_over = true
		_bot_node = -1
		if LaunchArgs.has_flag("verbose"):
			print("[client] gathering: first gather %s (frame %d)" % [
					"done" if _bot_done else "gave up", now / 250])
		return null
	if local.state.dead:
		return null
	if _bot_node < 0 or not nodes[_bot_node].is_available():
		_bot_node = _nearest_available(local.global_position, INF)
		if _bot_node < 0:
			return null
	return _bot_walk_and_ask(local)


## Bot: walks to _bot_node and asks to gather it once within reach and free to.
func _bot_walk_and_ask(local: Player) -> Variant:
	var node := nodes[_bot_node]
	var to := node.position - local.global_position
	var flat := Vector2(to.x, to.z)
	if flat.length() > _reach_of[node.kind] * BOT_REACH:
		return flat.normalized()
	if not local.state.can_change_loadout() or local.state.is_dodging() or not local.state.can_act():
		return Vector2.ZERO  # finish the swing (or gear change) first
	_bot_asked_msec = Time.get_ticks_msec()
	_bot_saw_lock = false
	_bot_tries += 1
	request_gather(node.id)
	if LaunchArgs.has_flag("verbose"):
		# The --screenshot-dir frame number, to find the gather in the frames.
		print("[client] gathers node %d (frame %d)" % [node.id, _bot_asked_msec / 250])
	return Vector2.ZERO


## Bot: it asked for a gather and is waiting for it or gathering (crafting's
## bot leaves it alone meanwhile; World asks every tick). The ask is over once
## its lock has come and gone (gathered or interrupted: done this cycle), or
## no lock came within BOT_WAIT_MS (refused), so a later lock (a craft, a gear
## change) is never taken for the gather's.
func bot_busy(local: Player) -> bool:
	if _bot_asked_msec < 0:
		return false
	if local.state.is_equipping():
		_bot_saw_lock = true
		return true
	if _bot_saw_lock:
		_bot_asked_msec = -1
		_bot_done = true
		return false
	if Time.get_ticks_msec() - _bot_asked_msec < BOT_WAIT_MS:
		return true
	_bot_asked_msec = -1  # refused
	return false


## Bot: the nearest available node it has the level for (locked ones skipped).
func _nearest_available(from: Vector3, within: float) -> int:
	var best := -1
	var best_distance := within
	for node in nodes:
		var distance := Vector2(node.position.x - from.x, node.position.z - from.z).length()
		if node.is_available() and distance <= best_distance and locked_level(node.id) == 0:
			best_distance = distance
			best = node.id
	return best


func print_client_summary() -> void:
	var resources := 0
	for item in loot.inventory:
		var def: ItemDatabase.ItemDef = ItemDatabase.current().items.get(item.item_id)
		if def and def.is_resource():
			resources += item.count
	print("SUMMARY client=%d gathering requests=%d node_updates=%d resources_in_bag=%d skin_requests=%d" % [
			multiplayer.get_unique_id(), _requests, _updates_seen, resources, _skin_requests])
