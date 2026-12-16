class_name GatherNodeMeshes
extends RefCounted
## The gathering nodes' models (GatherNodeVisual), built in code with
## MeshBuilder like the map's decor (DecorMeshes' pine tiers and rock blobs),
## so their faces carry texture slots (G1e: bark and leaves on the choppable
## pine, stone on the ore rock and its seams) and take ModelTextures' material
## like the forest around them. Coloured from a GatherNodeVisual palette
## (sRGB, the StandardMaterial3D convention) turned linear here, since vertex
## colours are linear. The ore's seams (veins) are the rock's own stone tinted
## the palette's `vein`, with the rock stained round them; only the ore's
## metal flecks and the pine's resin streaks are their own meshes, drawn with
## GatherNodeVisual's animated emissive material. The fiber node is a clump
## of wheat-like stalks (fiber; cut: stubble) that sways like the trees.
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
## The ore's seams (seam_layout): main seams (each with one or two thinner
## branches), their widths (m, the widest stretch; they taper to the ends),
## how many steps each runs and the angle of one step (radians round the
## rock's centre, ~8 cm), how much it may turn per step (radians).
const SEAMS := 5
const SEAM_WIDTHS := [0.24, 0.15, 0.2, 0.1, 0.17]
const SEAM_STEPS := Vector2i(9, 13)
const SEAM_STEP := 0.13
const SEAM_WANDER := 0.45
## A seam's ridge over the rock (m), the chance a cross-section sinks under
## the surface instead (the seam breaks there) and how deep its sunk ends lie
## (m, below the surface), how far its edges dig into the rock, and where it
## stops near the ground.
const SEAM_RAISE := Vector2(0.008, 0.03)
const SEAM_BREAK_CHANCE := 0.15
const SEAM_END_RAISE := -0.012
const SEAM_EDGE_SINK := 0.012
const SEAM_MIN_Y := 0.05
## Half-buried lumps on the seams: how many, their size (m) and how much of
## it is under the surface (fraction of the size).
const LUMPS := 6
## The rock's faces within STAIN_REACH m of a seam take up to STAIN of the
## vein colour (rust bleeding into the stone).
const STAIN_REACH := 0.25
const STAIN := 0.3
const LUMP_SIZE := Vector2(0.04, 0.08)
const LUMP_SINK := 0.4
## The glinting flecks: only on stretches raised at least this much (m),
## lifted this far off the ridge, this big (m, corner to centre).
const FLECK_MIN_RAISE := 0.0
const FLECK_LIFT := 0.003
const FLECK_SIZE := Vector2(0.012, 0.022)
## The fiber clump (fiber/stubble, m at scale 1): its stalks, the disc they
## stand in, where their feet start (under the ground, for slopes), their
## height range, lean (degrees, outward) and radius, the grain heads' length,
## kernels per head (two rows), awns per head and their length, a kernel's
## width, the low leaf blades (count, length, width), the cut stubble's height
## and how many seeded variants GatherNodeVisual picks from.
const FIBER_STALKS := 20
const FIBER_RADIUS := 0.38
const FIBER_FOOT := -0.08
const FIBER_HEIGHT := Vector2(0.95, 1.3)
const FIBER_LEAN := Vector2(3.0, 14.0)
const FIBER_STALK_RADIUS := 0.017
const FIBER_HEAD := Vector2(0.2, 0.28)
const FIBER_KERNELS := 10
const FIBER_AWNS := 4
const AWN_LENGTH := Vector2(0.08, 0.14)
const AWN_WIDTH := 0.008
const KERNEL_WIDTH := 0.05
const FIBER_BLADES := 6
const FIBER_BLADE_LENGTH := Vector2(0.45, 0.7)
const FIBER_BLADE_WIDTH := 0.05
const STUBBLE_HEIGHT := Vector2(0.08, 0.18)
const FIBER_VARIANTS := 4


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


