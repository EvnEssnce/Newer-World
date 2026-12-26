class_name StationMeshes
extends RefCounted
## The crafting stations' models (StationVisual), built in code with
## MeshBuilder in PropMeshes' style and palette, so their faces carry texture
## slots (G1e: stone, metal, wood; PropMeshes.palette_slots) and take
## ModelTextures' material like the town around them.
##
## The Forge, a working smithy corner: a stone hearth on a plinth with a
## stone rim round its fire pit, a back wall, two posts holding a sloped hood
## and a chimney with a cap; bellows feeding the hearth from the left; an
## anvil (feet, waist, face, horn, heel) on a log stump with a hammer and
## tongs on it; a quench trough of water; a rack of hanging tools behind.
## Its coals (`forge_coals`: a bed, glowing lumps and short flames) are their
## own mesh, drawn with StationVisual's flickering emissive material.
##
## Meters; origin on the ground at the station's marker, front toward +Z
## (the marker's +Z), everything inside FORGE_BOUNDS (about where the old
## primitive forge stood, clear of the props around the three Forges).
## Drawing only: the boxes it collides as are data/stations.cfg's colliders
## (CraftingSystem), fitted round this model. Seeded, so every
## machine draws the same; pure apart from making ArrayMeshes; unit tested
## (tests/test_station_meshes.gd).

## Where the Forge's model stays (x, z on the ground; y up to the chimney's cap).
const FORGE_BOUNDS := AABB(Vector3(-1.75, -0.3, -0.95), Vector3(3.5, 4.3, 1.7))
## The hearth's centre on x and the top of its rim (the coals sit just below).
const HEARTH_X := -0.55
const HEARTH_TOP := 0.98
## The fire pit's opening inside the rim (half sizes on x and z).
const PIT := Vector2(0.58, 0.36)
## How far stone goes below the origin (slopes), m.
const BURY := 0.3
## The anvil's stump and the trough (x, z of their centres).
const ANVIL_AT := Vector3(0.95, 0.0, 0.25)
const TROUGH_AT := Vector3(1.0, 0.0, -0.42)

const LEATHER := Color(0.16, 0.08, 0.04)
const WATER := Color(0.03, 0.07, 0.09)
const STEW := Color(0.3, 0.12, 0.03)


## Where the Campfire's model stays, and its fire's middle.
const CAMPFIRE_BOUNDS := AABB(Vector3(-0.75, -0.3, -0.75), Vector3(1.5, 1.85, 1.5))
const CAMPFIRE_AT := Vector3(0.0, 0.06, 0.0)


## The Campfire, without its flames: a ring of stones, crossed logs, and a pot
## hanging from a tripod.
static func campfire() -> ArrayMesh:
	var b := MeshBuilder.new(4200)
	b.palette_slots = PropMeshes.palette_slots()
	var stones: Array[Color] = [PropMeshes.STONE, PropMeshes.STONE_DARK, PropMeshes.STONE_LIGHT]
	for i in 9:
		var a := TAU * i / 9.0
		var size := Vector3(b.rng.randf_range(0.2, 0.26), b.rng.randf_range(0.16, 0.22), b.rng.randf_range(0.14, 0.18))
		var at := Vector3(sin(a) * 0.46, size.y / 2.0 - 0.05, cos(a) * 0.46)
		b.box(at, Basis(Vector3.UP, a + b.rng.randf_range(-0.2, 0.2)), size + Vector3(0, 0.1, 0), stones[i % 3])
	for i in 4:  # logs leaning together over the fire
		var a := TAU * i / 4.0 + 0.4
		var foot := Vector3(sin(a) * 0.34, 0.03, cos(a) * 0.34)
		b.cylinder(foot, Vector3(-sin(a) * 0.05, 0.27, -cos(a) * 0.05), 0.05, 0.04, 6, PropMeshes.WOOD_DARK)
	var apex := Vector3(0, 1.42, 0)
	for i in 3:
		var a := TAU * i / 3.0
		var foot := Vector3(sin(a) * 0.66, -BURY * 0.5, cos(a) * 0.66)
		b.cylinder(foot, apex + (apex - foot) * 0.05, 0.028, 0.02, 5, PropMeshes.WOODS[1])
	b.cylinder(apex, Vector3(0, 0.92, 0), 0.008, 0.008, 4, PropMeshes.IRON_DARK)  # the chain
	# The pot: a round belly, a rim and the stew in it.
	b.cylinder(Vector3(0, 0.5, 0), Vector3(0, 0.62, 0), 0.12, 0.21, 9, PropMeshes.IRON_DARK)
	b.cylinder(Vector3(0, 0.62, 0), Vector3(0, 0.76, 0), 0.21, 0.18, 9, PropMeshes.IRON_DARK)
	b.cylinder(Vector3(0, 0.76, 0), Vector3(0, 0.79, 0), 0.2, 0.2, 9, PropMeshes.IRON)
	b.cylinder(Vector3(0, 0.79, 0), Vector3(0, 0.795, 0), 0.165, 0.165, 9, STEW)
	for side: float in [-1.0, 1.0]:  # its handle up to the chain
		b.cylinder(Vector3(side * 0.19, 0.78, 0), Vector3(0, 0.93, 0), 0.008, 0.008, 4, PropMeshes.IRON)
	return b.to_mesh()


