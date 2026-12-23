class_name JournalSystem
extends Node
## World/Journal, on the server and every client (RPCs match by node path):
## places to discover, lore pages and first-time bonuses (data/journal.cfg,
## JournalDefs). Each pays its character XP once per character.
##
## Server: each player's Journal (saved inside the character's progression, see
## CharacterSave; save_changed marks it). Finds come only from what the server
## sees: a living player's own position inside a place (every [rules]
## check_interval s), a finished read (World/Interact runs a page like a quest
## interactable: the walk-only lock, its cancels; on_read), a kill they have
## credit for, a gather or skin, a craft. XP goes through World/Progression's
## grant (its feed line and level-ups).
##
## Server -> owner, reliable: _receive_journal(Journal.to_dict()) on join and
## after every find, then _receive_found(category, id, xp). Clients send
## nothing here. Never in snapshots or PlayerState.
##
## Client: `local` (the owner's copy; local_changed), the pages standing on the
## map (PageVisual), a feed line per first, the "Discovered" banner and the
## journal panel (H), which opens on a page as it's read.

const COLOR := Color(0.72, 0.86, 1.0)

## Server: `peer`'s journal changed (World/Saves marks it for saving).
signal save_changed(peer: int)
## Client: `local` was replaced.
signal local_changed
## Client: the local player found something (the banner and the panel).
signal found(category: String, id: String, xp: int)

## Set by World before it's added.
var players: Node
var progression: ProgressionSystem
var map: GameMap

var defs: JournalDefs
var places: Array[JournalDefs.Entry] = []
var pages: Array[JournalDefs.Entry] = []
var _is_client := false
# Server
var _journals: Dictionary[int, Journal] = {}
var _timer := 0.0
var _finds: Dictionary[String, int] = {}
var _xp := 0
# Client
var local := Journal.new()
var _visuals: Dictionary[String, PageVisual] = {}
var _found_seen := 0


func _ready() -> void:
	defs = JournalDefs.current()
	_is_client = not multiplayer.is_server()
	for category in JournalDefs.CATEGORIES:
		_finds[category] = 0
	if map:
		places = JournalDefs.on_map(defs.places, map.map_id)
		pages = JournalDefs.on_map(defs.pages, map.map_id)
	if not _is_client:
		Net.player_left.connect(func(peer: int) -> void: _journals.erase(peer))
		return
	if DisplayServer.get_name() == "headless":
		return
	for page in pages:
		var visual := PageVisual.new()
		add_child(visual)
		visual.setup(position_of(page), defs.view_distance)
		_visuals[page.id] = visual


## Where a page stands on the ground.
func position_of(page: JournalDefs.Entry) -> Vector3:
	return Vector3(page.at.x, map.ground_height(page.at.x, page.at.y) if map else 0.0, page.at.y)


## The pages as World/Interact's objects (QuestInteractable.from_entries), after
## the map's own; their ids carry PAGE_PREFIX so none can meet a marker's.
func interactables() -> Array[QuestInteractable]:
	var out: Array[QuestInteractable] = []
	for page in pages:
		out.append(QuestInteractable.new(JournalDefs.PAGE_PREFIX + page.id, position_of(page),
				page.name, "Read", defs.read_time))
	return out


## Those of interactables() a player with `journal` hasn't read.
func unread_ids(journal: Journal) -> PackedStringArray:
	var out := PackedStringArray()
	if journal:
		for id in journal.unread(pages):
			out.append(JournalDefs.PAGE_PREFIX + id)
	return out


# --- Server ---

func add_player(peer: int, save: CharacterSave = null) -> void:
	_journals[peer] = save.make_journal() if save else Journal.new()
	if Net.is_peer_connected(peer):
		_receive_journal.rpc_id(peer, _journals[peer].to_dict())


## A player's journal, or null (saving, World/Interact).
func journal_of(peer: int) -> Journal:
	return _journals.get(peer)


func _physics_process(delta: float) -> void:
	if _is_client or places.is_empty():
		return
	_timer += delta
	if _timer < defs.check_interval:
		return
	_timer = 0.0
	for peer: int in _journals.keys():
		var player := players.get_node_or_null(str(peer)) as Player
		if player == null or player.state.dead:
			continue
		var at := Vector2(player.global_position.x, player.global_position.z)
		for place in _journals[peer].new_places_at(places, at):
			_find(peer, JournalDefs.PLACES, place.id)


