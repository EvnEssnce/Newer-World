class_name NpcVisual
extends Node3D
## One NPC as a client draws it (never built on the server): the players'
## body (CharacterModel) standing idle, its class's own body where there is one
## and else the placeholder in its tint, its weapon in hand (NpcWeapons), a nameplate with its name
## and role over the head, and a floating quest mark (NpcSystem.mark_for:
## an ember diamond with "!" for something to offer, a gold one with "?" for
## something to turn in, nothing for ""). Drawing only: no collider. Hidden
## (and not animated) past data/npcs.cfg [look] view_distance from the camera,
## and holding still while no part of it is in the camera's view.

const NAME_COLOR := Color(1.0, 0.86, 0.55)
const ROLE_COLOR := Color(0.82, 0.8, 0.74)
const OFFER_COLOR := Color(1.0, 0.5, 0.12)
const TURN_IN_COLOR := Color(1.0, 0.84, 0.25)
## Meters above the feet: the name, the role under it, the mark's middle.
const NAME_HEIGHT := 2.25
const ROLE_HEIGHT := 2.07
const MARK_HEIGHT := 2.75
## The mark's bob (m, per second) and turn (radians per second).
const MARK_BOB := 0.08
const MARK_BOB_SPEED := 2.2
const MARK_TURN := 1.6
## How quickly it turns to whoever it talks to and back (share left after 1 s).
const TURN_EASE := 0.02
## A ball around the body, weapon and mark (its middle's height, its radius, m):
## outside the camera's view, nothing of it shows.
const BALL_HEIGHT := 1.4
const BALL_RADIUS := 2.2
## Past FAR_FROM m from the camera the idle pose moves on every FAR_INTERVAL s
## instead of every frame (a body's pose costs far more than drawing it, and at
## that distance breathing in place looks the same).
const FAR_FROM := 20.0
const FAR_INTERVAL := 0.05

var npc_id := ""
var _body: CharacterModel
var _idle := PlayerAnimation.new()
var _name: Label3D
var _role: Label3D
var _mark: Node3D
var _mark_glyph: Label3D
var _mark_material: StandardMaterial3D
var _mark_state := ""
var _view_distance := 120.0
var _time := 0.0
## Seconds since the pose last moved on.
var _held := 0.0
var _weapons: Array[NpcWeapons.Held] = []
var _rest_yaw := 0.0
## Who it is talking to (their position), or Vector3.INF.
var _talker := Vector3.INF


func setup(def: NpcDefs.NpcDef, view_distance: float) -> void:
	npc_id = def.id
	_view_distance = view_distance
	_rest_yaw = rotation.y
	_body = CharacterModel.new()
	_body.body = "%s_%s" % [def.class_id, def.body] if not def.class_id.is_empty() else ""
	add_child(_body)
	_weapons = NpcWeapons.build(def.weapon)
	for held in _weapons:
		add_child(held.pivot)
	var body := StandardMaterial3D.new()
	body.albedo_color = def.tint
	var joints := StandardMaterial3D.new()
	joints.albedo_color = def.tint.darkened(Player.JOINT_DARKEN)
	_body.set_materials(body, joints)
	_name = _label(def.name, 32, NAME_COLOR, NAME_HEIGHT)
	_role = _label(def.role, 22, ROLE_COLOR, ROLE_HEIGHT)
	_role.visible = not def.role.is_empty()
	_build_mark()
	set_mark("")


func _label(text: String, font_size: int, color: Color, height: float) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font_size = font_size
	label.outline_size = 8
	label.modulate = color
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position.y = height
	add_child(label)
	return label


## A small double cone (a diamond) and a glyph over it.
func _build_mark() -> void:
	_mark = Node3D.new()
	_mark.position.y = MARK_HEIGHT
	add_child(_mark)
	var b := MeshBuilder.new()
	b.cone(Vector3.ZERO, Vector3.UP * 0.22, 0.13, 4, Color.WHITE)
	b.cone(Vector3.ZERO, Vector3.DOWN * 0.22, 0.13, 4, Color.WHITE)
	var diamond := MeshInstance3D.new()
	diamond.mesh = b.to_mesh()
	diamond.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mark_material = StandardMaterial3D.new()
	_mark_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	diamond.material_override = _mark_material
	_mark.add_child(diamond)
	_mark_glyph = Label3D.new()
	_mark_glyph.font_size = 56
	_mark_glyph.outline_size = 12
	_mark_glyph.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_mark_glyph.position.y = 0.42
	_mark.add_child(_mark_glyph)


## Shows the quest mark for `state` (NpcDefs.MARK_*; "" hides it).
func set_mark(state: String) -> void:
	if state == _mark_state and _mark.visible == not state.is_empty():
		return
	_mark_state = state
	_mark.visible = state == NpcDefs.MARK_OFFER or state == NpcDefs.MARK_TURN_IN
	if not _mark.visible:
		return
	var color := OFFER_COLOR if state == NpcDefs.MARK_OFFER else TURN_IN_COLOR
	_mark_material.albedo_color = color
	_mark_glyph.text = "!" if state == NpcDefs.MARK_OFFER else "?"
	_mark_glyph.modulate = color
	_mark_glyph.outline_modulate = color.darkened(0.75)


## Turns it to someone standing at `at` (Vector3.INF = back to its own way).
func talk_to(at: Vector3) -> void:
	_talker = at


## True if any of a ball is inside `planes` (Camera3D.get_frustum: they face
## outward). Pure.
static func in_view(center: Vector3, radius: float, planes: Array[Plane]) -> bool:
	for plane in planes:
		if plane.distance_to(center) > radius:
			return false
	return true


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	var near := camera == null or camera.global_position.distance_to(global_position) <= _view_distance
	visible = near
	if not near:
		return
	if camera and not in_view(global_position + Vector3.UP * BALL_HEIGHT, BALL_RADIUS, camera.get_frustum()):
		return  # its shadow may still show: it keeps the pose
	_time += delta
	if _mark.visible:
		_mark.position.y = MARK_HEIGHT + sin(_time * MARK_BOB_SPEED) * MARK_BOB
		_mark.rotation.y = _time * MARK_TURN
	_held += delta
	if camera and _held < FAR_INTERVAL \
			and camera.global_position.distance_to(global_position) > FAR_FROM:
		return
	delta = _held
	_held = 0.0
	var yaw := _rest_yaw
	if _talker.is_finite():
		var way := _talker - global_position
		if Vector2(way.x, way.z).length() > 0.1:
			yaw = atan2(-way.x, -way.z)
	rotation.y = lerp_angle(yaw, rotation.y, pow(TURN_EASE, delta))
	_body.show_pick(_idle, 0.0)
	for held in _weapons:
		held.pivot.transform = NpcWeapons.placed(held.grip, _body.hand_transform(held.right), held.rest)
