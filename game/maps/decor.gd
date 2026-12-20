@tool
class_name MapDecor
extends StaticBody3D
## Trees and rocks scattered over a map's Terrain (DecorScatter): procedural
## low-poly models (DecorMeshes: pines more to the north, broadleaf and some
## autumn trees to the south, four rock shapes) drawn with one MultiMesh per
## model per cell (data/graphics.cfg [decor]: far cells aren't drawn); trunks and rocks collide as hex prisms (layer 1: players, enemies
## and projectiles stop at them; the enemies' navmesh goes around them).
## Built on every machine when the map loads; kept off roads, flats (town,
## camps, spawn points), waters, streams and their banks, the map's markers and its
## props (metadata/clearance, meters, default 5). A region's palette
## (data/regions.cfg: tree_tint on leaves, trunk_tint, rock_tint, pine_share) tints the models and
## changes the pine/broadleaf mix there: visual only, the colliders are the same.

@export var terrain_path := NodePath("../Terrain")
@export var seed_value := 11
@export var tree_count := 520
@export var rock_count := 160
## Meters kept clear around each enemy spawn, gathering node, station and
## player spawn marker of the map.
@export var marker_clearance := 4.0
## Forests: noise above this (lower = more forest), and wood nodes pull
## forests around them.
@export var forest_threshold := 0.12
@export_tool_button("Rebuild") var _rebuild_button := rebuild

## Gathering node kinds that stand in woods (forests grow around them).
const FOREST_KINDS: Array[String] = ["wood", "frostbark"]

## What was placed (Vector4: x, ground y, z, scale), for tests and tools.
var trees: Array[Vector4] = []
var rocks: Array[Vector4] = []
var _built: Array[Node] = []
## The plain vertex-colour material (the server, the editor, a headless
## client); a client with a screen uses ModelTextures' (G1e).
var _material: StandardMaterial3D


func _ready() -> void:
	rebuild()


func rebuild() -> void:
	for node in _built:
		if is_instance_valid(node):
			node.queue_free()
	_built.clear()
	var terrain := get_node_or_null(terrain_path) as Terrain
	if terrain == null:
		return
	var shape := terrain.shape()
	var scatter := DecorScatter.new()
	scatter.threshold = forest_threshold
	var map := get_parent()
	for group_name in GameMap.MARKER_GROUPS:
		var group := map.get_node_or_null(group_name)
		if group == null:
			continue
		for marker: Node in group.get_children():
			if marker is Node3D:
				var p: Vector3 = (marker as Node3D).position
				var clearance := marker_clearance
				if group_name in ["EnemySpawns", "PlayerSpawns", "Towns"]:
					clearance *= 2.0
				scatter.keep_out.append(Vector3(p.x, p.z, clearance))
				if group_name == "GatherNodes" and String(marker.get_meta("kind", "")) in FOREST_KINDS:
					scatter.boost_points.append(Vector2(p.x, p.z))
	var props := map.get_node_or_null(GameMap.PROPS)
	if props:
		for prop: Node in props.get_children():
			if prop is Node3D:
				var p: Vector3 = (prop as Node3D).position
				scatter.keep_out.append(Vector3(p.x, p.z, float(prop.get_meta("clearance", 5.0))))
	trees = scatter.scatter(shape, seed_value, tree_count, 0.8, 1.4)
	scatter.spacing = 2.5
	scatter.min_normal_y = 0.6
	rocks = scatter.scatter(shape, seed_value + 1, rock_count, 0.5, 1.6, false)
	_build_trees()
	_build_rocks()


func _add(node: Node) -> void:
	add_child(node)
	_built.append(node)


## The map's regions with a palette (none in the editor: no tuning there),
## and the ground's bounds they fade against.
func _palette() -> RegionRules:
	var map := get_parent() as GameMap
	if Engine.is_editor_hint() or map == null or map.map_id.is_empty():
		return null
	var rules := map.regions()
	return rules if not rules.palettes().is_empty() else null


