class_name MapSource
extends RefCounted
## What the minimap and the full map (M) show, read from this client's World
## (client only; nothing is sent or asked for). Fixed for the map: gather
## nodes (their state comes from World/Gathering's copy; the ones above your
## gathering level stay off both maps, `node_shown`), stations and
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
## One icon per cluster of nodes (NodeIcon); a lone node is a cluster of one.
var node_icons: Array[NodeIcon] = []
## [Vector2 x/z, name, kind] per crafting station.
var stations: Array[Array] = []
## The map's regions (data/regions.cfg; none on a map without any).
var regions := RegionRules.new()
## Meters: the view radius (network.cfg [interest] enter_radius).
var view_radius := 60.0

## Node index -> the gathering level it needs when that's above yours, else 0
## (GatheringSystem.locked_level; unset = nothing locked).
var locked_level := Callable()


## A cluster's place on the maps: its middle and its nodes' indices.
class NodeIcon:
	var pos := Vector2.ZERO
	var ids := PackedInt32Array()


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
		locked_level = world.gathering.locked_level
		for node in nodes:
			var params := GatherNodeParams.get_kind(node.kind)
			node_visuals.append(params.visual if params else node.kind)
			node_tiers.append(params.tier if params else 1)
			_places.nodes.append({"pos": xz(node.position), "kind": node.kind,
					"skill": params.tradeskill if params else "", "available": true})
		node_icons = group_nodes(nodes, float(Tuning.get_value("minimap", "nodes", "cluster_merge")))
	if world.crafting:
		var defs := RecipeDefs.current()
		for station in world.crafting.stations:
			var def: RecipeDefs.StationDef = defs.stations.get(station.kind)
			stations.append([xz(station.position), def.name if def else station.kind.capitalize(),
					station.kind])
			_places.stations.append(xz(station.position))
			_places.station_kinds.append(station.kind)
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


## True if node `i` is on the maps: only once you have its gathering level.
func node_shown(i: int) -> bool:
	return not locked_level.is_valid() or int(locked_level.call(i)) == 0


## `all` grouped into icons: nodes of one kind, each within `merge` meters of
## another of its group (0 or less: every node its own).
static func group_nodes(all: Array[GatherNode], merge: float) -> Array[NodeIcon]:
	var out: Array[NodeIcon] = []
	var taken := {}
	for i in all.size():
		if taken.has(i):
			continue
		taken[i] = true
		var icon := NodeIcon.new()
		icon.ids.append(i)
		var at := 0
		while merge > 0.0 and at < icon.ids.size():
			var from := all[icon.ids[at]]
			at += 1
			for k in range(i + 1, all.size()):
				if not taken.has(k) and all[k].kind == from.kind \
						and xz(all[k].position).distance_to(xz(from.position)) <= merge:
					taken[k] = true
					icon.ids.append(k)
		for id in icon.ids:
			icon.pos += xz(all[id].position) / icon.ids.size()
		out.append(icon)
	return out


## True if any of `icon`'s nodes has something left.
func icon_available(icon: NodeIcon) -> bool:
	for id in icon.ids:
		if nodes[id].is_available():
			return true
	return false


## True if any node of tier 2 or more is on the maps (for the legend).
func shows_tiered_nodes() -> bool:
	for i in node_tiers.size():
		if node_tiers[i] > 1 and node_shown(i):
			return true
	return false


## Where the quests the tracker shows (ticked in the quest log, up to its
## max_quests) and the main story, always (the next quest's giver while none is
## under way), send you now (QuestTargets), looked up a few times a second.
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
	_targets = QuestTargets.find(rules, QuestLogView.map_ids(rules,
			PlayerSettings.current().untracked_quests, _max_quests), _places, xz(local.global_position))
	_targets.append_array(QuestTargets.next_main(rules, _places))
	return _targets


## Quest `id`'s name, with the level it needs while yours is too low to take it.
func quest_name(id: String) -> String:
	var quest := QuestDefs.current().get_quest(id)
	if not _world.quests.local.is_active(id) and _world.quests.local_level() < quest.min_level:
		return "%s (level %d)" % [quest.name, quest.min_level]
	return quest.name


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
