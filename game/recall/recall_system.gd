class_name RecallSystem
extends Node
## Recall to the nearest town. World adds one at World/Recall on the server and
## on every client (RPCs are matched by node path). Towns are the Marker3D
## children of World/Map/Towns (metadata/name = the town's name; ids = indices).
##
## Client: the recall key (B, InputActions "recall") sends _request_recall()
## with no arguments: the server picks the destination.
## Server: RecallRules.start_error (a town on the map, alive, the cooldown over,
## out of combat (data/recall.cfg [recall] out_of_combat), nothing else under
## way), then the walk-only lock for [recall] cast_time
## (PlayerState.start_gather: equip_left, a server event), with the owner's
## busy bar "Recalling to <town>" (LootSystem.show_busy_bar). Moving, jumping or
## dodging (CraftProgress.is_moving), being hurt, staggered, moved, defeated or
## entering combat cancels it (RecallRules.interruption; PlayerState.cancel_equip).
## When the lock runs out (Player.equip_finished) the player is moved to a point
## World.SPAWN_RADIUS m around the town nearest where it stood when it started
## (World.teleport_player: PlayerState.note_teleport, a server event, so the
## owner's prediction takes it without a correction), and the cooldown
## ([recall] cooldown) starts: kept per character id (AccountService) while
## the server runs, so logging out and in doesn't reset it; not saved.
## Server -> owner, reliable: notices (LootSystem.notify) and
## _receive_recall_ended(result: RESULT_*, town id or -1) after every request, and
## _receive_cooldown(seconds) with the cooldown left when it starts, when a
## character joins with one still running (send_cooldown, from
## World._client_ready) and when a request is refused while it runs: the HUD's
## Recall line (Hud.setup_recall, RecallRules.hud_text). Drawing only.
## Long recalls (client, drawing only): a recall from farther than
## data/recall.cfg [recall] transition_distance m from its town shows the
## RecallVeil on the recaller's screen: it rises over the last [transition]
## fade_in s of the predicted cast (the local PlayerState's equip_left with the
## recall pose), holds with the town's name once _receive_recall_ended says
## done, and fades away (at once, nameless, on a cancel or refusal). Other
## players' recalls never show it; nothing reaches the sim or the server.
## --bot-recall (with --bot; the smoke test's restart phase): the bot stands
## still once it has joined and recalls before doing anything else.

enum { RESULT_DONE, RESULT_CANCELLED, RESULT_REFUSED }

## Bot: waits this long after joining before asking (ms: the server's queued
## inputs from the join settle), and gives up after BOT_TIMEOUT_MS.
const BOT_SETTLE_MS := 300
const BOT_TIMEOUT_MS := 4000

## World/Players and World/Loot. Set by World before adding this node.
var players: Node3D
var loot: LootSystem
## World/Map/Towns (the level's markers), or null. Set by World.
var markers: Node
## Server: moves a player (World.teleport_player). Set by World.
var teleport_hook: Callable

## Town positions and names, by id.
var towns := PackedVector3Array()
var town_names := PackedStringArray()
## Each town's metadata/safe_radius (-1 = data/towns.cfg [pvp] default_radius).
var _safe_overrides := PackedFloat32Array()
var _safe_radii := PackedFloat32Array()
var _safe_version := -1
var _is_client := false
# Server
var _verbose := false
var _cast_ticks := 1
## The pose the body takes while casting (a PlayerState.GATHER_ANIMS index,
## data/recall.cfg `animation`; 0 = none), seen by everyone.
var _cast_anim := 0
var _cooldown_ticks := 0
var _out_of_combat := true
## Peer -> [town id, health at start].
var _active: Dictionary[int, Array] = {}
## Cooldown key (AccountService character id, else the peer) -> the physics tick
## the next recall may start.
var _ready_at: Dictionary[String, int] = {}
var _requests := 0
var _started := 0
var _cancelled := 0
var _done := 0
var _refused := 0
# Client
var _bot := false
var _bot_recall := false
var _bot_joined_msec := -1
var _bot_asked := false
var _bot_over := false
var _sent := 0
var _results_seen: Array[int] = [0, 0, 0]
## The last cooldown the server sent (seconds left) and when it came (msec).
var _cooldown_seconds := 0.0
var _cooldown_received_msec := 0
## The transition veil (client) and the recall it's watching: where the
## request was sent from, the town nearest there, and whether that's far
## enough for the veil; _began once the veil rose for this cast.
var veil: RecallVeil
var _cast_from := Vector3.ZERO
var _cast_town := -1
var _cast_long := false
var _began := false


