class_name NpcSystem
extends Node
## NPCs and dialogue over the network. World adds one at World/Npcs on the
## server and on every client (RPCs are matched by node path). The NPCs come
## from the Marker3D children of World/Map/Npcs (metadata/npc = a [npc_<id>]
## of data/npcs.cfg; facing = the marker's yaw), so every machine builds the
## same list and only the NPC's id (a String) travels. NPCs have no state, no
## collider and are never in snapshots or the sim.
##
## Client: F near an NPC (LootSystem's interact key: loot first, then an NPC
## within [talk] range and [talk] aim_angle of the crosshair, then a gathering
## node, then a station; GatherNode.interact_choice) sends _request_talk(npc
## id). The answer opens the DialoguePanel; an option button sends
## _request_option(npc id, option id). Walking out of range, defeat, Esc, F,
## Goodbye or another panel closes it (nothing is sent: the server keeps no
## open conversation beyond the options it last offered).
##
## Server: checks the talker (a player, alive, within range + range_tolerance
## of its own position, a known NPC), emits `talked`, then sends the owner
## _receive_dialogue(npc id, data) (NpcDefs.dialogue: npc, name, role, lines,
## options). _request_option is accepted only for an option offered in the last
## dialogue of that NPC (and in range, alive); it emits `option_chosen`, then
## sends the dialogue again with the option's "reply" lines if it had any
## (and options asked afresh, so a taken quest drops out). Refusals go to the
## feed (LootSystem.notify).
##
## Quest seams (set by the quest system; unset = none):
##   signal talked(peer_id, npc_id) on every accepted talk (before the reply).
##   signal option_chosen(peer_id, npc_id, option_id) on every accepted option.
##   options_hook: Callable(peer_id: int, npc_id: String) -> Array of
##     {id, text, kind ("offer"/"turn_in"/"talk"), reply (optional lines)}.
##   lines_hook: Callable(peer_id: int, npc_id: String) -> Array of lines to
##     say instead of the data's (empty = the data's).
##   title_hook: Callable(peer_id: int, npc_id: String) -> String: what the
##     conversation is about (a quest's name, over the lines; "" = nothing).
##   page_hook: Callable(peer_id: int, npc_id: String) -> Dictionary added to
##     the dialogue: "quest" and "stage" (NpcDefs.STAGE_*), and "ends" true
##     when the conversation is over (the client closes its panel).
##   send_dialogue(peer, npc_id, lines) pushes a dialogue at any time.
##   Client: mark_hook: Callable(npc_id: String) -> String (NpcDefs.MARK_*):
##     the mark over the NPC and on the maps (mark_for).

signal talked(peer_id: int, npc_id: String)
signal option_chosen(peer_id: int, npc_id: String, option_id: String)

## Bot: talks to an NPC this much inside the talk range (a fraction of it).
const BOT_REACH := 0.9
## Bot: talks again to an NPC showing a quest mark at most this often (ms).
const BOT_RETALK_MS := 5000
## Bot: most quest options it picks in one run.
const BOT_MAX_CHOICES := 16
## The prompt's colour.
const PROMPT_COLOR := NpcVisual.NAME_COLOR
## Client: seconds between two looks at which quest mark each NPC shows (every
## quest's rules are read for each, too much for every frame).
const MARKS_INTERVAL := 0.1

## World/Players and World/Loot. Set by World before adding this node.
var players: Node3D
var loot: LootSystem
## World/Map/Npcs (the level's markers), or null. Set by World.
var markers: Node
## See the header.
var options_hook: Callable
var lines_hook: Callable
var title_hook: Callable
var page_hook: Callable
var mark_hook: Callable

var defs: NpcDefs
var npcs: Array[Npc] = []
var _by_id: Dictionary[String, Npc] = {}
var _is_client := false
# Server
## Peer -> [npc id, the options last offered (clean_options' shape)].
var _offered: Dictionary[int, Array] = {}
var _talks := 0
var _options := 0
var _refused := 0
var _verbose := false
# Client
var _visuals: Dictionary[String, NpcVisual] = {}
## Seconds until the quest marks are worked out again.
var _marks_in := 0.0
var _panel: DialoguePanel
var _talks_sent := 0
var _dialogues := 0
var _options_sent := 0
## Notes to read (dialogue Dictionaries), oldest first.
var _notes: Array[Dictionary] = []
## Where the local player stood when a note opened (walking off closes it).
var _note_from := Vector3.ZERO
var _bot := false
var _bot_talked := false
var _bot_talked_at := -BOT_RETALK_MS
var _bot_choices := 0
## --dialogue-panel (screenshot checks): open on the nearest NPC with sample
## options once the local player exists (nothing is sent).
var _panel_flag := false
var _panel_flag_done := false


