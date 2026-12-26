class_name ToolMeshes
extends RefCounted
## The gathering tools held while a gathering clip plays (client, drawing
## only): a felling axe (chop), a pickaxe (mine), a sickle (pick) and a fishing rod (fish), low-poly
## and flat-shaded (MeshBuilder), built like the code-made weapons: the grip at
## the origin, the handle along -Z, the head's working side along +Y (the way
## the fist's knuckles face), so CharacterModel.grip(HILT) puts it in the hand
## and the clip swings it. Placeholders: the developer's own models may
## replace them. Pure apart from the shared material.

## Tool kinds, and which one each gathering clip holds (PlayerState.GATHER_ANIMS
## name -> kind).
const KINDS: Array[String] = ["axe", "pickaxe", "sickle", "rod"]
const FOR_ANIM := {"chop": "axe", "mine": "pickaxe", "pick": "sickle", "fish": "rod"}
## How far the handle reaches behind the fist (m, +Z).
const BUTT := 0.09
## The fishing rod's tip, where the line leaves it (FishingLines).
const ROD_TIP := Vector3(0.0, 0.62, -1.75)

# Palette (linear vertex colours).
const HANDLE := Color(0.36, 0.22, 0.11)
const HANDLE_DARK := Color(0.22, 0.13, 0.07)
const WRAP := Color(0.3, 0.24, 0.17)
const IRON := Color(0.22, 0.22, 0.24)
const IRON_DARK := Color(0.12, 0.12, 0.13)
const EDGE := Color(0.62, 0.63, 0.66)

static var _material: StandardMaterial3D
static var _meshes: Dictionary[String, ArrayMesh] = {}


## The tool a gathering clip holds ("" for none: crafting, gear, an unknown
## clip). `anim` is a PlayerState.GATHER_ANIMS index.
static func kind_for_gather_anim(anim: int) -> String:
	if anim <= 0 or anim >= PlayerState.GATHER_ANIMS.size():
		return ""
	return FOR_ANIM.get(PlayerState.GATHER_ANIMS[anim], "")


## One shared mesh per kind (client).
static func mesh(kind: String) -> ArrayMesh:
	if not _meshes.has(kind):
		_meshes[kind] = build(kind)
	return _meshes[kind]


## The vertex-colour material every tool shares (client).
static func material() -> StandardMaterial3D:
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.vertex_color_use_as_albedo = true
		_material.roughness = 0.6
		_material.metallic = 0.2
	return _material


## A tool's model (an unknown kind: the axe). The same every time (one seed
## per kind).
static func build(kind: String) -> ArrayMesh:
	var b := MeshBuilder.new(KINDS.find(kind) + 11)
	match kind:
		"pickaxe":
			_pickaxe(b)
		"sickle":
			_sickle(b)
		"rod":
			_rod(b)
		_:
			_axe(b)
	return b.to_mesh()


## A short felling axe: a wedge head whose bit faces +Y, a little poll behind.
static func _axe(b: MeshBuilder) -> void:
	var top := -0.6
	_handle(b, top, 0.024, 0.02)
	var mid := top + 0.05
	# The eye around the handle and the poll behind it.
	b.box(Vector3(0.0, 0.0, mid), Basis.IDENTITY, Vector3(0.056, 0.09, 0.11), IRON_DARK)
	# The cheeks: from the eye out to the bit, widening along the handle and
	# thinning to the edge.
	var inner := 0.045
	var outer := 0.2
	_wedge(b, Vector3(0.0, inner, mid), Vector3(0.0, outer, mid), Vector2(0.11, 0.2),
			Vector2(0.026, 0.004), IRON, EDGE)


## A pickaxe: a long handle, a curved double pick across its top (points
## along +Y and -Y, bent back toward the hand).
static func _pickaxe(b: MeshBuilder) -> void:
	var top := -0.7
	_handle(b, top, 0.026, 0.022)
	var mid := top + 0.045
	b.box(Vector3(0.0, 0.0, mid), Basis.IDENTITY, Vector3(0.06, 0.1, 0.09), IRON_DARK)
	for side: float in [1.0, -1.0]:
		var reach := 0.3 if side > 0.0 else 0.24  # the front pick a little longer
		var bend := Vector3(0.0, side * reach * 0.55, mid - 0.012)
		var tip := Vector3(0.0, side * reach, mid + 0.07)
		b.cylinder(Vector3(0.0, side * 0.045, mid), bend, 0.036, 0.026, 5, IRON)
		b.cylinder(bend, tip + Vector3(0.0, -side * 0.03, -0.012), 0.026, 0.016, 5, IRON)
		b.cone(tip + Vector3(0.0, -side * 0.03, -0.012), tip, 0.016, 5, EDGE)


