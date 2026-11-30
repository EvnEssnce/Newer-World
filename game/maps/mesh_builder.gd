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


func _init(seed_value := 0) -> void:
	rng.seed = seed_value


## One triangle facing away from `inside` (a point inside its piece).
func tri(a: Vector3, b: Vector3, c: Vector3, color: Color, inside: Vector3) -> void:
	_emit(a, b, c, _shade(color), inside)


## A flat four-cornered face (corners in order around it), one colour.
func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color, inside: Vector3) -> void:
	var shaded := _shade(color)
	_emit(a, b, c, shaded, inside)
	_emit(a, c, d, shaded, inside)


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


## An upright box (world axes).
func block(center: Vector3, size: Vector3, color: Color) -> void:
	box(center, Basis.IDENTITY, size, color)


func to_mesh() -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _shade(color: Color) -> Color:
	var k := 1.0 + rng.randf_range(-color_jitter, color_jitter)
	return Color(color.r * k, color.g * k, color.b * k)


func _emit(a: Vector3, b: Vector3, c: Vector3, color: Color, inside: Vector3) -> void:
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
