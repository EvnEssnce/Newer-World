extends EnemyLook
## The Emberhart: a red deer (the shared capsule laid along its back as the
## barrel), four long thin legs, a raised neck and head, branching antlers
## with ember-lit tips and a pale tail. Its kick: it rears up during the windup
## (front legs folded high), then plunges forward striking down with them.
## Placeholder parts; cosmetic only.
## With [astra_art] emberhart on: Astra's Emberhart v2 (assets/enemies/emberhart),
## with its far mesh past 22 m when enemy_lod is on.

const AstraCreature := preload("res://game/enemy/looks/astra_creature.gd")
const VISUAL := "res://assets/enemies/emberhart/emberhart_visual.tscn"

## Astra's model (graphics.cfg [astra_art]), or null for the code-built look.
var _astra: AstraCreature
## Astra's stag: name label over its antlers, its chest's height over its hooves
## and how far its fur sinks into the ground as it lies dead (m).
const ASTRA_LABEL := 3.7
const ASTRA_CHEST := 1.05
const ASTRA_SINK := 0.03


const BODY_COLOR := Color(0.56, 0.2, 0.11)
const BELLY_COLOR := Color(0.78, 0.52, 0.36)
const LEG_COLOR := Color(0.32, 0.13, 0.08)
const HOOF_COLOR := Color(0.12, 0.08, 0.06)
const ANTLER_COLOR := Color(0.84, 0.74, 0.58)
const EMBER_COLOR := Color(1.0, 0.45, 0.12)
## Glow of the antler tips (emission energy).
const EMBER_GLOW := 1.6

## Where the barrel's middle sits under body_pivot (m; the pivot is 1.1 m up).
const BODY_DROP := 0.05
## Front and hind leg roots along the body (z, m) and their length (m).
const FRONT_Z := -0.5
const HIND_Z := 0.48
const LEG_LENGTH := 1.0
## The rear in the windup and the plunge in the kick (body pitch, radians;
## + lifts the front).
const REAR_PITCH := 0.45
const PLUNGE_PITCH := -0.12
## Front legs' swing (radians; + brings the hooves forward and up): folded
## high in the windup, striking down-forward in the kick.
const LEGS_FOLDED := 1.25
const LEGS_STRIKE := 0.35

var _front_legs: Node3D
var _head: Node3D


func build() -> void:
	var astra := AstraCreature.new()
	if astra.attach(self, "emberhart", VISUAL, "Emberhart"):
		_astra = astra
		astra.tips_over(ASTRA_CHEST, ASTRA_SINK, ["Upper", "Shin", "Hoof"], "Neck", "Crown")
		return
	club_pivot.visible = false
	# The barrel: the capsule laid along Z, slim and deep-chested.
	body.rotation = Vector3(PI / 2.0, 0.0, 0.0)
	body.scale = Vector3(0.62, 0.62, 0.58)
	body.position = Vector3(0.0, BODY_DROP, 0.0)
	add_box(body_pivot, Vector3(0.42, 0.12, 0.9), Vector3(0.0, BODY_DROP - 0.24, -0.02), BELLY_COLOR)

	# Hind legs fixed under the haunches; front legs on a shoulder pivot that
	# swings them up for the kick.
	for x in [-0.17, 0.17]:
		_add_leg(body_pivot, Vector3(x, BODY_DROP - 0.1, HIND_Z), 0.0)
	_front_legs = Node3D.new()
	_front_legs.position = Vector3(0.0, BODY_DROP - 0.1, FRONT_Z)
	body_pivot.add_child(_front_legs)
	for x in [-0.16, 0.16]:
		_add_leg(_front_legs, Vector3(x, 0.0, 0.0), 0.0)

	# Neck rising forward, the head on top of it.
	add_box(body_pivot, Vector3(0.24, 0.72, 0.3), Vector3(0.0, BODY_DROP + 0.38, -0.78),
			BODY_COLOR.darkened(0.05), Vector3(-0.55, 0.0, 0.0))
	_head = Node3D.new()
	_head.position = Vector3(0.0, BODY_DROP + 0.72, -1.0)
	body_pivot.add_child(_head)
	add_box(_head, Vector3(0.26, 0.26, 0.3), Vector3(0.0, 0.0, 0.0), BODY_COLOR)
	add_box(_head, Vector3(0.18, 0.18, 0.28), Vector3(0.0, -0.05, -0.25), BODY_COLOR.lightened(0.08))
	add_box(_head, Vector3(0.1, 0.07, 0.05), Vector3(0.0, -0.06, -0.4), HOOF_COLOR)  # the nose
	for side in [-1.0, 1.0]:  # ears
		add_box(_head, Vector3(0.06, 0.18, 0.04), Vector3(side * 0.16, 0.12, 0.08),
				BODY_COLOR.darkened(0.1), Vector3(0.0, 0.0, side * -0.7))
		_add_antler(side)
	eyes.position = _head.position + Vector3(0.0, 0.04, -0.17)
	eyes.scale = Vector3(0.55, 0.55, 0.8)

	# A short pale tail.
	add_box(body_pivot, Vector3(0.12, 0.2, 0.08), Vector3(0.0, BODY_DROP + 0.12, 0.72),
			BELLY_COLOR.lightened(0.25), Vector3(0.5, 0.0, 0.0))