## The Campfire's embers and flames (no slots: StationVisual's emissive material).
static func campfire_coals() -> ArrayMesh:
	var b := MeshBuilder.new(4201)
	b.color_jitter = 0.2
	for i in 9:
		var a := b.rng.randf() * TAU
		var r := b.rng.randf_range(0.0, 0.26)
		_lump(b, CAMPFIRE_AT + Vector3(sin(a) * r, 0, cos(a) * r), b.rng.randf_range(0.06, 0.1),
				PropMeshes.EMBER if i % 3 else PropMeshes.EMBER_DARK)
	for i in 5:
		var a := TAU * i / 5.0
		var at := CAMPFIRE_AT + Vector3(sin(a) * 0.13, 0.04, cos(a) * 0.13)
		b.cone(at, at + Vector3(-sin(a) * 0.06, b.rng.randf_range(0.26, 0.4), -cos(a) * 0.06), 0.075, 4,
				PropMeshes.FLAME_LIGHT if i % 2 else PropMeshes.FLAME, b.rng.randf() * TAU)
	return b.to_mesh()


## The Forge, without its coals.
static func forge() -> ArrayMesh:
	var b := MeshBuilder.new(4100)
	b.palette_slots = PropMeshes.palette_slots()
	_hearth(b)
	_bellows(b)
	_anvil(b)
	_trough(b)
	_tool_rack(b)
	return b.to_mesh()


## The hearth's coals: a dark bed filling the pit, glowing lumps and a few
## low flames (no slots: StationVisual's emissive material).
static func forge_coals() -> ArrayMesh:
	var b := MeshBuilder.new(4101)
	b.color_jitter = 0.2
	var y := HEARTH_TOP - 0.1
	var c := Vector3(HEARTH_X, y, 0)
	b.quad(c + Vector3(-PIT.x, 0, -PIT.y), c + Vector3(PIT.x, 0, -PIT.y), c + Vector3(PIT.x, 0, PIT.y),
			c + Vector3(-PIT.x, 0, PIT.y), PropMeshes.EMBER_DARK, c - Vector3.UP)
	for i in 16:
		var at := c + Vector3(b.rng.randf_range(-PIT.x + 0.1, PIT.x - 0.1), 0.0,
				b.rng.randf_range(-PIT.y + 0.1, PIT.y - 0.1))
		_lump(b, at, b.rng.randf_range(0.07, 0.12), PropMeshes.EMBER if i % 3 else PropMeshes.EMBER_DARK)
	for i in 4:
		var at := c + Vector3(-0.35 + 0.23 * i + b.rng.randf_range(-0.05, 0.05), 0.02,
				b.rng.randf_range(-0.15, 0.15))
		b.cone(at, at + Vector3(0, b.rng.randf_range(0.18, 0.3), 0), 0.08, 4,
				PropMeshes.FLAME_LIGHT if i == 1 else PropMeshes.FLAME, b.rng.randf() * TAU)
	return b.to_mesh()


