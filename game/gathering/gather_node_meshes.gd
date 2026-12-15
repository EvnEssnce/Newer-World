class_name GatherNodeMeshes
extends RefCounted
## The ore and wood gathering nodes' models (GatherNodeVisual), built in code
## with MeshBuilder like the map's decor (DecorMeshes' pine tiers and rock
## blobs), so their faces carry texture slots (G1e: bark and leaves on the
## choppable pine, stone on the ore rock) and take ModelTextures' material
## like the forest around them. Coloured from a GatherNodeVisual palette
## (sRGB, the StandardMaterial3D convention) turned linear here, since vertex
## colours are linear. The glinting parts (ore veins, resin streaks) are their
## own meshes: GatherNodeVisual draws them with its animated emissive material.
##
## Visual only: the nodes collide as GatheringSystem's hex prisms
## (data/gathering.cfg collider_radius / collider_height), never from these.
## Meters at scale 1 (GatherNodeVisual scales a tier up), origin on the ground
## under the node's centre. Seeded, so every machine draws the same; pure
## apart from making ArrayMeshes; unit tested (tests/test_gather_node_meshes.gd).

## Where the pine's trunk starts, below the ground (slopes).
const TRUNK_BOTTOM := -0.3
## Where the trunk's top hides inside the crown.
const TRUNK_TOP := 3.5
const TRUNK_RADIUS_BOTTOM := 0.26
const TRUNK_RADIUS_TOP := 0.09
const TRUNK_SIDES := 6
## The pine's skirts of needles: [rim height, radius, height, palette key].
## The last is the crown (the tier's tip colour: tier 1's gold).
const PINE_TIERS := [
	[1.2, 1.3, 1.5, "needles_dark"],
	[1.85, 1.05, 1.35, "needles"],
	[2.5, 0.8, 1.2, "needles_light"],
	[3.05, 0.56, 1.15, "crown"],
]
## The resin streaks: [height of the centre, length] each, on every other
## trunk face.
const RESIN := [[0.8, 0.55], [1.15, 0.7], [1.45, 0.85]]
## How far the ore rock reaches from its centre, and its top (m).
const ORE_RADIUS := 1.2
const ORE_TOP := 0.85
const VEINS := 5


## A palette entry as a linear vertex colour (palettes are sRGB).
static func lin(palette: Dictionary, key: String) -> Color:
	return (palette[key] as Color).srgb_to_linear()


## The choppable pine: a bark trunk under four leaf skirts, the top one in
## the palette's crown colour.
static func pine(palette: Dictionary) -> ArrayMesh:
	var b := MeshBuilder.new(310)
	b.slot = ModelTextures.Slot.BARK
	b.cylinder(Vector3(0, TRUNK_BOTTOM, 0), Vector3(0, TRUNK_TOP, 0), TRUNK_RADIUS_BOTTOM, TRUNK_RADIUS_TOP,
			TRUNK_SIDES, lin(palette, "bark"))
	b.slot = ModelTextures.Slot.LEAVES
	var needles := lin(palette, "needles")
	var shades := {"needles_dark": needles.darkened(0.2), "needles": needles,
		"needles_light": needles.lightened(0.12), "crown": lin(palette, "crown")}
	for i in PINE_TIERS.size():
		var t: Array = PINE_TIERS[i]
		DecorMeshes.pine_tier(b, t[0], t[1], t[2], 8 if i < PINE_TIERS.size() - 1 else 7, shades[t[3]],
				0.45 * i)
	return b.to_mesh()


## The trunk's radius to the middle of a face at height `y` (its apothem).
static func trunk_face_radius(y: float) -> float:
	var t := clampf((y - TRUNK_BOTTOM) / (TRUNK_TOP - TRUNK_BOTTOM), 0.0, 1.0)
	return lerpf(TRUNK_RADIUS_BOTTOM, TRUNK_RADIUS_TOP, t) * cos(PI / TRUNK_SIDES)


## The resin streaks, lying on every other trunk face (no slot: the glint's
## own material).
static func resin() -> ArrayMesh:
	var b := MeshBuilder.new(311)
	b.color_jitter = 0.0
	for i in RESIN.size():
		var at: Array = RESIN[i]
		# MeshBuilder.cylinder's faces have their middles between its corners.
		var angle := TAU * (2 * i + 0.5) / TRUNK_SIDES
		var out := Vector3(cos(angle), 0, sin(angle))
		var y: float = at[0]
		var centre := out * (trunk_face_radius(y) + 0.012) + Vector3(0, y, 0)
		b.box(centre, Basis(out.cross(Vector3.UP), Vector3.UP, out), Vector3(0.09, at[1], 0.05), Color.WHITE)
	return b.to_mesh()


