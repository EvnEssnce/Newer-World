@tool
class_name DecorMeshes
extends RefCounted
## Procedural low-poly models for a map's decor (MapDecor): pines, broadleaf
## trees (one autumn variant) and boulders, flat-shaded, coloured per face
## (one material using vertex colours). Each variant is built from its own
## seed, so every machine draws the same ones.
##
## Cosmetic only: collision stays MapDecor's hex prisms, so the models may use
## trig. They're sized to those colliders: a trunk no wider than the trunk
## prism near the ground, a rock's top at the rock prism's top.
##
## Meters at scale 1; the origin is the ground under the trunk (a rock's
## centre on the ground). Pure apart from making ArrayMeshes; unit tested.

const PINE_VARIANTS := 3
## Broadleaf variants; the last is the autumn one.
const BROADLEAF_VARIANTS := 3
const TREE_VARIANTS := PINE_VARIANTS + BROADLEAF_VARIANTS
const ROCK_VARIANTS := 4
## How tall a rock is above its origin (the rock prism's top is 0.9 at scale 1).
const ROCK_TOP := 0.88
## How far a rock goes below its origin (buried, so slopes don't show a gap).
const ROCK_BOTTOM := -0.45
## Widest a rock reaches from its centre (the rock prism's radius is 1.0).
const ROCK_RADIUS := 1.15
## Where the trunk starts, below the ground (slopes).
const TRUNK_BOTTOM := -0.4
## Share of autumn trees among broadleaf ones.
const AUTUMN_SHARE := 0.12

const BARK := Color(0.27, 0.18, 0.12)
const BARK_DARK := Color(0.2, 0.14, 0.1)
const PINE_DARK := Color(0.07, 0.18, 0.1)
const PINE_MID := Color(0.1, 0.25, 0.13)
const PINE_LIGHT := Color(0.15, 0.32, 0.16)
const LEAF_DARK := Color(0.19, 0.32, 0.13)
const LEAF_MID := Color(0.28, 0.44, 0.17)
const LEAF_LIGHT := Color(0.38, 0.54, 0.21)
const AUTUMN_DARK := Color(0.48, 0.2, 0.09)
const AUTUMN_MID := Color(0.68, 0.33, 0.12)
const AUTUMN_LIGHT := Color(0.82, 0.52, 0.17)
const STONE := Color(0.42, 0.41, 0.39)
const STONE_DARK := Color(0.29, 0.28, 0.27)
const STONE_LIGHT := Color(0.5, 0.49, 0.46)
const MOSS := Color(0.27, 0.36, 0.17)

const _PHI := 1.618033988749895
const _ICO_POINTS := [
	Vector3(-1, _PHI, 0), Vector3(1, _PHI, 0), Vector3(-1, -_PHI, 0), Vector3(1, -_PHI, 0),
	Vector3(0, -1, _PHI), Vector3(0, 1, _PHI), Vector3(0, -1, -_PHI), Vector3(0, 1, -_PHI),
	Vector3(_PHI, 0, -1), Vector3(_PHI, 0, 1), Vector3(-_PHI, 0, -1), Vector3(-_PHI, 0, 1)]
const _ICO_FACES := [
	[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11],
	[1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8],
	[3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9],
	[4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]]


## Flat-shaded triangles with a colour each.
class Builder:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var rng := RandomNumberGenerator.new()
	## How much each face's colour varies (fraction), for a faceted look.
	var color_jitter := 0.05

	func _init(seed_value: int) -> void:
		rng.seed = seed_value

	## One triangle facing away from `inside` (a point inside its piece).
	func tri(a: Vector3, b: Vector3, c: Vector3, color: Color, inside: Vector3) -> void:
		var n := (b - a).cross(c - a)
		if n.length_squared() < 1e-10:
			return
		if n.dot((a + b + c) / 3.0 - inside) < 0.0:
			var swap := b
			b = c
			c = swap
			n = -n
		n = n.normalized()
		var k := 1.0 + rng.randf_range(-color_jitter, color_jitter)
		var shaded := Color(color.r * k, color.g * k, color.b * k)
		# Godot's front faces wind clockwise as seen from outside.
		for p in [a, c, b]:
			verts.append(p)
			normals.append(n)
			colors.append(shaded)

	func to_mesh() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colors
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return mesh


