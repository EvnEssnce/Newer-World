class_name MapSource
extends RefCounted
## What the minimap and the full map (M) show, read from this client's World
## (client only; nothing is sent or asked for). Fixed for the map: gather
## nodes (their state comes from World/Gathering's copy), stations and
## regions. Live: where the tracked quests send you (QuestTargets), party
## members anywhere, and (the minimap) the players and enemies this client
## has, i.e. those in its view radius (interest management).

## Milliseconds between looking up the quest targets again (both maps draw
## every frame).
const TARGETS_REFRESH_MS := 250

## The map's name ("Ashvale").
var map_name := ""
## World/Gathering's nodes (GatherNode: position, kind, is_available()).
var nodes: Array[GatherNode] = []
## Each node's look (ore, wood, fiber), by node index.
var node_visuals := PackedStringArray()
## Each node's material tier (1-3; data/gathering.cfg `tier`), by node index.
var node_tiers := PackedInt32Array()
## [Vector2 x/z, name] per crafting station.
var stations: Array[Array] = []
## The map's regions (data/regions.cfg; none on a map without any).
var regions := RegionRules.new()
## Meters: the view radius (network.cfg [interest] enter_radius).
var view_radius := 60.0

var _world: World
var _players: Node
var _enemies: Node
## The places quests can send you to.
var _places := QuestTargets.Places.new()
var _max_quests := 3
var _targets: Array[QuestTargets.Target] = []
var _targets_msec := -TARGETS_REFRESH_MS


func setup(world: World) -> void:
	_world = world
	_players = world.get_node("Players")
	_enemies = world.get_node("Enemies")
	view_radius = float(Tuning.get_value("network", "interest", "enter_radius"))
	map_name = GameMap.current_id().capitalize()
	if world.gathering:
		nodes = world.gathering.nodes
		for node in nodes:
			var params := GatherNodeParams.get_kind(node.kind)
			node_visuals.append(params.visual if params else node.kind)
			node_tiers.append(params.tier if params else 1)
			_places.nodes.append({"pos": xz(node.position), "kind": node.kind,
					"skill": params.tradeskill if params else "", "available": true})
	if world.crafting:
		var defs := RecipeDefs.current()
		for station in world.crafting.stations:
			var def: RecipeDefs.StationDef = defs.stations.get(station.kind)
			stations.append([xz(station.position), def.name if def else station.kind.capitalize()])
			_places.stations.append(xz(station.position))
	if world.npcs:
		for npc in world.npcs.npcs:
			_places.npcs[npc.id] = xz(npc.position)
	if world.interact:
		for object in world.interact.objects:
			_places.objects[object.id] = xz(object.position)
		_places.sources = QuestInteractable.Settings.from_tuning().sources
	_places.held = func(item_id: String) -> int: return Inventory.count_in(world.loot.inventory, item_id)
	_max_quests = int(Tuning.get_value("hud", "quest_tracker", "max_quests"))
	var map := world.map
	if map == null:
		return
	regions = map.regions()
	_places.region_of = regions.region_at
	_places.merge = float(Tuning.get_value("minimap", "quest_targets", "spawn_merge"))
	for marker in map.markers("EnemySpawns"):
		_places.spawns.append({"pos": xz(marker.global_position), "kind": String(marker.get_meta("kind", "")),
				"camp": String(marker.get_meta("camp", "")), "marker": String(marker.name)})
	for kind in Skinning.skinnable_kinds():
		_places.skinnable[kind] = Skinning.params_for(kind).tradeskill


## The gathering level node `i` needs when it's above yours (its icon is
## greyed with this number), else 0.
func node_locked_level(i: int) -> int:
	return _world.gathering.locked_level(i) if _world and _world.gathering else 0


## Where the quests the tracker shows (ticked in the quest log, up to its
## max_quests) send you now (QuestTargets), looked up a few times a second.
func quest_targets() -> Array[QuestTargets.Target]:
	var now := Time.get_ticks_msec()
	if now - _targets_msec < TARGETS_REFRESH_MS:
		return _targets
	_targets_msec = now
	_targets = []
	var local := local_player()
	if local == null or _world.quests == null or _world.quests.local == null:
		return _targets
	for i in nodes.size():
		_places.nodes[i]["available"] = nodes[i].is_available()
	var rules := _world.quests.local
	_targets = QuestTargets.find(rules, QuestLogView.tracked_ids(rules,
			PlayerSettings.current().untracked_quests, _max_quests), _places, xz(local.global_position))
	return _targets


## Quest `id`'s name.
func quest_name(id: String) -> String:
	return QuestDefs.current().get_quest(id).name


## The sense points (x, z) of this client's open quest objectives
## (QuestRules.sense_points on its own quest copy; none before it arrives).
func sense_points() -> PackedVector2Array:
	if _world == null or _world.quests == null or _world.quests.local == null:
		return PackedVector2Array()
	return _world.quests.local.sense_points()


static func xz(position: Vector3) -> Vector2:
	return Vector2(position.x, position.z)


## This client's own player, or null (not spawned yet).
func local_player() -> Player:
	for player: Player in _players.get_children():
		if player.is_local:
			return player
	return null


## Every other player this client has.
func other_players() -> Array[Player]:
	var out: Array[Player] = []
	for player: Player in _players.get_children():
		if not player.is_local:
			out.append(player)
	return out


## The members of this client's party, wherever they are.
func party_members() -> Array[Player]:
	var local := local_player()
	var out: Array[Player] = []
	if local:
		for player in other_players():
			if in_party(local.peer_id, player.peer_id):
				out.append(player)
	return out


## Every enemy this client has.
func enemies() -> Array[Enemy]:
	var out: Array[Enemy] = []
	for enemy: Enemy in _enemies.get_children():
		out.append(enemy)
	return out


## True if peer `peer` is in this client's party (World.are_allies).
func in_party(local_peer: int, peer: int) -> bool:
	return _world.are_allies(local_peer, peer)
