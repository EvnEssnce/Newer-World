@tool
class_name BuildingMeshes
extends RefCounted
## Procedural low-poly town houses (BlockoutBuilding with a roof): a stone
## plinth, plastered walls in a dark timber frame (corner posts, sill, rail,
## top plate, studs, chevron braces), shuttered windows, a plank door with a
## stone step, a gabled roof of stepped shingle rows with overhangs and a
## ridge cap, and on most a stone chimney. Flat-shaded, one vertex-colour
## surface (MeshBuilder), seeded per house. Colours here are linear, like
## every vertex colour (Godot's default); the wall/roof colours passed in are
## editor (sRGB) colours and get converted.
##
## Cosmetic only: the house still collides as BlockoutBuilding's box (`size`),
## so this may use trig. The walls lie exactly on that box's sides; trim
## stands a few centimetres proud of them.
##
## Meters; the origin is the middle of the base, the door faces −Z, the
## ridge runs along X.

## Height of the stone plinth's top (the floor), m.
const FLOOR := 0.45
## How far the plinth goes below the ground (slopes), m.
const PLINTH_BURY := 0.3
## Roof overhang past the front and back walls (eaves) and past the sides (gables), m.
const EAVE := 0.45
const GABLE := 0.35
## Roof shingle rows per slope.
const ROOF_ROWS := 4
## Timber beams: face width and how far they stand proud of the plaster, m.
const BEAM := 0.18
const PROUD := 0.06
## Aim for a bay (the wall between two studs) this wide, m.
const BAY_WIDTH := 2.0
## Narrowest bay that gets a window, m.
const WINDOW_MIN_BAY := 1.3
## The stone step in front of the door: how far it comes out from the wall
## and how much wider than the door it is, m.
const STEP_DEPTH := 0.7
const STEP_EXTRA_WIDTH := 0.5
## Meters in front of the step where its invisible ramp (step_ramp) meets
## the ground: a gentler slope (about 23°) than over the step alone (33°).
const STEP_RAMP_LEAD := 0.35

const TIMBER := Color(0.22, 0.14, 0.09)
const STONE := Color(0.42, 0.41, 0.39)
const STONE_DARK := Color(0.33, 0.32, 0.31)
const GLASS := Color(0.1, 0.13, 0.17)
const DOOR := Color(0.33, 0.21, 0.13)
const SHUTTERS := [Color(0.2, 0.3, 0.34), Color(0.45, 0.17, 0.13), Color(0.22, 0.32, 0.17),
	Color(0.36, 0.27, 0.17)]

enum Bay { PLAIN, WINDOW, DOOR }


## What fills each bay of a wall `length` m long, left to right as seen from
## outside: the door in the middle (a door wall has an odd number of bays),
## windows beside it and then every other bay out from the middle, braces
## (PLAIN) in the rest. A one-bay wall without a door gets a window.
static func wall_layout(length: float, has_door: bool) -> Array[int]:
	var bays := maxi(1, int(round(length / BAY_WIDTH)))
	if has_door and bays % 2 == 0:
		bays += 1
	var width := length / bays
	var middle := (bays - 1) / 2.0
	var out: Array[int] = []
	for i in bays:
		var steps := int(absf(i - middle) + 0.5)
		if has_door and steps == 0 and absf(i - middle) < 0.1:
			out.append(Bay.DOOR)
		elif width >= WINDOW_MIN_BAY and (steps % 2 == 1 or (bays == 1 and not has_door)):
			out.append(Bay.WINDOW)
		else:
			out.append(Bay.PLAIN)
	return out


## The door's width (m) in a bay `bay` m wide.
static func door_width(bay: float) -> float:
	return minf(1.1, bay - 0.4)


## The front door's width (m) on a house of `size`: the middle bay of the
## −Z wall.
static func front_door_width(size: Vector3) -> float:
	return door_width(size.x / wall_layout(size.x, true).size())