## The ore rock: stone faces, lighter on top, darker underneath, stained
## toward the vein colour near the seams (veins()).
static func ore(palette: Dictionary) -> ArrayMesh:
	var b := MeshBuilder.new(321)
	b.color_jitter = 0.07
	b.slot = ModelTextures.Slot.STONE
	var stone := lin(palette, "stone")
	var light := stone.lightened(0.18)
	var dark := lin(palette, "rubble").darkened(0.1)
	var vein := lin(palette, "vein")
	var seam_points := PackedVector3Array()
	for seam: Array in seam_layout():
		for section: Dictionary in seam:
			seam_points.append(section.centre)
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
			# Rust stains the stone round the seams.
			var near := INF
			for p in seam_points:
				near = minf(near, p.distance_to((a + c1 + c2) / 3.0))
			if near < STAIN_REACH:
				color = color.lerp(vein, STAIN * (1.0 - near / STAIN_REACH))
			b.tri(a, c1, c2, color, inside)
	return b.to_mesh()


## The ore's veins: seams of ore-bearing stone grown across the big rock's
## faces (seam_layout), each a low ridge whose edges dig into the rock, so its
## outline is wherever it breaks the surface (ragged, never a rectangle), and
## sections that sink under the surface break it up. Lumps of the same stone
## sit half buried along them. Stone slot, coloured from the palette's
## `vein`, mottled: the rock's own texture tinted rust (tier 1). Drawn with the
## rock's material; only `flecks()` glint.
static func veins(palette: Dictionary) -> ArrayMesh:
	var b := MeshBuilder.new(322)
	b.color_jitter = 0.12
	b.slot = ModelTextures.Slot.STONE
	var vein := lin(palette, "vein")
	var shades := [vein, vein.darkened(0.3), vein.lightened(0.12), vein.darkened(0.15)]
	var inside := ore_centre()
	var seams := seam_layout()
	for seam: Array in seams:
		for i in seam.size() - 1:
			var s0: Dictionary = seam[i]
			var s1: Dictionary = seam[i + 1]
			var color: Color = shades[b.rng.randi() % shades.size()]
			# Two sloping sides per stretch: a ridge lit from one side.
			b.tri(s0.left, s0.centre, s1.centre, color, inside)
			b.tri(s0.left, s1.centre, s1.left, color, inside)
			var other := color.darkened(0.12)
			b.tri(s0.centre, s0.right, s1.right, other, inside)
			b.tri(s0.centre, s1.right, s1.centre, other, inside)
	# Half-buried lumps on the seams' visible stretches.
	var rng := RandomNumberGenerator.new()
	rng.seed = 325
	var spots := _lump_spots(seams, rng)
	for spot: Array in spots:
		var at: Vector3 = spot[0]
		var normal: Vector3 = spot[1]
		var size: float = spot[2]
		var piece: Array = DecorMeshes.blob(rng, at - normal * size * LUMP_SINK, Vector3(size, size * 0.8, size),
				0.25, false)
		var points: PackedVector3Array = piece[0]
		var centre := _centre(points)
		var color: Color = shades[rng.randi() % shades.size()]
		for face: Array in piece[1]:
			b.tri(points[face[0]], points[face[1]], points[face[2]], color, centre)
	return b.to_mesh()


## The metal flecks in the seams: small chips on the ridges' visible
## stretches (no slot: GatherNodeVisual's glinting material).
static func flecks() -> ArrayMesh:
	var b := MeshBuilder.new(326)
	b.color_jitter = 0.0
	for seam: Array in seam_layout():
		for i in seam.size() - 1:
			var s0: Dictionary = seam[i]
			var s1: Dictionary = seam[i + 1]
			if minf(s0.raise, s1.raise) < FLECK_MIN_RAISE:
				continue
			for k in b.rng.randi_range(1, 3):
				var t := b.rng.randf_range(0.15, 0.85)
				var normal: Vector3 = (s0.normal as Vector3).lerp(s1.normal, t).normalized()
				var at: Vector3 = (s0.centre as Vector3).lerp(s1.centre, t) + normal * FLECK_LIFT
				var u := normal.cross(Vector3.UP if absf(normal.y) < 0.9 else Vector3.RIGHT).normalized()
				u = u.rotated(normal, b.rng.randf() * TAU)
				var v := normal.cross(u)
				var size := b.rng.randf_range(FLECK_SIZE.x, FLECK_SIZE.y)
				b.tri(at + u * size, at + (-u * 0.5 + v * 0.8) * size, at + (-u * 0.6 - v * 0.7) * size,
						Color.WHITE, at - normal)
	return b.to_mesh()