static func _hearth(b: MeshBuilder) -> void:
	var x := HEARTH_X
	# Plinth, body, and the rim round the pit.
	b.block(Vector3(x, (-BURY + 0.12) / 2.0, 0), Vector3(1.66, 0.12 + BURY, 1.22), PropMeshes.STONE_DARK)
	var body_top := HEARTH_TOP - 0.12
	b.block(Vector3(x, (0.12 + body_top) / 2.0, 0), Vector3(1.5, body_top - 0.12, 1.1), PropMeshes.STONE)
	var rim := 0.5 * (0.75 - PIT.x)  # the rim's width along x
	var rim_y := body_top + 0.06
	b.block(Vector3(x - PIT.x - rim, rim_y, 0), Vector3(2.0 * rim, 0.12, 1.1), PropMeshes.STONE_LIGHT)
	b.block(Vector3(x + PIT.x + rim, rim_y, 0), Vector3(2.0 * rim, 0.12, 1.1), PropMeshes.STONE_LIGHT)
	var rim_z := 0.5 * (0.55 - PIT.y)
	for side: float in [-1.0, 1.0]:
		b.block(Vector3(x, rim_y, side * (PIT.y + rim_z)), Vector3(2.0 * PIT.x, 0.12, 2.0 * rim_z),
				PropMeshes.STONE_LIGHT)
	# The ash pit's mouth on the front: a dark opening under the fire.
	b.block(Vector3(x, 0.35, 0.551), Vector3(0.5, 0.3, 0.004), PropMeshes.IRON_DARK)
	# Back wall and the posts holding the hood.
	var hood_low := 1.95
	b.block(Vector3(x, (HEARTH_TOP + hood_low) / 2.0, -0.43), Vector3(1.5, hood_low - HEARTH_TOP, 0.24),
			PropMeshes.STONE)
	for side: float in [-1.0, 1.0]:
		b.block(Vector3(x + side * 0.66, (HEARTH_TOP + hood_low) / 2.0, 0.44),
				Vector3(0.16, hood_low - HEARTH_TOP, 0.16), PropMeshes.STONE_DARK)
	# The hood: a lintel, then sloping in to the chimney.
	b.block(Vector3(x, hood_low + 0.08, 0.0), Vector3(1.6, 0.16, 1.12), PropMeshes.STONE_DARK)
	var hood_top := 2.75
	var low := [Vector3(x - 0.76, hood_low + 0.16, -0.55), Vector3(x + 0.76, hood_low + 0.16, -0.55),
		Vector3(x + 0.76, hood_low + 0.16, 0.55), Vector3(x - 0.76, hood_low + 0.16, 0.55)]
	var chimney_z := -0.2
	var high := [Vector3(x - 0.3, hood_top, chimney_z - 0.3), Vector3(x + 0.3, hood_top, chimney_z - 0.3),
		Vector3(x + 0.3, hood_top, chimney_z + 0.3), Vector3(x - 0.3, hood_top, chimney_z + 0.3)]
	var inside := Vector3(x, (hood_low + hood_top) / 2.0, -0.1)
	for i in 4:
		var j := (i + 1) % 4
		b.quad(low[i], low[j], high[j], high[i], PropMeshes.STONE_DARK, inside)
	# The chimney, a band and a cap.
	var chimney_top := 3.85
	b.block(Vector3(x, (hood_top + chimney_top) / 2.0, chimney_z), Vector3(0.6, chimney_top - hood_top, 0.6),
			PropMeshes.STONE)
	b.block(Vector3(x, 3.2, chimney_z), Vector3(0.66, 0.1, 0.66), PropMeshes.STONE_DARK)
	b.block(Vector3(x, chimney_top + 0.06, chimney_z), Vector3(0.76, 0.12, 0.76), PropMeshes.STONE_DARK)


