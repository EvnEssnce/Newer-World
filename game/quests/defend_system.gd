class_name DefendSystem
extends Node
## World/Defend, on the server and every client (RPCs match by node path):
## "defend a spot" quest events (DefendEvent; data/quests.cfg [defend_<id>]).
##
## Server: a finished use of a quest interactable (InteractSystem.finish_interact
## → try_start) that is an event's `at` starts that event, if the user's quests
## have its defend objective open and none runs there (one per spot; anyone
## else with the objective open who stands inside defends it too). Every tick
## it counts the defenders inside its radius (living and defeated),
## DefendEvent.step says which waves are due and whether it's over; a wave's
## enemies appear `spawn_distance` m from the spot (World.spawn_event_enemy:
## ordinary Enemy nodes with DefendEvent.enemy_id ids, home = the spot, no
## respawn, no loot/XP/quest credit unless `rewards`), alerted on the defenders
## inside. Won: every defender inside then counts its objective
## (QuestSystem.on_defended). Won or failed, the living wave enemies leave at
## once (the dead after `corpse_time`), the defenders who took part get the
## feed line, and the objective stays open after a failure: the spot is usable
## again to restart it. Never in snapshots or PlayerState.
##
## Server -> each defender who took part, reliable: _receive_defend(event_id,
## spot_id, text) when the tracker text changes (about once a second) and
## _receive_defend_ended(event_id, result). Clients keep the text for the
## quest tracker (QuestSystem.defend_status) and which spots run (F's prompt
## leaves them out). SUMMARY defend started= won= failed_left= failed_fell=
## wave_enemies= removed= running_now=.

## A running event (server).
class Running:
	extends RefCounted
	var event: DefendEvent
	var event_id := ""
	var spot_id := ""
	var spot_index := -1
	var anchor := Vector3.ZERO
	## Peers who were inside as defenders at some point (they get its lines).
	var participants: Dictionary[int, bool] = {}
	var enemies: Array[Enemy] = []
	## Peer -> the last status text sent.
	var sent: Dictionary[int, String] = {}


## Set by World before it's added.
var players: Node
var quests: QuestSystem
var loot: LootSystem
var interact: InteractSystem
## World (spawn_event_enemy / remove_event_enemy). Server.
var world: World

var _is_client := false
var _rng := RandomNumberGenerator.new()
## Server: spot id -> Running.
var _running: Dictionary[String, Running] = {}
var _started := 0
var _won := 0
var _failed_left := 0
var _failed_fell := 0
var _wave_enemies := 0
var _removed := 0
# Client: event id -> spot id, while one runs for the local player.
var _local_spots: Dictionary[String, String] = {}
var _updates_seen := 0


func _ready() -> void:
	if multiplayer.is_server():
		_rng.randomize()
		return
	_is_client = true


# --- Server ---

## Server: the spot ids with an event running (InteractSystem leaves them out
## of what a player may use).
func running_spots() -> PackedStringArray:
	return PackedStringArray(_running.keys())


## Server: `peer` finished using interactable `object_id`: starts the defend
## event there if its quests have one open for that spot and none runs.
func try_start(peer: int, object_id: String) -> void:
	if _is_client or _running.has(object_id) or quests == null:
		return
	var rules := quests.quests_of(peer)
	if rules == null:
		return
	var event_id := ""
	for open_id in rules.open_targets(QuestDefs.DEFEND):
		var d: DefendEvent.Def = quests.defs.defends.get(open_id)
		if d and d.at == object_id:
			event_id = open_id
			break
	var object := interact.get_object(object_id) if interact else null
	if event_id.is_empty() or object == null:
		return
	var run := Running.new()
	run.event = DefendEvent.new(quests.defs.defends[event_id])
	run.event_id = event_id
	run.spot_id = object_id
	run.spot_index = interact.index_of(object_id)
	run.anchor = object.position
	run.participants[peer] = true
	_running[object_id] = run
	_started += 1
	if not run.event.def.start_text.is_empty():
		loot.notify(peer, run.event.def.start_text)
	print("[server] defend: %d started '%s' at '%s'" % [peer, event_id, object_id])