## The big rock's centre (the point the seams are cast from).
static func ore_centre() -> Vector3:
	return _centre(_ore_pieces()[0][0])


## Where a ray from the big rock's centre along `dir` leaves it: [point,
## outward face normal] (the rock is star-shaped about its centre).
static func ore_surface(dir: Vector3) -> Array:
	var piece: Array = _ore_pieces()[0]
	return _surface(piece[0], piece[1], _centre(piece[0]), dir)


## The seams across the big rock, the same every call: an Array of seams,
## each an Array of cross-sections ({dir, centre, left, right, normal, raise,
## width}): `centre` is `raise` m over (below 0: under) the surface where the
## ray along `dir` leaves it, `left`/`right` SEAM_EDGE_SINK m under the
## surface `width` apart. SEAMS main seams wander from points spread round
## the rock (SEAM_WIDTHS), each with one or two thinner branches; the ends
## taper to nothing; a seam stops before it goes under the ground.
static func seam_layout() -> Array:
	var piece: Array = _ore_pieces()[0]
	var points: PackedVector3Array = piece[0]
	var faces: Array = piece[1]
	var inside := _centre(points)
	var rng := RandomNumberGenerator.new()
	rng.seed = 324
	var seams := []
	for i in SEAMS:
		var angle := TAU * i / SEAMS + rng.randf_range(-0.4, 0.4)
		var dir := Vector3(cos(angle), rng.randf_range(-0.05, 0.3), sin(angle)).normalized()
		# Mostly up and over the rock or slanting across its side.
		var heading := (Vector3.UP - dir * dir.y).normalized().rotated(dir, rng.randf_range(-1.1, 1.1))
		var width: float = SEAM_WIDTHS[i % SEAM_WIDTHS.size()]
		var seam := _walk(rng, points, faces, inside, dir, heading, rng.randi_range(SEAM_STEPS.x, SEAM_STEPS.y),
				width)
		seams.append(seam)
		for k in 1 + i % 2:
			if seam.size() < 5:
				break
			var from: Dictionary = seam[rng.randi_range(2, seam.size() - 3)]
			var turn := rng.randf_range(0.6, 1.1) * (1.0 if rng.randf() < 0.5 else -1.0)
			var branch := _walk(rng, points, faces, inside, from.dir, (from.heading as Vector3).rotated(from.dir, turn),
					rng.randi_range(3, 5), width * 0.55)
			if branch.size() > 1:
				seams.append(branch)
	return seams


static func _walk(rng: RandomNumberGenerator, points: PackedVector3Array, faces: Array, inside: Vector3,
		dir: Vector3, heading: Vector3, steps: int, width: float) -> Array:
	var out := []
	for s in steps + 1:
		var hit := _surface(points, faces, inside, dir)
		var at: Vector3 = hit[0]
		if at.y < SEAM_MIN_Y:
			# Near the ground: the last stretch sinks into the stone.
			if not out.is_empty():
				var last: Dictionary = out[-1]
				last.centre = (last.centre as Vector3) - (last.normal as Vector3) * (last.raise - SEAM_END_RAISE)
				last.raise = SEAM_END_RAISE
			break
		var normal: Vector3 = hit[1]
		var t := float(s) / steps
		var w := width * sqrt(sin(PI * t)) * rng.randf_range(0.55, 1.35)
		var side := dir.cross(heading).normalized()
		var r := (at - inside).length()
		var left: Array = _surface(points, faces, inside, (dir + side * w * rng.randf_range(0.35, 0.65) / r).normalized())
		var right: Array = _surface(points, faces, inside, (dir - side * w * rng.randf_range(0.35, 0.65) / r).normalized())
		# The ends sink, so a seam fades into the stone; elsewhere a ridge or,
		# now and then, a break where it runs under the surface.
		var raise := rng.randf_range(SEAM_RAISE.x, SEAM_RAISE.y)
		if rng.randf() < SEAM_BREAK_CHANCE:
			raise = rng.randf_range(SEAM_END_RAISE, -0.004)
		if s == 0 or s == steps:
			raise = SEAM_END_RAISE
		out.append({"dir": dir, "heading": heading, "centre": at + normal * raise,
			"left": (left[0] as Vector3) - (left[1] as Vector3) * SEAM_EDGE_SINK,
			"right": (right[0] as Vector3) - (right[1] as Vector3) * SEAM_EDGE_SINK,
			"normal": normal, "raise": raise, "width": w})
		# Wander: turn a little, then step along the heading, carrying it.
		heading = heading.rotated(dir, rng.randf_range(-SEAM_WANDER, SEAM_WANDER))
		var next := (dir * cos(SEAM_STEP) + heading * sin(SEAM_STEP)).normalized()
		heading = (heading * cos(SEAM_STEP) - dir * sin(SEAM_STEP))
		heading = (heading - next * heading.dot(next)).normalized()
		dir = next
	return out