## The invisible ramp over the front step (BlockoutBuilding collides with it,
## since the body can't climb a step's edge): a wedge as wide as the step,
## from the ground STEP_RAMP_LEAD m in front of the step up to FLOOR at the
## wall, its bottom PLINTH_BURY under the ground. Points for a
## ConvexPolygonShape3D, in the house's frame; rounded to 1/64 m so every
## machine builds the same one.
static func step_ramp(size: Vector3) -> PackedVector3Array:
	var half := _q((front_door_width(size) + STEP_EXTRA_WIDTH) / 2.0)
	var wall := _q(-size.z / 2.0)
	var foot := _q(-size.z / 2.0 - STEP_DEPTH - STEP_RAMP_LEAD)
	var top := _q(FLOOR)
	var bottom := _q(-PLINTH_BURY)
	var out := PackedVector3Array()
	for x: float in [-half, half]:
		out.append(Vector3(x, top, wall))
		out.append(Vector3(x, bottom, wall))
		out.append(Vector3(x, 0.0, foot))
		out.append(Vector3(x, bottom, foot))
	return out


static func _q(v: float) -> float:
	return roundf(v * 64.0) / 64.0


## Whether a house of this size and seed has a chimney.
static func has_chimney(size: Vector3, seed_value: int) -> bool:
	return size.x >= 7.5 or seed_value % 3 != 0


static func house(size: Vector3, roof_height: float, has_door: bool, wall_color: Color,
		roof_color: Color, seed_value: int) -> ArrayMesh:
	var b := MeshBuilder.new(seed_value)
	b.color_jitter = 0.04
	var w := size.x
	var h := size.y
	var d := size.z
	# The scene's colours are editor (sRGB) colours; vertex colours are linear.
	var plaster := wall_color.srgb_to_linear().lightened(0.1)
	roof_color = roof_color.srgb_to_linear()
	var shutters: Color = SHUTTERS[posmod(seed_value, SHUTTERS.size())]
	# Texture slots (G1e): the palette's parts by colour, the roof's
	# shingles (any other colour) by default.
	b.palette_slots = {TIMBER: ModelTextures.Slot.WOOD, STONE: ModelTextures.Slot.STONE,
		STONE_DARK: ModelTextures.Slot.STONE, GLASS: ModelTextures.Slot.NONE,
		DOOR: ModelTextures.Slot.WOOD, DOOR.darkened(0.12): ModelTextures.Slot.WOOD,
		shutters: ModelTextures.Slot.WOOD, plaster: ModelTextures.Slot.PLASTER}
	b.slot = ModelTextures.Slot.SHINGLES
	# Plinth and the plastered body (its sides are the collider's).
	b.color_jitter = 0.08
	b.block(Vector3(0, (FLOOR - PLINTH_BURY) / 2.0, 0), Vector3(w + 0.2, FLOOR + PLINTH_BURY, d + 0.2), STONE)
	b.color_jitter = 0.02
	b.block(Vector3(0, (FLOOR + h) / 2.0, 0), Vector3(w, h - FLOOR, d), plaster)
	b.color_jitter = 0.04
	# The four walls: [outward normal, length].
	var walls := [[Vector3.FORWARD, w, has_door], [Vector3.BACK, w, false],
		[Vector3.LEFT, d, false], [Vector3.RIGHT, d, false]]
	for wall: Array in walls:
		_wall(b, wall[0], wall[1], w, d, h, wall[2], shutters)
	# Corner posts.
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			b.block(Vector3(sx * w / 2.0, (FLOOR + h) / 2.0, sz * d / 2.0),
					Vector3(BEAM + 2.0 * PROUD, h - FLOOR, BEAM + 2.0 * PROUD), TIMBER)
	if roof_height > 0.0:
		_roof(b, w, h, d, roof_height, roof_color, plaster)
		if has_chimney(size, seed_value):
			var side := -1.0 if seed_value % 2 == 0 else 1.0
			var cx := side * maxf(w / 2.0 - 1.1, 0.5)
			var top := h + roof_height + 0.55
			b.color_jitter = 0.08
			b.block(Vector3(cx, (FLOOR + top) / 2.0, d * 0.2), Vector3(0.8, top - FLOOR, 0.8), STONE)
			b.block(Vector3(cx, top + 0.08, d * 0.2), Vector3(1.0, 0.16, 1.0), STONE_DARK)
			b.color_jitter = 0.04
	return b.to_mesh()


