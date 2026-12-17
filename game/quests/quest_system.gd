class_name QuestSystem
extends Node
## World/Quests, on the server and every client (RPCs match by node path).
##
## Server: each player's QuestRules (the character's saved quests on join, see
## add_player; save_changed marks them for saving after any change). Only the
## server moves objectives on, from what it already sees: kills
## (on_enemy_killed, from World._damage_enemy: everyone in Enemy.damaged_by),
## gathers (on_gathered, World/Gathering's `gathered`), crafts (on_crafted,
## World/Crafting's `crafted`), reaching a place (checked every
## [rules] reach_interval s from the player's server position, only for
## players with a reach objective open), talking to an NPC (on_talked) and
## interacting with something (on_interacted); NPCs and interactables call
## those two. A quest whose last step is done completes at once: its XP and
## mastery XP (the weapon out) through World/Progression's grant, its items
## into the bag (all or none). With no room for the items it waits, ready,
## and completes as soon as the bag changes and they fit (a notice says so).
##
## Client -> server, reliable: _request_accept(quest_id) (auto quests only;
## NPC givers call accept(peer, id, npc) on the server), _request_abandon(quest_id).
## Server -> owner, reliable: _receive_quests(QuestRules.to_dict()) on join and
## after every change, _receive_line(text) for the feed ("Quest accepted: X",
## "X: Husks slain 2/3", "Quest complete: X", refusals). Never in snapshots or
## PlayerState.
##
## Client: the local player's copy (`local`) and the feed lines (LootHud's feed).
##
## NPCs (World/Npcs, `npcs`): the server sets NpcSystem.options_hook to
## QuestRules.npc_options (quests that NPC gives which the player may take now,
## and quests waiting to be handed in to it) and takes NpcSystem.option_chosen
## (an "accept:<id>" option → accept(peer, id, npc), a "complete:<id>" one →
## hand_in(peer, id, npc)) and NpcSystem.talked (on_talked: talk objectives).
## Clients set NpcSystem.mark_hook to QuestRules.npc_mark of `local` at the
## local character's level (asked every frame, so marks follow quest and
## level changes).

const QUEST_COLOR := Color(1.0, 0.78, 0.45)
const REFUSED_COLOR := Color(1.0, 0.6, 0.5)

## Server: `peer`'s quests changed (World/Saves marks it for saving).
signal save_changed(peer: int)
## Client: `local` was replaced by a new state from the server (the quest log
## and the tracker redraw).
signal local_changed

## Set by World before it's added.
var players: Node
var loot: LootSystem
var progression: ProgressionSystem
## World/Npcs (both sides), or null. Set by World before it's added.
var npcs: NpcSystem

var defs: QuestDefs
var _is_client := false

# Server
var _rules: Dictionary[int, QuestRules] = {}
## Peer -> quest ids waiting for bag room (the notice went once).
var _waiting: Dictionary[int, PackedStringArray] = {}
var _rng := RandomNumberGenerator.new()
var _reach_timer := 0.0
var _completing := false
var _accepted := 0
var _objectives_advanced := 0
var _steps_done := 0
var _completed := 0
var _abandoned := 0
var _refused := 0
var _reward_waits := 0
var _dropped_ids := 0
var _npc_accepts := 0
var _turn_ins := 0

# Client
## The local player's quests, as the server last sent them.
var local: QuestRules
var _updates_received := 0
var _lines_seen := 0
var _bot_asked := false


func _ready() -> void:
	defs = QuestDefs.current()
	if multiplayer.is_server():
		_rng.randomize()
		Net.player_left.connect(_on_peer_left)
		if npcs:
			npcs.options_hook = npc_options
			npcs.option_chosen.connect(_on_npc_option)
			npcs.talked.connect(on_talked)
		return
	_is_client = true
	local = QuestRules.new(defs)
	if npcs:
		npcs.mark_hook = npc_mark


# --- Server ---