## [point, normal, size] of each lump: on a visible stretch of a seam.
static func _lump_spots(seams: Array, rng: RandomNumberGenerator) -> Array:
	var candidates := []
	for seam: Array in seams:
		for i in range(1, seam.size() - 1):
			if seam[i].raise > 0.0:
				candidates.append(seam[i])
	var out := []
	for i in mini(LUMPS, candidates.size()):
		var pick: Dictionary = candidates[rng.randi() % candidates.size()]
		candidates.erase(pick)
		var normal: Vector3 = pick.normal
		out.append([(pick.centre as Vector3) - normal * pick.raise, normal,
				rng.randf_range(LUMP_SIZE.x, LUMP_SIZE.y)])
	return out


## Where a ray from `inside` along `dir` leaves the piece: [point, outward
## normal] (the farthest crossing; straight out if it misses).
static func _surface(points: PackedVector3Array, faces: Array, inside: Vector3, dir: Vector3) -> Array:
	var best := -1.0
	var normal := dir
	for face: Array in faces:
		var a := points[face[0]]
		var b := points[face[1]]
		var c := points[face[2]]
		var e1 := b - a
		var e2 := c - a
		var p := dir.cross(e2)
		var det := e1.dot(p)
		if absf(det) < 1e-9:
			continue
		var to := inside - a
		var u := to.dot(p) / det
		if u < -1e-6 or u > 1.0 + 1e-6:
			continue
		var q := to.cross(e1)
		var v := dir.dot(q) / det
		if v < -1e-6 or u + v > 1.0 + 1e-6:
			continue
		var t := e2.dot(q) / det
		if t > best:
			best = t
			normal = _normal(a, b, c, inside)
	if best < 0.0:
		return [inside + dir * 0.5, dir]
	return [inside + dir * best, normal]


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