## Which tree model stands at (x, z): pines grow more to the north (−z, the
## harder, rockier end of Ashvale), broadleaf trees to the south.
static func tree_variant(x: float, z: float) -> int:
	var pine_chance := clampf(0.5 - z / 300.0, 0.2, 0.9)
	if _hash(x, z, 0) < pine_chance:
		return mini(int(_hash(x, z, 1) * PINE_VARIANTS), PINE_VARIANTS - 1)
	if _hash(x, z, 2) < AUTUMN_SHARE:
		return TREE_VARIANTS - 1
	return PINE_VARIANTS + mini(int(_hash(x, z, 3) * (BROADLEAF_VARIANTS - 1)), BROADLEAF_VARIANTS - 2)


static func is_pine(variant: int) -> bool:
	return variant < PINE_VARIANTS


static func rock_variant(x: float, z: float) -> int:
	return mini(int(_hash(x, z, 4) * ROCK_VARIANTS), ROCK_VARIANTS - 1)


## 0..1 from a position and a salt, the same on every machine for the same
## numbers (cosmetic choices only).
static func _hash(x: float, z: float, salt: int) -> float:
	return fposmod(sin(x * 12.9898 + z * 78.233 + salt * 37.719) * 43758.5453, 1.0)


static func tree(variant: int) -> ArrayMesh:
	if is_pine(variant):
		return _pine(variant)
	return _broadleaf(variant - PINE_VARIANTS, variant == TREE_VARIANTS - 1)


static func rock(variant: int) -> ArrayMesh:
	var b := Builder.new(500 + variant)
	b.color_jitter = 0.07
	var pieces: Array = []  # [points, faces]
	match variant:
		0:  # a rounded boulder
			pieces.append(_blob(b.rng, Vector3.ZERO, Vector3(1.0, 0.8, 0.9), 0.16, true))
		1:  # a flat slab, its top cut level
			var slab: Array = _blob(b.rng, Vector3.ZERO, Vector3(1.25, 0.6, 0.95), 0.12, true)
			var points: PackedVector3Array = slab[0]
			for i in points.size():
				var p := points[i]
				p.y = minf(p.y, 0.32)
				points[i] = p
			slab[0] = points  # packed arrays are copies
			pieces.append(slab)
		2:  # a tall, angular stone
			pieces.append(_blob(b.rng, Vector3.ZERO, Vector3(0.8, 1.0, 0.75), 0.26, false))
		_:  # a boulder with two small stones beside it
			pieces.append(_blob(b.rng, Vector3(-0.15, 0, 0), Vector3(0.85, 0.75, 0.8), 0.16, true))
			pieces.append(_blob(b.rng, Vector3(0.85, -0.25, 0.4), Vector3(0.35, 0.3, 0.32), 0.2, false))
			pieces.append(_blob(b.rng, Vector3(0.45, -0.3, -0.8), Vector3(0.28, 0.24, 0.3), 0.2, false))
	_fit_rock(pieces)
	var mossy := variant != 2
	for piece: Array in pieces:
		var points: PackedVector3Array = piece[0]
		var inside := Vector3.ZERO
		for p in points:
			inside += p
		inside /= points.size()
		for face: Array in piece[1]:
			var a := points[face[0]]
			var c1 := points[face[1]]
			var c2 := points[face[2]]
			var n := (c1 - a).cross(c2 - a).normalized()
			if n.dot((a + c1 + c2) / 3.0 - inside) < 0.0:
				n = -n
			var color := STONE
			if n.y > 0.72 and mossy:
				color = MOSS
			elif n.y > 0.4:
				color = STONE_LIGHT
			elif n.y < -0.25:
				color = STONE_DARK
			b.tri(a, c1, c2, color, inside)
	return b.to_mesh()