## One wall's timber frame, windows and door. `normal` points out of the wall;
## `along` runs across it.
static func _wall(b: MeshBuilder, normal: Vector3, length: float, w: float, d: float, h: float,
		has_door: bool, shutters: Color) -> void:
	var along := Vector3.UP.cross(normal) * -1.0
	var face := normal * (d / 2.0 if absf(normal.z) > 0.5 else w / 2.0)
	var frame := Basis(along, Vector3.UP, normal)
	var depth := 2.0 * PROUD
	var rail := FLOOR + 0.95
	var layout := wall_layout(length, has_door)
	var bay := length / layout.size()
	# Sill beam and top plate along the whole wall.
	b.box(face + Vector3.UP * (FLOOR + BEAM / 2.0), frame, Vector3(length, BEAM, depth), TIMBER)
	b.box(face + Vector3.UP * (h - BEAM / 2.0), frame, Vector3(length, BEAM, depth), TIMBER)
	for i in layout.size():
		var left := -length / 2.0 + bay * i
		var centre := face + along * (left + bay / 2.0)
		# A stud between this bay and the next.
		if i > 0:
			b.box(face + along * left + Vector3.UP * (FLOOR + h) / 2.0, frame,
					Vector3(BEAM * 0.9, h - FLOOR, depth), TIMBER)
		if layout[i] != Bay.DOOR:
			b.box(centre + Vector3.UP * rail, frame, Vector3(bay, BEAM * 0.8, depth), TIMBER)
		match layout[i]:
			Bay.WINDOW:
				_window(b, centre, frame, bay, rail, h, shutters)
			Bay.DOOR:
				_door(b, centre, frame, bay, h, normal)
			_:
				# A brace from a low corner to the opposite high one, leaning
				# away from the middle (chevrons either side of it).
				var lean := 1.0 if left + bay / 2.0 >= 0.0 else -1.0
				var low := FLOOR + BEAM
				var high := h - BEAM
				var run := Vector2(bay - BEAM, high - low)
				var dir := (along * run.x * lean + Vector3.UP * run.y).normalized()
				var brace := Basis(dir, normal.cross(dir), normal)
				b.box(centre + Vector3.UP * (low + high) / 2.0, brace,
						Vector3(run.length(), BEAM * 0.8, depth * 0.8), TIMBER)


static func _window(b: MeshBuilder, centre: Vector3, frame: Basis, bay: float, rail: float,
		h: float, shutters: Color) -> void:
	var width := minf(0.8, bay * 0.42)
	var bottom := rail + BEAM * 0.4
	var top := minf(rail + 1.1, h - BEAM - 0.15)
	if top - bottom < 0.4:
		return
	var mid := centre + Vector3.UP * (bottom + top) / 2.0
	var tall := top - bottom
	var n := frame.z
	var a := frame.x
	b.box(mid + n * 0.02, frame, Vector3(width, tall, PROUD), GLASS)
	# Frame, a mullion and a sill.
	for side: float in [-1.0, 1.0]:
		b.box(mid + a * side * (width / 2.0 + 0.04), frame, Vector3(0.08, tall + 0.08, 2.0 * PROUD + 0.02), TIMBER)
	b.box(mid, frame, Vector3(0.05, tall, PROUD + 0.08), TIMBER)
	b.box(centre + Vector3.UP * (top + 0.04), frame, Vector3(width + 0.16, 0.08, 2.0 * PROUD + 0.02), TIMBER)
	b.box(centre + Vector3.UP * (bottom - 0.03) + n * 0.06, frame, Vector3(width + 0.3, 0.07, 0.24), TIMBER)
	# Shutters, open against the wall either side.
	for side: float in [-1.0, 1.0]:
		b.box(mid + a * side * (width * 0.75 + 0.09) + n * 0.03, frame,
				Vector3(width / 2.0, tall, 0.05), shutters)


static func _door(b: MeshBuilder, centre: Vector3, frame: Basis, bay: float, h: float,
		normal: Vector3) -> void:
	var width := door_width(bay)
	var top := FLOOR + minf(2.05, h - FLOOR - 0.45)
	var a := frame.x
	# Planks, alternately shaded, set slightly in front of the plaster.
	var planks := 4
	for i in planks:
		var shade := DOOR if i % 2 == 0 else DOOR.darkened(0.12)  # both in house()'s palette_slots
		var x := -width / 2.0 + width * (i + 0.5) / planks
		b.box(centre + a * x + Vector3.UP * (FLOOR + top) / 2.0 + normal * 0.045, frame,
				Vector3(width / planks, top - FLOOR, PROUD), shade)
	# Frame and lintel.
	for side: float in [-1.0, 1.0]:
		b.box(centre + a * side * (width / 2.0 + 0.06) + Vector3.UP * (FLOOR + top) / 2.0, frame,
				Vector3(0.12, top - FLOOR, 2.0 * PROUD + 0.02), TIMBER)
	b.box(centre + Vector3.UP * (top + 0.08), frame, Vector3(width + 0.36, 0.16, 2.0 * PROUD + 0.04), TIMBER)
	# A stone step out front, up to the floor.
	b.color_jitter = 0.08
	b.box(centre + normal * STEP_DEPTH / 2.0 + Vector3.UP * (FLOOR - PLINTH_BURY) / 2.0, frame,
			Vector3(width + STEP_EXTRA_WIDTH, FLOOR + PLINTH_BURY, STEP_DEPTH), STONE)
	b.color_jitter = 0.04


