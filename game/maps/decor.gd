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
## The ground this scatter covers (x, z, width, depth; no area = the whole
## map). The world map keeps its first 800 x 800 m here, so growing it north
## left every older tree and rock where it was; new land uses a region's
## ground cover (data/regions.cfg).
@export var scatter_area := Rect2()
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
	scatter.area_rect = scatter_area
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
	# Regions with a ground cover (data/regions.cfg forest_share...) are filled
	# by it instead: grassland, groves and forests at the region's densities.
	var covers := _covers()
	for cover in covers:
		scatter.skip_rects.append(cover.rect)
	trees = scatter.scatter(shape, seed_value, tree_count, 0.8, 1.4)
	var n := 0
	for cover in covers:
		n += 1
		trees.append_array(scatter.scatter_cover(shape, seed_value + 100 * n, cover, cover.trees,
				0.8, 1.4, trees))
	scatter.spacing = 2.5
	scatter.min_normal_y = 0.6
	rocks = scatter.scatter(shape, seed_value + 1, rock_count, 0.5, 1.6, false)
	n = 0
	for cover in covers:
		n += 1
		rocks.append_array(scatter.scatter_cover(shape, seed_value + 100 * n + 1, cover, cover.rocks,
				0.5, 1.6, rocks))
	_build_trees()
	_build_rocks()
	_build_plants(shape, scatter, covers)


## Astra's small plants (Wilds v4: grass clumps, daisies, amber flowers, reeds),
## drawing only, on a client with the wilds kit and [astra_art] plants on:
## scattered by each ground cover's *_plants density (thickest in the open
## grassland), and reeds around each pond's shore inside it. No collision, no
## shadows; small cells ([decor] plant_cell_size) hidden past
## plant_view_distance.
const PLANT_KEYS: Array[String] = ["grass_a", "grass_b", "grass_c", "grass_a", "daisy", "amber"]
const REEDS_PER_METER := 0.35


func _build_plants(shape: TerrainShape, scatter: DecorScatter, covers: Array[GroundCover]) -> void:
	if covers.is_empty() or not AstraArt.wanted("wilds") or not AstraArt.value("plants", true):
		return
	scatter.spacing = 1.2
	scatter.min_normal_y = 0.75
	scatter.road_margin = 0.6
	scatter.water_margin = 0.8
	for i in scatter.keep_out.size():
		var c := scatter.keep_out[i]
		scatter.keep_out[i] = Vector3(c.x, c.y, c.z * 0.5)
	var by_key := {}
	var n := 0
	for cover in covers:
		n += 1
		for p in scatter.scatter_cover(shape, seed_value + 100 * n + 2, cover, cover.plants, 0.8, 1.3):
			var pick := posmod(int(p.x * 7.0) * 31 + int(p.z * 7.0) * 17, PLANT_KEYS.size())
			# Flowers stay near the paths and the open; clumps everywhere.
			var key := PLANT_KEYS[pick]
			if key in ["daisy", "amber"] and cover.kind_at(p.x, p.z) == GroundCover.Kind.FOREST:
				key = "grass_b"
			_add_plant(by_key, key, p)
		for p in _reeds(shape, cover):
			_add_plant(by_key, "reeds", p)
	var palette := _palette()
	var bounds := shape.bounds()
	for key: String in by_key:
		var mesh := WildsMeshes.mesh(key)
		if mesh == null:
			continue
		var items: Array = by_key[key]
		if palette != null:
			for item: Array in items:
				var at: Vector3 = (item[0] as Transform3D).origin
				item[2] = palette.decor_tint(Vector2(at.x, at.z), bounds)
		_place_plants("Plants_" + key, mesh, items)


func _add_plant(by_key: Dictionary, key: String, p: Vector4) -> void:
	if not by_key.has(key):
		by_key[key] = []
	var turn := fposmod(p.x * 2.9 + p.z * 1.3, TAU)
	var xform := Transform3D(Basis(Vector3.UP, turn).scaled(Vector3.ONE * p.w), Vector3(p.x, p.y, p.z))
	(by_key[key] as Array).append([xform, Color.WHITE, Color.WHITE])


## Points along the waterline of each pond inside `cover`'s rectangle.
func _reeds(shape: TerrainShape, cover: GroundCover) -> Array[Vector4]:
	var out: Array[Vector4] = []
	for i in shape.waters.size():
		var water: Array = shape.waters[i]
		var center: Vector2 = water[0]
		if not cover.rect.has_point(center):
			continue
		var radius := float(water[1])
		var count := int(TAU * radius * REEDS_PER_METER)
		for k in count:
			var angle := TAU * (k + 0.37 * fposmod(k * 1.618, 1.0)) / maxf(count, 1)
			# Clumps: skip stretches of the shore.
			if fposmod(sin(angle * 3.0 + i) * 43758.5453, 1.0) < 0.35:
				continue
			for r: float in [radius * 0.92, radius * 1.0, radius * 1.08]:
				var x := center.x + cos(angle) * r
				var z := center.y + sin(angle) * r
				var off := shape.shore_offset(i, x, z)
				if off > -1.2 and off < 0.6:
					out.append(Vector4(x, shape.surface_height(x, z), z,
							0.8 + 0.4 * fposmod(k * 0.618, 1.0)))
					break
	return out