func _build_trees() -> void:
	var palette := _palette()
	# Leaves and trunks tinted apart (G1b2): the shader multiplies the leaves
	# by the instance's custom data; the plain material tints the whole tree
	# by the leaves' tint, as before.
	var wilds := AstraArt.wanted("wilds")
	var split := _shaded() or wilds
	var bounds := (get_node(terrain_path) as Terrain).shape().bounds()
	var by_variant: Array[Array] = []
	by_variant.resize(DecorMeshes.TREE_VARIANTS)
	for i in trees.size():
		var t := trees[i]
		var share := -1.0
		if palette:
			share = palette.pine_chance(Vector2(t.x, t.z), bounds, DecorMeshes.pine_chance(t.z))
		by_variant[DecorMeshes.tree_variant(t.x, t.z, share)].append(t)
	for variant in by_variant.size():
		var placed: Array = by_variant[variant]
		var items: Array = []
		for t: Vector4 in placed:
			var s := t.w
			# Cosmetic: a turn and a little height variety (the collider doesn't change).
			var stretch := 0.9 + 0.2 * fposmod(t.x * 0.29 + t.z * 0.83, 1.0)
			var turn := Basis(Vector3.UP, fposmod(t.x * 1.7 + t.z * 0.9, TAU)).scaled(Vector3(s, s * stretch, s))
			var tint := 0.9 + 0.2 * fposmod(t.x * 0.37 + t.z * 0.61, 1.0)
			var color := Color(tint, tint, tint)
			var leaves := Color.WHITE
			var trunk := Color.WHITE
			if palette:
				leaves = palette.decor_tint(Vector2(t.x, t.z), bounds)
				trunk = palette.trunk_tint(Vector2(t.x, t.z), bounds)
			if split:
				items.append([Transform3D(turn, Vector3(t.x, t.y, t.z)), color * trunk,
						leaf_extra(leaves, trunk)])
			else:
				items.append([Transform3D(turn, Vector3(t.x, t.y, t.z)), color * leaves])
		if wilds:
			_place_wilds("Trees%d" % variant, WildsMeshes.TREE_KEYS[variant], WildsMeshes.TREE_TURNS[variant],
					items, "tree_view_distance", AstraArt.value("near_tree_distance", 45.0))
		else:
			_place("Trees%d" % variant, DecorMeshes.tree(variant), items, "tree_view_distance", true)
	for t in trees:
		var s := t.w
		var collision := CollisionShape3D.new()
		collision.shape = hex_prism(0.35 * s, 4.0 * s)
		collision.position = Vector3(t.x, t.y + 1.6 * s, t.z)
		_add(collision)


func _build_rocks() -> void:
	var palette := _palette()
	var bounds := (get_node(terrain_path) as Terrain).shape().bounds()
	var by_variant: Array[Array] = []
	by_variant.resize(DecorMeshes.ROCK_VARIANTS)
	for i in rocks.size():
		by_variant[DecorMeshes.rock_variant(rocks[i].x, rocks[i].z)].append(rocks[i])
	for variant in by_variant.size():
		var placed: Array = by_variant[variant]
		var items: Array = []
		for r: Vector4 in placed:
			var s := r.w
			var turn := Basis(Vector3.UP, fposmod(r.x * 2.3 + r.z * 1.1, TAU)).scaled(Vector3.ONE * s)
			var tint := 0.85 + 0.25 * fposmod(r.x * 0.53 + r.z * 0.29, 1.0)
			var color := Color(tint, tint, tint)
			if palette:
				color *= palette.decor_tint(Vector2(r.x, r.z), bounds, true)
			items.append([Transform3D(turn, Vector3(r.x, r.y, r.z)), color])
		if AstraArt.wanted("wilds"):
			_place_wilds("Rocks%d" % variant, WildsMeshes.ROCK_KEYS[variant], WildsMeshes.ROCK_TURNS[variant],
					items, "rock_view_distance", AstraArt.value("near_rock_distance", 23.0))
		else:
			_place("Rocks%d" % variant, DecorMeshes.rock(variant), items, "rock_view_distance")
	for r in rocks:
		var s := r.w
		var collision := CollisionShape3D.new()
		collision.shape = hex_prism(1.0 * s, 1.6 * s)
		collision.position = Vector3(r.x, r.y + 0.1 * s, r.z)
		_add(collision)


## What a tree's leaves are multiplied by on top of its instance colour
## (which carries the trunk's tint): `leaves` / `trunk` per channel, in the
## MultiMesh's custom data (model.gdshaderinc reads it on leaf faces).
## (Region tints are never 0.)
static func leaf_extra(leaves: Color, trunk: Color) -> Color:
	return Color(leaves.r / maxf(trunk.r, 0.001), leaves.g / maxf(trunk.g, 0.001),
			leaves.b / maxf(trunk.b, 0.001), 1.0)


## True if the models get ModelTextures' shader material (a client with a screen).
func _shaded() -> bool:
	return not Engine.is_editor_hint() and ModelTextures.wanted()


## A six-sided upright prism (a cheap stand-in for a cylinder: the enemies'
## navmesh parses a CylinderShape3D into hundreds of triangles). No trig, so
## every platform builds the same one.
static func hex_prism(radius: float, height: float) -> ConvexPolygonShape3D:
	const SIN60 := 0.8660254037844386
	var corners := [Vector2(1.0, 0.0), Vector2(0.5, SIN60), Vector2(-0.5, SIN60),
			Vector2(-1.0, 0.0), Vector2(-0.5, -SIN60), Vector2(0.5, -SIN60)]
	var points := PackedVector3Array()
	for y: float in [-height / 2.0, height / 2.0]:
		for c: Vector2 in corners:
			points.append(Vector3(c.x * radius, y, c.y * radius))
	var shape := ConvexPolygonShape3D.new()
	shape.points = points
	return shape