func _ready() -> void:
	defs = NpcDefs.current()
	for problem in defs.validate():
		push_error("NPC data: " + problem)
	_build_npcs()
	if multiplayer.is_server():
		_verbose = LaunchArgs.has_flag("verbose")
		Net.peer_left.connect(func(peer: int) -> void: _offered.erase(peer))
		return
	_is_client = true
	_bot = LaunchArgs.has_flag("bot")
	_panel_flag = LaunchArgs.has_flag("dialogue-panel")
	for npc in npcs:
		var visual := NpcVisual.new()
		add_child(visual)
		visual.global_position = npc.position
		visual.rotation.y = npc.yaw
		visual.setup(defs.get_npc(npc.id), defs.view_distance)
		_visuals[npc.id] = visual
	var layer := CanvasLayer.new()
	layer.layer = 2  # with the other panels, above the HUD
	add_child(layer)
	_panel = DialoguePanel.new()
	_panel.option_pressed.connect(choose)
	layer.add_child(_panel)


func _build_npcs() -> void:
	if markers == null:
		return
	var entries: Array = []
	for marker in markers.get_children():
		if marker is Marker3D:
			entries.append([marker.name, str(marker.get_meta("npc", "")),
					(marker as Marker3D).global_position, (marker as Marker3D).global_rotation.y])
	var built: Array = Npc.from_entries(entries, defs)
	npcs = built[0]
	for problem: String in built[1]:
		push_error(problem)
	for npc in npcs:
		_by_id[npc.id] = npc


func get_npc(npc_id: String) -> Npc:
	return _by_id.get(npc_id)


# --- Server ---

@rpc("any_peer", "call_remote", "reliable")
func _request_talk(npc_id: String) -> void:
	if _is_client:
		return
	var peer := multiplayer.get_remote_sender_id()
	var player := players.get_node_or_null(str(peer)) as Player
	if player == null:
		return
	var error := _talk_error(player, npc_id)
	if not error.is_empty():
		_refuse(peer, npc_id, error)
		return
	_talks += 1
	talked.emit(peer, npc_id)
	send_dialogue(peer, npc_id)


@rpc("any_peer", "call_remote", "reliable")
func _request_option(npc_id: String, option_id: String) -> void:
	if _is_client:
		return
	var peer := multiplayer.get_remote_sender_id()
	var player := players.get_node_or_null(str(peer)) as Player
	if player == null:
		return
	var error := _talk_error(player, npc_id)
	var option := {}
	if error.is_empty():
		var offered: Array = _offered.get(peer, ["", []])
		if offered[0] == npc_id:
			option = NpcDefs.find_option(offered[1], option_id)
		if option.is_empty():
			error = "That's no longer on offer."
	if not error.is_empty():
		_refuse(peer, npc_id, error)
		return
	_options += 1
	option_chosen.emit(peer, npc_id, option_id)
	send_dialogue(peer, npc_id, option.get("reply", PackedStringArray()))


## Why `player` can't talk to `npc_id` now; "" if it can.
func _talk_error(player: Player, npc_id: String) -> String:
	var npc := get_npc(npc_id)
	if npc == null:
		return "There's nobody to talk to there."
	var def := defs.get_npc(npc_id)
	if player.state.dead:
		return "You can't talk while defeated."
	if not npc.in_reach(player.global_position, defs.talk_range + defs.range_tolerance):
		return "Too far from %s." % def.name
	return ""


func _refuse(peer: int, npc_id: String, error: String) -> void:
	_refused += 1
	loot.notify(peer, error)
	if _verbose:
		print("[server] npcs: %d refused '%s' (%s)" % [peer, npc_id, error])