## World/Interact: `peer` finished using object `object_id`: a page counts as read.
func on_read(peer: int, object_id: String) -> void:
	if object_id.begins_with(JournalDefs.PAGE_PREFIX):
		_find(peer, JournalDefs.PAGES, object_id.trim_prefix(JournalDefs.PAGE_PREFIX))


## An enemy that gives rewards died: a first for everyone with kill credit.
func on_enemy_killed(enemy: Enemy) -> void:
	for peer: int in enemy.damaged_by:
		_find(peer, JournalDefs.KILLS, enemy.kind)


## World/Gathering's `gathered` (a skinned body's kind is its enemy kind).
func on_gathered(peer: int, _skill: String, node_kind: String, _amount: int) -> void:
	_find(peer, JournalDefs.GATHERS, node_kind)


## World/Crafting's `crafted`. A recipe that only exists during a quest pays nothing.
func on_crafted(peer: int, recipe_id: String, made: int) -> void:
	var recipe := RecipeDefs.current().get_recipe(recipe_id)
	if made > 0 and recipe and recipe.quest.is_empty():
		_find(peer, JournalDefs.CRAFTS, recipe_id, recipe.gear_tier(ItemDatabase.current()))


## Marks a find and pays it, the first time only.
func _find(peer: int, category: String, id: String, craft_tier := 0) -> void:
	var journal: Journal = _journals.get(peer)
	var xp := defs.xp_for(category, id, craft_tier)
	if _is_client or journal == null or xp <= 0 or not journal.add(category, id):
		return
	_finds[category] += 1
	_xp += xp
	save_changed.emit(peer)
	if Net.is_peer_connected(peer):
		_receive_journal.rpc_id(peer, journal.to_dict())
		_receive_found.rpc_id(peer, category, id, xp)
	progression.grant(peer, xp, {} as Dictionary[String, int])


func print_summary() -> void:
	var parts := PackedStringArray()
	for category in JournalDefs.CATEGORIES:
		parts.append("%s=%d" % [category, _finds[category]])
	print("SUMMARY journal %s xp=%d places_on_map=%d pages_on_map=%d" % [" ".join(parts), _xp,
			places.size(), pages.size()])


# --- Client ---

@rpc("authority", "call_remote", "reliable")
func _receive_journal(data: Dictionary) -> void:
	local = Journal.from_dict(data)
	for id: String in _visuals:
		_visuals[id].set_read(local.has(JournalDefs.PAGES, id))
	local_changed.emit()


@rpc("authority", "call_remote", "reliable")
func _receive_found(category: String, id: String, xp: int) -> void:
	_found_seen += 1
	found.emit(category, id, xp)
	if category == JournalDefs.PLACES or category == JournalDefs.PAGES:
		return  # the banner, or the page itself
	var feed := _feed()
	if feed:
		feed.add_feed_line(first_line(category, id), COLOR)


## "First Husk defeated" / "First Gloomsteel Vein gathered" / "First Iron Spear made".
static func first_line(category: String, id: String) -> String:
	var ends := {JournalDefs.KILLS: "defeated", JournalDefs.GATHERS: "gathered",
			JournalDefs.CRAFTS: "made"}
	var end: String = ends.get(category, "found")
	if category == JournalDefs.GATHERS and FishingRules.current().has_fish(id):
		end = "caught"
	return "First %s %s" % [entry_name(category, id), end]


## The shown name of any entry.
static func entry_name(category: String, id: String) -> String:
	match category:
		JournalDefs.PLACES, JournalDefs.PAGES:
			var entry := JournalDefs.current().find(category, id)
			return entry.name if entry else id
		JournalDefs.KILLS:
			return enemy_name(id)
		JournalDefs.GATHERS:
			var node := GatherNodeParams.get_kind(id)
			if node:
				return node.name
			var item: ItemDatabase.ItemDef = ItemDatabase.current().items.get(id)
			return item.name if item else enemy_name(id)  # a fish, or a skinned body
		JournalDefs.CRAFTS:
			var recipe := RecipeDefs.current().get_recipe(id)
			return recipe.display_name(ItemDatabase.current()) if recipe else id
	return id


static func enemy_name(kind: String) -> String:
	return str(Tuning.get_optional("enemy_" + kind, "stats", "name", kind.capitalize())) \
			if Tuning.has_file("enemy_" + kind) else kind


func _feed() -> LootHud:
	var loot := get_parent().get_node_or_null(^"Loot")
	if loot:
		for child in loot.get_children():
			if child is LootHud:
				return child
	return null


func print_client_summary() -> void:
	print("SUMMARY client=%d journal found=%d" % [multiplayer.get_unique_id(), _found_seen])