## The fiber node: a clump of FIBER_STALKS wheat-like stalks (a gentle bend,
## a seeded lean outward), each topped by a grain head (two rows of kernels
## up a tapering spindle, a few awns), and FIBER_BLADES narrow leaf blades low
## down. Palette: `stem` the stalks, `bloom` the heads, `leaves` the blades
## (tier 1 straw and gold). `variant` (0..FIBER_VARIANTS - 1) picks the seed:
## GatherNodeVisual chooses one by the node's position. Everything above the
## ground sways as a stalk (MeshBuilder.stalk); thin parts are two-sided.
static func fiber(palette: Dictionary, variant: int) -> ArrayMesh:
	var b := MeshBuilder.new(330 + variant)
	b.color_jitter = 0.08
	b.stalk = true
	var stem := lin(palette, "stem")
	var head := lin(palette, "bloom")
	var blade := lin(palette, "leaves")
	for i in FIBER_STALKS:
		# Spread over the clump's disc (golden angle), a little jittered.
		var angle := i * 2.39996 + b.rng.randf_range(-0.3, 0.3)
		var r := FIBER_RADIUS * sqrt((i + 0.5) / FIBER_STALKS) * b.rng.randf_range(0.7, 1.1)
		var out := Vector3(cos(angle), 0.0, sin(angle))
		var foot := out * r + Vector3(0, FIBER_FOOT, 0)
		var height := b.rng.randf_range(FIBER_HEIGHT.x, FIBER_HEIGHT.y)
		# Lean outward (more at the rim) and a little to one side.
		var lean := deg_to_rad(b.rng.randf_range(FIBER_LEAN.x, FIBER_LEAN.y)) * (0.4 + 0.6 * r / FIBER_RADIUS)
		var side := out.rotated(Vector3.UP, PI / 2.0) * b.rng.randf_range(-0.3, 0.3)
		var tilt := (out + side).normalized()
		var top := foot + (Vector3.UP * cos(lean) + tilt * sin(lean)) * height
		# The bend: the middle leans half as much.
		var mid := foot + (Vector3.UP * cos(lean * 0.5) + tilt * sin(lean * 0.5)) * height * 0.5
		var stalk_color := stem.lerp(head, b.rng.randf_range(0.0, 0.35))
		b.cylinder(foot, mid, FIBER_STALK_RADIUS, FIBER_STALK_RADIUS * 0.85, 4, stalk_color, angle)
		b.cylinder(mid, top, FIBER_STALK_RADIUS * 0.85, FIBER_STALK_RADIUS * 0.6, 4, stalk_color, angle)
		_grain_head(b, top, (top - mid).normalized(), b.rng.randf_range(FIBER_HEAD.x, FIBER_HEAD.y),
				head.lerp(stem, b.rng.randf_range(0.0, 0.2)))
	for i in FIBER_BLADES:
		var angle := TAU * i / FIBER_BLADES + b.rng.randf_range(-0.4, 0.4)
		var out := Vector3(cos(angle), 0.0, sin(angle))
		var foot := out * b.rng.randf_range(0.03, FIBER_RADIUS * 0.6) + Vector3(0, FIBER_FOOT, 0)
		_blade(b, foot, out, b.rng.randf_range(FIBER_BLADE_LENGTH.x, FIBER_BLADE_LENGTH.y),
				blade.lerp(stem, b.rng.randf_range(0.0, 0.3)))
	return b.to_mesh()


## A cut fiber node: short stubble (open cut tops in the palette's `dry`),
## a few fallen straws and two low blades.
static func stubble(palette: Dictionary) -> ArrayMesh:
	var b := MeshBuilder.new(340)
	b.color_jitter = 0.1
	var dry := lin(palette, "dry")
	var cut := dry.lightened(0.2)
	for i in FIBER_STALKS:
		var angle := i * 2.39996 + b.rng.randf_range(-0.3, 0.3)
		var r := FIBER_RADIUS * sqrt((i + 0.5) / FIBER_STALKS) * b.rng.randf_range(0.7, 1.1)
		var out := Vector3(cos(angle), 0.0, sin(angle))
		var foot := out * r + Vector3(0, FIBER_FOOT, 0)
		var top := foot + (Vector3.UP + out * b.rng.randf_range(0.05, 0.3)).normalized() \
				* b.rng.randf_range(STUBBLE_HEIGHT.x, STUBBLE_HEIGHT.y)
		b.cylinder(foot, top, FIBER_STALK_RADIUS * 1.1, FIBER_STALK_RADIUS, 4, dry, angle)
		# The cut: a flat cap, slanted like a sickle's stroke.
		b.cone(top, top + (out + Vector3.UP).normalized() * 0.004, FIBER_STALK_RADIUS, 4, cut, angle)
	for i in 3:
		var angle := b.rng.randf() * TAU
		var at := Vector3(cos(angle), 0, sin(angle)) * b.rng.randf_range(0.1, FIBER_RADIUS + 0.1)
		var along := Vector3(cos(angle + 1.2), 0.03, sin(angle + 1.2))
		var length := b.rng.randf_range(0.25, 0.45)
		b.cylinder(at + Vector3(0, 0.012, 0), at + along * length + Vector3(0, 0.012, 0), FIBER_STALK_RADIUS,
				FIBER_STALK_RADIUS * 0.7, 4, dry.darkened(0.1))
	for i in 2:
		var out := Vector3(cos(i * PI + 0.7), 0, sin(i * PI + 0.7))
		_blade(b, out * 0.08 + Vector3(0, FIBER_FOOT, 0), out, 0.22, dry.darkened(0.15))
	return b.to_mesh()