## Server: sends `peer` what `npc_id` says: `lines` (else lines_hook's, else
## the data's) and the options options_hook gives now, which are then the only
## ones _request_option accepts from that peer.
func send_dialogue(peer: int, npc_id: String, lines := PackedStringArray()) -> void:
	var def := defs.get_npc(npc_id)
	if def == null:
		return
	if lines.is_empty() and lines_hook.is_valid():
		var hooked: Variant = lines_hook.call(peer, npc_id)
		if hooked is Array or hooked is PackedStringArray:
			for line: Variant in hooked:
				lines.append(str(line))
	var options := NpcDefs.clean_options(options_hook.call(peer, npc_id)) if options_hook.is_valid() else []
	var title := str(title_hook.call(peer, npc_id)) if title_hook.is_valid() else ""
	_offered[peer] = [npc_id, options]
	var data := NpcDefs.dialogue(def, lines, options, title)
	if page_hook.is_valid():
		data.merge(page_hook.call(peer, npc_id))
	_receive_dialogue.rpc_id(peer, npc_id, data)
	if _verbose:
		print("[server] npcs: %d talks to %s (%d options)" % [peer, npc_id, options.size()])


## Server: `peer` reads something (an interactable's [note_<id>], a completed
## quest's letter): `lines` in the dialogue panel, under `title`, with nobody
## speaking. The client keeps it until a conversation under way is over.
func send_note(peer: int, title: String, lines: PackedStringArray) -> void:
	_receive_note.rpc_id(peer, title, lines)


func print_summary() -> void:
	print("SUMMARY npcs talks=%d options=%d refused=%d npcs=%d" % [_talks, _options, _refused, npcs.size()])


# --- Client ---

@rpc("authority", "call_remote", "reliable")
func _receive_dialogue(npc_id: String, data: Dictionary) -> void:
	_dialogues += 1
	if LaunchArgs.has_flag("verbose"):
		print("[client] npcs: %s says %d lines, %d options" % [npc_id, data.get("lines", []).size(),
				data.get("options", []).size()])
	if _bot:
		var pick := bot_option(data.get("options", []))
		if not pick.is_empty() and _bot_choices < BOT_MAX_CHOICES:
			_bot_choices += 1
			choose(pick, npc_id)
		return
	if get_npc(npc_id) != null and _panel:
		if bool(data.get("ends", false)):
			_panel.close_panel()
		else:
			_panel.show_dialogue(data)


@rpc("authority", "call_remote", "reliable")
func _receive_note(title: String, lines: PackedStringArray) -> void:
	if not _bot:
		_notes.append({"name": title, "lines": lines, "stage": NpcDefs.STAGE_NOTE, "options": []})


## Client: opens the oldest unread note once no conversation is open.
func _show_next_note(local: Player) -> void:
	if _notes.is_empty() or panel_open() or local.state.dead:
		return
	_note_from = local.global_position
	_panel.show_dialogue(_notes.pop_front())


func _process(delta: float) -> void:
	if not _is_client:
		return
	_marks_in -= delta
	var marks_due := _marks_in <= 0.0
	if marks_due:
		_marks_in = MARKS_INTERVAL
	for npc_id: String in _visuals:
		if marks_due:
			_visuals[npc_id].set_mark(mark_for(npc_id))
		_visuals[npc_id].talk_to(_talker_position(npc_id))
	var local := loot.local_player() if loot else null
	if local == null:
		return
	_show_next_note(local)
	if _panel_flag and not _panel_flag_done:
		_open_sample(local)
	elif _panel.visible and _should_close(local):
		close_panel()
	if _bot and not local.state.dead \
			and Time.get_ticks_msec() - _bot_talked_at >= BOT_RETALK_MS:
		var nearest := _nearest(local.global_position, defs.talk_range * BOT_REACH)
		# Once to anyone it passes, then again only to one with a quest mark.
		if not nearest.is_empty() and (not _bot_talked or mark_for(nearest) != NpcDefs.MARK_NONE):
			_bot_talked = true
			_bot_talked_at = Time.get_ticks_msec()
			request_talk(nearest)
			if LaunchArgs.has_flag("verbose"):
				print("[client] talks to %s (frame %d)" % [nearest, Time.get_ticks_msec() / 250])


## Client: where the local player stands while talking to `npc_id` (it turns to
## them), or Vector3.INF.
func _talker_position(npc_id: String) -> Vector3:
	var local := loot.local_player() if loot and panel_open() and _panel.npc_id == npc_id else null
	return local.global_position if local else Vector3.INF