## Squeezes a rock's pieces into the rock prism: bottom at ROCK_BOTTOM, top at
## ROCK_TOP, no farther than ROCK_RADIUS from the centre.
static func _fit_rock(pieces: Array) -> void:
	var low := INF
	var high := -INF
	var reach := 0.0
	for piece: Array in pieces:
		for p: Vector3 in piece[0]:
			low = minf(low, p.y)
			high = maxf(high, p.y)
			reach = maxf(reach, Vector2(p.x, p.z).length())
	var y_scale := (ROCK_TOP - ROCK_BOTTOM) / (high - low)
	var xz_scale := minf(1.0, ROCK_RADIUS / reach)
	for piece: Array in pieces:
		var points: PackedVector3Array = piece[0]
		for i in points.size():
			var p := points[i]
			points[i] = Vector3(p.x * xz_scale, ROCK_BOTTOM + (p.y - low) * y_scale, p.z * xz_scale)
		piece[0] = points  # packed arrays are copies


## A jittered icosahedron (subdivided once when `smooth`): [points, faces].
## Points move along their direction by up to ±`jitter`, then scale by `size`.
static func _blob(rng: RandomNumberGenerator, center: Vector3, size: Vector3, jitter: float,
		smooth: bool) -> Array:
	var points := PackedVector3Array()
	for p: Vector3 in _ICO_POINTS:
		points.append(p.normalized())
	var faces: Array = _ICO_FACES.duplicate(true)
	if smooth:
		var midpoints := {}
		var split: Array = []
		for f: Array in faces:
			var m := []
			for k in 3:
				var i: int = f[k]
				var j: int = f[(k + 1) % 3]
				var key := Vector2i(mini(i, j), maxi(i, j))
				if not midpoints.has(key):
					midpoints[key] = points.size()
					points.append(((points[i] + points[j]) / 2.0).normalized())
				m.append(midpoints[key])
			split.append([f[0], m[0], m[2]])
			split.append([f[1], m[1], m[0]])
			split.append([f[2], m[2], m[1]])
			split.append([m[0], m[1], m[2]])
		faces = split
	for i in points.size():
		var p := points[i] * (1.0 + rng.randf_range(-jitter, jitter))
		points[i] = center + Vector3(p.x * size.x, p.y * size.y, p.z * size.z)
	return [points, faces]


static func _pine(variant: int) -> ArrayMesh:
	var b := Builder.new(100 + variant)
	var tiers: int = [4, 3, 5][variant]
	var width: float = [1.0, 1.15, 0.8][variant]
	var top: float = [7.2, 6.4, 8.2][variant]
	var first := 1.5  # the lowest tier's rim
	var step := (top - 1.6 - first) / float(tiers - 1)
	_frustum(b, Vector3(0, TRUNK_BOTTOM, 0), 0.3, 0.1, first + step * (tiers - 1) + 0.5 - TRUNK_BOTTOM,
			6, BARK, Vector3.ZERO, false)
	var greens := [PINE_DARK, PINE_MID, PINE_DARK, PINE_MID, PINE_LIGHT]
	for i in tiers:
		var t := float(i) / float(tiers - 1)
		var radius: float = lerpf(2.1, 0.75, t) * width
		var height := lerpf(2.3, 1.6, t)
		var color: Color = PINE_LIGHT if i == tiers - 1 else greens[i % 4]
		_pine_tier(b, first + step * i, radius, height, 8, color, b.rng.randf() * TAU)
	return b.to_mesh()


## One skirt of needles: a jagged cone with a shallow underside.
static func _pine_tier(b: Builder, y: float, radius: float, height: float, sides: int,
		color: Color, turn: float) -> void:
	var rim := PackedVector3Array()
	for i in sides:
		var angle := turn + TAU * i / sides
		var r := radius * (1.0 if i % 2 == 0 else 0.72) * (1.0 + b.rng.randf_range(-0.08, 0.08))
		var droop := 0.25 if i % 2 == 0 else 0.0
		rim.append(Vector3(cos(angle) * r, y - droop * radius / 2.0, sin(angle) * r))
	var apex := Vector3(b.rng.randf_range(-0.08, 0.08), y + height, b.rng.randf_range(-0.08, 0.08))
	var under := Vector3(0, y + height * 0.22, 0)
	var inside := Vector3(0, y + height * 0.3, 0)
	var dark := color.darkened(0.35)
	for i in sides:
		var a := rim[i]
		var c := rim[(i + 1) % sides]
		b.tri(a, c, apex, color, inside)
		b.tri(a, c, under, dark, Vector3(0, y + height * 0.6, 0))


