@tool
class_name Palisade
extends StaticBody3D
## A ring of sharpened log stakes around a town, with a gatehouse at each gap:
## box colliders (layer 1, WALL_COLLIDER_HEIGHT tall: invisible above the
## stakes) along a circle; at each gate two big posts and two
## plank door leaves swung open into the town (colliders too), under a lintel
## with a little plank roof. Drawn as one procedural mesh (MeshBuilder): stakes
## of varying height with lighter cut points, two rails along the inside.
## Its origin is the ring's centre on the ground (under the map's Props node,
## GameMap sets it on the ground). Collider corners use cos/sin rounded to
## 1/4096 and everything else is built from them with + − × ÷ and sqrt, so
## every platform builds the same walls (prediction). The mesh is visual only.

## Meters from the centre to the wall.
@export var radius := 36.0
@export var height := 3.2
## Degrees around the ring where gates are: 0 = east (+X), 90 = south (+Z),
## 180 = west, 270 = north.
@export var gates := PackedFloat32Array([0.0, 180.0, 270.0])
## Meters of opening per gate (whole wall segments are left out, so the real
## opening is a few segments: see `openings`).
@export var gate_width := 8.0
## Meters per wall segment (one collider each).
@export var segment := 3.0
@export_tool_button("Rebuild") var _rebuild_button := rebuild

## Gate posts: radius and height, m.
const GATE_POST_RADIUS := 0.4
const GATE_POST_HEIGHT := 5.2
## Door leaves: thickness and height, m.
const LEAF_THICKNESS := 0.16
const LEAF_HEIGHT := 3.0
## Wall segments collide this high (m), well over the ~3.2 m stakes drawn:
## an invisible top so no jump or launch (a Vault peaks ~3.6 m) clears the
## wall. Gate openings stay open.
const WALL_COLLIDER_HEIGHT := 6.0
## Wall segment colliders' thickness, m.
const WALL_THICKNESS := 0.6
## Underside of the lintel, m (well above any jump).
const LINTEL_HEIGHT := 4.4
## Stakes: spacing and radius, m.
const STAKE_SPACING := 0.5
const STAKE_RADIUS := 0.25

const LOG := Color(0.17, 0.1, 0.055)
const LOG_DARK := Color(0.12, 0.07, 0.04)
const CUT_WOOD := Color(0.42, 0.3, 0.17)
const PLANK := Color(0.2, 0.12, 0.065)
const ROOF := Color(0.1, 0.065, 0.04)
const IRON := Color(0.06, 0.06, 0.065)

var _built: Array[Node] = []


## Texture slots by palette colour (G1e, ModelTextures); every other colour
## (the logs and their shades) is bark.
static func palette_slots() -> Dictionary:
	var out := {CUT_WOOD: ModelTextures.Slot.WOOD, ROOF: ModelTextures.Slot.WOOD,
		IRON: ModelTextures.Slot.METAL}
	for shade: Color in [PLANK, PLANK.darkened(0.15), PLANK.darkened(0.3)]:
		out[shade] = ModelTextures.Slot.WOOD
	return out


func _ready() -> void:
	rebuild()


static func _q(v: float) -> float:
	return roundf(v * 4096.0) / 4096.0


## Whether a point at `degrees` around the ring falls in a gate.
func in_gate(degrees: float) -> bool:
	var half := rad_to_deg(gate_width / 2.0 / maxf(radius, 0.1))
	for gate in gates:
		var d := absf(fposmod(degrees - gate + 180.0, 360.0) - 180.0)
		if d < half:
			return true
	return false


func segment_count() -> int:
	return maxi(8, roundi(TAU * radius / segment))


## Where the wall bends: segment i runs from corner i to corner i + 1 (the
## last corner is the first again).
func corners() -> PackedVector3Array:
	var count := segment_count()
	var out := PackedVector3Array()
	for i in count + 1:
		var a := TAU * i / count
		out.append(Vector3(_q(cos(a)) * radius, 0.0, _q(sin(a)) * radius))
	return out


## The gates as they're built: runs of left-out segments, Vector2i(first,
## last) segment indices; `last` may pass the segment count (a run across
## east wraps around). The opening runs from corner `first` to corner
## `last + 1` (indices modulo the count).
func openings() -> Array[Vector2i]:
	var count := segment_count()
	var skip: Array[bool] = []
	for i in count:
		skip.append(in_gate(360.0 * (i + 0.5) / count))
	var out: Array[Vector2i] = []
	for i in count:
		if skip[i] and not skip[posmod(i - 1, count)]:
			var last := i
			while skip[posmod(last + 1, count)] and last + 1 - i < count:
				last += 1
			out.append(Vector2i(i, last))
	return out