## Draws one model's instances (each [Transform3D in map space, Color] and,
## for a tree on the shader material, its leaves' extra tint): one
## MultiMesh per cell of data/graphics.cfg [decor] cell_size (`DecorCells`),
## each node at its cell's centre and hidden past `view_key`'s distance from
## the camera, with a fade. In the editor (no tuning) or with cell_size 0:
## one MultiMesh for all, always drawn. Drawing only.
## Trees (`sways`) get the swaying material on a client with a screen.
func _place(node_name: String, mesh: ArrayMesh, items: Array, view_key: String, sways := false,
		slots: Array = []) -> void:
	var size := 0.0
	var view := 0.0
	var fade := 0.0
	if not Engine.is_editor_hint() and Tuning.has_value("graphics", "decor", "cell_size"):
		size = float(Tuning.get_value("graphics", "decor", "cell_size"))
		view = float(Tuning.get_value("graphics", "decor", view_key))
		fade = float(Tuning.get_value("graphics", "decor", "fade_margin"))
	var by_cell := {}
	for item: Array in items:
		var origin: Vector3 = (item[0] as Transform3D).origin
		var cell := Vector2i.ZERO if size <= 0.0 else DecorCells.cell_of(origin.x, origin.z, size)
		if not by_cell.has(cell):
			by_cell[cell] = []
		(by_cell[cell] as Array).append(item)
	for cell: Vector2i in by_cell:
		var in_cell: Array = by_cell[cell]
		var node := _multimesh(node_name if size <= 0.0 else "%s_%d_%d" % [node_name, cell.x, cell.y], mesh,
				sways)
		var offset := Vector3.ZERO if size <= 0.0 else DecorCells.center(cell, size)
		node.position = offset
		var custom: bool = (in_cell[0] as Array).size() > 2 and in_cell[0][2] != null
		node.multimesh.use_custom_data = custom
		node.multimesh.instance_count = in_cell.size()
		for i in in_cell.size():
			var xform: Transform3D = in_cell[i][0]
			xform.origin -= offset
			if not slots.is_empty():
				slots[in_cell[i][3]] = [node.multimesh, i, offset]
			node.multimesh.set_instance_transform(i, xform)
			node.multimesh.set_instance_color(i, in_cell[i][1])
			if custom:
				node.multimesh.set_instance_custom_data(i, in_cell[i][2])
		if size > 0.0 and view > 0.0:
			node.visibility_range_end = view
			node.visibility_range_end_margin = fade
			if fade > 0.0:
				node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF


## Astra's model `key` (WildsMeshes) for one code-built variant's instances
## (as `_place`'s, turned a further `turn` radians): its far model in
## `_place`'s cells, and the near model for the ones within `near` m of the
## camera (DecorLod; one near MultiMesh per variant, at the map's origin).
## Falls back to nothing drawn if the kit can't be loaded (logged).
func _place_wilds(node_name: String, key: String, turn: float, items: Array, view_key: String,
		near: float) -> void:
	var far_mesh := WildsMeshes.mesh(key, true)
	var near_mesh := WildsMeshes.mesh(key)
	if far_mesh == null or near_mesh == null or items.is_empty():
		return
	var turned: Array = []
	for i in items.size():
		var item: Array = items[i]
		var xform: Transform3D = item[0]
		xform.basis = xform.basis * Basis(Vector3.UP, turn)
		turned.append([xform, item[1], item[2] if item.size() > 2 else Color.WHITE, i])
	var slots: Array = []
	slots.resize(turned.size())
	_place(node_name, far_mesh, turned, view_key, false, slots)
	var lod := _lod()
	var group := DecorLod.Group.new()
	group.near_distance = near
	group.items = turned
	group.far_slots = slots
	var node := MultiMeshInstance3D.new()
	node.name = node_name + "_near"
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = near_mesh
	node.multimesh = mm
	_add(node)
	group.near_node = node
	lod.add_group(group)


## The one DecorLod for this decor's near models (made on first use).
func _lod() -> DecorLod:
	for node in _built:
		if node is DecorLod:
			return node
	var lod := DecorLod.new()
	lod.name = "NearFar"
	lod.margin = AstraArt.value("near_margin", 3.0)
	lod.interval = AstraArt.value("near_interval", 0.2)
	_add(lod)
	return lod


func _multimesh(node_name: String, mesh: ArrayMesh, sways: bool) -> MultiMeshInstance3D:
	if mesh.has_meta("astra"):
		pass  # Astra's models keep their own material
	elif _shaded():
		mesh.surface_set_material(0, ModelTextures.material(sways))
	else:
		if _material == null:
			_material = StandardMaterial3D.new()
			_material.vertex_color_use_as_albedo = true
			_material.roughness = 1.0
		mesh.surface_set_material(0, _material)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	var node := MultiMeshInstance3D.new()
	node.name = node_name
	node.multimesh = mm
	_add(node)
	return node