## The gabled roof: ridge along X at h + `rise`, shingle rows stepping out
## toward the eaves, a ridge cap, plaster gables with a king post.
static func _roof(b: MeshBuilder, w: float, h: float, d: float, rise: float, roof_color: Color,
		plaster: Color) -> void:
	var half := d / 2.0
	var x0 := -w / 2.0 - GABLE
	var x1 := w / 2.0 + GABLE
	var ridge := h + rise
	var eave_z := half + EAVE
	var eave_y := h - EAVE * rise / half
	var under := roof_color.darkened(0.45)
	for s: float in [-1.0, 1.0]:
		var slope_normal := Vector3(0, eave_z, s * (ridge - eave_y)).normalized()
		for k in ROOF_ROWS:
			var u0 := float(k) / ROOF_ROWS
			var u1 := minf(1.0, float(k + 1) / ROOF_ROWS + 0.08)
			var low := Vector3(0, lerpf(eave_y, ridge, u0), s * eave_z * (1.0 - u0))
			var high := Vector3(0, lerpf(eave_y, ridge, u1), s * eave_z * (1.0 - u1))
			# Each row's lower edge stands out a little more: stepped shingles.
			var low_top := low + slope_normal * 0.1
			var high_top := high + slope_normal * 0.02
			var low_bottom := low - slope_normal * 0.06
			var high_bottom := high - slope_normal * 0.06
			var color := roof_color if k % 2 == 0 else roof_color.darkened(0.1)
			_slab(b, x0, x1, low_top, high_top, low_bottom, high_bottom, color, under)
	b.color_jitter = 0.02
	b.block(Vector3(0, ridge + 0.06, 0), Vector3(x1 - x0 + 0.1, 0.2, 0.36), roof_color.darkened(0.3))
	for s: float in [-1.0, 1.0]:
		var gx := s * w / 2.0
		b.tri(Vector3(gx, h, -half), Vector3(gx, h, half), Vector3(gx, ridge, 0), plaster,
				Vector3(0, h + rise / 3.0, 0))
	b.color_jitter = 0.04
	for s: float in [-1.0, 1.0]:
		var gx := s * w / 2.0
		b.block(Vector3(gx, (h + ridge) / 2.0 - 0.1, 0), Vector3(2.0 * PROUD + 0.02, rise - 0.2, BEAM), TIMBER)


## A roof row from x0 to x1: top edge points low/high (along the slope) and
## the matching underside points.
static func _slab(b: MeshBuilder, x0: float, x1: float, low_top: Vector3, high_top: Vector3,
		low_bottom: Vector3, high_bottom: Vector3, color: Color, under: Color) -> void:
	var lt0 := Vector3(x0, low_top.y, low_top.z)
	var lt1 := Vector3(x1, low_top.y, low_top.z)
	var ht0 := Vector3(x0, high_top.y, high_top.z)
	var ht1 := Vector3(x1, high_top.y, high_top.z)
	var lb0 := Vector3(x0, low_bottom.y, low_bottom.z)
	var lb1 := Vector3(x1, low_bottom.y, low_bottom.z)
	var hb0 := Vector3(x0, high_bottom.y, high_bottom.z)
	var hb1 := Vector3(x1, high_bottom.y, high_bottom.z)
	var inside := (lt0 + ht1 + lb1 + hb0) / 4.0
	b.quad(lt0, lt1, ht1, ht0, color, inside)
	b.quad(lb0, lb1, hb1, hb0, under, inside)
	b.quad(lt0, lt1, lb1, lb0, color.darkened(0.2), inside)
	b.quad(ht0, ht1, hb1, hb0, under, inside)
	b.quad(lt0, ht0, hb0, lb0, under, inside)
	b.quad(lt1, ht1, hb1, lb1, under, inside)
