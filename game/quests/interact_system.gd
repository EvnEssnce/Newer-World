class_name InteractSystem
extends Node
## Quest interactables over the network. World adds one at World/Interact on
## the server and on every client (RPCs are matched by node path). The objects
## come from the Marker3D children of World/Map/Interactables (metadata/id,
## name, optional verb and cast_time; QuestInteractable.from_entries), so every
## machine builds the same list and only an id (a String) travels. No state,
## collider, snapshot or sim field of their own.
##
## Client: F (LootSystem's interact key: loot, then an NPC, then an
## interactable, then a node, then a station; GatherNode.interact_choice) sends
## _request_interact(id) for the one QuestInteractable.pick names: within
## [rules] range and aim_angle of the crosshair, and wanted by the local quests
## as the server last sent them (QuestSystem.local, QuestRules.open_targets
## "interact"). Only then does the "[F] <verb> <name>" prompt show.
##
## Server: QuestInteractable.start_error (known, alive, range + tolerance by
## its own positions, wanted by the player's quests now, not busy, combat per
## [rules] out_of_combat), then the walk-only lock (PlayerState.start_gather:
## equip_left, a server event, the [rules] animation pose seen by everyone,
## the body turned to the object) with the owner's busy bar "<verb> <name>"
## (LootSystem.show_busy_bar). Moving, jumping, dodging, being hurt,
## staggered, moved or defeated cancels it (QuestInteractable.interruption,
## every tick and once more at the end; PlayerState.cancel_equip). When the
## lock runs out (Player.equip_finished) QuestSystem.on_interacted(peer, id)
## counts it. Refusals and cancels reach the feed (LootSystem.notify).
## SUMMARY interact requests= started= done= cancelled= refused= objects=.
## An object with a body_kind (metadata/body_kind: the fallen Husk) is also
## every dead enemy of that kind: kneeling at any of them is a use of it.
## Lore pages (World/Journal) are objects here too, after the markers' ones: a
## page is wanted until its player has read it, and a finished use goes to
## JournalSystem.on_read.
## --bot-interact (with --bot): once one of its quests wants an interactable
## within [rules] range, the bot stands still and uses it (bot_step, from
## World's bot input), once per object; `SUMMARY client=N interact sent= done=`.

## Bot: gives up on a use (and walks on) after this long (ms).
const BOT_TIMEOUT_MS := 10000

## World/Players, World/Loot and World/Quests. Set by World before adding this node.
var players: Node3D
var loot: LootSystem
var quests: QuestSystem
## World/Map/Interactables (the level's markers), or null. Set by World.
var markers: Node
## World/Enemies: bodies that count as an object (QuestInteractable.body_kind).
## Set by World.
var enemies: Node
## World/Map/EnemySpawns (QuestMarks), or null. Set by World.
var spawns: Node
## World/Defend (defend events: a finished use at an event's spot starts it),
## or null. Set by World.
var defend: DefendSystem
## World/Journal (its lore pages are read like quest objects), or null. Set by World.
var journal: JournalSystem

var settings: QuestInteractable.Settings
var objects: Array[QuestInteractable] = []
var _by_id: Dictionary[String, QuestInteractable] = {}
var _is_client := false
var _settings_version := -1
# Server
var _verbose := false
## Peer -> [interactable id, health at start].
var _active: Dictionary[int, Array] = {}
var _requests := 0
var _started := 0
var _done := 0
var _cancelled := 0
var _refused := 0
## Items source objects handed out ([source_<id>]).
var _items_given := 0
# Client
var _sent := 0
## Client: uses that ran to the end (the bot's lock seen start and run out).
var _done_seen := 0
var _bot_interact := false
## Bot: ids it has tried, the one under way ("" = none) and when it asked.
var _bot_tried := PackedStringArray()
var _bot_using := ""
var _bot_asked_msec := 0
var _bot_lock_seen := false
## Bot: a finished use waiting for the quest update that counts it.
var _bot_counting := ""


func _ready() -> void:
	_tuned()
	for problem in settings.validate():
		push_error("interactables.cfg: " + problem)
	_build_objects()
	if multiplayer.is_server():
		_verbose = LaunchArgs.has_flag("verbose")
		Net.player_left.connect(func(peer: int) -> void: _active.erase(peer))
		return
	_is_client = true
	var marks := QuestMarks.new()
	marks.name = "Marks"
	marks.interact = self
	add_child(marks)
	_bot_interact = LaunchArgs.has_flag("bot") and LaunchArgs.has_flag("bot-interact")


## The [rules] values, read again when Tuning.version moves.
func _tuned() -> QuestInteractable.Settings:
	if settings == null or _settings_version != Tuning.version:
		_settings_version = Tuning.version
		settings = QuestInteractable.Settings.from_tuning()
	return settings


