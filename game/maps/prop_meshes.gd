@tool
class_name PropMeshes
extends RefCounted
## Procedural low-poly props (MapProp): braziers, standing stones, ruined
## walls and pillars, crates, barrels, fences, market stalls and the
## sundial's gnomon (Sunfall Vale's landmark). Flat-shaded,
## one vertex-colour surface each (MeshBuilder), seeded per prop so two of a
## kind differ. Colours here are linear, like every vertex colour.
##
## Cosmetic only: a prop collides as MapProp's box (`size`), so this may use
## trig; a ruin wall collides as `ruin_wall_blocks` and a ruin pillar as
## `ruin_pillar_plinth` + `ruin_pillar_hulls` (whole 1/Q m, from the same
## layout the model draws), a sundial as `sundial_blocks`. Each model stands in that box (origin at the middle of its base,
## front toward −Z); stone and posts reach BURY m below it for slopes, and a
## few things lie a little outside it (a stall's awning, a ruin's fallen
## blocks, a lean): at most OUTSIDE m.

const KINDS: Array[String] = ["brazier", "standing_stone", "ruin_wall", "ruin_pillar", "crate",
	"barrel", "fence", "stall", "sundial", "block", "ramp", "plank_ramp", "planks", "pole", "snag",
	"head_gate"]
## How far stone and posts go below the origin (slopes), m.
const BURY := 0.3
## The most a model reaches past its box's sides, m.
const OUTSIDE := 1.0
## Ruin walls' and pillars' layouts and colliders are in whole 1/Q m.
const Q := 64

const STONE := Color(0.3, 0.29, 0.27)
const STONE_DARK := Color(0.21, 0.2, 0.19)
const STONE_LIGHT := Color(0.38, 0.37, 0.35)
const MOSS := Color(0.19, 0.28, 0.11)
const IRON := Color(0.12, 0.12, 0.13)
const IRON_DARK := Color(0.07, 0.07, 0.08)
const WOODS := [Color(0.36, 0.24, 0.14), Color(0.42, 0.3, 0.18), Color(0.3, 0.2, 0.12)]
const WOOD_DARK := Color(0.2, 0.13, 0.08)
const WEATHERED := Color(0.33, 0.29, 0.24)
const CLOTHS := [Color(0.45, 0.07, 0.05), Color(0.07, 0.16, 0.38), Color(0.11, 0.28, 0.09),
	Color(0.55, 0.33, 0.04)]
const CREAM := Color(0.72, 0.65, 0.5)
const EMBER_DARK := Color(0.45, 0.06, 0.02)
const EMBER := Color(0.95, 0.3, 0.04)
const FLAME := Color(1.0, 0.5, 0.08)
const FLAME_LIGHT := Color(1.0, 0.78, 0.25)
const ASH_STONE := Color(0.4, 0.38, 0.35)
const ASH_SHEAF := Color(0.24, 0.23, 0.2)
const GOLD := Color(0.78, 0.5, 0.1)
const GOLD_DARK := Color(0.46, 0.27, 0.05)
const GOODS := [Color(0.55, 0.06, 0.04), Color(0.25, 0.45, 0.1), Color(0.75, 0.5, 0.08),
	Color(0.4, 0.22, 0.4)]


## Texture slots by palette colour (G1e, ModelTextures): stone, iron and
## gilding, wood; everything else (cloth, goods, jars, fire) plain.
static func palette_slots() -> Dictionary:
	var out := {}
	for c: Color in [STONE, STONE_DARK, STONE_LIGHT, MOSS, ASH_STONE]:
		out[c] = ModelTextures.Slot.STONE
	for c: Color in [IRON, IRON_DARK, GOLD, GOLD_DARK]:
		out[c] = ModelTextures.Slot.METAL
	for c: Color in WOODS + [WOOD_DARK, WEATHERED]:
		out[c] = ModelTextures.Slot.WOOD
	return out


## The model of `kind` for a box of `size`.
static func build(kind: String, size: Vector3, seed_value: int) -> ArrayMesh:
	var b := MeshBuilder.new(seed_value)
	b.palette_slots = palette_slots()
	match kind:
		"brazier":
			_brazier(b, size)
		"standing_stone":
			_standing_stone(b, size)
		"ruin_wall":
			_ruin_wall(b, size, seed_value)
		"ruin_pillar":
			_ruin_pillar(b, size, seed_value)
		"barrel":
			_barrel(b, Vector3.ZERO, size)
		"fence":
			_fence(b, size)
		"stall":
			_stall(b, size, seed_value)
		"sundial":
			_sundial(b, size)
		"block":
			_block(b, size)
		"ramp":
			_ramp(b, size, STONE)
		"plank_ramp":
			_ramp(b, size, WEATHERED)
		"planks":
			_planks(b, size)
		"pole":
			_pole(b, size)
		"snag":
			_snag(b, size)
		"head_gate":
			_head_gate(b, size)
		_:
			_crate(b, Vector3.ZERO, size)
	return b.to_mesh()


## A brazier's fire (glowing coals and flame tongues), for an unshaded
## material: its origin is the bowl's rim (the top of the box).
static func brazier_fire(size: Vector3, seed_value: int) -> ArrayMesh:
	var b := MeshBuilder.new(seed_value + 7)
	b.color_jitter = 0.2
	var r := minf(size.x, size.z) / 2.0
	# A lumpy mound of coals filling the bowl.
	var sides := 10
	var rim := PackedVector3Array()
	var mid := PackedVector3Array()
	for i in sides:
		var a := TAU * i / sides
		var dir := Vector3(cos(a), 0, sin(a))
		rim.append(dir * r * 0.9 + Vector3.UP * -0.1)
		mid.append(dir * r * b.rng.randf_range(0.4, 0.6) + Vector3.UP * b.rng.randf_range(-0.02, 0.05))
	var apex := Vector3(0, 0.08, 0)
	var inside := Vector3(0, -0.2, 0)
	for i in sides:
		var j := (i + 1) % sides
		var c: Color = EMBER if b.rng.randf() < 0.5 else EMBER_DARK
		b.tri(rim[i], rim[j], mid[j], c, inside)
		b.tri(rim[i], mid[j], mid[i], EMBER_DARK, inside)
		b.tri(mid[i], mid[j], apex, EMBER, inside)
	# Flame tongues.
	for i in 5:
		var a := TAU * i / 5.0 + b.rng.randf_range(-0.4, 0.4)
		var at := Vector3(cos(a), 0, sin(a)) * r * (0.1 if i == 0 else b.rng.randf_range(0.2, 0.45))
		var height := b.rng.randf_range(0.3, 0.45) if i > 0 else 0.6
		var lean := Vector3(b.rng.randf_range(-0.08, 0.08), 0, b.rng.randf_range(-0.08, 0.08))
		b.cone(at, at + lean + Vector3.UP * height, b.rng.randf_range(0.1, 0.17), 4,
				FLAME_LIGHT if i == 0 else FLAME, b.rng.randf() * TAU)
	return b.to_mesh()


