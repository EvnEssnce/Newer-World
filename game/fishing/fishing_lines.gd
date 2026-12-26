class_name FishingLines
extends Node3D
## Client, drawing only: a line from the rod's tip to a float on the water for
## every player drawn fishing. Each machine works the spot out itself from the
## drawn position and facing (FishingSystem.cast_point), so nothing is sent.
## Our own float is pulled under when something bites (only the angler knows).

const FLOAT_RED := Color(0.62, 0.06, 0.04)
const FLOAT_WHITE := Color(0.85, 0.82, 0.74)
const LINE_COLOR := Color(0.85, 0.88, 0.9, 0.75)
const LINE_WIDTH := 0.008
## How far a bite pulls the float under (m), and the float's bob on the water.
const BITE_DEPTH := 0.13
const BOB := 0.018
## Seconds between ripples round a resting float, and round a biting one.
const RIPPLE_EVERY := 1.8
const BITE_RIPPLE_EVERY := 0.3


## One angler's float and line.
class Tackle:
	extends RefCounted
	var bob: MeshInstance3D
	var line: MeshInstance3D
	var since := 0.0
	var ripple := 0.0
	var wet := false


var fishing: FishingSystem
var _tackle: Dictionary[int, Tackle] = {}
var _float_mesh: ArrayMesh
var _line_mesh: BoxMesh
var _line_material: StandardMaterial3D


func _ready() -> void:
	top_level = true
	_float_mesh = float_mesh()
	_line_mesh = BoxMesh.new()
	_line_mesh.size = Vector3(LINE_WIDTH, LINE_WIDTH, 1.0)
	_line_material = StandardMaterial3D.new()
	_line_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_line_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_line_material.albedo_color = LINE_COLOR


## A small float: a red cap over a pale body, a peg on top.
static func float_mesh() -> ArrayMesh:
	var b := MeshBuilder.new(77)
	b.cone(Vector3(0, 0.0, 0), Vector3(0, -0.09, 0), 0.055, 6, FLOAT_WHITE)
	b.cylinder(Vector3(0, 0.0, 0), Vector3(0, 0.045, 0), 0.055, 0.04, 6, FLOAT_RED)
	b.cylinder(Vector3(0, 0.045, 0), Vector3(0, 0.13, 0), 0.012, 0.008, 5, FLOAT_RED)
	return b.to_mesh()


func _process(delta: float) -> void:
	var seen := {}
	for player: Player in fishing.players.get_children():
		if not player.drawn_fishing():
			continue
		var at := fishing.cast_point(player.drawn_position(), player.drawn_yaw())
		if at == FishingRules.NOWHERE:
			continue
		seen[player.peer_id] = true
		_draw_tackle(player, at, delta)
	for peer: int in _tackle.keys():
		if not seen.has(peer):
			_tackle[peer].bob.queue_free()
			_tackle[peer].line.queue_free()
			_tackle.erase(peer)


func _draw_tackle(player: Player, at: Vector3, delta: float) -> void:
	var t: Tackle = _tackle.get(player.peer_id)
	if t == null:
		t = Tackle.new()
		t.bob = _part(_float_mesh, ToolMeshes.material())
		t.line = _part(_line_mesh, _line_material)
		_tackle[player.peer_id] = t
	t.since += delta
	var tip := player.rod_tip()
	var flight := clampf(t.since / maxf(FishingRules.current().cast_time, 0.01) - 1.0, 0.0, 1.0)
	t.bob.visible = flight > 0.0
	t.line.visible = t.bob.visible
	if not t.bob.visible:
		return  # still swinging the rod back
	var bite := player.is_local and fishing.biting
	var rest := at + Vector3.UP * (BOB * sin(t.since * 2.1) - (BITE_DEPTH if bite else 0.0))
	# Out in a low arc, then resting on the water.
	var where := tip.lerp(rest, flight) + Vector3.UP * (4.0 * flight * (1.0 - flight) * 0.8)
	t.bob.global_position = where
	var to := where + Vector3.UP * 0.12 - tip
	if to.length() > 0.05 and absf(to.normalized().y) < 0.999:
		t.line.global_transform = Transform3D(Basis.looking_at(to) * Basis.from_scale(Vector3(1, 1, to.length())),
				tip + to * 0.5)
	if flight < 1.0:
		return
	var splashes := fishing.get_node_or_null("../" + WadingSplashes.NODE_NAME) as WadingSplashes
	t.ripple -= delta
	if splashes and (t.ripple <= 0.0 or not t.wet):
		splashes.splash(at, 6 if bite or not t.wet else 0)
		t.ripple = BITE_RIPPLE_EVERY if bite else RIPPLE_EVERY
	t.wet = true
	if bite:
		t.ripple = minf(t.ripple, BITE_RIPPLE_EVERY)


func _part(mesh: Mesh, material: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = material
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(part)
	return part