## Bellows on a little wooden stand at the hearth's left end, the nozzle in its side.
static func _bellows(b: MeshBuilder) -> void:
	var wood: Color = PropMeshes.WOODS[1]
	var y := 0.62
	var z := 0.05
	# Stand: two legs and a board.
	for dz: float in [-0.18, 0.18]:
		b.block(Vector3(-1.55, (y - 0.08) / 2.0, z + dz), Vector3(0.08, y - 0.08 + 0.02, 0.08), PropMeshes.WOOD_DARK)
	b.block(Vector3(-1.55, y - 0.06, z), Vector3(0.3, 0.04, 0.5), PropMeshes.WOOD_DARK)
	# A wedge: the wide back (x -1.72) to the narrow front (x -1.36), boards
	# top and bottom, leather between them.
	var back := -1.72
	var front := -1.36
	var bottom := y - 0.03
	var lo := [Vector3(back, bottom, z - 0.2), Vector3(front, bottom, z - 0.08),
		Vector3(front, bottom, z + 0.08), Vector3(back, bottom, z + 0.2)]
	var hi := [Vector3(back, bottom + 0.2, z - 0.2), Vector3(front, bottom + 0.06, z - 0.08),
		Vector3(front, bottom + 0.06, z + 0.08), Vector3(back, bottom + 0.2, z + 0.2)]
	var inside := Vector3((back + front) / 2.0, bottom + 0.06, z)
	b.quad(lo[0], lo[1], lo[2], lo[3], wood, inside)
	b.quad(hi[0], hi[1], hi[2], hi[3], wood, inside)
	for i in 4:
		var j := (i + 1) % 4
		b.quad(lo[i], lo[j], hi[j], hi[i], LEATHER, inside)
	# Handles out of the back, and the iron nozzle into the hearth.
	b.block(Vector3(back - 0.0, bottom + 0.24, z), Vector3(0.05, 0.05, 0.3), wood)
	b.cylinder(Vector3(front, bottom + 0.03, z), Vector3(-1.29, bottom + 0.03, z), 0.035, 0.025, 6,
			PropMeshes.IRON)


static func _anvil(b: MeshBuilder) -> void:
	var at := ANVIL_AT
	var wood: Color = PropMeshes.WOODS[0]
	# The stump: an eight-sided log, a lighter cut top.
	b.cylinder(at + Vector3(0, -BURY, 0), at + Vector3(0, 0.5, 0), 0.32, 0.29, 8, wood, PI / 8.0)
	var top := PackedVector3Array()
	for i in 8:
		var a := PI / 8.0 + TAU * i / 8.0
		top.append(at + Vector3(cos(a) * 0.29, 0.5, sin(a) * 0.29))
	for i in 8:
		b.tri(top[i], top[(i + 1) % 8], at + Vector3(0, 0.5, 0), PropMeshes.WEATHERED, at)
	# Feet, waist, face, heel and horn (toward +X, away from the hearth).
	b.block(at + Vector3(0, 0.56, 0), Vector3(0.36, 0.12, 0.28), PropMeshes.IRON_DARK)
	b.block(at + Vector3(0, 0.69, 0), Vector3(0.18, 0.14, 0.16), PropMeshes.IRON)
	b.block(at + Vector3(-0.02, 0.82, 0), Vector3(0.5, 0.12, 0.24), PropMeshes.IRON)
	b.block(at + Vector3(-0.3, 0.84, 0), Vector3(0.1, 0.08, 0.18), PropMeshes.IRON_DARK)
	b.cone(at + Vector3(0.23, 0.83, 0), at + Vector3(0.48, 0.85, 0), 0.1, 6, PropMeshes.IRON)
	# A hammer on the face, tongs leaning on the stump.
	b.cylinder(at + Vector3(-0.08, 0.9, 0.15), at + Vector3(-0.02, 0.9, -0.2), 0.022, 0.022, 5,
			PropMeshes.WOODS[1])
	b.block(at + Vector3(-0.02, 0.91, -0.22), Vector3(0.14, 0.07, 0.07), PropMeshes.IRON_DARK)
	b.cylinder(at + Vector3(0.18, 0.02, 0.3), at + Vector3(0.3, 0.62, 0.22), 0.018, 0.015, 4,
			PropMeshes.IRON_DARK)
	b.cylinder(at + Vector3(0.24, 0.02, 0.32), at + Vector3(0.31, 0.62, 0.24), 0.018, 0.015, 4,
			PropMeshes.IRON_DARK)


