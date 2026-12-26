extends Node
## Level tool: grows a map's lone wood and fiber markers (World/Map/GatherNodes)
## into clusters of the same kind (SIZES), and spreads extra ore, writing
## plain Marker3D nodes into the map's scene (the game only knows markers).
##
##   Godot --headless res://tools/gather_clusters.tscn -- --map=ashvale
##       [--ore=<kind>:<region id>:<count>]... [--regrow=wood|fiber]
##       [--seed=1] [--write]
##
## --regrow rolls a new size for every cluster of that look already there and
## adds what's missing (never removes any): once, after changing its SIZES.
## Without --write it only prints what it would place. Safe to run again: a
## marker that already has company of its kind is left alone. New markers go
## last (a node's id is its index). Rules (Evan, 2026-12-21): wood stands
## among trees, fiber in the open. In a region with a ground cover a lone wood
## marker in the open, or a fiber one under trees, first moves to the nearest
## fitting spot; elsewhere forests grow around the wood markers by themselves
## (MapDecor), and only fiber moves, off the trees.
## Run the tests after it (test_gather_clusters, test_coldmarch...).

## Meters between a cluster's neighbours (min, max): room to walk between.
const WOOD_GAP := Vector2(4.5, 6.5)
const FIBER_GAP := Vector2(2.6, 4.2)
## Meters: a node of the same kind this near is a cluster mate already (as on
## the maps: data/minimap.cfg [nodes] cluster_merge).
const CLUSTER_REACH := 8.0
## Look -> cluster size -> its chance (fiber 3 to 6: Evan, 2026-12-26).
const SIZES := {
	"wood": {2: 0.25, 3: 0.45, 4: 0.3},
	"fiber": {3: 0.25, 4: 0.25, 5: 0.25, 6: 0.25},
}
## Meters to any other marker (another cluster included).
const OTHERS_GAP := 14.0
## Meters to a journal page's post.
const PAGE_GAP := 5.0
## Meters a lone marker may move to reach its kind of ground.
const MOVE_WITHIN := 130.0
## Meters between two ore nodes, at least.
const ORE_GAP := 45.0

var _map: GameMap
var _shape: TerrainShape
var _trees: Array[Vector4] = []
var _rng := RandomNumberGenerator.new()
## Every gather node: {name, kind, pos (Vector2), cluster (int)}.
var _nodes: Array[Dictionary] = []
var _keep_out: Array[Vector3] = []


func _ready() -> void:
	var map_id := LaunchArgs.get_value("map", "ashvale")
	_rng.seed = int(LaunchArgs.get_value("seed", "1"))
	_map = GameMap.instantiate_map(map_id)
	_shape = (_map.get_node("Terrain") as Terrain).shape()
	var decor := _map.get_node("Decor") as MapDecor
	decor.rebuild()
	_trees = decor.trees
	_read()
	var old := _nodes.size()
	var moved := _grow()
	var regrow := LaunchArgs.get_value("regrow", "")
	if SIZES.has(regrow):
		_regrow(regrow)
	for value in LaunchArgs.get_values("ore"):
		var parts := value.split(":")
		_add_ore(parts[0], _map.regions().by_id(parts[1]), int(parts[2]))
	var counts := {}
	for node in _nodes:
		counts[node["kind"]] = int(counts.get(node["kind"], 0)) + 1
	print("nodes %d -> %d, moved %d: %s" % [old, _nodes.size(), moved.size(), counts])
	if LaunchArgs.has_flag("write"):
		_write("res://game/maps/%s.tscn" % map_id, old, moved)
	_map.free()
	get_tree().quit()


func _read() -> void:
	for group in GameMap.MARKER_GROUPS:
		for marker in _map.markers(group):
			var p := Vector2(marker.position.x, marker.position.z)
			if group == "GatherNodes":
				_nodes.append({"name": String(marker.name), "kind": String(marker.get_meta("kind")), "pos": p,
						"cluster": _nodes.size()})
			else:
				_keep_out.append(Vector3(p.x, p.y, OTHERS_GAP))
	for prop: Node in _map.get_node(GameMap.PROPS).get_children():
		if prop is Node3D:
			var at := (prop as Node3D).position
			var radius := float(prop.get_meta("clearance", 5.0)) + 2.0
			if prop is Palisade:
				radius = (prop as Palisade).radius + 8.0
			_keep_out.append(Vector3(at.x, at.z, radius))
	for page in JournalDefs.on_map(JournalDefs.from_tuning().pages, LaunchArgs.get_value("map", "ashvale")):
		_keep_out.append(Vector3(page.at.x, page.at.y, PAGE_GAP))