## A player joined: their saved quests (`save`; null = none), sent to them.
func add_player(peer: int, save: CharacterSave = null) -> void:
	var dropped := PackedStringArray()
	_rules[peer] = save.make_quests(defs, dropped) if save else QuestRules.new(defs)
	if not dropped.is_empty():
		_dropped_ids += dropped.size()
		print("[server] %s: dropped saved quests no longer in data/quests.cfg: %s" % [
				save.name, ", ".join(dropped)])
	_send(peer)
	_complete_ready(peer)


## A player's quests, or null (saving). Server.
func quests_of(peer: int) -> QuestRules:
	return _rules.get(peer)


## Server: `peer` takes quest `quest_id` (`npc` = the NPC giving it, "" = a
## request with no NPC). Returns the refusal ("" = accepted); refusals reach
## the player as a feed line.
func accept(peer: int, quest_id: String, npc: String = "") -> String:
	var rules: QuestRules = _rules.get(peer)
	if rules == null:
		return "No player."
	var error := rules.accept(quest_id, _level(peer), npc)
	if not error.is_empty():
		_refused += 1
		_line(peer, error, true)
		return error
	_accepted += 1
	_changed(peer)
	_line(peer, "Quest accepted: %s" % defs.get_quest(quest_id).name)
	# A quest can be done the moment it's taken (a reach objective where you stand).
	if rules.wants(QuestDefs.REACH):
		_check_reach(peer)
	return ""


## Server: `peer` hands quest `quest_id` in to NPC `npc` (its turn_in): the
## turn-in step is done and the quest completes (or waits for bag room).
## Returns the refusal ("" = handed in).
func hand_in(peer: int, quest_id: String, npc: String) -> String:
	var rules: QuestRules = _rules.get(peer)
	if rules == null:
		return "No player."
	var moved := rules.turn_in(quest_id, npc)
	if moved.is_empty():
		_refused += 1
		var error := "That quest isn't ready to hand in here."
		_line(peer, error, true)
		return error
	_turn_ins += 1
	_apply(peer, moved)
	return ""


## Server: NpcSystem.options_hook: what `npc_id` offers `peer` now.
func npc_options(peer: int, npc_id: String) -> Array:
	var rules: QuestRules = _rules.get(peer)
	return rules.npc_options(npc_id, _level(peer)) if rules else []


## Server: NpcSystem.option_chosen: a quest offer taken or a quest handed in.
func _on_npc_option(peer: int, npc_id: String, option_id: String) -> void:
	if option_id.begins_with(QuestRules.OFFER_PREFIX):
		if accept(peer, option_id.trim_prefix(QuestRules.OFFER_PREFIX), npc_id).is_empty():
			_npc_accepts += 1
	elif option_id.begins_with(QuestRules.TURN_IN_PREFIX):
		hand_in(peer, option_id.trim_prefix(QuestRules.TURN_IN_PREFIX), npc_id)


## Server: `peer` drops quest `quest_id` (its progress is lost).
func abandon(peer: int, quest_id: String) -> bool:
	var rules: QuestRules = _rules.get(peer)
	if rules == null or not rules.abandon(quest_id):
		_refused += 1
		_line(peer, "That quest isn't under way.", true)
		return false
	_abandoned += 1
	if _waiting.has(peer):
		var at := _waiting[peer].find(quest_id)
		if at >= 0:
			_waiting[peer].remove_at(at)
	_changed(peer)
	_line(peer, "Quest abandoned: %s" % defs.get_quest(quest_id).name)
	return true


## An enemy died: everyone with kill credit (Enemy.damaged_by) counts it. Server.
func on_enemy_killed(enemy: Enemy) -> void:
	if _is_client:
		return
	for peer: int in enemy.damaged_by:
		if _rules.has(peer):
			_apply(peer, _rules[peer].on_kill(enemy.kind, enemy.camp))


## World/Gathering's `gathered`: `amount` units from a `node_kind` node of `skill`. Server.
func on_gathered(peer: int, skill: String, node_kind: String, amount: int) -> void:
	if not _is_client and _rules.has(peer):
		_apply(peer, _rules[peer].on_gather(node_kind, skill, amount))