func _build_objects() -> void:
	var entries: Array = []
	for marker in markers.get_children() if markers else []:
		if marker is Marker3D:
			entries.append([marker.name, str(marker.get_meta("id", "")),
					(marker as Marker3D).global_position, str(marker.get_meta("name", "")),
					str(marker.get_meta("verb", "")), float(marker.get_meta("cast_time", 0.0)),
					str(marker.get_meta("body_kind", ""))])
	var built: Array = QuestInteractable.from_entries(entries)
	objects = built[0]
	for problem: String in built[1]:
		push_error(problem)
	if journal:
		objects.append_array(journal.interactables())
	for object in objects:
		_by_id[object.id] = object


func get_object(object_id: String) -> QuestInteractable:
	return _by_id.get(object_id)


## Where the dead of `object`'s body_kind lie now (none without one).
func bodies_of(object: QuestInteractable) -> PackedVector3Array:
	var out := PackedVector3Array()
	if object == null or object.body_kind.is_empty() or enemies == null:
		return out
	for enemy: Enemy in enemies.get_children():
		if enemy.dead and enemy.kind == object.body_kind:
			out.append(enemy.global_position)
	return out


## The index of `object_id` in `objects` (the same on every machine: defend
## event enemy ids carry it), or -1.
func index_of(object_id: String) -> int:
	for i in objects.size():
		if objects[i].id == object_id:
			return i
	return -1


# --- Server ---

func _physics_process(_delta: float) -> void:
	if _is_client:
		return
	for peer: int in _active.keys():
		var player := players.get_node_or_null(str(peer)) as Player
		if player == null:
			_active.erase(peer)
			continue
		var reason := QuestInteractable.interruption(player.state, player.health, _active[peer][1],
				player.last_move, player.last_buttons, _tuned().out_of_combat)
		if not reason.is_empty():
			_cancel(player, reason)


@rpc("any_peer", "call_remote", "reliable")
func _request_interact(object_id: String) -> void:
	if _is_client:
		return
	var peer := multiplayer.get_remote_sender_id()
	var player := players.get_node_or_null(str(peer)) as Player
	if player == null:
		return
	_requests += 1
	var object := get_object(object_id)
	if object:
		object = object.nearest_place(player.global_position, bodies_of(object))
	var wanted := server_wanted(peer).has(object_id)
	var error := QuestInteractable.start_error(object, player.state, player.global_position,
			wanted, _active.has(peer), _tuned())
	if error.is_empty():
		var ticks := object.cast_ticks(settings, Engine.physics_ticks_per_second)
		var to := Vector2(object.position.x - player.global_position.x,
				object.position.z - player.global_position.z)
		var face := PlayerState.yaw_for_direction(to) if to.length() > 0.01 else NAN
		var anim := maxi(0, PlayerState.gather_anim_index(settings.animation))
		if player.state.start_gather(ticks, anim, face):
			_active[peer] = [object_id, player.health]
			_started += 1
			loot.show_busy_bar(peer, object.busy_text(settings), ticks)
			if _verbose:
				print("[server] interact: %d started '%s'" % [peer, object_id])
			return
		error = QuestInteractable.BUSY
	_refused += 1
	loot.notify(peer, error)
	if _verbose:
		print("[server] interact: %d refused '%s' (%s)" % [peer, object_id, error])


## Server: stops `player`'s use and tells the owner why.
func _cancel(player: Player, reason: String) -> void:
	var peer := player.peer_id
	_active.erase(peer)
	_cancelled += 1
	player.state.cancel_equip()
	loot.notify(peer, reason)
	if _verbose:
		print("[server] interact: %d interrupted (%s)" % [peer, reason])


## Server (Player.equip_finished): the lock ran out. A last check (this step's
## input could be a move), then the quest counts the interaction.
func finish_interact(player: Player) -> void:
	var peer := player.peer_id
	if not _active.has(peer):
		return
	var active: Array = _active[peer]
	var reason := QuestInteractable.interruption(player.state, player.health, active[1],
			player.last_move, player.last_buttons, _tuned().out_of_combat, false)
	if not reason.is_empty():
		_cancel(player, reason)
		return
	_active.erase(peer)
	_done += 1
	var object_id := str(active[0])
	# A source object hands out its item first (still wanted: none held).
	if quests and settings.sources.has(object_id) and server_wanted(peer).has(object_id):
		var item := str(settings.sources[object_id])
		quests.give_items(peer, {item: 1})
		_items_given += 1
		var text := str(settings.source_texts.get(object_id, ""))
		if not text.is_empty():
			loot.notify(peer, text)
	if quests:
		quests.on_interacted(peer, object_id)
	if settings.notes.has(object_id) and loot.npcs:
		loot.npcs.send_note(peer, settings.notes[object_id][0], settings.notes[object_id][1])
	if journal:
		journal.on_read(peer, object_id)
	# A defend event's spot: the event starts (its objective may have just opened).
	if defend:
		defend.try_start(peer, object_id)
	print("[server] interact: %d used '%s'" % [peer, object_id])