## A sickle: a short handle and a thin blade that leaves its top along -Z and
## curls round toward +Y, its inner edge facing back to the hand.
static func _sickle(b: MeshBuilder) -> void:
	var top := -0.3
	_handle(b, top, 0.022, 0.019)
	b.cylinder(Vector3(0.0, 0.0, top + 0.02), Vector3(0.0, 0.0, top - 0.025), 0.027, 0.024, 6,
			IRON_DARK)
	# The blade's spine: a circle's arc from the handle's end round to the tip.
	var center := Vector3(0.0, 0.16, top - 0.04)
	var radius := 0.16
	var steps := 7
	var start := -PI / 2.0  # straight down from the centre: the handle's end
	var sweep := PI * 1.12
	var width := 0.045
	var previous_spine := Vector3.ZERO
	var previous_edge := Vector3.ZERO
	for i in steps + 1:
		var f := float(i) / steps
		var angle := start - sweep * f  # round through -Z, then +Y and back
		var out := Vector3(0.0, sin(angle), cos(angle))
		var spine := center + out * radius
		# Narrows to a point at the tip; the edge is on the inside of the curve.
		var edge := center + out * (radius - width * (1.0 - f * 0.92))
		if i > 0:
			_blade_strip(b, previous_spine, spine, previous_edge, edge)
		previous_spine = spine
		previous_edge = edge


## A fishing rod: a short grip, then a thin pole bending up to ROD_TIP, a reel
## under it and rings along it for the line.
static func _rod(b: MeshBuilder) -> void:
	_handle(b, -0.2, 0.02, 0.016)
	var points: Array[Vector3] = []
	for i in 6:
		var f := i / 5.0
		points.append(Vector3(0.0, ROD_TIP.y * pow(f, 1.4), lerpf(-0.2, ROD_TIP.z, f)))
	for i in 5:
		b.cylinder(points[i], points[i + 1], lerpf(0.014, 0.005, i / 5.0), lerpf(0.014, 0.005, (i + 1) / 5.0), 5,
				HANDLE if i % 2 == 0 else HANDLE_DARK)
		b.box(points[i + 1] + Vector3(0.0, -0.012, 0.0), Basis.IDENTITY, Vector3(0.012, 0.024, 0.008), EDGE)
	b.cylinder(Vector3(-0.022, -0.05, -0.13), Vector3(0.022, -0.05, -0.13), 0.034, 0.034, 8, IRON)
	b.box(Vector3(0.0, -0.022, -0.13), Basis.IDENTITY, Vector3(0.01, 0.04, 0.02), IRON_DARK)


## The handle from BUTT behind the fist to `top` (along -Z), tapering from
## `r0` to `r1`, with a darker wrap where the hand holds it.
static func _handle(b: MeshBuilder, top: float, r0: float, r1: float) -> void:
	b.cylinder(Vector3(0.0, 0.0, BUTT), Vector3(0.0, 0.0, -0.06), r0 * 1.12, r0 * 1.12, 6, WRAP)
	b.cylinder(Vector3(0.0, 0.0, -0.06), Vector3(0.0, 0.0, top), r0, r1, 6, HANDLE)
	b.cylinder(Vector3(0.0, 0.0, BUTT), Vector3(0.0, 0.0, BUTT + 0.015), r0 * 1.2, r0 * 0.6, 6,
			HANDLE_DARK)


## A wedge from the face at `from` to the face at `to`: its length along Z
## grows from size.x to size.y, its thickness along X thins from thick.x to
## thick.y. The face at `to` is the edge (`edge` colour).
static func _wedge(b: MeshBuilder, from: Vector3, to: Vector3, size: Vector2, thick: Vector2,
		color: Color, edge: Color) -> void:
	var corners: Array[Vector3] = []
	for end in 2:
		var at := from if end == 0 else to
		var z := (size.x if end == 0 else size.y) / 2.0
		var x := (thick.x if end == 0 else thick.y) / 2.0
		corners.append_array([at + Vector3(-x, 0.0, -z), at + Vector3(x, 0.0, -z),
				at + Vector3(x, 0.0, z), at + Vector3(-x, 0.0, z)])
	var inside := (from + to) / 2.0
	for i in 4:
		var j := (i + 1) % 4
		b.quad(corners[i], corners[j], corners[4 + j], corners[4 + i], color, inside)
	b.quad(corners[4], corners[5], corners[6], corners[7], edge, inside)
	b.quad(corners[0], corners[1], corners[2], corners[3], color, inside)


## One piece of the sickle's blade between two spine points and two edge
## points: two thin sides (the spine thicker than the edge) and the spine's back.
static func _blade_strip(b: MeshBuilder, spine0: Vector3, spine1: Vector3, edge0: Vector3,
		edge1: Vector3) -> void:
	var back := 0.008
	var x := Vector3(back, 0.0, 0.0)
	var e := Vector3(0.002, 0.0, 0.0)
	var mid := (spine0 + spine1 + edge0 + edge1) / 4.0
	b.quad(spine0 + x, spine1 + x, edge1 + e, edge0 + e, IRON, mid - x)
	b.quad(spine0 - x, spine1 - x, edge1 - e, edge0 - e, IRON, mid + x)
	b.quad(spine0 + x, spine1 + x, spine1 - x, spine0 - x, IRON_DARK, mid)
	b.quad(edge0 + e, edge1 + e, edge1 - e, edge0 - e, EDGE, mid)