func _look(kind: String) -> String:
	return GatherNodeParams.get_kind(kind).visual


## Clusters every lone wood and fiber marker; returns the moved ones' indices.
func _grow() -> Array[int]:
	var moved: Array[int] = []
	for i in _nodes.size():
		var node := _nodes[i]
		var look := _look(node["kind"])
		if look == "ore" or _company(i):
			continue
		if not _fits(node["kind"], node["pos"]):
			var to := _nearest_fit(i)
			if to == Vector2.INF:
				print("no better ground near %s at %s" % [node["name"], node["pos"]])
			else:
				print("%s moves %s -> %s" % [node["name"], node["pos"], to])
				node["pos"] = to
				moved.append(i)
		var members: Array[Vector2] = [node["pos"]]
		_fill(i, members)
	return moved


## Rolls a size for every cluster of `look` nodes and adds what it lacks.
func _regrow(look: String) -> void:
	for i in _nodes.size():
		if _look(_nodes[i]["kind"]) != look or int(_nodes[i]["cluster"]) != i:
			continue
		var members: Array[Vector2] = [_nodes[i]["pos"]]
		var grew := true
		while grew:
			grew = false
			for k in _nodes.size():
				var p: Vector2 = _nodes[k]["pos"]
				if _nodes[k]["kind"] != _nodes[i]["kind"] or members.has(p):
					continue
				if members.any(func(q: Vector2) -> bool: return p.distance_to(q) <= CLUSTER_REACH):
					members.append(p)
					_nodes[k]["cluster"] = i
					grew = true
		_fill(i, members)


## Adds nodes round `members`, the cluster of node `i`, up to a rolled size.
func _fill(i: int, members: Array[Vector2]) -> void:
	var node := _nodes[i]
	var look := _look(node["kind"])
	var gap: Vector2 = WOOD_GAP if look == "wood" else FIBER_GAP
	var sizes: Dictionary = SIZES[look]
	var want: int = sizes.keys()[_rng.rand_weighted(PackedFloat32Array(sizes.values()))]
	var tries := 400
	while members.size() < want and tries > 0:
		tries -= 1
		var from := members[_rng.randi_range(0, members.size() - 1)]
		var p := (from + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(gap.x, gap.y)).snapped(Vector2(0.5, 0.5))
		var free := _open_ground(p, i) and _fits(node["kind"], p) \
				and _map.regions().region_at(p) == _map.regions().region_at(node["pos"])
		for q in members:
			free = free and p.distance_to(q) >= gap.x
		if free:
			members.append(p)
			_nodes.append({"name": "", "kind": node["kind"], "pos": p, "cluster": i})
	if members.size() < want:
		print("%s at %s: only %d of %d fit" % [node["name"], node["pos"], members.size(), want])


func _company(i: int) -> bool:
	for k in _nodes.size():
		if k != i and _nodes[k]["kind"] == _nodes[i]["kind"] \
				and (_nodes[k]["pos"] as Vector2).distance_to(_nodes[i]["pos"]) <= CLUSTER_REACH:
			return true
	return false


## Wood among trees, fiber in the open (see the header).
func _fits(kind: String, p: Vector2) -> bool:
	var region := _map.regions().region_at(p)
	var wood := _look(kind) == "wood"
	if region != null and region.cover != null:
		return (region.cover.kind_at(p.x, p.y) == GroundCover.Kind.OPEN) != wood
	if wood:
		return true
	var near := 0
	for t in _trees:
		near += 1 if Vector2(t.x, t.z).distance_to(p) < 12.0 else 0
	return near <= 3


func _nearest_fit(i: int) -> Vector2:
	var from: Vector2 = _nodes[i]["pos"]
	var region := _map.regions().region_at(from)
	var r := 4.0
	while r <= MOVE_WITHIN:
		for k in 24:
			var p := (from + Vector2.from_angle(TAU * k / 24.0) * r).snapped(Vector2.ONE)
			if _map.regions().region_at(p) != region or not _open_ground(p, i):
				continue
			# Room for its cluster on the same ground.
			var around := 0
			for d: Vector2 in [Vector2(5, 0), Vector2(-5, 0), Vector2(0, 5), Vector2(0, -5)]:
				around += 1 if _fits(_nodes[i]["kind"], p + d) else 0
			if _fits(_nodes[i]["kind"], p) and around >= 3:
				return p
		r += 4.0
	return Vector2.INF