## Server: the interactable ids `peer` may use now (QuestRules.wanted_interactables:
## open interact targets, sources of items its quests want, defend spots with
## no event running), and the pages it hasn't read.
func server_wanted(peer: int) -> PackedStringArray:
	var pages := journal.unread_ids(journal.journal_of(peer)) if journal else PackedStringArray()
	var rules := quests.quests_of(peer) if quests else null
	if rules == null:
		return pages
	var bag := loot.bag_of(peer) if loot else null
	return rules.wanted_interactables(_tuned().sources, bag.count_of if bag else Callable(),
			defend.running_spots() if defend else PackedStringArray()) + pages


func print_summary() -> void:
	print("SUMMARY interact requests=%d started=%d done=%d cancelled=%d refused=%d objects=%d items_given=%d" % [
			_requests, _started, _done, _cancelled, _refused, objects.size(), _items_given])


# --- Client ---

## Client: the interactable ids the local quests want now, and the unread pages.
func wanted_ids() -> PackedStringArray:
	return quest_wanted_ids() \
			+ (journal.unread_ids(journal.local) if journal else PackedStringArray())


## Client: the interactable ids the local quests want now.
func quest_wanted_ids() -> PackedStringArray:
	if quests == null or quests.local == null:
		return PackedStringArray()
	return quests.local.wanted_interactables(_tuned().sources, _local_held,
			defend.local_running_spots() if defend else PackedStringArray())


## Client: how many of `item_id` the local bag holds (as last sent).
func _local_held(item_id: String) -> int:
	var count := 0
	if loot:
		for item: Item in loot.inventory:
			if item and item.item_id == item_id:
				count += maxi(1, item.count)
	return count


## Client: the interactable F would use for `local` (wanted, in range, near
## the crosshair), or "".
func target_object(local: Player) -> String:
	if local == null or local.state.dead or objects.is_empty():
		return ""
	var wanted := wanted_ids()
	if wanted.is_empty():
		return ""
	var ray := local.aim_ray()
	var s := _tuned()
	var places: Array[QuestInteractable] = objects.duplicate()
	for object in objects:
		if wanted.has(object.id):
			for at in bodies_of(object):
				places.append(object.moved_to(at))
	return QuestInteractable.pick(places, wanted, s.range, s.aim_angle, local.global_position,
			ray.origin, ray.direction)


## Client: "[F] Kneel at Ashvale brazier" for the one F would use, or "".
func prompt_text(local: Player) -> String:
	var object := get_object(target_object(local))
	return object.prompt(InputActions.key_label(&"pickup"), _tuned()) if object else ""


func request_interact(object_id: String) -> void:
	_sent += 1
	_request_interact.rpc_id(1, object_id)


## Bot (--bot-interact): Vector2.ZERO (stand still) while it uses a wanted
## interactable in reach, else null (World's bot input carries on).
func bot_step(local: Player) -> Variant:
	if not _bot_interact or local == null or local.state.dead:
		return null
	var now := Time.get_ticks_msec()
	if not _bot_counting.is_empty() and not wanted_ids().has(_bot_counting):
		_done_seen += 1  # the quest update that counted it came in
		_bot_counting = ""
	if not _bot_using.is_empty():
		if local.state.is_equipping():
			_bot_lock_seen = true
		elif _bot_lock_seen or now - _bot_asked_msec > BOT_TIMEOUT_MS:
			# The predicted lock runs out a little before the server's quest update.
			_bot_counting = _bot_using if _bot_lock_seen else ""
			_bot_using = ""
			return null
		return Vector2.ZERO
	if local.state.is_equipping():
		return null
	for object_id in wanted_ids():
		var object := get_object(object_id)
		if object and not _bot_tried.has(object_id) and object.in_reach(local.global_position, _tuned().range):
			_bot_tried.append(object_id)
			_bot_using = object_id
			_bot_asked_msec = now
			_bot_lock_seen = false
			request_interact(object_id)
			print("[client] interact: uses '%s'" % object_id)
			return Vector2.ZERO
	return null


func print_client_summary() -> void:
	print("SUMMARY client=%d interact sent=%d done=%d" % [multiplayer.get_unique_id(), _sent, _done_seen])