# --- Stone ---------------------------------------------------------------------

## An iron fire bowl on a stone pedestal; the fire is `brazier_fire`.
static func _brazier(b: MeshBuilder, size: Vector3) -> void:
	var r := minf(size.x, size.z) / 2.0
	var h := size.y
	var turn := PI / 8.0
	_prism(b, -BURY, 0.22, r, r * 0.94, 8, STONE, turn)
	_prism(b, 0.22, 0.3, r * 0.8, r * 0.76, 8, STONE_DARK, turn)
	var bowl := h - 0.34
	_prism(b, 0.3, bowl, r * 0.5, r * 0.44, 8, STONE, turn)
	_prism(b, bowl - 0.08, bowl, r * 0.62, r * 0.62, 8, STONE_DARK, turn)
	# The bowl flares out; its inside shows above the coals.
	_band(b, bowl, h - 0.07, r * 0.55, r * 0.95, 8, IRON, turn, false)
	_band(b, bowl + 0.12, h - 0.07, r * 0.73, r * 0.95, 8, IRON_DARK, turn, true)
	_band(b, h - 0.08, h, r * 0.95, r, 8, IRON_DARK, turn, false)
	_band(b, h - 0.08, h, r * 0.93, r * 0.98, 8, IRON_DARK, turn, true)
	# Four iron brackets from the column to the bowl.
	for i in 4:
		var dir := Vector3(cos(TAU * i / 4.0 + PI / 4.0), 0, sin(TAU * i / 4.0 + PI / 4.0))
		var low := dir * r * 0.44 + Vector3.UP * (bowl - 0.25)
		var high := dir * r * 0.85 + Vector3.UP * (h - 0.12)
		_beam(b, low, high, Vector3(0.05, 0.05, 0.0), IRON)


## A tall rough monolith, tapering to a slanted crown, a little lean, moss on top.
static func _standing_stone(b: MeshBuilder, size: Vector3) -> void:
	var rng := b.rng
	var h := size.y
	var sides := 6
	var shape := []
	for i in sides:
		var a := TAU * i / sides + rng.randf_range(-0.2, 0.2)
		shape.append(Vector2(cos(a) * size.x / 2.0, sin(a) * size.z * 0.38) * rng.randf_range(0.75, 1.0))
	var lean := Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)) * 0.06
	var levels := [-BURY, h * 0.3, h * 0.6, h * 0.82]
	var scales := [1.0, rng.randf_range(0.85, 1.0), rng.randf_range(0.7, 0.88), rng.randf_range(0.5, 0.7)]
	var rings: Array[PackedVector3Array] = []
	for k in levels.size():
		var ring := PackedVector3Array()
		for p: Vector2 in shape:
			var y: float = levels[k] + (rng.randf_range(-0.1, 0.1) if k > 0 else 0.0)
			var s: float = scales[k] * rng.randf_range(0.88, 1.08)
			ring.append(Vector3(p.x * s + lean.x * y, y, p.y * s + lean.y * y))
		rings.append(ring)
	# The crown slopes down from one side.
	var high_side := rng.randf() * TAU
	var crown := PackedVector3Array()
	for p: Vector2 in shape:
		var drop := 0.12 + 0.3 * (0.5 - 0.5 * cos(atan2(p.y, p.x) - high_side))
		var y := h - drop
		crown.append(Vector3(p.x * 0.42 + lean.x * y, y, p.y * 0.42 + lean.y * y))
	rings.append(crown)
	var inside := Vector3(lean.x * h / 2.0, h / 2.0, lean.y * h / 2.0)
	var colors := [STONE_DARK, STONE, STONE_LIGHT, STONE, MOSS]
	for k in rings.size() - 1:
		for i in sides:
			var j := (i + 1) % sides
			var c: Color = colors[k]
			if k == rings.size() - 2 and rng.randf() < 0.4:
				c = MOSS
			b.quad(rings[k][i], rings[k][j], rings[k + 1][j], rings[k + 1][i], c, inside)
	var top := Vector3(lean.x * h, h, lean.y * h)
	for i in sides:
		b.tri(crown[i], crown[(i + 1) % sides], top, MOSS if i % 2 == 0 else STONE_LIGHT, inside)


## Courses of stone blocks, the top ones bitten away somewhere along it,
## moss on some tops, and a few blocks fallen beside it. Which blocks stand
## is `ruin_wall_layout` (shared with the colliders, `ruin_wall_blocks`);
## the jitter, colours, moss and fallen blocks are this model's own.
static func _ruin_wall(b: MeshBuilder, size: Vector3, seed_value: int) -> void:
	var rng := b.rng
	var layout := ruin_wall_layout(size, seed_value)
	var depth := size.z
	var length := float(layout.length) / Q
	var half := length / 2.0
	var tops: PackedInt32Array = layout.tops
	b.block(Vector3(0, -BURY / 2.0, 0), Vector3(length + 0.12, BURY, depth + 0.12), STONE_DARK)
	var stones := [STONE, STONE_LIGHT, STONE_DARK, STONE]
	# A mortar core behind the joints of the courses that always stand.
	if layout.core > 0:
		var core := float(tops[layout.core - 1]) / Q
		b.block(Vector3(0, core / 2.0, 0), Vector3(length - 0.1, core, depth - 0.14), STONE_DARK)
	for block: PackedInt32Array in layout.blocks:
		var k := block[0]
		var x0 := float(block[1]) / Q - half
		var x1 := float(block[2]) / Q - half
		var y0 := 0.0 if k == 0 else float(tops[k - 1]) / Q
		var course := float(tops[k]) / Q - y0
		var d := depth + rng.randf_range(-0.08, 0.02)
		var at := Vector3((x0 + x1) / 2.0, y0 + course / 2.0, rng.randf_range(-0.03, 0.03))
		b.block(at, Vector3(x1 - x0 - 0.02, course - 0.02, d), stones[rng.randi() % stones.size()])
		if block[3] == 1 and rng.randf() < 0.45:
			b.block(at + Vector3.UP * (course / 2.0), Vector3(x1 - x0 - 0.1, 0.04, d - 0.06), MOSS)
	# Fallen blocks on the ground beside it.
	for i in 2 + rng.randi() % 3:
		var side := 1.0 if i % 2 == 0 else -1.0
		var at := Vector3(rng.randf_range(-0.45, 0.45) * length, 0.12,
				side * (depth / 2.0 + rng.randf_range(0.25, 0.45)))
		var basis := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.3, 0.3))
		b.box(at, basis, Vector3(rng.randf_range(0.45, 0.8), 0.36, rng.randf_range(0.35, 0.5)),
				stones[rng.randi() % stones.size()])