static func _broadleaf(variant: int, autumn: bool) -> ArrayMesh:
	var b := Builder.new(200 + variant + (10 if autumn else 0))
	var dark := AUTUMN_DARK if autumn else LEAF_DARK
	var mid := AUTUMN_MID if autumn else LEAF_MID
	var light := AUTUMN_LIGHT if autumn else LEAF_LIGHT
	var trunk_top := 2.8 if variant == 0 else 3.4
	var lean := Vector3(b.rng.randf_range(-0.25, 0.25), 0, b.rng.randf_range(-0.25, 0.25))
	_frustum(b, Vector3(0, TRUNK_BOTTOM, 0), 0.3, 0.17, trunk_top - TRUNK_BOTTOM, 6, BARK, lean, true)
	var fork := Vector3(lean.x, trunk_top, lean.z)
	# Two branches out of the fork.
	for i in 2:
		var angle := b.rng.randf() * PI + PI * i
		var out := Vector3(cos(angle), 0, sin(angle)) * 1.0
		_frustum(b, fork - Vector3(0, 0.4, 0), 0.13, 0.06, 1.3, 5, BARK_DARK, out, false)
	# The crown: overlapping blobs, a big one over the fork and smaller around it.
	var crown := fork + Vector3(0, 1.6 if variant == 0 else 1.9, 0)
	var blobs := [[crown, Vector3(1.9, 1.5, 1.9)]]
	var around := 4 if variant == 0 else 5
	for i in around:
		var angle := TAU * i / around + b.rng.randf_range(-0.3, 0.3)
		var r := b.rng.randf_range(1.1, 1.5)
		var size := b.rng.randf_range(1.0, 1.35)
		var offset := Vector3(cos(angle) * r, b.rng.randf_range(-0.7, 0.6), sin(angle) * r)
		blobs.append([crown + offset, Vector3(size, size * 0.85, size)])
	if variant == 1:  # a taller crown: one more on top
		blobs.append([crown + Vector3(0.2, 1.4, -0.1), Vector3(1.1, 1.0, 1.1)])
	for blob: Array in blobs:
		var piece: Array = _blob(b.rng, blob[0], blob[1], 0.14, false)
		var points: PackedVector3Array = piece[0]
		for face: Array in piece[1]:
			var a := points[face[0]]
			var c1 := points[face[1]]
			var c2 := points[face[2]]
			var n := (c1 - a).cross(c2 - a).normalized()
			if n.dot((a + c1 + c2) / 3.0 - blob[0]) < 0.0:
				n = -n
			var color := mid
			if n.y > 0.45:
				color = light
			elif n.y < -0.2:
				color = dark
			b.tri(a, c1, c2, color, blob[0])
	return b.to_mesh()


## A tapered prism standing on `base`, its top shifted by `lean`.
static func _frustum(b: Builder, base: Vector3, bottom_radius: float, top_radius: float,
		height: float, sides: int, color: Color, lean: Vector3, cap: bool) -> void:
	var turn := b.rng.randf() * TAU
	var low := PackedVector3Array()
	var high := PackedVector3Array()
	for i in sides:
		var angle := turn + TAU * i / sides
		var dir := Vector3(cos(angle), 0, sin(angle))
		low.append(base + dir * bottom_radius)
		high.append(base + lean + Vector3.UP * height + dir * top_radius)
	var inside := base + lean / 2.0 + Vector3.UP * height / 2.0
	for i in sides:
		var j := (i + 1) % sides
		b.tri(low[i], low[j], high[j], color, inside)
		b.tri(low[i], high[j], high[i], color, inside)
	if cap:
		var centre := base + lean + Vector3.UP * height
		for i in sides:
			b.tri(high[i], high[(i + 1) % sides], centre, color, inside)