func _ready() -> void:
	if markers:
		for marker in markers.get_children():
			if marker is Marker3D:
				towns.append((marker as Marker3D).global_position)
				town_names.append(str(marker.get_meta("name", marker.name)))
				_safe_overrides.append(float(marker.get_meta("safe_radius", -1.0)))
	if multiplayer.is_server():
		_verbose = LaunchArgs.has_flag("verbose")
		var tps := Engine.physics_ticks_per_second
		_cast_ticks = maxi(1, roundi(float(Tuning.get_value("recall", "recall", "cast_time")) * tps))
		_cast_anim = maxi(0, PlayerState.gather_anim_index(
				str(Tuning.get_optional("recall", "recall", "animation", ""))))
		_cooldown_ticks = maxi(0, roundi(float(Tuning.get_value("recall", "recall", "cooldown")) * tps))
		_out_of_combat = bool(Tuning.get_value("recall", "recall", "out_of_combat"))
		Net.player_left.connect(func(peer: int) -> void: _active.erase(peer))
		return
	_is_client = true
	veil = RecallVeil.new()
	veil.name = "Veil"
	add_child(veil)
	_bot = LaunchArgs.has_flag("bot")
	_bot_recall = _bot and LaunchArgs.has_flag("bot-recall")


## Each town's safe radius (TownSafety, no PvP in towns), rebuilt when the
## tuning moves.
func safe_radii() -> PackedFloat32Array:
	if _safe_version != Tuning.version:
		_safe_version = Tuning.version
		var default_radius := float(Tuning.get_optional("towns", "pvp", "default_radius", 0.0))
		_safe_radii = PackedFloat32Array()
		for override in _safe_overrides:
			_safe_radii.append(TownSafety.radius_of(override, default_radius))
	return _safe_radii


## Whether PvP is on in towns (data/towns.cfg [pvp] pvp_in_towns).
func pvp_in_towns() -> bool:
	return bool(Tuning.get_optional("towns", "pvp", "pvp_in_towns", true))


## The town whose safe area holds `pos` (-1 = none, or PvP is on in towns).
func safe_town_at(pos: Vector3) -> int:
	if pvp_in_towns():
		return -1
	return TownSafety.town_at(pos, towns, safe_radii())


func _physics_process(_delta: float) -> void:
	if _is_client:
		_watch_cast()
		return
	for peer: int in _active.keys():
		var player := players.get_node_or_null(str(peer)) as Player
		if player == null:
			_active.erase(peer)
			continue
		var reason := RecallRules.interruption(player.state, player.health, _active[peer][1],
				player.last_move, player.last_buttons, _out_of_combat)
		if not reason.is_empty():
			_cancel(player, reason)


# --- Server ---

@rpc("any_peer", "call_remote", "reliable")
func _request_recall() -> void:
	if _is_client:
		return
	var peer := multiplayer.get_remote_sender_id()
	var player := players.get_node_or_null(str(peer)) as Player
	if player == null:
		return
	_requests += 1
	var left := RecallRules.cooldown_left(_ready_at.get(_cooldown_key(peer), 0), Engine.get_physics_frames())
	var error := RecallRules.start_error(player.state, not towns.is_empty(), left,
			Engine.physics_ticks_per_second, _active.has(peer), _out_of_combat)
	var town := RecallRules.nearest_town(towns, player.global_position)
	if error.is_empty() and not player.state.start_gather(_cast_ticks, _cast_anim):
		error = RecallRules.BUSY
	if not error.is_empty():
		_refused += 1
		loot.notify(peer, error)
		if left > 0:
			send_cooldown(peer)
		_receive_recall_ended.rpc_id(peer, RESULT_REFUSED, -1)
		if _verbose:
			print("[server] recall: %d refused (%s)" % [peer, error])
		return
	_active[peer] = [town, player.health]
	_started += 1
	loot.show_busy_bar(peer, "Recalling to %s" % town_names[town], _cast_ticks)
	if _verbose:
		print("[server] recall: %d started to %s" % [peer, town_names[town]])