## World/Crafting's `crafted`: `made` items of recipe `recipe_id`. Server.
func on_crafted(peer: int, recipe_id: String, made: int) -> void:
	if not _is_client and _rules.has(peer):
		_apply(peer, _rules[peer].on_craft(recipe_id, made))


## Server: `peer` talked to NPC `npc_id` (the NPC code calls this once per
## conversation). Returns whether it moved any quest on.
func on_talked(peer: int, npc_id: String) -> bool:
	if _is_client or not _rules.has(peer):
		return false
	return _apply(peer, _rules[peer].on_talk(npc_id))


## Server: `peer` interacted with `target_id` (a quest object, a body, a
## brazier...). Returns whether it moved any quest on.
func on_interacted(peer: int, target_id: String) -> bool:
	if _is_client or not _rules.has(peer):
		return false
	return _apply(peer, _rules[peer].on_interact(target_id))


## World/Loot's `save_changed` (the bag or gear changed): quests waiting for
## room try again. Server.
func on_bag_changed(peer: int) -> void:
	if not _is_client and _waiting.has(peer) and not _waiting[peer].is_empty():
		_complete_ready(peer)


func _physics_process(delta: float) -> void:
	if _is_client:
		return
	_reach_timer += delta
	if _reach_timer < defs.reach_interval:
		return
	_reach_timer = 0.0
	for peer: int in _rules:
		if _rules[peer].wants(QuestDefs.REACH):
			_check_reach(peer)


func _check_reach(peer: int) -> void:
	var player := players.get_node_or_null(str(peer)) as Player if players else null
	if player == null or player.state.dead:
		return
	_apply(peer, _rules[peer].on_reach(player.global_position.x, player.global_position.z))


## Feed lines for what moved, then completes ready quests. True if anything moved.
func _apply(peer: int, moved: Array[QuestRules.Advance]) -> bool:
	if moved.is_empty():
		return false
	for advance in moved:
		_objectives_advanced += 1
		if advance.step_done:
			_steps_done += 1
		_line(peer, "%s: %s" % [defs.get_quest(advance.quest_id).name, advance.line()])
	_changed(peer)
	_complete_ready(peer)
	return true


## Completes every ready quest of `peer` whose items fit in the bag.
func _complete_ready(peer: int) -> void:
	var rules: QuestRules = _rules.get(peer)
	if rules == null:
		return
	if _completing:
		return  # the reward's bag change calls back in; the loop below carries on
	_completing = true
	for id in rules.ready_ids():
		if not rules.is_ready(id):
			continue
		var quest := defs.get_quest(id)
		var bag := loot.bag_of(peer) if loot else null
		var items := QuestRules.reward_items(quest, ItemDatabase.current(), _rng)
		if not items.is_empty() and (bag == null or not QuestRules.put_in_bag(items, bag,
				ItemDatabase.current())):
			var waiting: PackedStringArray = _waiting.get(peer, PackedStringArray())
			if not waiting.has(id):
				waiting.append(id)
				_waiting[peer] = waiting
				_reward_waits += 1
				_line(peer, "%s: make room in your bag for the reward (%d items)." % [
						quest.name, items.size()], true)
			continue
		if _waiting.has(peer):
			var at := _waiting[peer].find(id)
			if at >= 0:
				_waiting[peer].remove_at(at)
		rules.complete(id)
		_completed += 1
		_changed(peer)
		_line(peer, "Quest complete: %s" % quest.name)
		if not items.is_empty():
			var gained := []
			for item in items:
				gained.append(item.to_dict())
			loot.bag_changed(peer, gained)
		if progression and (quest.xp > 0 or quest.mastery_xp > 0):
			var mastery: Dictionary[String, int] = {}
			var weapon := _weapon_out(peer)
			if quest.mastery_xp > 0 and not weapon.is_empty():
				mastery[weapon] = quest.mastery_xp
			progression.grant(peer, quest.xp, mastery)
	_completing = false


func _weapon_out(peer: int) -> String:
	var player := players.get_node_or_null(str(peer)) as Player if players else null
	return player.state.weapon_id() if player else ""


