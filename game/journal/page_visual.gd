class_name PageVisual
extends Node3D
## A lore page as a client draws it: paper pinned to a slanted board on a short
## post. Unread, the paper is lit a little so it shows from the road; read, it
## goes dull. A soft halo over it, turned to the camera, marks an unread one from
## any side. Drawing only, no collider. Hidden past the view distance.

const WOOD := Color(0.13, 0.075, 0.04)
const PAPER := Color(0.74, 0.66, 0.48)
const INK := Color(0.12, 0.09, 0.07)
const BOARD_HEIGHT := 1.0
const TILT := deg_to_rad(38.0)
const UNREAD_GLOW := 0.55
const HALO_COLOR := Color(1.0, 0.82, 0.45, 0.5)
const HALO_SIZE := 1.1

static var _wood_mesh: ArrayMesh
static var _paper_mesh: ArrayMesh
static var _halo_material: StandardMaterial3D
var _halo: MeshInstance3D
var _paper: StandardMaterial3D


func setup(at: Vector3, view_distance: float) -> void:
	global_position = at
	# Turned by where it stands, so no two face quite the same way.
	rotation.y = fposmod(at.x * 0.37 + at.z * 0.61, TAU)
	if _wood_mesh == null:
		_build()
	var wood := StandardMaterial3D.new()
	wood.vertex_color_use_as_albedo = true
	wood.roughness = 0.95
	_paper = StandardMaterial3D.new()
	_paper.vertex_color_use_as_albedo = true
	_paper.roughness = 1.0
	_paper.emission_enabled = true
	_paper.emission = Color(0.9, 0.78, 0.5)
	_paper.emission_energy_multiplier = UNREAD_GLOW
	for part: Array in [[_wood_mesh, wood], [_paper_mesh, _paper]]:
		var mesh := MeshInstance3D.new()
		mesh.mesh = part[0]
		mesh.material_override = part[1]
		mesh.visibility_range_end = view_distance
		add_child(mesh)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * HALO_SIZE
	_halo = MeshInstance3D.new()
	_halo.mesh = quad
	_halo.material_override = _halo_material
	_halo.position.y = BOARD_HEIGHT + 0.15
	_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_halo.visibility_range_end = view_distance
	add_child(_halo)


func set_read(read: bool) -> void:
	_paper.emission_energy_multiplier = 0.0 if read else UNREAD_GLOW
	_halo.visible = not read


static func _build() -> void:
	var fade := Gradient.new()
	fade.set_color(0, Color.WHITE)
	fade.set_color(1, Color(1, 1, 1, 0))
	var disc := GradientTexture2D.new()
	disc.gradient = fade
	disc.fill = GradientTexture2D.FILL_RADIAL
	disc.fill_from = Vector2(0.5, 0.5)
	disc.fill_to = Vector2(1.0, 0.5)
	_halo_material = StandardMaterial3D.new()
	_halo_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_halo_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_halo_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_halo_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_halo_material.albedo_color = HALO_COLOR
	_halo_material.albedo_texture = disc
	var tilt := Basis(Vector3.RIGHT, TILT)
	var board := Vector3(0.0, BOARD_HEIGHT, 0.0)
	var wood := MeshBuilder.new(1)
	wood.box(Vector3(0, 0.3, 0), Basis.IDENTITY, Vector3(0.09, 1.3, 0.09), WOOD)
	wood.box(board, tilt, Vector3(0.62, 0.04, 0.48), WOOD * 1.5)
	wood.box(board + tilt * Vector3(0, 0.03, 0.23), tilt, Vector3(0.62, 0.05, 0.03), WOOD)
	var paper := MeshBuilder.new(2)
	var turned := tilt * Basis(Vector3.UP, 0.09)
	paper.box(board + tilt * Vector3(0, 0.03, -0.01), turned, Vector3(0.34, 0.008, 0.4), PAPER)
	for i in 6:
		var width := 0.13 if i == 5 else 0.24
		wood.box(board + tilt * Vector3(0, 0.03, 0) + turned * Vector3((width - 0.24) / 2.0, 0.005,
				-0.14 + i * 0.05), turned, Vector3(width, 0.004, 0.012), INK)
	_wood_mesh = wood.to_mesh()  # the ink too: it mustn't glow with the paper
	_paper_mesh = paper.to_mesh()