func _physics_process(_delta: float) -> void:
	if _is_client or _running.is_empty():
		return
	var tps := float(Engine.physics_ticks_per_second)
	for spot_id: String in _running.keys():
		var run := _running[spot_id]
		var alive := 0
		var dead := 0
		var inside: Array[Player] = []
		for player: Player in players.get_children():
			if not quests.defends(player.peer_id, run.event_id):
				continue
			var flat := Vector2(player.global_position.x - run.anchor.x,
					player.global_position.z - run.anchor.z)
			if flat.length() > run.event.def.radius:
				continue
			inside.append(player)
			run.participants[player.peer_id] = true
			if player.state.dead:
				dead += 1
			else:
				alive += 1
		for wave in run.event.step(alive, dead):
			_spawn_wave(run, wave, inside)
		if run.event.result != DefendEvent.RUNNING:
			_finish(run, inside)
			continue
		var text := DefendEvent.status_text(run.event.seconds_left(tps), run.event.grace_left(tps))
		for peer: int in run.participants:
			if run.sent.get(peer, "") != text and Net.is_peer_connected(peer):
				run.sent[peer] = text
				_receive_defend.rpc_id(peer, run.event_id, spot_id, text)


func _spawn_wave(run: Running, wave_index: int, inside: Array[Player]) -> void:
	var wave: DefendEvent.Wave = run.event.def.waves[wave_index]
	var offsets := DefendEvent.spawn_offsets(wave.count, run.event.def.spawn_distance, _rng.randf() * TAU)
	var targets: Array[int] = []
	for player in inside:
		if not player.state.dead:
			targets.append(player.peer_id)
	for slot in wave.count:
		var id := DefendEvent.enemy_id(run.spot_index, wave_index, slot)
		var enemy := world.spawn_event_enemy(id, wave.kind, wave.gear_score, run.anchor, offsets[slot],
				run.event.def.rewards, run.event.def.corpse_ticks, targets)
		if enemy:
			run.enemies.append(enemy)
			_wave_enemies += 1


func _finish(run: Running, inside: Array[Player]) -> void:
	_running.erase(run.spot_id)
	var d := run.event.def
	var line := ""
	match run.event.result:
		DefendEvent.WON:
			_won += 1
			line = d.won_text
			for player in inside:
				quests.on_defended(player.peer_id, run.event_id)
		DefendEvent.FAILED_LEFT:
			_failed_left += 1
			line = d.left_text
		DefendEvent.FAILED_FELL:
			_failed_fell += 1
			line = d.fell_text
	for enemy in run.enemies:
		if is_instance_valid(enemy) and enemy.is_inside_tree() and not enemy.dead:
			world.remove_event_enemy(enemy)
			_removed += 1
	for peer: int in run.participants:
		if not Net.is_peer_connected(peer):
			continue
		if not line.is_empty():
			loot.notify(peer, line)
		_receive_defend_ended.rpc_id(peer, run.event_id, run.event.result)
	print("[server] defend: '%s' at '%s' ended (%s)" % [run.event_id, run.spot_id,
			["running", "won", "failed: left", "failed: fell"][run.event.result]])


func print_summary() -> void:
	print("SUMMARY defend started=%d won=%d failed_left=%d failed_fell=%d wave_enemies=%d removed=%d running_now=%d" % [
			_started, _won, _failed_left, _failed_fell, _wave_enemies, _removed, _running.size()])


# --- Client ---

## Client: the spots with an event running for the local player.
func local_running_spots() -> PackedStringArray:
	return PackedStringArray(_local_spots.values())


@rpc("authority", "call_remote", "reliable")
func _receive_defend(event_id: String, spot_id: String, text: String) -> void:
	_updates_seen += 1
	_local_spots[event_id] = spot_id
	if quests:
		quests.defend_status[event_id] = text


@rpc("authority", "call_remote", "reliable")
func _receive_defend_ended(event_id: String, _result: int) -> void:
	_local_spots.erase(event_id)
	if quests:
		quests.defend_status.erase(event_id)


func print_client_summary() -> void:
	print("SUMMARY client=%d defend updates=%d running=%d" % [multiplayer.get_unique_id(),
			_updates_seen, _local_spots.size()])