func _level(peer: int) -> int:
	var progress := progression.progression_of(peer) if progression else null
	return progress.level() if progress else Progression.START_LEVEL


func _changed(peer: int) -> void:
	save_changed.emit(peer)
	_send(peer)


func _send(peer: int) -> void:
	if _connected(peer):
		_receive_quests.rpc_id(peer, _rules[peer].to_dict())


func _line(peer: int, text: String, refused := false) -> void:
	if _connected(peer):
		_receive_line.rpc_id(peer, text, refused)


func _connected(peer: int) -> bool:
	return Net.is_peer_connected(peer)


func _on_peer_left(peer: int) -> void:
	_rules.erase(peer)
	_waiting.erase(peer)


## The sender, if it has quests (a player in the world); else 0.
func _sender() -> int:
	var peer := multiplayer.get_remote_sender_id()
	return peer if _rules.has(peer) else 0


@rpc("any_peer", "call_remote", "reliable")
func _request_accept(quest_id: String) -> void:
	if _is_client:
		return
	var peer := _sender()
	if peer != 0:
		accept(peer, quest_id)


@rpc("any_peer", "call_remote", "reliable")
func _request_abandon(quest_id: String) -> void:
	if _is_client:
		return
	var peer := _sender()
	if peer != 0:
		abandon(peer, quest_id)


func print_summary() -> void:
	var active := 0
	for rules in _rules.values():
		active += rules.active.size()
	print("SUMMARY quests accepted=%d objectives_advanced=%d completed=%d abandoned=%d refused=%d steps_done=%d reward_waits=%d active_now=%d dropped_ids=%d npc_accepts=%d turn_ins=%d" % [
			_accepted, _objectives_advanced, _completed, _abandoned, _refused, _steps_done,
			_reward_waits, active, _dropped_ids, _npc_accepts, _turn_ins])


# --- Client ---

## Client: NpcSystem.mark_hook: the mark over `npc_id` for the local
## character (its quests as last sent, its level).
func npc_mark(npc_id: String) -> String:
	if local == null:
		return NpcDefs.MARK_NONE
	var progress := progression.local if progression else null
	return local.npc_mark(npc_id, progress.level() if progress else Progression.START_LEVEL)


## Client: asks the server to take an auto quest.
func request_accept(quest_id: String) -> void:
	_request_accept.rpc_id(1, quest_id)


## Client: asks the server to drop a quest under way.
func request_abandon(quest_id: String) -> void:
	_request_abandon.rpc_id(1, quest_id)


@rpc("authority", "call_remote", "reliable")
func _receive_quests(data: Dictionary) -> void:
	local = QuestRules.from_dict(data, defs)
	_updates_received += 1
	local_changed.emit()
	# --bot: takes the test quests (data/testing.cfg [quests] bot_quests) once,
	# after its first state arrives (it's in the world then).
	if not _bot_asked and LaunchArgs.has_flag("bot"):
		_bot_asked = true
		for id: Variant in Tuning.get_optional("testing", "quests", "bot_quests", []):
			if not local.is_active(str(id)) and not local.is_completed(str(id)):
				request_accept(str(id))


@rpc("authority", "call_remote", "reliable")
func _receive_line(text: String, refused: bool) -> void:
	_lines_seen += 1
	var feed := _feed()
	if feed:
		feed.add_feed_line(text, REFUSED_COLOR if refused else QUEST_COLOR)
	if feed == null or LaunchArgs.has_flag("verbose"):
		print("[client] quest: %s" % text)


## The loot feed (LootHud under World/Loot).
func _feed() -> LootHud:
	var loot_node := get_parent().get_node_or_null(^"Loot")
	if loot_node == null:
		return null
	for child in loot_node.get_children():
		if child is LootHud:
			return child
	return null


func print_client_summary() -> void:
	print("SUMMARY client=%d quests updates=%d active=%d completed=%d lines_seen=%d" % [
			multiplayer.get_unique_id(), _updates_received, local.active.size(),
			local.completed.size(), _lines_seen])