func _place_plants(node_name: String, mesh: ArrayMesh, items: Array) -> void:
	var size := float(Tuning.get_optional("graphics", "decor", "plant_cell_size", 32.0))
	var view := float(Tuning.get_optional("graphics", "decor", "plant_view_distance", 55.0))
	var fade := float(Tuning.get_optional("graphics", "decor", "plant_fade_margin", 10.0))
	var by_cell := {}
	for item: Array in items:
		var origin: Vector3 = (item[0] as Transform3D).origin
		var cell := DecorCells.cell_of(origin.x, origin.z, size)
		if not by_cell.has(cell):
			by_cell[cell] = []
		(by_cell[cell] as Array).append(item)
	for cell: Vector2i in by_cell:
		var in_cell: Array = by_cell[cell]
		var node := _multimesh("%s_%d_%d" % [node_name, cell.x, cell.y], mesh, false)
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var offset := DecorCells.center(cell, size)
		node.position = offset
		node.multimesh.use_custom_data = true
		node.multimesh.instance_count = in_cell.size()
		for i in in_cell.size():
			var xform: Transform3D = in_cell[i][0]
			xform.origin -= offset
			node.multimesh.set_instance_transform(i, xform)
			node.multimesh.set_instance_color(i, in_cell[i][1])
			node.multimesh.set_instance_custom_data(i, in_cell[i][2])
		node.visibility_range_end = view
		node.visibility_range_end_margin = fade
		node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF


## The ground covers of this map's regions (none in the editor: no tuning).
func _covers() -> Array[GroundCover]:
	var out: Array[GroundCover] = []
	var map := get_parent() as GameMap
	if Engine.is_editor_hint() or map == null or map.map_id.is_empty():
		return out
	for region in map.regions().regions:
		if region.cover != null:
			out.append(region.cover)
	return out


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
					items, "tree_view_distance", AstraArt.value("near_tree_distance", 45.0),
					float(Tuning.get_optional("graphics", "decor", "tree_shadow_cell_size", 0.0)))
		else:
			_place("Trees%d" % variant, DecorMeshes.tree(variant), items, "tree_view_distance", true)
	# The trunks' own body: the camera passes them (CameraPass), not the rocks.
	var trunks := CameraPass.body("Trunks")
	_add(trunks)
	for t in trees:
		var s := t.w
		var collision := CollisionShape3D.new()
		collision.shape = hex_prism(0.35 * s, 4.0 * s)
		collision.position = Vector3(t.x, t.y + 1.6 * s, t.z)
		trunks.add_child(collision)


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
		slots: Array = [], shadows := true) -> void:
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
		if not shadows:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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
## With `shadow_cell` > 0 neither casts a shadow: `_place_shadows` does.
## Falls back to nothing drawn if the kit can't be loaded (logged).
func _place_wilds(node_name: String, key: String, turn: float, items: Array, view_key: String,
		near: float, shadow_cell := 0.0) -> void:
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
	_place(node_name, far_mesh, turned, view_key, false, slots, shadow_cell <= 0.0)
	if shadow_cell > 0.0:
		_place_shadows(node_name, far_mesh, turned, shadow_cell)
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
	if shadow_cell > 0.0:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add(node)
	group.near_node = node
	lod.add_group(group)


## Shadows of one model's instances (`_place_wilds`' items, near and far
## alike): the far model, in cells of `size` m, drawn into the sun's shadows
## only. The full model's thousands of leaf cut-outs cost far more there
## than they show, and small cells keep each layer of the shadows to the
## trees that can throw one into it. Drawing only.
func _place_shadows(node_name: String, mesh: ArrayMesh, items: Array, size: float) -> void:
	var by_cell := {}
	for item: Array in items:
		var origin: Vector3 = (item[0] as Transform3D).origin
		var cell := DecorCells.cell_of(origin.x, origin.z, size)
		if not by_cell.has(cell):
			by_cell[cell] = []
		(by_cell[cell] as Array).append(item[0])
	for cell: Vector2i in by_cell:
		var in_cell: Array = by_cell[cell]
		var node := _multimesh("%s_shadow_%d_%d" % [node_name, cell.x, cell.y], mesh, false)
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		node.material_override = WildsMeshes.shadow_material()
		var offset := DecorCells.center(cell, size)
		node.position = offset
		node.multimesh.instance_count = in_cell.size()
		for i in in_cell.size():
			var xform: Transform3D = in_cell[i]
			xform.origin -= offset
			node.multimesh.set_instance_transform(i, xform)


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
