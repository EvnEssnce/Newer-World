extends EnemyLook
## The Ashwing Matriarch, a placeholder built from boxes until her model is
## made: a huge ash-grey bird of prey on two legs, a hooked beak, wide wings
## that beat while she flies and fold on the ground. One wing rises through
## the windup and cuts across in the sweep. Her stolen Ember glows along the
## wings and in her chest: bright while no weapon harms her, dark while it's
## torn, flickering as the cores shake loose (the statuses of her
## [wing_gates]). Cosmetic only.

const ASH := Color(0.36, 0.35, 0.37)
const ASH_DARK := Color(0.22, 0.21, 0.24)
const BEAK := Color(0.62, 0.5, 0.3)
const EMBER := Color(1.0, 0.42, 0.08)

const MODEL_SCALE := 1.6
## Wing pivots' roll (radians) folded and spread, and the beat's swing.
const FOLDED := -1.25
const SPREAD := 0.1
const BEAT := 0.45
const BEAT_PER_SECOND := 5.0
## The striking wing's yaw at the end of the windup and of the sweep.
const SWEEP_BACK := -0.7
const SWEEP_ACROSS := 1.5
const FOLD_SPEED := 4.0

var _wings: Array[Node3D] = []
var _embers: Array[StandardMaterial3D] = []
var _open := 0.0
var _posed_msec := 0
var _status := {}


func build() -> void:
	model.scale = Vector3.ONE * MODEL_SCALE
	club_pivot.visible = false
	body.scale = Vector3(1.05, 0.72, 1.05)
	body.rotation.x = -0.45
	eyes.position += Vector3(0.0, 0.42, -0.32)
	# Neck, head and a hooked beak.
	add_box(body_pivot, Vector3(0.42, 0.5, 0.42), Vector3(0.0, 0.72, -0.36), ASH, Vector3(-0.4, 0.0, 0.0))
	add_box(body_pivot, Vector3(0.5, 0.42, 0.6), Vector3(0.0, 1.0, -0.52), ASH)
	add_box(body_pivot, Vector3(0.2, 0.2, 0.42), Vector3(0.0, 0.96, -0.96), BEAK)
	add_box(body_pivot, Vector3(0.16, 0.24, 0.12), Vector3(0.0, 0.83, -1.12), BEAK, Vector3(0.3, 0.0, 0.0))
	for i in 3:  # a crest swept back
		add_box(body_pivot, Vector3(0.08, 0.1, 0.55), Vector3(-0.14 + 0.14 * i, 1.28, -0.2), ASH_DARK,
				Vector3(0.5, 0.0, 0.0))
	# Tail and legs (the feet at pivot y -1.1).
	add_box(body_pivot, Vector3(0.75, 0.1, 1.1), Vector3(0.0, -0.35, 0.95), ASH_DARK, Vector3(-0.35, 0.0, 0.0))
	for side: float in [-1.0, 1.0]:
		add_box(body_pivot, Vector3(0.16, 0.55, 0.16), Vector3(0.24 * side, -0.8, 0.0), BEAK)
		add_box(body_pivot, Vector3(0.26, 0.08, 0.5), Vector3(0.24 * side, -1.06, -0.12), BEAK)
	# Her stolen feathercores, in her chest.
	_embers.append(material(EMBER, 2.0))
	_part(body_pivot, Vector3(0.36, 0.36, 0.16), Vector3(0.0, 0.18, -0.56), _embers[0])
	# Wings: an arm, three long feathers and an ember seam along each.
	for side: float in [-1.0, 1.0]:
		var pivot := Node3D.new()
		pivot.position = Vector3(0.42 * side, 0.45, 0.05)
		body_pivot.add_child(pivot)
		_wings.append(pivot)
		add_box(pivot, Vector3(1.5, 0.14, 0.34), Vector3(0.75 * side, 0.0, 0.0), ASH)
		for i in 3:
			add_box(pivot, Vector3(0.52, 0.06, 1.15 - 0.15 * i), Vector3((0.4 + 0.55 * i) * side, -0.02, 0.6),
					ASH_DARK if i % 2 == 0 else ASH)
		add_box(pivot, Vector3(0.95, 0.06, 0.5), Vector3(1.85 * side, 0.0, 0.3), ASH_DARK,
				Vector3(0.0, -0.35 * side, 0.0))
		_embers.append(material(EMBER, 2.0))
		_part(pivot, Vector3(1.6, 0.05, 0.07), Vector3(0.85 * side, 0.09, 0.12), _embers[-1])


func _part(parent: Node3D, size: Vector3, position: Vector3, painted: StandardMaterial3D) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = painted
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = position
	parent.add_child(part)


func base_color() -> Color:
	return ASH


func label_height() -> float:
	return 4.6


func pose(attack_tick: float) -> void:
	var now := Time.get_ticks_msec()
	var delta := minf((now - _posed_msec) / 1000.0, 0.1)
	_posed_msec = now
	var flying := _has("aloft") or _height() > 1.5
	_open = move_toward(_open, 1.0 if flying else 0.0, delta * FOLD_SPEED)
	var roll := lerpf(FOLDED, SPREAD, _open)
	if flying:
		roll += sin(now / 1000.0 * BEAT_PER_SECOND) * BEAT * _open
	for i in _wings.size():
		var side := -1.0 if i == 0 else 1.0
		_wings[i].rotation = Vector3(0.0, 0.0, roll * side)
	# The sweep: her right wing.
	if attack_tick >= 0.0:
		var yaw := SWEEP_BACK * windup_fraction(attack_tick)
		var strike := strike_fraction(attack_tick)
		var recovery := recovery_fraction(attack_tick)
		var out := windup_fraction(attack_tick)
		if strike >= 0.0:
			yaw = lerpf(SWEEP_BACK, SWEEP_ACROSS, strike)
			out = 1.0
		elif recovery >= 0.0:
			yaw = lerpf(SWEEP_ACROSS, 0.0, recovery)
			out = 1.0 - recovery
		_wings[1].rotation = Vector3(0.0, yaw, lerpf(roll, SPREAD, out))
	var glow := 2.0
	if _has("fire_torn"):
		glow = 0.15
	elif _has("cores_loose"):
		glow = 3.0 + 2.5 * sin(now / 60.0)
	elif _has("stolen_fire"):
		glow = 4.0 + 0.8 * sin(now / 250.0)
	for ember in _embers:
		set_base_emission(ember, EMBER, glow)


func dead_pose() -> void:
	body_pivot.rotation = Vector3(-0.3, 0.0, 1.3)
	body_pivot.position.y = Enemy.BODY_RADIUS
	for i in _wings.size():
		_wings[i].rotation = Vector3(0.0, 0.0, 0.0)


## Whether she carries status `id`, as drawn.
func _has(id: String) -> bool:
	var enemy := model.get_parent() as Enemy
	if not _status.has(id):
		_status[id] = enemy.status_defs.index_of(id)
	return enemy.drawn_statuses.has(_status[id])


## Meters of air under her.
func _height() -> float:
	var enemy := model.get_parent() as Enemy
	var from := enemy.global_position + Vector3.UP * 0.2
	var hit := enemy.get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 20.0, 1))
	return from.y - (hit["position"] as Vector3).y if not hit.is_empty() else 20.0