## A wooden quench trough with iron bands, full of dark water.
static func _trough(b: MeshBuilder) -> void:
	var at := TROUGH_AT
	var size := Vector3(0.9, 0.48, 0.42)
	var wood: Color = PropMeshes.WOODS[2]
	var wall := 0.05
	b.block(at + Vector3(0, 0.04, 0), Vector3(size.x, 0.08, size.z), wood)
	for side: float in [-1.0, 1.0]:
		b.block(at + Vector3(0, size.y / 2.0, side * (size.z - wall) / 2.0), Vector3(size.x, size.y, wall), wood)
		b.block(at + Vector3(side * (size.x - wall) / 2.0, size.y / 2.0, 0),
				Vector3(wall, size.y, size.z - 2.0 * wall), wood)
		b.block(at + Vector3(side * 0.3, size.y / 2.0, 0), Vector3(0.04, size.y + 0.01, size.z + 0.01),
				PropMeshes.IRON_DARK)
	var w := at + Vector3(0, size.y - 0.08, 0)
	var hx := size.x / 2.0 - wall
	var hz := size.z / 2.0 - wall
	b.quad(w + Vector3(-hx, 0, -hz), w + Vector3(hx, 0, -hz), w + Vector3(hx, 0, hz), w + Vector3(-hx, 0, hz),
			WATER, w - Vector3.UP)


## A standing rack behind the trough: two posts, a rail, tools hanging from it.
static func _tool_rack(b: MeshBuilder) -> void:
	var z := -0.82
	var height := 1.45
	for x: float in [0.4, 1.5]:
		b.block(Vector3(x, (height - BURY) / 2.0, z), Vector3(0.08, height + BURY, 0.08), PropMeshes.WOOD_DARK)
	b.block(Vector3(0.95, height - 0.12, z), Vector3(1.2, 0.07, 0.07), PropMeshes.WOODS[1])
	# Hanging tools: [x, handle length, head kind] — hammers, tongs, a file.
	var tools := [[0.58, 0.45, "hammer"], [0.78, 0.6, "tongs"], [0.98, 0.5, "hammer"], [1.16, 0.55, "file"],
		[1.33, 0.62, "tongs"]]
	for t: Array in tools:
		var x: float = t[0]
		var top := height - 0.16
		var bottom: float = top - float(t[1])
		match t[2]:
			"hammer":
				b.cylinder(Vector3(x, top, z + 0.05), Vector3(x, bottom, z + 0.05), 0.02, 0.02, 5, PropMeshes.WOODS[0])
				b.block(Vector3(x, bottom - 0.02, z + 0.05), Vector3(0.16, 0.07, 0.07), PropMeshes.IRON_DARK)
			"tongs":
				b.cylinder(Vector3(x, top, z + 0.05), Vector3(x - 0.04, bottom, z + 0.05), 0.014, 0.014, 4,
						PropMeshes.IRON_DARK)
				b.cylinder(Vector3(x, top, z + 0.05), Vector3(x + 0.04, bottom, z + 0.05), 0.014, 0.014, 4,
						PropMeshes.IRON_DARK)
			_:
				b.block(Vector3(x, top - 0.06, z + 0.05), Vector3(0.04, 0.12, 0.04), PropMeshes.WOODS[0])
				b.block(Vector3(x, (top - 0.12 + bottom) / 2.0, z + 0.05), Vector3(0.035, top - 0.12 - bottom, 0.015),
						PropMeshes.IRON)


## A rough coal lump: an octahedron squashed a little.
static func _lump(b: MeshBuilder, at: Vector3, r: float, color: Color) -> void:
	var c := at + Vector3(0, r * 0.4, 0)
	var top := c + Vector3(0, r * 0.7, 0)
	var ring := [c + Vector3(r, 0, 0), c + Vector3(0, 0, r), c + Vector3(-r, 0, 0), c + Vector3(0, 0, -r)]
	for i in 4:
		b.tri(ring[i], ring[(i + 1) % 4], top, color, c)
		b.tri(ring[i], ring[(i + 1) % 4], c - Vector3(0, r * 0.4, 0), color, c)
