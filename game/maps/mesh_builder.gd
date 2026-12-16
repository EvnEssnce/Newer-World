@tool
class_name MeshBuilder
extends RefCounted
## Flat-shaded triangles with a colour each, for the models built in code
## (DecorMeshes, BuildingMeshes): one surface for a vertex-colour material.
## Each face's colour varies a little (`color_jitter`, from a seeded RNG) for
## a faceted look; a quad or box face shares one variation, so flat walls
## show no seam.

var verts := PackedVector3Array()
var normals := PackedVector3Array()
var colors := PackedColorArray()
var rng := RandomNumberGenerator.new()
## How much each face's colour varies (fraction).
var color_jitter := 0.05
## The texture slot of the faces added from now on (ModelTextures.Slot).
var slot := 0
## Palette colours -> texture slot, checked before `slot` (the colour as
## passed in, before the jitter).
var palette_slots := {}
## True: the faces added from now on sway as a stalk (UV.y = 1: the sway
## shader stretches their height by [tree_sway] stalk_height_scale, so a
## knee-high plant bends like a tree's crown; ModelTextures).
var stalk := false
var uvs := PackedVector2Array()
var _slotted := false


func _init(seed_value := 0) -> void:
	rng.seed = seed_value


## One triangle facing away from `inside` (a point inside its piece).
func tri(a: Vector3, b: Vector3, c: Vector3, color: Color, inside: Vector3) -> void:
	_emit(a, b, c, _shade(color), inside, slot_for(color))


## A flat four-cornered face (corners in order around it), one colour.
func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color, inside: Vector3) -> void:
	var shaded := _shade(color)
	var face_slot := slot_for(color)
	_emit(a, b, c, shaded, inside, face_slot)
	_emit(a, c, d, shaded, inside, face_slot)


## A box of `size` along `basis`'s axes (unit length) around `center`.
func box(center: Vector3, basis: Basis, size: Vector3, color: Color) -> void:
	var x := basis.x * size.x / 2.0
	var y := basis.y * size.y / 2.0
	var z := basis.z * size.z / 2.0
	var c := center
	quad(c - x - y - z, c - x + y - z, c - x + y + z, c - x - y + z, color, c)
	quad(c + x - y - z, c + x + y - z, c + x + y + z, c + x - y + z, color, c)
	quad(c - x - y - z, c + x - y - z, c + x - y + z, c - x - y + z, color, c)
	quad(c - x + y - z, c + x + y - z, c + x + y + z, c - x + y + z, color, c)
	quad(c - x - y - z, c + x - y - z, c + x + y - z, c - x + y - z, color, c)
	quad(c - x - y + z, c + x - y + z, c + x + y + z, c - x + y + z, color, c)


## A log: an n-sided tapered prism from `from` (radius r0) to `to` (r1),
## open at both ends (hide them in the ground or against something).
func cylinder(from: Vector3, to: Vector3, r0: float, r1: float, sides: int, color: Color,
		turn := 0.0) -> void:
	var ring0 := _ring(from, to - from, r0, sides, turn)
	var ring1 := _ring(to, to - from, r1, sides, turn)
	var inside := (from + to) / 2.0
	for i in sides:
		var j := (i + 1) % sides
		quad(ring0[i], ring0[j], ring1[j], ring1[i], color, inside)


## A cone (a sharpened stake's point): base ring of `r` around `base`, tip at `apex`.
func cone(base: Vector3, apex: Vector3, r: float, sides: int, color: Color, turn := 0.0) -> void:
	var ring := _ring(base, apex - base, r, sides, turn)
	var inside := base + (apex - base) * 0.25
	for i in sides:
		tri(ring[i], ring[(i + 1) % sides], apex, color, inside)


## An upright box (world axes).
func block(center: Vector3, size: Vector3, color: Color) -> void:
	box(center, Basis.IDENTITY, size, color)


func to_mesh() -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	if _slotted:
		arrays[Mesh.ARRAY_TEX_UV] = uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _ring(centre: Vector3, axis: Vector3, r: float, sides: int, turn: float) -> PackedVector3Array:
	var dir := axis.normalized()
	var u := dir.cross(Vector3.UP) if absf(dir.y) < 0.99 else Vector3.RIGHT
	u = u.normalized()
	var v := u.cross(dir)
	var out := PackedVector3Array()
	for i in sides:
		var a := turn + TAU * i / sides
		out.append(centre + (u * cos(a) + v * sin(a)) * r)
	return out


## The texture slot a face of `color` gets.
func slot_for(color: Color) -> int:
	return int(palette_slots.get(color, slot))


func _shade(color: Color) -> Color:
	var k := 1.0 + rng.randf_range(-color_jitter, color_jitter)
	return Color(color.r * k, color.g * k, color.b * k)


func _emit(a: Vector3, b: Vector3, c: Vector3, color: Color, inside: Vector3, face_slot := 0) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-10:
		return
	if n.dot((a + b + c) / 3.0 - inside) < 0.0:
		var swap := b
		b = c
		c = swap
		n = -n
	n = n.normalized()
	# Godot's front faces wind clockwise as seen from outside.
	for p in [a, c, b]:
		verts.append(p)
		normals.append(n)
		colors.append(color)
		uvs.append(Vector2(face_slot, 1.0 if stalk else 0.0))
	if face_slot != 0 or stalk:
		_slotted = true