## Server: stops `player`'s recall and tells the owner why (no cooldown).
func _cancel(player: Player, reason: String) -> void:
	var peer := player.peer_id
	_active.erase(peer)
	_cancelled += 1
	player.state.cancel_equip()
	loot.notify(peer, reason)
	_receive_recall_ended.rpc_id(peer, RESULT_CANCELLED, -1)
	if _verbose:
		print("[server] recall: %d interrupted (%s)" % [peer, reason])


## Server (Player.equip_finished): the cast ran out. A last check (this step's
## input could be a move, a hit could have come since the last tick's), then
## the move to the town and the cooldown.
func finish_recall(player: Player) -> void:
	var peer := player.peer_id
	if not _active.has(peer):
		return
	var active: Array = _active[peer]
	var reason := RecallRules.interruption(player.state, player.health, active[1],
			player.last_move, player.last_buttons, _out_of_combat, false)
	if not reason.is_empty():
		_cancel(player, reason)
		return
	_active.erase(peer)
	var town: int = active[0]
	teleport_hook.call(player, RecallRules.arrival(towns[town], randf() * TAU, World.SPAWN_RADIUS))
	_ready_at[_cooldown_key(peer)] = Engine.get_physics_frames() + _cooldown_ticks
	send_cooldown(peer)
	_done += 1
	# What a Recall puts out (items.cfg lost_on_recall: the Harvest Flame).
	loot.lose_items(peer, LostItems.RECALL)
	loot.notify(peer, "You recalled to %s." % town_names[town])
	_receive_recall_ended.rpc_id(peer, RESULT_DONE, town)
	print("[server] recall: %d arrived at %s" % [peer, town_names[town]])


## Server: tells `peer` how long until its Recall is ready, if it's waiting
## (a join with the cooldown still running; nothing otherwise).
func send_cooldown(peer: int) -> void:
	var left := RecallRules.cooldown_left(_ready_at.get(_cooldown_key(peer), 0), Engine.get_physics_frames())
	if left > 0:
		_receive_cooldown.rpc_id(peer, float(left) / Engine.physics_ticks_per_second)


## The cooldown's key: the peer's character (AccountService), else the peer.
func _cooldown_key(peer: int) -> String:
	var accounts := get_node_or_null("/root/Main/Accounts") as AccountService
	var character: Dictionary = accounts.character_of(peer) if accounts else {}
	return "c%d" % int(character["id"]) if character.has("id") else "p%d" % peer


func print_summary() -> void:
	print("SUMMARY recall requests=%d started=%d cancelled=%d done=%d refused=%d towns=%d" % [
			_requests, _started, _cancelled, _done, _refused, towns.size()])


# --- Client ---

func _unhandled_input(event: InputEvent) -> void:
	if not _is_client or event.is_echo() or not event.is_action_pressed(&"recall"):
		return
	if loot and loot.local_player() != null:
		request_recall()


## Client: asks the server to recall the local player to the nearest town.
func request_recall() -> void:
	_sent += 1
	var local := loot.local_player() if loot else null
	if local and not _casting(local):
		# Where the cast starts (it can't move without cancelling) and the town
		# the server will pick from there: is it a long recall?
		_cast_from = local.global_position
		_cast_town = RecallRules.nearest_town(towns, _cast_from)
		_cast_long = _cast_town >= 0 and RecallTransition.should_show(
				RecallTransition.horizontal_distance(_cast_from, towns[_cast_town]), _transition_distance())
		_began = false
	_request_recall.rpc_id(1)


## data/recall.cfg [recall] transition_distance (m; < 0 = never).
static func _transition_distance() -> float:
	return float(Tuning.get_optional("recall", "recall", "transition_distance", -1.0))


## The recall pose's GATHER_ANIMS index (0 = none: then the veil only rises
## on arrival, since a cast can't be told from crafting).
static func _recall_anim() -> int:
	return maxi(0, PlayerState.gather_anim_index(str(Tuning.get_optional("recall", "recall", "animation", ""))))


## Whether `local`'s predicted state is in a recall cast.
static func _casting(local: Player) -> bool:
	var anim := _recall_anim()
	return anim > 0 and local.state.gather_anim == anim and local.state.equip_left > 0


