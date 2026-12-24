class_name QuestMark
extends Node3D
## A floating quest mark (client, drawing only): a small diamond that bobs and
## turns, with an optional glyph over it. NpcVisual puts one over an NPC's head
## ("!" or "?"), QuestMarks over what a quest wants you to use or strike.

const GOLD := Color(1.0, 0.84, 0.25)
## The bob (m, per second) and turn (radians per second).
const BOB := 0.08
const BOB_SPEED := 2.2
const TURN := 1.6
## The dark edge round the diamond (m), so it stands out against trees and sky.
const EDGE := 0.045
const EDGE_COLOR := Color(0.16, 0.08, 0.02)

## Meters above its parent: the diamond's middle.
var height := 2.75
var _glyph: Label3D
var _material := StandardMaterial3D.new()
var _time := 0.0


func _init() -> void:
	# A small double cone.
	var b := MeshBuilder.new()
	b.cone(Vector3.ZERO, Vector3.UP * 0.22, 0.13, 4, Color.WHITE)
	b.cone(Vector3.ZERO, Vector3.DOWN * 0.22, 0.13, 4, Color.WHITE)
	var diamond := MeshInstance3D.new()
	diamond.mesh = b.to_mesh()
	diamond.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	diamond.material_override = _material
	add_child(diamond)
	# The edge: the same shape a little bigger, only its far side drawn.
	var edge_material := StandardMaterial3D.new()
	edge_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	edge_material.albedo_color = EDGE_COLOR
	edge_material.cull_mode = BaseMaterial3D.CULL_FRONT
	edge_material.grow = true
	edge_material.grow_amount = EDGE
	var edge := MeshInstance3D.new()
	edge.mesh = diamond.mesh
	edge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	edge.material_override = edge_material
	add_child(edge)
	_glyph = Label3D.new()
	_glyph.font_size = 56
	_glyph.outline_size = 12
	_glyph.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_glyph.position.y = 0.42
	add_child(_glyph)
	set_look(GOLD)


func set_look(color: Color, glyph := "") -> void:
	_material.albedo_color = color
	_glyph.text = glyph
	_glyph.modulate = color
	_glyph.outline_modulate = color.darkened(0.75)


func _process(delta: float) -> void:
	_time += delta
	position.y = height + sin(_time * BOB_SPEED) * BOB
	rotation.y = _time * TURN