## A grain head from `base` along `axis`: a thin core, two rows of kernels
## (little four-sided spindles) getting smaller to the tip, and awns.
static func _grain_head(b: MeshBuilder, base: Vector3, axis: Vector3, length: float, color: Color) -> void:
	var u := axis.cross(Vector3.UP if absf(axis.y) < 0.95 else Vector3.RIGHT).normalized()
	u = u.rotated(axis, b.rng.randf() * TAU)
	var v := axis.cross(u)
	# The spindle the kernels sit on: swelling, then tapering to the tip.
	var swell := base + axis * length * 0.35
	b.cylinder(base, swell, FIBER_STALK_RADIUS, KERNEL_WIDTH * 0.42, 4, color.darkened(0.08), PI / 4.0)
	b.cylinder(swell, base + axis * length, KERNEL_WIDTH * 0.42, FIBER_STALK_RADIUS * 0.3, 4, color.darkened(0.08),
			PI / 4.0)
	var kernel := length / (FIBER_KERNELS * 0.5 + 0.5)
	for k in FIBER_KERNELS:
		var t := (k * 0.5 + 0.25) * kernel / length
		var taper := 1.0 - 0.45 * t
		var out := (u if k % 2 == 0 else -u) * KERNEL_WIDTH * 0.7 * taper
		var c := base + axis * (t * length) + out
		var tip_dir := (axis + out.normalized() * 0.25).normalized()
		_kernel(b, c, tip_dir, out.normalized(), v, kernel * 0.62 * taper + 0.006, KERNEL_WIDTH * taper,
				color.lightened(0.06 * (k % 3)))
	# Awns: long thin spikes off the upper kernels, splayed a little.
	for k in FIBER_AWNS:
		var t := lerpf(0.45, 0.95, float(k) / maxf(FIBER_AWNS - 1, 1))
		var spread := (u if k % 2 == 0 else -u) * 0.3 + v * b.rng.randf_range(-0.2, 0.2)
		var from := base + axis * (t * length) + spread.normalized() * KERNEL_WIDTH * 0.4
		var to := from + (axis + spread).normalized() * b.rng.randf_range(AWN_LENGTH.x, AWN_LENGTH.y)
		var dir := (to - from).normalized()
		var w := dir.cross(v if absf(dir.dot(v)) < 0.9 else u).normalized() * AWN_WIDTH * 0.5
		_two_sided(b, from - w, from + w, to, color.lightened(0.1))


## One kernel: a four-sided double spindle around `centre`, its long axis
## along `along`, `length` long and `width` wide.
static func _kernel(b: MeshBuilder, centre: Vector3, along: Vector3, out: Vector3, v: Vector3, length: float,
		width: float, color: Color) -> void:
	var bottom := centre - along * length * 0.5
	var tip := centre + along * length * 0.5
	var ring := [centre + out * width * 0.5, centre + v * width * 0.35, centre - out * width * 0.3,
		centre - v * width * 0.35]
	for i in 4:
		var a: Vector3 = ring[i]
		var c: Vector3 = ring[(i + 1) % 4]
		b.tri(a, c, tip, color, centre)
		b.tri(a, c, bottom, color.darkened(0.12), centre)


## A narrow leaf blade from `foot`, arching out along `out` and drooping at
## the tip: two stretches, both sides drawn.
static func _blade(b: MeshBuilder, foot: Vector3, out: Vector3, length: float, color: Color) -> void:
	var side := out.cross(Vector3.UP).normalized() * FIBER_BLADE_WIDTH * 0.5
	var bend := foot + (Vector3.UP * 0.8 + out * 0.45).normalized() * length * 0.55
	var tip := bend + (Vector3.UP * 0.1 + out).normalized() * length * 0.45 - Vector3(0, length * 0.12, 0)
	_two_sided(b, foot - side, foot + side, bend + side * 0.8, color)
	_two_sided(b, foot - side, bend + side * 0.8, bend - side * 0.8, color)
	_two_sided(b, bend - side * 0.8, bend + side * 0.8, tip, color.lightened(0.05))


## A triangle seen from both sides (back faces are culled).
static func _two_sided(b: MeshBuilder, a: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	var n := (c - a).cross(d - a)
	if n.length_squared() < 1e-12:
		return
	var mid := (a + c + d) / 3.0
	n = n.normalized() * 0.01
	b.tri(a, c, d, color, mid - n)
	b.tri(a, c, d, color, mid + n)