## Level, dry ground off roads, flats and ridges, inside the map, clear of
## props, markers and every node outside cluster `cluster`.
func _open_ground(p: Vector2, cluster: int) -> bool:
	var inner := _shape.bounds().grow(-(_shape.size / 2.0 - _shape.edge_start) - 6.0)
	if not inner.has_point(p) or _shape.ridge_height(p.x, p.y) != 0.0:
		return false
	for d: Vector2 in [Vector2.ZERO, Vector2(2.5, 0), Vector2(-2.5, 0), Vector2(0, 2.5), Vector2(0, -2.5)]:
		if _shape.surface_normal(p.x + d.x, p.y + d.y).y < 0.88:
			return false
	if _shape.road_distance(p.x, p.y, 5.0) < 5.0 or _shape.shore_distance(p.x, p.y) < 7.0:
		return false
	for i in _shape.waters.size():
		if _shape.shore_offset(i, p.x, p.y) < float(_shape.waters[i][3]) + 7.0:
			return false
	for i in _shape.streams.size():
		if _shape.stream_offset(i, p.x, p.y) < float(_shape.streams[i][3]) + 7.0:
			return false
	for flat: Array in _shape.flats:
		if p.distance_to(flat[0]) < float(flat[1]) + float(flat[2]) + 1.0:
			return false
	for c in _keep_out:
		if p.distance_to(Vector2(c.x, c.y)) < c.z:
			return false
	for node in _nodes:
		if int(node["cluster"]) != cluster and p.distance_to(node["pos"]) < OTHERS_GAP:
			return false
	return true


## `count` single ore nodes in `region`, each at the best of many spots: the
## farthest from the ore there already is (so gaps fill first); among trees
## where the region has a ground cover.
func _add_ore(kind: String, region: RegionRules.Region, count: int) -> void:
	for n in count:
		var best := Vector2.INF
		var best_gap := ORE_GAP
		for k in 600:
			var p := Vector2(_rng.randf_range(region.rect.position.x, region.rect.end.x),
					_rng.randf_range(region.rect.position.y, region.rect.end.y)).snapped(Vector2.ONE)
			var gap := INF
			for node in _nodes:
				if _look(node["kind"]) == "ore":
					gap = minf(gap, p.distance_to(node["pos"]))
			if gap <= best_gap or not _open_ground(p, -1):
				continue
			if region.cover != null and region.cover.kind_at(p.x, p.y) == GroundCover.Kind.OPEN:
				continue
			best = p
			best_gap = gap
		if best == Vector2.INF:
			print("no room for more %s in %s after %d" % [kind, region.name, n])
			return
		_nodes.append({"name": "", "kind": kind, "pos": best, "cluster": _nodes.size()})


func _write(path: String, old: int, moved: Array[int]) -> void:
	var text := FileAccess.get_file_as_string(path)
	for i in moved:
		var head := "[node name=\"%s\" type=\"Marker3D\" parent=\"GatherNodes\"]\n" % _nodes[i]["name"]
		var at := text.find(head) + head.length()
		var end := text.find("\n", at)
		text = text.substr(0, at) + _transform(_nodes[i]["pos"]) + text.substr(end)
	var numbers := {}
	for i in old:
		var node_name: String = _nodes[i]["name"]
		var base := node_name.rstrip("0123456789")
		numbers[base] = maxi(int(numbers.get(base, 0)), int(node_name.trim_prefix(base)))
	var added := ""
	for i in range(old, _nodes.size()):
		var base: String = (_nodes[i]["kind"] as String).to_pascal_case()
		numbers[base] = int(numbers.get(base, 0)) + 1
		added += "\n[node name=\"%s%d\" type=\"Marker3D\" parent=\"GatherNodes\"]\n%s\nmetadata/kind = \"%s\"\n" % [
				base, numbers[base], _transform(_nodes[i]["pos"]), _nodes[i]["kind"]]
	# After the last gather node's own lines.
	var last := text.rfind("parent=\"GatherNodes\"]")
	var after := text.find("\n[", last)
	text = text.rstrip("\n") + "\n" + added if after < 0 else text.insert(after, added.rstrip("\n") + "\n")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()
	print("wrote ", path)


func _transform(p: Vector2) -> String:
	return "transform = Transform3D(1.0, 0, 0, 0, 1, 0, 0, 0, 1.0, %s, 0, %s)" % [String.num(p.x), String.num(p.y)]