## The collider of the wall segment from corner `a` to corner `c`: [size,
## Transform3D], WALL_COLLIDER_HEIGHT tall from the ground (y 0) up.
static func wall_collider(a: Vector3, c: Vector3) -> Array:
	var along := c - a
	var length := along.length()
	var x_axis := along / length
	var z_axis := x_axis.cross(Vector3.UP)  # into the town
	return [Vector3(length, WALL_COLLIDER_HEIGHT, WALL_THICKNESS),
			Transform3D(Basis(x_axis, Vector3.UP, z_axis), (a + c) / 2.0 + Vector3.UP * WALL_COLLIDER_HEIGHT / 2.0)]


## A gate's colliders between wall ends `left` and `right` (corners on the
## ring): [size, Transform3D] for each post and each open leaf. Axes: x across
## the opening, z into the town.
static func gate_colliders(left: Vector3, right: Vector3) -> Array:
	var frame := gate_frame(left, right)
	var across: Vector3 = frame.x
	var inward: Vector3 = frame.z
	var leaf := leaf_width(left, right)
	var out := []
	for end: Vector3 in [left, right]:
		out.append([Vector3(2.0 * GATE_POST_RADIUS, GATE_POST_HEIGHT, 2.0 * GATE_POST_RADIUS),
				Transform3D(frame, end + Vector3.UP * GATE_POST_HEIGHT / 2.0)])
	for side: float in [1.0, -1.0]:
		var hinge: Vector3 = left if side > 0.0 else right
		var centre := hinge + across * side * (GATE_POST_RADIUS + LEAF_THICKNESS / 2.0) \
				+ inward * (leaf / 2.0 + 0.1) + Vector3.UP * (LEAF_HEIGHT / 2.0 + 0.05)
		out.append([Vector3(LEAF_THICKNESS, LEAF_HEIGHT, leaf), Transform3D(frame, centre)])
	return out


## x across the opening (left to right), y up, z into the town.
static func gate_frame(left: Vector3, right: Vector3) -> Basis:
	var across := (right - left).normalized()
	# Square to `across` (the rounded corners aren't quite symmetric), toward the centre.
	var inward := across.cross(Vector3.UP).normalized()
	if inward.dot(-(left + right)) < 0.0:
		inward = -inward
	return Basis(across, Vector3.UP, inward)


## Each door leaf closes half the opening between the posts.
static func leaf_width(left: Vector3, right: Vector3) -> float:
	return ((right - left).length() - 2.0 * GATE_POST_RADIUS) / 2.0


func rebuild() -> void:
	for node in _built:
		if is_instance_valid(node):
			node.queue_free()
	_built.clear()
	var count := segment_count()
	var ring := corners()
	var b := MeshBuilder.new(17)
	b.color_jitter = 0.08
	b.slot = ModelTextures.Slot.BARK
	b.palette_slots = palette_slots()
	for i in count:
		if in_gate(360.0 * (i + 0.5) / count):
			continue
		var a := ring[i]
		var c := ring[i + 1]
		var along := c - a
		var length := along.length()
		var x_axis := along / length
		var z_axis := x_axis.cross(Vector3.UP)  # into the town
		var wall := wall_collider(a, c)
		_collider(wall[0], wall[1])
		var steps := maxi(1, roundi(length / STAKE_SPACING))
		for k in steps:
			_stake(b, a + along * (k + 0.5) / steps)
		for y: float in [1.0, 2.5]:
			var offset := z_axis * (STAKE_RADIUS + 0.09) + Vector3.UP * y
			b.cylinder(a + offset - x_axis * 0.05, c + offset + x_axis * 0.05, 0.1, 0.1, 5, LOG_DARK,
					b.rng.randf() * TAU)
	for gate in openings():
		var left := ring[posmod(gate.x, count)]
		var right := ring[posmod(gate.y + 1, count)]
		for part: Array in gate_colliders(left, right):
			_collider(part[0], part[1])
		_gate(b, left, right)
	var mesh := b.to_mesh()
	mesh.surface_set_material(0, BlockoutBuilding.model_material())
	var node := MeshInstance3D.new()
	node.mesh = mesh
	_add(node)


## One sharpened log, buried 0.5 m, a little uneven.
func _stake(b: MeshBuilder, at: Vector3) -> void:
	var top := height + b.rng.randf_range(0.0, 0.45)
	var lean := Vector3(b.rng.randf_range(-0.04, 0.04), 0.0, b.rng.randf_range(-0.04, 0.04))
	var r := STAKE_RADIUS * b.rng.randf_range(0.88, 1.08)
	var turn := b.rng.randf() * TAU
	var shade := LOG.lerp(LOG_DARK, b.rng.randf() * 0.6)
	var head := at + lean + Vector3.UP * top
	b.cylinder(at + Vector3.DOWN * 0.5, head, r, r * 0.92, 6, shade, turn)
	b.cone(head, head + lean + Vector3.UP * b.rng.randf_range(0.35, 0.55), r * 0.92, 6, CUT_WOOD, turn)