## A chopped pine's stump (bark sides, a cut top in the palette's `cut`).
static func stump(palette: Dictionary) -> ArrayMesh:
	var b := MeshBuilder.new(312)
	b.slot = ModelTextures.Slot.BARK
	b.cylinder(Vector3(0, TRUNK_BOTTOM, 0), Vector3(0, 0.45, 0), 0.3, 0.25, TRUNK_SIDES, lin(palette, "bark"))
	b.slot = ModelTextures.Slot.WOOD
	var cut := lin(palette, "cut")
	for i in TRUNK_SIDES:
		var a0 := TAU * i / TRUNK_SIDES
		var a1 := TAU * (i + 1) / TRUNK_SIDES
		b.tri(Vector3(cos(a0) * 0.25, 0.45, sin(a0) * 0.25), Vector3(cos(a1) * 0.25, 0.45, sin(a1) * 0.25),
				Vector3(0, 0.47, 0), cut, Vector3(0, 0.2, 0))
	return b.to_mesh()


## The ore rock's pieces ([points, faces] each: a big rounded rock and a
## smaller one leaning on it), the same every call.
static func _ore_pieces() -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 320
	var pieces := [
		DecorMeshes.blob(rng, Vector3(0, 0.3, 0), Vector3(0.95, 0.55, 0.78), 0.12, true),
		DecorMeshes.blob(rng, Vector3(0.72, 0.12, 0.38), Vector3(0.45, 0.4, 0.42), 0.18, false),
	]
	# Fit inside ORE_RADIUS and under ORE_TOP.
	var reach := 0.0
	var high := -INF
	for piece: Array in pieces:
		for p: Vector3 in piece[0]:
			reach = maxf(reach, Vector2(p.x, p.z).length())
			high = maxf(high, p.y)
	var xz := minf(1.0, ORE_RADIUS / reach)
	var y := minf(1.0, ORE_TOP / high)
	for piece: Array in pieces:
		var points: PackedVector3Array = piece[0]
		for i in points.size():
			points[i] = Vector3(points[i].x * xz, points[i].y * y, points[i].z * xz)
		piece[0] = points  # packed arrays are copies
	return pieces


## The ore rock: stone faces, lighter on top, darker underneath.
static func ore(palette: Dictionary) -> ArrayMesh:
	var b := MeshBuilder.new(321)
	b.color_jitter = 0.07
	b.slot = ModelTextures.Slot.STONE
	var stone := lin(palette, "stone")
	var light := stone.lightened(0.18)
	var dark := lin(palette, "rubble").darkened(0.1)
	for piece: Array in _ore_pieces():
		var points: PackedVector3Array = piece[0]
		var inside := _centre(points)
		for face: Array in piece[1]:
			var a := points[face[0]]
			var c1 := points[face[1]]
			var c2 := points[face[2]]
			var n := _normal(a, c1, c2, inside)
			var color := stone
			if n.y > 0.55:
				color = light
			elif n.y < -0.25:
				color = dark
			b.tri(a, c1, c2, color, inside)
	return b.to_mesh()


## The ore's glinting veins: thin slabs on VEINS of the big rock's side
## faces, spread around it (no slot: the glint's own material).
static func veins() -> ArrayMesh:
	var b := MeshBuilder.new(322)
	b.color_jitter = 0.0
	var piece: Array = _ore_pieces()[0]
	var points: PackedVector3Array = piece[0]
	var inside := _centre(points)
	for i in VEINS:
		var angle := TAU * i / VEINS + 0.3
		var want := Vector3(cos(angle), 0.15, sin(angle)).normalized()
		var best := -INF
		var spot := Vector3.ZERO
		var normal := Vector3.UP
		for face: Array in piece[1]:
			var a := points[face[0]]
			var c1 := points[face[1]]
			var c2 := points[face[2]]
			var n := _normal(a, c1, c2, inside)
			if n.dot(want) > best:
				best = n.dot(want)
				spot = (a + c1 + c2) / 3.0
				normal = n
		var side := normal.cross(Vector3.UP).normalized()
		var up := side.cross(normal).normalized().rotated(normal, 0.5 + 0.35 * (i % 3))
		var basis := Basis(up.cross(normal).normalized(), up, normal)
		b.box(spot + normal * 0.01, basis, Vector3(0.09, 0.4, 0.05), Color.WHITE)
	return b.to_mesh()


## A mined-out node: a ring of stone chunks.
static func rubble(palette: Dictionary) -> ArrayMesh:
	var b := MeshBuilder.new(323)
	b.color_jitter = 0.07
	b.slot = ModelTextures.Slot.STONE
	var color := lin(palette, "rubble")
	for i in 4:
		var angle := i * TAU / 4.0
		var piece: Array = DecorMeshes.blob(b.rng, Vector3(cos(angle) * 0.45, 0.06, sin(angle) * 0.4),
				Vector3(0.28, 0.17, 0.25), 0.2, false)
		var points: PackedVector3Array = piece[0]
		var inside := _centre(points)
		for face: Array in piece[1]:
			b.tri(points[face[0]], points[face[1]], points[face[2]], color, inside)
	return b.to_mesh()


static func _centre(points: PackedVector3Array) -> Vector3:
	var sum := Vector3.ZERO
	for p in points:
		sum += p
	return sum / points.size()


static func _normal(a: Vector3, b: Vector3, c: Vector3, inside: Vector3) -> Vector3:
	var n := (b - a).cross(c - a).normalized()
	return -n if n.dot((a + b + c) / 3.0 - inside) < 0.0 else n