func base_color() -> Color:
	return BODY_COLOR


func label_height() -> float:
	return ASTRA_LABEL if _astra else 2.6


## Lies on its side, legs out (the default lays it on its tail).
func dead_pose() -> void:
	if _astra:
		# Its own fall (AstraCreature.tips_over) moves the model, not the pivot.
		body_pivot.rotation = Vector3.ZERO
		body_pivot.position.y = Enemy.BODY_HEIGHT / 2.0
		_astra.dead()
		return
	body_pivot.rotation = Vector3(0.0, 0.0, PI / 2.0)
	body_pivot.position.y = Enemy.BODY_RADIUS * 0.7


func pose(attack_tick: float) -> void:
	if _astra:
		_astra.pose(AstraCreature.phase_seconds(self, attack_tick, 0.75, 0.15, 0.55))
		return
	var pitch := 0.0
	var legs := 0.0
	var head := 0.0
	var strike := strike_fraction(attack_tick)
	var recovery := recovery_fraction(attack_tick)
	if strike >= 0.0:
		pitch = lerpf(REAR_PITCH, PLUNGE_PITCH, strike)
		legs = lerpf(LEGS_FOLDED, LEGS_STRIKE, strike)
		head = -0.35
	elif recovery >= 0.0:
		pitch = lerpf(PLUNGE_PITCH, 0.0, recovery)
		legs = lerpf(LEGS_STRIKE, 0.0, recovery)
		head = lerpf(-0.35, 0.0, recovery)
	elif attack_tick >= 0.0:
		var w := windup_fraction(attack_tick)
		pitch = REAR_PITCH * w
		legs = LEGS_FOLDED * w
		head = -0.35 * w  # antlers lowered for the charge
	# Enemy._show set the stagger tilt this frame; the rear adds to it, and
	# lifts the body so the hind hooves stay on the ground.
	body_pivot.rotation.x += pitch
	body_pivot.position.y += absf(sin(pitch)) * HIND_Z
	_front_legs.rotation.x = legs
	_head.rotation.x = head


## A leg hanging from `root` (under `parent`): thigh, shin and hoof boxes.
func _add_leg(parent: Node3D, root: Vector3, lean: float) -> void:
	var pivot := Node3D.new()
	pivot.position = root
	pivot.rotation.x = lean
	parent.add_child(pivot)
	add_box(pivot, Vector3(0.13, 0.45, 0.16), Vector3(0.0, -0.2, 0.0), LEG_COLOR.lightened(0.15))
	add_box(pivot, Vector3(0.08, LEG_LENGTH - 0.45, 0.09), Vector3(0.0, -0.45 - (LEG_LENGTH - 0.45) / 2.0, 0.0),
			LEG_COLOR)
	add_box(pivot, Vector3(0.1, 0.08, 0.12), Vector3(0.0, -LEG_LENGTH, -0.01), HOOF_COLOR)


## One antler on side `side` (-1 left, +1 right): a beam rising up and out
## with two tines and an ember-lit tip on each.
func _add_antler(side: float) -> void:
	var beam := Node3D.new()
	beam.position = Vector3(side * 0.09, 0.13, 0.04)
	beam.rotation = Vector3(0.25, 0.0, side * -0.45)
	_head.add_child(beam)
	add_box(beam, Vector3(0.05, 0.6, 0.05), Vector3(0.0, 0.3, 0.0), ANTLER_COLOR)
	for tine: Array in [[0.25, 0.9], [0.45, -0.8]]:
		var at: float = tine[0]
		var lean: float = tine[1]
		var t := Node3D.new()
		t.position = Vector3(0.0, at, 0.0)
		t.rotation = Vector3(lean, 0.0, 0.0)
		beam.add_child(t)
		add_box(t, Vector3(0.04, 0.24, 0.04), Vector3(0.0, 0.12, 0.0), ANTLER_COLOR)
		_add_ember(t, Vector3(0.0, 0.25, 0.0))
	_add_ember(beam, Vector3(0.0, 0.62, 0.0))


func _add_ember(parent: Node3D, at: Vector3) -> void:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.06, 0.07, 0.06)
	mesh.material = material(EMBER_COLOR, EMBER_GLOW)
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = at
	parent.add_child(part)


func apply_tint(telegraph: float, flash: bool, dead: bool, alpha := 1.0) -> void:
	super.apply_tint(telegraph, flash, dead, alpha)
	if _astra:
		_astra.after_tint(flash, dead)