## Which blocks of a ruin wall stand, in whole 1/Q m (integers only, so every
## machine gets the same, and the colliders follow it): `length` (the wall's
## length, ≤ size.x), `tops` (each course's top height; the last = size.y
## rounded down), `core` (how many courses always stand: the mortar core's
## height) and `blocks`, each `[course, x0, x1, topmost]` from the wall's
## left end (x0 < x1; topmost 1 = nothing stands on it in the model's V).
## The bottom course always runs the whole length. The bite: a V-shaped break
## up to 3 courses deep (never the bottom one), narrower each course down,
## and a fifth of the top course's blocks missing elsewhere.
static func ruin_wall_layout(size: Vector3, seed_value: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 7919 + 104729
	var length := 2 * maxi(Q / 2, int(floor(size.x * Q / 2)))  # even: the middle is whole too
	var height := maxi(Q / 4, int(floor(size.y * Q)))
	var courses := maxi(1, int(ceil(size.y / 0.45)))
	var tops := PackedInt32Array()
	for k in courses:
		tops.append(height * (k + 1) / courses)
	var bite2 := 2 * rng.randi_range(0, length)  # twice the bite's middle
	var bite_width := length * rng.randi_range(45, 70) / 100
	var bitten := mini(3, courses - 1)
	var blocks: Array[PackedInt32Array] = []
	for k in courses:
		var x := 0
		var first := true
		while x < length:
			var w := rng.randi_range(38, 70)  # 0.6–1.1 m
			if first and k % 2 == 1:
				w /= 2
			first = false
			var x1 := mini(x + w, length)
			if length - x1 < 19:  # no sliver under 0.3 m at the end
				x1 = length
			# |middle - bite| / (bite_width / 2) < 1 - 0.3 × from_top, times 10.
			var off := absi(x + x1 - bite2)
			var from_top := courses - 1 - k
			var gone := from_top < bitten and 10 * off < (10 - 3 * from_top) * bite_width
			if k > 0 and from_top == 0 and rng.randi_range(0, 4) == 0:
				gone = true
			if not gone:
				var topmost := from_top == 0 or (from_top <= bitten
						and 10 * off < (13 - 3 * from_top) * bite_width)
				blocks.append(PackedInt32Array([k, x, x1, 1 if topmost else 0]))
			x = x1
	return {"length": length, "tops": tops, "core": courses - bitten, "blocks": blocks}


## A ruin wall's colliders (local AABBs, origin at the middle of its base,
## like MapProp's box): the length cut where the standing stone's height
## changes, each piece as tall as the highest block over it less 1/Q m (never
## above the drawn top), as deep as the wall, down to the ground. Every
## coordinate is a whole 1/Q m.
static func ruin_wall_blocks(size: Vector3, seed_value: int) -> Array[AABB]:
	var layout := ruin_wall_layout(size, seed_value)
	var length: int = layout.length
	var tops: PackedInt32Array = layout.tops
	var cuts := {0: true, length: true}
	for block: PackedInt32Array in layout.blocks:
		cuts[block[1]] = true
		cuts[block[2]] = true
	var xs: Array = cuts.keys()
	xs.sort()
	var depth := 2 * maxi(1, int(floor(size.z * Q / 2)))
	var result: Array[AABB] = []
	var start: int = xs[0]
	var start_top := -1
	for i in xs.size() - 1:
		var x0: int = xs[i]
		var x1: int = xs[i + 1]
		var top := 0
		for block: PackedInt32Array in layout.blocks:
			if block[1] < x1 and block[2] > x0:
				top = maxi(top, tops[block[0]] - 1)
		if i > 0 and top != start_top:
			result.append(_ruin_box(start, x0, start_top, length, depth))
			start = x0
		start_top = top
	result.append(_ruin_box(start, length, start_top, length, depth))
	return result


static func _ruin_box(x0: int, x1: int, top: int, length: int, depth: int) -> AABB:
	var q := float(Q)
	return AABB(Vector3(float(2 * x0 - length) / (2.0 * q), 0.0, float(-depth) / (2.0 * q)),
			Vector3(float(x1 - x0) / q, float(top) / q, float(depth) / q))


## A square plinth, a moulding and column drums, the last one broken off at a
## slant; odd seeds have a drum lying beside it. The sizes and where the
## fallen drum lies are `ruin_pillar_layout` (shared with the colliders,
## `ruin_pillar_hulls`); the drum heights, turns, colours and the break are
## this model's own.
static func _ruin_pillar(b: MeshBuilder, size: Vector3, seed_value: int) -> void:
	var rng := b.rng
	var layout := ruin_pillar_layout(size, seed_value)
	var q := float(Q)
	var h := float(layout.height) / q
	var half := float(layout.half) / q
	var plinth := float(PILLAR_PLINTH) / q
	var moulding := float(PILLAR_MOULDING) / q
	b.block(Vector3(0, (plinth - BURY) / 2.0, 0), Vector3(size.x, plinth + BURY, size.z), STONE_DARK)
	_prism(b, plinth, moulding, half * 0.9, half * 0.8, 8, STONE, PI / 8.0)
	var r := float(layout.radius) / q
	var y := moulding
	var turn := PI / 8.0
	while y < h - 0.9:
		var top := minf(y + rng.randf_range(0.55, 0.8), h - 0.5)
		turn += rng.randf_range(-0.1, 0.1)
		_prism(b, y, top, r * rng.randf_range(0.97, 1.0), r * rng.randf_range(0.95, 0.99), 8,
				STONE if rng.randf() < 0.6 else STONE_LIGHT, turn)
		y = top
	# The broken drum: its top slopes from h down to ~0.4 m below (never
	# lower than PILLAR_BREAK under h: the column's collider stops there).
	var low := PackedVector3Array()
	var high := PackedVector3Array()
	var high_side := rng.randf() * TAU
	for i in 8:
		var a := turn + TAU * i / 8.0
		var dir := Vector3(cos(a), 0, sin(a))
		low.append(dir * r * 0.97 + Vector3.UP * y)
		var drop := 0.4 * (0.5 - 0.5 * cos(a - high_side)) + rng.randf_range(0.0, 0.06)
		high.append(dir * r * 0.95 + Vector3.UP * (h - drop))
	var inside := Vector3.UP * (y + 0.1)
	for i in 8:
		var j := (i + 1) % 8
		b.quad(low[i], low[j], high[j], high[i], STONE, inside)
	var centre := Vector3.UP * (h - 0.2)
	for i in 8:
		b.tri(high[i], high[(i + 1) % 8], centre, MOSS if i % 3 == 0 else STONE_LIGHT, inside)
	if layout.fallen >= 0:
		var dir := _pillar_direction(layout.fallen)
		var along := Vector3(-dir.z, 0, dir.x)
		var at := dir * (float(layout.fallen_distance) / q) + Vector3.UP * (float(layout.fallen_height) / q)
		var fallen_r := float(layout.fallen_radius) / q
		var spin := rng.randf() * TAU
		b.cylinder(at - along * 0.33, at + along * 0.33, fallen_r, fallen_r, 8, STONE_LIGHT, spin)
		for end in [-0.33, 0.33]:
			var face: Vector3 = at + along * end
			_fan(b, b._ring(face, along, fallen_r, 8, spin), face, STONE, at)


## A ruin pillar's plinth top, m × Q.
const PILLAR_PLINTH := 26
## Its moulding's top, where the drums start, m × Q.
const PILLAR_MOULDING := 35
## The broken top's lowest point is at most this far below the pillar's
## height (the model drops ≤ 0.46 m), m × Q.
const PILLAR_BREAK := 30
## The fallen drum's half length as a collider (the model's is 0.33 m), m × Q.
const PILLAR_FALLEN_HALF := 21
## cos 45°: the fallen drum lies in one of 8 directions (no trig).
const _DIAGONAL := 0.7071067811865476
## cos 30° (a hex prism's corners).
const _SIN60 := 0.8660254037844386


## A ruin pillar's sizes, in whole 1/Q m (integers only, so every machine
## gets the same, and the colliders follow it): `half_x`/`half_z` (the
## plinth's half footprint, ≤ size), `half` (the smaller), `height` (size.y
## rounded down), `radius` (the drums' outer radius, 72% of `half`),
## `column_top` (the column collider's top: under the lowest point of the
## break), and the fallen drum (odd seeds; `fallen` = −1 for none, else one
## of 8 directions, `_pillar_direction`): `fallen_distance` (its axis from
## the pillar's), `fallen_height` (its axis over the ground), `fallen_radius`
## (the drawn octagon's corners).
static func ruin_pillar_layout(size: Vector3, seed_value: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 6151 + 92821
	var half_x := maxi(Q / 8, int(floor(size.x * Q / 2)))
	var half_z := maxi(Q / 8, int(floor(size.z * Q / 2)))
	var half := mini(half_x, half_z)
	var height := maxi(PILLAR_MOULDING + PILLAR_BREAK + Q / 8, int(floor(size.y * Q)))
	var radius := half * 72 / 100
	var fallen := rng.randi_range(0, 7) if seed_value % 2 != 0 else -1
	return {"half_x": half_x, "half_z": half_z, "half": half, "height": height,
		"radius": radius, "column_top": height - PILLAR_BREAK, "fallen": fallen,
		"fallen_distance": half + 35, "fallen_height": radius * 90 / 100,
		"fallen_radius": radius * 95 / 100}


## One of 8 horizontal directions (0 = +X, then a quarter turn every 2), no trig.
static func _pillar_direction(index: int) -> Vector3:
	var dirs := [Vector3(1, 0, 0), Vector3(_DIAGONAL, 0, _DIAGONAL), Vector3(0, 0, 1),
		Vector3(-_DIAGONAL, 0, _DIAGONAL), Vector3(-1, 0, 0), Vector3(-_DIAGONAL, 0, -_DIAGONAL),
		Vector3(0, 0, -1), Vector3(_DIAGONAL, 0, -_DIAGONAL)]
	return dirs[posmod(index, 8)]


## A ruin pillar's plinth collider (local AABB, origin at the middle of its
## base): the plinth's footprint, from the ground to its top. Whole 1/Q m.
static func ruin_pillar_plinth(size: Vector3, seed_value: int) -> AABB:
	var layout := ruin_pillar_layout(size, seed_value)
	var q := float(Q)
	return AABB(Vector3(-float(layout.half_x) / q, 0.0, -float(layout.half_z) / q),
			Vector3(float(2 * layout.half_x) / q, float(PILLAR_PLINTH) / q, float(2 * layout.half_z) / q))


## A ruin pillar's hex prism colliders above the plinth, as convex hull
## points (local; each point rounded to whole 1/Q m, so every machine builds
## the same): the moulding, the column of drums up to `column_top`, and the
## fallen drum lying on its side (12 points: the ring at one end, then the
## other). Each hex sits inside the octagon drawn there (corners at most the
## octagon's narrowest radius), so nothing invisible sticks out of the stone.
static func ruin_pillar_hulls(size: Vector3, seed_value: int) -> Array[PackedVector3Array]:
	var layout := ruin_pillar_layout(size, seed_value)
	var hulls: Array[PackedVector3Array] = []
	# The moulding narrows from 0.9 to 0.8 × half: its octagon's sides at 0.8 × cos 22.5° = 0.739.
	hulls.append(_upright_hex(PILLAR_PLINTH, PILLAR_MOULDING, layout.half * 73 / 100))
	# Drums are 0.95–1.0 × radius at the corners: the sides at ≥ 0.95 × 0.924 = 0.878.
	hulls.append(_upright_hex(PILLAR_MOULDING, layout.column_top, layout.radius * 87 / 100))
	if layout.fallen >= 0:
		var dir := _pillar_direction(layout.fallen)
		var along := Vector3(-dir.z, 0, dir.x)
		var q := float(Q)
		var centre := dir * (float(layout.fallen_distance) / q) + Vector3.UP * (float(layout.fallen_height) / q)
		var r := float(layout.fallen_radius * 92 / 100) / q
		var points := PackedVector3Array()
		for end: float in [-1.0, 1.0]:
			var face := centre + along * (end * float(PILLAR_FALLEN_HALF) / q)
			# Flat faces up and down.
			for c: Vector2 in [Vector2(1.0, 0.0), Vector2(0.5, _SIN60), Vector2(-0.5, _SIN60),
					Vector2(-1.0, 0.0), Vector2(-0.5, -_SIN60), Vector2(0.5, -_SIN60)]:
				points.append(_snap(face + dir * (c.x * r) + Vector3.UP * (c.y * r)))
		hulls.append(points)
	return hulls


## An upright hex prism from y0 to y1 (whole 1/Q m) with corners `radius` /Q m out.
static func _upright_hex(y0: int, y1: int, radius: int) -> PackedVector3Array:
	var q := float(Q)
	var r := float(radius) / q
	var points := PackedVector3Array()
	for y: int in [y0, y1]:
		for c: Vector2 in [Vector2(1.0, 0.0), Vector2(0.5, _SIN60), Vector2(-0.5, _SIN60),
				Vector2(-1.0, 0.0), Vector2(-0.5, -_SIN60), Vector2(0.5, -_SIN60)]:
			points.append(_snap(Vector3(c.x * r, float(y) / q, c.y * r)))
	return points


static func _snap(p: Vector3) -> Vector3:
	var q := float(Q)
	return Vector3(round(p.x * q) / q, round(p.y * q) / q, round(p.z * q) / q)


# --- Wood ----------------------------------------------------------------------

## A plank crate in a frame of edge beams, with a diagonal brace on each side.
static func _crate(b: MeshBuilder, at: Vector3, size: Vector3) -> void:
	var rng := b.rng
	var wood: Color = WOODS[rng.randi() % WOODS.size()]
	var t := 0.08
	var s := size
	b.block(at + Vector3.UP * s.y / 2.0, s - Vector3(0.06, 0.06, 0.06), wood)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			b.block(at + Vector3(sx * (s.x - t) / 2.0, s.y / 2.0, sz * (s.z - t) / 2.0), Vector3(t, s.y, t), WOOD_DARK)
	for y in [t / 2.0, s.y - t / 2.0]:
		for sz in [-1.0, 1.0]:
			b.block(at + Vector3(0, y, sz * (s.z - t) / 2.0), Vector3(s.x - 2.0 * t, t, t), WOOD_DARK)
		for sx in [-1.0, 1.0]:
			b.block(at + Vector3(sx * (s.x - t) / 2.0, y, 0), Vector3(t, t, s.z - 2.0 * t), WOOD_DARK)
	# Braces across the four sides.
	for face in 4:
		var normal: Vector3 = [Vector3.BACK, Vector3.FORWARD, Vector3.RIGHT, Vector3.LEFT][face]
		var across := Vector3.UP.cross(normal)
		var width := absf(across.dot(s)) - 2.0 * t
		var height := s.y - 2.0 * t
		var reach := absf(normal.dot(s)) / 2.0 - 0.03 + 0.012
		var diagonal := (across * width + Vector3.UP * height).normalized()
		var basis := Basis(diagonal, normal.cross(diagonal), normal)
		b.box(at + Vector3.UP * s.y / 2.0 + normal * reach, basis,
				Vector3(sqrt(width * width + height * height), t * 0.8, 0.024), WOOD_DARK)


## Bulging staves, iron hoops and a lid set a little down.
static func _barrel(b: MeshBuilder, at: Vector3, size: Vector3) -> void:
	var rng := b.rng
	var wood: Color = WOODS[rng.randi() % WOODS.size()]
	var r := minf(size.x, size.z) / 2.0
	var h := size.y
	var sides := 12
	var turn := rng.randf() * TAU
	var heights := [0.0, 0.22, 0.5, 0.78, 1.0]
	var widths := [0.84, 0.96, 1.0, 0.96, 0.84]
	for k in heights.size() - 1:
		_band(b, at.y + h * heights[k], at.y + h * heights[k + 1], r * widths[k], r * widths[k + 1], sides,
				wood, turn, false, at)
	_band(b, at.y + h - 0.05, at.y + h, r * 0.82, r * 0.84, sides, WOOD_DARK, turn, true, at)
	var lid := PackedVector3Array()
	for i in sides:
		var a := turn + TAU * i / sides
		lid.append(at + Vector3(cos(a) * r * 0.83, h - 0.05, sin(a) * r * 0.83))
	_fan(b, lid, at + Vector3.UP * (h - 0.05), WOOD_DARK, at + Vector3.UP * h * 0.5)
	for f in [0.12, 0.36, 0.64, 0.88]:
		var y: float = h * f
		var w := r * _barrel_width(f, heights, widths) + 0.015
		_band(b, at.y + y - 0.035, at.y + y + 0.035, w, w, sides, IRON, turn, false, at)


static func _barrel_width(f: float, heights: Array, widths: Array) -> float:
	for k in heights.size() - 1:
		if f <= heights[k + 1]:
			var t := (f - float(heights[k])) / (float(heights[k + 1]) - float(heights[k]))
			return lerpf(widths[k], widths[k + 1], t)
	return widths[-1]


## Posts about every 1.8 m along X with pointed tops, two rails between them.
static func _fence(b: MeshBuilder, size: Vector3) -> void:
	var rng := b.rng
	var length := size.x
	var h := size.y
	var posts := maxi(2, int(ceil(length / 1.8)) + 1)
	var post := 0.14
	var xs: Array[float] = []
	for i in posts:
		xs.append(-length / 2.0 + post / 2.0 + (length - post) * i / float(posts - 1))
	for x in xs:
		var top := h - 0.12 - rng.randf_range(0.0, 0.08)
		var bottom := -BURY
		b.block(Vector3(x, (top + bottom) / 2.0, 0), Vector3(post, top - bottom, post), WEATHERED)
		var corners := [Vector3(-1, 0, -1), Vector3(1, 0, -1), Vector3(1, 0, 1), Vector3(-1, 0, 1)]
		var tip := Vector3(x, top + 0.12, 0)
		for k in 4:
			var a: Vector3 = Vector3(x, top, 0) + corners[k] * post / 2.0
			var c: Vector3 = Vector3(x, top, 0) + corners[(k + 1) % 4] * post / 2.0
			b.tri(a, c, tip, WEATHERED, Vector3(x, top - 0.05, 0))
	for i in posts - 1:
		for f in [0.35, 0.75]:
			var y: float = h * f + rng.randf_range(-0.03, 0.03)
			var from := Vector3(xs[i] - 0.03, y, 0)
			var to := Vector3(xs[i + 1] + 0.03, y + rng.randf_range(-0.05, 0.05), 0)
			_beam(b, from, to, Vector3(0.1, 0.07, 0.0), WOODS[rng.randi() % WOODS.size()])


## How much of a head gate's height its leaf covers, and how far it lifts (m).
const LEAF_HEIGHT := 0.5
const LEAF_LIFT := 0.55


## A head gate across a stream (the water runs along X, the gate stands along
## Z): two heavy posts, a cross beam and the windlass that lifts the leaf
## (head_gate_leaf, a mesh of its own).
static func _head_gate(b: MeshBuilder, size: Vector3) -> void:
	var post := 0.42
	var h := size.y
	for side in [-1.0, 1.0]:
		var z: float = side * (size.z - post) / 2.0
		b.block(Vector3(0, (h - BURY) / 2.0, z), Vector3(post, h + BURY, post), WOOD_DARK)
		b.block(Vector3(0, 0.25, z), Vector3(size.x, 0.5, post + 0.2), STONE)
		b.block(Vector3(0, h * 0.62, z), Vector3(post + 0.06, 0.14, post + 0.06), IRON)
	_beam(b, Vector3(0, h - 0.3, -size.z / 2.0), Vector3(0, h - 0.3, size.z / 2.0),
			Vector3(0.34, 0.34, 0.0), WOODS[0])
	# The windlass over the beam: a drum and a spoked wheel on the front.
	b.cylinder(Vector3(0, h - 0.62, -0.8), Vector3(0, h - 0.62, 0.8), 0.13, 0.13, 8, WEATHERED)
	for i in 4:
		var turn := Basis(Vector3.BACK, PI * i / 4.0)
		b.box(Vector3(0, h - 0.62, 0.86), turn, Vector3(0.86, 0.07, 0.07), WOODS[1])
	for z in [-0.7, 0.7]:
		b.cylinder(Vector3(0, h * LEAF_HEIGHT - 0.1, z), Vector3(0, h - 0.62, z), 0.03, 0.03, 5, IRON)


## The leaf that stops the water: planks and iron bands; `jammed` = packed with
## ash and grey sheaves against its upstream side (+X).
static func head_gate_leaf(size: Vector3, seed_value: int, jammed: bool) -> ArrayMesh:
	var b := MeshBuilder.new(seed_value + 3)
	b.palette_slots = palette_slots()
	var rng := b.rng
	var width := size.z - 0.9
	var h := size.y * LEAF_HEIGHT
	var planks := 7
	for i in planks:
		var w := width / planks
		var z := -width / 2.0 + w * (i + 0.5)
		b.block(Vector3(0, (h - BURY) / 2.0, z), Vector3(0.12, h + BURY - rng.randf_range(0.0, 0.08), w - 0.02),
				WOODS[rng.randi() % WOODS.size()])
	for y in [0.25, h - 0.2]:
		b.block(Vector3(0, y, 0), Vector3(0.18, 0.1, width), IRON)
	if jammed:
		for i in 26:
			var at := Vector3(rng.randf_range(0.15, 0.55), 0, rng.randf_range(-0.46, 0.46) * width)
			at.y = rng.randf_range(0.0, h - (at.x - 0.1))
			var way := Vector3(rng.randf_range(-0.3, 0.3), rng.randf_range(-0.3, 0.3), 1.0).normalized()
			b.cylinder(at - way * 0.38, at + way * 0.38, 0.13, 0.07, 6,
					ASH_SHEAF if rng.randf() < 0.75 else CREAM.darkened(0.5))
	return b.to_mesh()


## A market stall: four posts, a counter with a planked front, a striped cloth
## awning sloping toward the front (−Z) past it, goods on the counter and
## crates at the back. The cloth colour comes from the seed.
static func _stall(b: MeshBuilder, size: Vector3, seed_value: int) -> void:
	var rng := b.rng
	var w := size.x
	var d := size.z
	var h := size.y
	var post := 0.12
	var front_top := h - 0.5
	var wood: Color = WOODS[rng.randi() % WOODS.size()]
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var top := front_top if sz < 0.0 else h
			b.block(Vector3(sx * (w - post) / 2.0, (top - BURY) / 2.0, sz * (d - post) / 2.0),
					Vector3(post, top + BURY, post), WOOD_DARK)
	# The counter: a top board over a planked front.
	var counter := 0.95
	var depth := minf(0.75, d * 0.5)
	b.block(Vector3(0, counter, -d / 2.0 + depth / 2.0), Vector3(w - 0.06, 0.07, depth), wood)
	b.block(Vector3(0, counter / 2.0, -d / 2.0 + 0.08), Vector3(w - 2.0 * post, counter - 0.04, 0.05), wood)
	var planks := maxi(2, int(round(w / 0.4)))
	for i in range(1, planks):
		var x := -w / 2.0 + post + (w - 2.0 * post) * i / float(planks)
		b.block(Vector3(x, counter / 2.0, -d / 2.0 + 0.05), Vector3(0.025, counter - 0.08, 0.012), WOOD_DARK)
	# The awning: stripes of cloth from the back posts' tops to past the front.
	var cloth: Color = CLOTHS[rng.randi() % CLOTHS.size()]
	var back := Vector3(0, h + 0.02, d / 2.0 + 0.04)
	var front := Vector3(0, front_top - 0.18, -d / 2.0 - 0.45)
	var slope := (front - back).normalized()
	var basis := Basis(Vector3.RIGHT, slope.cross(Vector3.RIGHT), slope)
	var length := (front - back).length()
	var stripes := maxi(3, int(round(w / 0.45)))
	var stripe := (w + 0.2) / stripes
	for i in stripes:
		var x := -(w + 0.2) / 2.0 + stripe * (i + 0.5)
		var c: Color = cloth if i % 2 == 0 else CREAM
		b.box((back + front) / 2.0 + Vector3(x, 0, 0), basis, Vector3(stripe, 0.03, length), c)
		# A hanging flap along the front edge.
		b.box(front + Vector3(x, -0.13, 0), Basis.IDENTITY, Vector3(stripe - 0.02, 0.24, 0.02), c)
	# Goods along the counter: baskets of fruit or jars.
	var spots := maxi(2, int(w / 0.8))
	for i in spots:
		var x := -w / 2.0 + w * (i + 0.5) / float(spots) + rng.randf_range(-0.08, 0.08)
		var at := Vector3(x, counter + 0.035, -d / 2.0 + depth / 2.0 + rng.randf_range(-0.08, 0.08))
		if rng.randf() < 0.6:
			_band(b, at.y, at.y + 0.14, 0.16, 0.2, 8, WOODS[2], 0.0, false, at)
			_band(b, at.y + 0.02, at.y + 0.14, 0.15, 0.19, 8, WOOD_DARK, 0.0, true, at)
			_fan(b, _circle(at + Vector3.UP * 0.02, 0.17, 8), at + Vector3.UP * 0.02, WOOD_DARK, at - Vector3.UP)
			var fruit: Color = GOODS[rng.randi() % GOODS.size()]
			for k in 5:
				var a := TAU * k / 5.0
				_gem(b, at + Vector3(cos(a) * 0.09, 0.16 + (0.04 if k % 2 == 0 else 0.0), sin(a) * 0.09), 0.065, fruit)
		else:
			var jar: Color = [Color(0.45, 0.22, 0.12), Color(0.5, 0.42, 0.3)][rng.randi() % 2]
			_band(b, at.y, at.y + 0.18, 0.08, 0.12, 6, jar, 0.0, false, at)
			_band(b, at.y + 0.18, at.y + 0.3, 0.12, 0.05, 6, jar, 0.0, false, at)
			_fan(b, _circle(at + Vector3.UP * 0.3, 0.05, 6), at + Vector3.UP * 0.3, jar, at)
	# Crates at the back.
	_crate(b, Vector3(-w / 4.0, 0, d / 2.0 - 0.35), Vector3(0.6, 0.55, 0.5))
	_crate(b, Vector3(w / 5.0, 0, d / 2.0 - 0.32), Vector3(0.5, 0.45, 0.45))


# --- Sundial ------------------------------------------------------------------

## The sundial's plinth top and its shaft's top, fractions of the box's
## height; the shaft's half width at its foot and at its top, fractions of
## the box's half width; where along it the gilded bands sit (fractions of
## the height; the last is the shaft's top).
const SUNDIAL_PLINTH := 0.11
const SUNDIAL_SHAFT_TOP := 0.8
const SUNDIAL_SHAFT_FOOT := 0.46
const SUNDIAL_SHAFT_HEAD := 0.24
const SUNDIAL_BANDS: Array[float] = [0.3, 0.55, 0.8]


## The Harvest Sundial's gnomon: a stepped square plinth, a tall tapering
## ash-grey shaft with gilded bands, a gilded cap and a sun disc with rays
## facing both ways (its shadow falls across the stone dial the map lays
## round it, with hour stones as standing stones). Collides as
## `sundial_blocks`.
static func _sundial(b: MeshBuilder, size: Vector3) -> void:
	var h := size.y
	var half := minf(size.x, size.z) / 2.0
	var corner := PI / 4.0
	var sq := sqrt(2.0)  # a 4-sided prism turned 45 degrees: corners at half × sqrt 2
	var plinth := h * SUNDIAL_PLINTH
	_prism(b, -BURY, plinth * 0.4, half * sq, half * sq, 4, STONE_DARK, corner)
	_prism(b, plinth * 0.4, plinth * 0.72, half * 0.82 * sq, half * 0.8 * sq, 4, STONE, corner)
	_prism(b, plinth * 0.72, plinth, half * 0.64 * sq, half * 0.62 * sq, 4, STONE_DARK, corner)
	var shaft_top := h * SUNDIAL_SHAFT_TOP
	var base_r := half * SUNDIAL_SHAFT_FOOT * sq
	var top_r := half * SUNDIAL_SHAFT_HEAD * sq
	var y := plinth
	var k := 0
	for band_at in SUNDIAL_BANDS:
		var y1: float = h * band_at
		var r0 := lerpf(base_r, top_r, (y - plinth) / (shaft_top - plinth))
		var r1 := lerpf(base_r, top_r, (y1 - plinth) / (shaft_top - plinth))
		_band(b, y, y1, r0, r1, 4, ASH_STONE if k % 2 == 0 else STONE_LIGHT, corner, false)
		if y1 < shaft_top - 0.01:
			_band(b, y1 - 0.18, y1 + 0.18, r1 * 1.12, r1 * 1.12, 4, GOLD_DARK, corner, false)
		y = y1
		k += 1
	# The gilded pyramid cap.
	b.cone(Vector3.UP * shaft_top, Vector3.UP * (h - 0.05), top_r * 1.15, 4, GOLD, corner)
	_fan(b, _circle(Vector3.UP * shaft_top, top_r * 1.15, 4, corner), Vector3.UP * shaft_top, GOLD_DARK,
			Vector3.UP * (shaft_top + 0.3))
	# The sun disc on both faces (front −Z and back), rays round it.
	var disc_y := h * 0.86 - half * 0.2
	var disc_r := minf(half * 0.9, h * 0.07)
	var ray_r := disc_r + clampf(OUTSIDE + half - disc_r - 0.05, 0.0, 0.7)
	for side in [-1.0, 1.0]:
		var face: float = side * (top_r / sq + 0.1)
		var centre := Vector3(0, disc_y, face)
		var behind := Vector3(0, disc_y, face - side * 0.2)
		var rim := PackedVector3Array()
		for i in 12:
			var a := TAU * i / 12.0
			rim.append(centre + Vector3(cos(a) * disc_r, sin(a) * disc_r, 0))
		for i in 12:
			b.tri(rim[i], rim[(i + 1) % 12], centre + Vector3(0, 0, side * 0.08), GOLD, behind)
		for i in 12:
			var a := TAU * (i + 0.5) / 12.0
			var tip := centre + Vector3(cos(a) * ray_r, sin(a) * ray_r, 0)
			b.tri(rim[i], rim[(i + 1) % 12], tip, GOLD_DARK if i % 2 == 0 else GOLD, behind)


## The boxes a sundial of `size` collides as (local, origin at the middle of
## its base): the plinth's lowest step (the whole footprint), then the shaft
## as one box per stretch between its bands, each as wide as the drawn shaft
## at that stretch's top (it tapers), so every box is inside the stone.
## Every edge in whole 1/Q m, so every machine builds the same.
static func sundial_blocks(size: Vector3) -> Array[AABB]:
	var q := float(Q)
	var half := minf(size.x, size.z) / 2.0
	var half_x := floorf(size.x / 2.0 * q) / q
	var half_z := floorf(size.z / 2.0 * q) / q
	var bottom := roundf(size.y * SUNDIAL_PLINTH * 0.4 * q) / q
	var blocks: Array[AABB] = [AABB(Vector3(-half_x, 0.0, -half_z), Vector3(half_x * 2.0, bottom, half_z * 2.0))]
	var plinth := size.y * SUNDIAL_PLINTH
	var shaft_top := size.y * SUNDIAL_SHAFT_TOP
	for band_at in SUNDIAL_BANDS:
		var top := roundf(size.y * band_at * q) / q
		var t := (size.y * band_at - plinth) / (shaft_top - plinth)
		var w := floorf(half * lerpf(SUNDIAL_SHAFT_FOOT, SUNDIAL_SHAFT_HEAD, t) * q) / q
		blocks.append(AABB(Vector3(-w, bottom, -w), Vector3(w * 2.0, top - bottom, w * 2.0)))
		bottom = top
	return blocks


# --- Blockout shapes -----------------------------------------------------------
# Plain pieces for a zone's first layout (Drowsmere), each exactly its box, for
# real models to replace later.

## Meters: how thick a `planks` deck is, and how far apart its posts stand.
const DECK := 0.3125
const DECK_POST_SPACING := 4.0


## A stone box (walls, floors, ledges): two courses of slightly different stone.
static func _block(b: MeshBuilder, size: Vector3) -> void:
	var foot := minf(size.y * 0.3, 1.2)
	b.block(Vector3(0, foot / 2.0, 0), Vector3(size.x, foot, size.z), STONE_DARK)
	b.block(Vector3(0, (size.y + foot) / 2.0, 0), Vector3(size.x, size.y - foot, size.z), STONE)


## A ramp's six corners (local): level with its base at the back (+Z), rising
## to the box's top at the front (-Z). Its collider and its model, snapped to
## whole 1/Q m so every machine builds the same.
static func ramp_hull(size: Vector3) -> PackedVector3Array:
	var x := size.x / 2.0
	var z := size.z / 2.0
	return PackedVector3Array([_snap(Vector3(-x, 0, z)), _snap(Vector3(x, 0, z)),
			_snap(Vector3(-x, 0, -z)), _snap(Vector3(x, 0, -z)),
			_snap(Vector3(-x, size.y, -z)), _snap(Vector3(x, size.y, -z))])


static func _ramp(b: MeshBuilder, size: Vector3, color: Color) -> void:
	var p := ramp_hull(size)
	var inside := Vector3(0, size.y * 0.25, -size.z * 0.2)
	b.quad(p[2], p[3], p[5], p[4], color, inside)
	b.quad(p[0], p[1], p[3], p[2], color, inside)
	b.tri(p[0], p[2], p[4], color, inside)
	b.tri(p[1], p[3], p[5], color, inside)
	# The slope in strips, so it reads as steps or boards.
	var strips := maxi(2, roundi(size.z / 0.8))
	for i in strips:
		var t0 := float(i) / strips
		var t1 := float(i + 1) / strips
		b.quad(p[0].lerp(p[4], t0), p[1].lerp(p[5], t0), p[1].lerp(p[5], t1), p[0].lerp(p[4], t1), color, inside)


## The box a `planks` walkway collides as: its deck, at the top of its box.
static func deck_block(size: Vector3) -> AABB:
	return AABB(Vector3(-size.x / 2.0, size.y - DECK, -size.z / 2.0), Vector3(size.x, DECK, size.z))


## A boardwalk: boards across its longer side on pairs of posts.
static func _planks(b: MeshBuilder, size: Vector3) -> void:
	var along_x := size.x > size.z
	var length := maxf(size.x, size.z)
	var width := minf(size.x, size.z)
	var turn := Basis(Vector3(0, 0, -1), Vector3.UP, Vector3(1, 0, 0)) if along_x else Basis.IDENTITY
	var boards := maxi(1, roundi(length / 0.6))
	for i in boards:
		var at := -length / 2.0 + (i + 0.5) * length / boards
		b.box(turn * Vector3(0, size.y - DECK / 2.0, at), turn, Vector3(width, DECK, length / boards), WOODS[i % 3])
	var posts := maxi(1, roundi(length / DECK_POST_SPACING))
	for i in posts + 1:
		var at := lerpf(-length / 2.0 + 0.2, length / 2.0 - 0.2, float(i) / posts)
		for side: float in [-1.0, 1.0]:
			var top := size.y - DECK
			b.box(turn * Vector3(side * (width / 2.0 - 0.15), (top - BURY) / 2.0, at), turn,
					Vector3(0.24, top + BURY, 0.24), WOOD_DARK)


## A marker pole with a strip of cloth near its top.
static func _pole(b: MeshBuilder, size: Vector3) -> void:
	var r := minf(size.x, size.z) / 2.0
	_prism(b, -BURY, size.y, r, r * 0.8, 6, WEATHERED, 0.0)
	b.block(Vector3(r + 0.25, size.y - 0.4, 0), Vector3(0.5, 0.6, 0.05), CREAM)


## A dead, drowned tree: a bare tapering trunk and a few broken branches.
static func _snag(b: MeshBuilder, size: Vector3) -> void:
	var r := minf(size.x, size.z) / 2.0
	_prism(b, -BURY, size.y, r, r * 0.35, 6, WOOD_DARK, b.rng.randf() * TAU)
	for i in 4:
		var a := TAU * i / 4.0 + b.rng.randf_range(-0.6, 0.6)
		var from := Vector3.UP * size.y * b.rng.randf_range(0.45, 0.85)
		var out := Vector3(cos(a), b.rng.randf_range(0.3, 0.9), sin(a)) * b.rng.randf_range(0.5, 0.85)
		var tip := from + out
		tip.y = minf(tip.y, size.y)
		b.cylinder(from, tip, r * 0.35, r * 0.12, 4, WOOD_DARK)


# --- Helpers -------------------------------------------------------------------

## An upright n-sided prism from y0 (radius r0) to y1 (r1) on the Y axis, top capped.
static func _prism(b: MeshBuilder, y0: float, y1: float, r0: float, r1: float, sides: int,
		color: Color, turn: float) -> void:
	_band(b, y0, y1, r0, r1, sides, color, turn, false)
	_fan(b, _circle(Vector3.UP * y1, r1, sides, turn), Vector3.UP * y1, color, Vector3.UP * (y0 + y1) / 2.0)


## The side of an upright n-sided frustum around `at`'s axis, facing out (or
## in, for the inside of a bowl or a barrel's rim).
static func _band(b: MeshBuilder, y0: float, y1: float, r0: float, r1: float, sides: int,
		color: Color, turn: float, facing_in: bool, at := Vector3.ZERO) -> void:
	var low := _circle(Vector3(at.x, y0, at.z), r0, sides, turn)
	var high := _circle(Vector3(at.x, y1, at.z), r1, sides, turn)
	for i in sides:
		var j := (i + 1) % sides
		var mid := (low[i] + high[j]) / 2.0
		var axis := Vector3(at.x, mid.y, at.z)
		var inside := axis + (mid - axis) * 3.0 if facing_in else axis
		b.quad(low[i], low[j], high[j], high[i], color, inside)


static func _circle(centre: Vector3, r: float, sides: int, turn := 0.0) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in sides:
		var a := turn + TAU * i / sides
		out.append(centre + Vector3(cos(a) * r, 0, sin(a) * r))
	return out


## Triangles from each edge of `ring` to `centre`, facing away from `inside`.
static func _fan(b: MeshBuilder, ring: PackedVector3Array, centre: Vector3, color: Color,
		inside: Vector3) -> void:
	for i in ring.size():
		b.tri(ring[i], ring[(i + 1) % ring.size()], centre, color, inside)


## A square beam from `from` to `to`, `thickness.x` wide (horizontal) and `.y` tall.
static func _beam(b: MeshBuilder, from: Vector3, to: Vector3, thickness: Vector3, color: Color) -> void:
	var along := (to - from).normalized()
	var side := along.cross(Vector3.UP)
	if side.length_squared() < 0.0001:
		side = Vector3.RIGHT
	side = side.normalized()
	var up := side.cross(along)
	b.box((from + to) / 2.0, Basis(side, up, along), Vector3(thickness.x, thickness.y, (to - from).length()), color)


## A little octahedron (fruit, a cabbage).
static func _gem(b: MeshBuilder, at: Vector3, r: float, color: Color) -> void:
	var points := [Vector3.RIGHT, Vector3.BACK, Vector3.LEFT, Vector3.FORWARD]
	var top := at + Vector3.UP * r
	var bottom := at - Vector3.UP * r * 0.8
	for i in 4:
		var p: Vector3 = at + points[i] * r
		var q: Vector3 = at + points[(i + 1) % 4] * r
		b.tri(p, q, top, color, at)
		b.tri(p, q, bottom, color, at)