## Client, each physics frame: a long recall's veil starts rising over the
## cast's last [transition] fade_in s (the predicted lock), so it's full by the
## time the server moves us.
func _watch_cast() -> void:
	if not _cast_long or _began or veil == null:
		return
	var local := loot.local_player() if loot else null
	if local == null or not _casting(local):
		return
	var fade_in := float(Tuning.get_optional("recall", "transition", "fade_in", 0.4))
	if local.state.equip_left <= ceili(fade_in * Engine.physics_ticks_per_second):
		_began = true
		veil.begin()


@rpc("authority", "call_remote", "reliable")
func _receive_recall_ended(result: int, town: int) -> void:
	if result >= 0 and result < _results_seen.size():
		_results_seen[result] += 1
	_show_end(result, town)
	if _bot_recall and _bot_asked and not _bot_over:
		_bot_over = true
		if LaunchArgs.has_flag("verbose"):
			print("[client] recall ended: %s (frame %d)" % [
					["done", "cancelled", "refused"][clampi(result, 0, 2)], Time.get_ticks_msec() / 250])


## Client: the veil's part of a recall's end. Done and long: hold with the
## town's name; anything else fades a rising veil away. A refusal while our own
## cast still runs (B pressed twice) answers the second press, not the cast.
func _show_end(result: int, town: int) -> void:
	if veil == null:
		return
	var local := loot.local_player() if loot else null
	if result == RESULT_REFUSED and local and _casting(local):
		return
	if result == RESULT_DONE:
		Sfx.play("recall_arrive")
	if result == RESULT_DONE and town >= 0 and town < towns.size():
		var from := _cast_from if _cast_town >= 0 else (local.global_position if local else towns[town])
		if RecallTransition.should_show(RecallTransition.horizontal_distance(from, towns[town]),
				_transition_distance()):
			veil.arrived(town_names[town])
			if LaunchArgs.has_flag("verbose"):
				print("[client] recall transition to %s (frame %d)" % [
						town_names[town], Time.get_ticks_msec() / 250])
		else:
			veil.abort()
	else:
		veil.abort()
	_cast_town = -1
	_cast_long = false
	_began = false


## Server -> owner: the Recall cooldown has `seconds` left (the HUD counts down).
@rpc("authority", "call_remote", "reliable")
func _receive_cooldown(seconds: float) -> void:
	_cooldown_seconds = maxf(0.0, seconds)
	_cooldown_received_msec = Time.get_ticks_msec()
	if LaunchArgs.has_flag("verbose"):
		print("[client] recall cooldown %.1f s" % _cooldown_seconds)


## Client: seconds until Recall is ready (0 = ready), as the server last said.
func cooldown_seconds_left() -> float:
	return RecallRules.seconds_left(_cooldown_seconds, _cooldown_received_msec, Time.get_ticks_msec())


## Bot (--bot-recall): true until its recall is over. A gear change meanwhile
## would get it refused ("Finish what you're doing first.": LootSystem._bot_equip).
func bot_busy() -> bool:
	return _bot_recall and not _bot_over


## Bot (--bot-recall): stands still and recalls once, right after joining.
## A zero move while it waits for the answer, else null (nothing to do).
func bot_step(local: Player) -> Variant:
	if not _bot_recall or _bot_over or local == null:
		return null
	var now := Time.get_ticks_msec()
	if _bot_joined_msec < 0:
		_bot_joined_msec = now
	if now - _bot_joined_msec > BOT_TIMEOUT_MS:
		_bot_over = true
		print("[client] recall: gave up waiting")
		return null
	if not _bot_asked and now - _bot_joined_msec >= BOT_SETTLE_MS:
		_bot_asked = true
		request_recall()
		if LaunchArgs.has_flag("verbose"):
			print("[client] recalls (frame %d)" % (now / 250))
	return Vector2.ZERO


func print_client_summary() -> void:
	print("SUMMARY client=%d recall requests=%d done=%d cancelled=%d refused=%d transitions=%d transition_arrivals=%d" % [
			multiplayer.get_unique_id(), _sent, _results_seen[RESULT_DONE],
			_results_seen[RESULT_CANCELLED], _results_seen[RESULT_REFUSED],
			veil.shown if veil else 0, veil.arrivals if veil else 0])