## Two big posts, a lintel with a little plank roof, and two plank leaves
## swung open into the town (matching `gate_colliders`).
func _gate(b: MeshBuilder, left: Vector3, right: Vector3) -> void:
	var frame := gate_frame(left, right)
	var across := frame.x
	var inward := frame.z
	var span := (right - left).length()
	var centre := (left + right) / 2.0
	for end: Vector3 in [left, right]:
		var turn := b.rng.randf() * TAU
		var head := end + Vector3.UP * GATE_POST_HEIGHT
		b.cylinder(end + Vector3.DOWN * 0.5, head, GATE_POST_RADIUS, GATE_POST_RADIUS * 0.9, 8, LOG, turn)
		b.cone(head, head + Vector3.UP * 0.6, GATE_POST_RADIUS * 0.9, 8, CUT_WOOD, turn)
	# Lintel beams, ends past the posts.
	b.box(centre + Vector3.UP * (LINTEL_HEIGHT + 0.2), frame, Vector3(span + 1.3, 0.4, 0.45), LOG)
	b.box(centre + Vector3.UP * (LINTEL_HEIGHT - 0.55), frame, Vector3(span, 0.26, 0.3), LOG_DARK)
	# A pitched plank roof over the lintel, ridge across the opening.
	var ridge := centre + Vector3.UP * (LINTEL_HEIGHT + 1.0)
	for side: float in [-1.0, 1.0]:
		var down := (inward * side * 0.95 + Vector3.DOWN * 0.55)
		var slope := down.normalized()
		var normal := across.cross(slope) * -side
		if normal.y < 0.0:
			normal = -normal
		b.box(ridge + down / 2.0 + normal * 0.06, Basis(across, normal, slope),
				Vector3(span + 1.7, 0.12, down.length() + 0.15), ROOF)
	b.box(ridge + Vector3.UP * 0.1, frame, Vector3(span + 1.8, 0.14, 0.22), LOG_DARK)
	# Short posts holding the roof up off the lintel.
	for s: float in [-1.0, 1.0]:
		b.box(centre + across * s * (span / 2.0 - 0.6) + Vector3.UP * (LINTEL_HEIGHT + 0.7), frame,
				Vector3(0.2, 0.7, 0.2), LOG_DARK)
	# The leaves: vertical planks, two battens and a brace, iron hinges.
	var leaf := leaf_width(left, right)
	for side: float in [1.0, -1.0]:
		var hinge: Vector3 = left if side > 0.0 else right
		var face := hinge + across * side * (GATE_POST_RADIUS + LEAF_THICKNESS / 2.0)
		var planks := maxi(3, roundi(leaf / 0.4))
		for k in planks:
			var depth := 0.1 + leaf * (k + 0.5) / planks
			var tall := LEAF_HEIGHT + 0.05 * float(k % 2)
			var shade := PLANK if k % 2 == 0 else PLANK.darkened(0.15)
			b.box(face + inward * depth + Vector3.UP * (tall / 2.0 + 0.05), frame,
					Vector3(LEAF_THICKNESS, tall, leaf / planks), shade)
		var back := face - across * side * (LEAF_THICKNESS / 2.0 + 0.04)
		for y: float in [0.6, LEAF_HEIGHT - 0.5]:
			b.box(back + inward * (leaf / 2.0 + 0.1) + Vector3.UP * y, frame,
					Vector3(0.08, 0.22, leaf - 0.1), PLANK.darkened(0.3))
			# An iron hinge strap on the far side, by the post.
			b.box(face + inward * 0.35 + Vector3.UP * y + across * side * (LEAF_THICKNESS / 2.0 + 0.02),
					frame, Vector3(0.04, 0.12, 0.6), IRON)
		var rise := LEAF_HEIGHT - 1.1
		var brace_dir := (inward * (leaf - 0.3) + Vector3.UP * rise).normalized()
		b.box(back + inward * (leaf / 2.0 + 0.1) + Vector3.UP * (0.6 + rise / 2.0),
				Basis(-across * side, brace_dir, brace_dir.cross(-across * side)).orthonormalized(),
				Vector3(0.08, Vector2(leaf - 0.3, rise).length(), 0.18), PLANK.darkened(0.3))


func _collider(size: Vector3, at: Transform3D) -> void:
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	collision.shape = box
	collision.transform = at
	_add(collision)


func _add(node: Node) -> void:
	add_child(node)
	_built.append(node)