## Bot: the option it picks from a dialogue's options: a hand-in first, then
## an offer; "" for none (plain talk options are left alone). Pure.
static func bot_option(options: Array) -> String:
	for kind: String in [NpcDefs.KIND_TURN_IN, NpcDefs.KIND_OFFER]:
		for option: Variant in options:
			if option is Dictionary and str(option.get("kind", "")) == kind:
				return str(option.get("id", ""))
	return ""


func _should_close(local: Player) -> bool:
	if _panel.npc_id.is_empty():  # a note
		return local.state.dead or local.global_position.distance_to(_note_from) > defs.talk_range
	var npc := get_npc(_panel.npc_id)
	return npc == null or local.state.dead or not npc.in_reach(local.global_position,
			defs.talk_range + defs.range_tolerance)


## --dialogue-panel: the nearest NPC's lines with two sample options, shown
## locally (the panel then stays open wherever the bot walks).
func _open_sample(local: Player) -> void:
	_panel_flag_done = true
	var nearest := _nearest(local.global_position, INF)
	if nearest.is_empty():
		return
	var options := NpcDefs.clean_options([
			{"id": "sample_offer", "text": "(Sample) A quest to take", "kind": NpcDefs.KIND_OFFER},
			{"id": "sample_turn_in", "text": "(Sample) A quest to hand in", "kind": NpcDefs.KIND_TURN_IN},
			{"id": "sample_talk", "text": "(Sample) Tell me about this place.", "kind": NpcDefs.KIND_TALK}])
	_panel.show_dialogue(NpcDefs.dialogue(defs.get_npc(nearest), PackedStringArray(), options))


## Client: the quest mark over `npc_id` (NpcDefs.MARK_*): mark_hook's, else none.
func mark_for(npc_id: String) -> String:
	if not mark_hook.is_valid():
		return NpcDefs.MARK_NONE
	var mark := str(mark_hook.call(npc_id))
	return mark if mark in NpcDefs.MARKS else NpcDefs.MARK_NONE


## Client: the NPC F would talk to for `local` (in range, near the crosshair), or "".
func target_npc(local: Player) -> String:
	if local == null or local.state.dead:
		return ""
	var ray := local.aim_ray()
	return Npc.pick(npcs, defs.talk_range, defs.aim_angle, local.global_position, ray.origin, ray.direction)


## Client: "[F] Talk to Maera Dawnplume" for the NPC F would talk to, or "".
func prompt_text(local: Player) -> String:
	if panel_open():
		return ""
	var npc_id := target_npc(local)
	if npc_id.is_empty():
		return ""
	return "[%s] Talk to %s" % [InputActions.key_label(&"pickup"), defs.get_npc(npc_id).name]


func panel_open() -> bool:
	return _panel != null and _panel.visible


## Client: F while the panel is open: on to the next line, or at the last one
## close it.
func advance_panel() -> void:
	if _panel and not _panel.advance():
		_panel.close_panel()


func close_panel() -> void:
	if _panel:
		_panel.close_panel()


func request_talk(npc_id: String) -> void:
	_talks_sent += 1
	_request_talk.rpc_id(1, npc_id)


## Client: asks for option `option_id` of the NPC whose dialogue is shown
## (`npc_id`, else the panel's).
func choose(option_id: String, npc_id: String = "") -> void:
	if npc_id.is_empty():
		npc_id = _panel.npc_id if _panel else ""
	if npc_id.is_empty() or option_id.begins_with("sample_"):
		return
	_options_sent += 1
	_request_option.rpc_id(1, npc_id, option_id)


## The NPC nearest `from` within `within` m (horizontally), or "".
func _nearest(from: Vector3, within: float) -> String:
	var best := ""
	var best_distance := within
	for npc in npcs:
		var distance := Vector2(npc.position.x - from.x, npc.position.z - from.z).length()
		if distance <= best_distance:
			best_distance = distance
			best = npc.id
	return best


func print_client_summary() -> void:
	print("SUMMARY client=%d npcs talks_sent=%d dialogues=%d options_sent=%d" % [
			multiplayer.get_unique_id(), _talks_sent, _dialogues, _options_sent])
