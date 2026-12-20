class_name MapSource
extends RefCounted
## What the minimap and the full map (M) show, read from this client's World
## (client only; nothing is sent or asked for). Fixed for the map: gather
## nodes (their state comes from World/Gathering's copy), stations, NPCs
## (with their quest marks), spawn shrines and the enemy camps from the map's EnemySpawns markers. Live: the
## players and enemies this client has, i.e. those in its view radius
## (interest management) plus party members anywhere.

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
## [Vector2 x/z, name, npc id] per NPC (World/Npcs).
var npcs: Array[Array] = []
## Where players appear (x, z).
var shrines := PackedVector2Array()
## Camp marks (MinimapMath.group_camps) plus "name" (the kind's) and "gs_text".
var camps: Array[Dictionary] = []
## The map's regions (data/regions.cfg; none on a map without any).
var regions := RegionRules.new()
## Meters: the view radius (network.cfg [interest] enter_radius).
var view_radius := 60.0

var _world: World
var _players: Node
var _enemies: Node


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
	if world.crafting:
		var defs := RecipeDefs.current()
		for station in world.crafting.stations:
			var def: RecipeDefs.StationDef = defs.stations.get(station.kind)
			stations.append([xz(station.position), def.name if def else station.kind.capitalize()])
	if world.npcs:
		for npc in world.npcs.npcs:
			npcs.append([xz(npc.position), world.npcs.defs.get_npc(npc.id).name, npc.id])
	var map := world.map
	if map == null:
		return
	regions = map.regions()
	for marker in map.markers("PlayerSpawns"):
		shrines.append(xz(marker.global_position))
	var spawns: Array = []
	for marker in map.markers("EnemySpawns"):
		var kind := String(marker.get_meta("kind", ""))
		var params := EnemyParams.for_kind(kind)
		if params == null or params.stationary:
			continue  # the training dummy isn't a camp
		spawns.append({"pos": xz(marker.global_position), "kind": kind,
				"camp": String(marker.get_meta("camp", "")),
				"gear_score": _marker_gear_score(marker, params)})
	var merge := float(Tuning.get_value("minimap", "full_map", "camp_merge"))
	camps = MinimapMath.group_camps(spawns, merge)
	for camp in camps:
		var params := EnemyParams.for_kind(camp["kind"])
		camp["name"] = params.display_name
		camp["gs_text"] = MinimapMath.gear_score_text(camp)


## A camp marker's gear score: its metadata/gear_score, else its region's
## default (World.placed_gear_score's rule), else the kind's own.
func _marker_gear_score(marker: Marker3D, params: EnemyParams) -> int:
	if marker.has_meta("gear_score"):
		return int(marker.get_meta("gear_score"))
	var region_gs := regions.default_gear_score_at(marker.position)
	return region_gs if region_gs >= 0 else params.gear_score


## The gathering level node `i` needs when it's above yours (its icon is
## greyed with this number), else 0.
func node_locked_level(i: int) -> int:
	return _world.gathering.locked_level(i) if _world and _world.gathering else 0


## NPC `i`'s quest mark (NpcSystem.mark_for; "" = none).
func npc_mark(i: int) -> String:
	return _world.npcs.mark_for(npcs[i][2]) if _world and _world.npcs else ""


## The sense points (x, z) of this client's open quest objectives
## (QuestRules.sense_points on its own quest copy; none before it arrives).
func sense_points() -> PackedVector2Array:
	if _world == null or _world.quests == null or _world.quests.local == null:
		return PackedVector2Array()
	return _world.quests.local.sense_points()


## Whether any NPC shows a quest mark (the full map's legend lists "Quest").
func any_npc_mark() -> bool:
	for i in npcs.size():
		if not npc_mark(i).is_empty():
			return true
	return false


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


## Every enemy this client has.
func enemies() -> Array[Enemy]:
	var out: Array[Enemy] = []
	for enemy: Enemy in _enemies.get_children():
		out.append(enemy)
	return out


## True if peer `peer` is in this client's party (World.are_allies).
func in_party(local_peer: int, peer: int) -> bool:
	return _world.are_allies(local_peer, peer)
