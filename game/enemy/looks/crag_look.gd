extends "res://game/enemy/looks/crag_stone_look.gd"
## The Cragmaw: Astra's stone guardian (Cragmaw v3, assets/enemies/cragmaw) on a
## client with a screen and data/graphics.cfg [astra_art] cragmaw on; else the
## code-built look (crag_stone_look.gd, which Old Cinderhide and the Rime Warden
## keep). Astra's model is already full size (2.95 m, fists up to 4 m in the
## windup), so the model isn't scaled up; it stands under the body pivot (feet on
## the ground), keeps the enemy's yaw, stagger tilt and dead pose, and plays its
## own clips: Idle, Wander/Chase/Return by how fast it's moving (its drawn
## position, never the server's state), and Slam through the windup, strike and
## recovery. Cosmetic only: hits use the normal capsule and the [attack] cone.

const VISUAL := "res://assets/enemies/cragmaw/cragmaw_visual.tscn"
## Glow while a hit flash shows (Astra's stone isn't emissive on its own).
const FLASH_ENERGY := 0.8
## Seconds over which the drawn speed follows the movement (smooths snapshots).
const SPEED_SMOOTHING := 0.15
## Meters in one frame past which the move is a teleport (not walked: no stride).
const TELEPORT := 2.0

var _visual: Node3D
var _stone: Array[StandardMaterial3D] = []
var _heat: Dictionary = {}
var _last_position := Vector3.INF
var _last_time := 0.0
var _start := 0.0
var _distance := 0.0
var _speed := 0.0


func build() -> void:
	if not AstraArt.wanted("cragmaw") or not ResourceLoader.exists(VISUAL):
		super.build()
		return
	var scene := load(VISUAL) as PackedScene
	_visual = scene.instantiate() as Node3D if scene else null
	if _visual == null:
		push_error("crag_look: can't load %s" % VISUAL)
		super.build()
		return
	body.visible = false
	eyes.visible = false
	club_pivot.visible = false
	_visual.position.y = -Enemy.BODY_HEIGHT / 2.0
	body_pivot.add_child(_visual)  # its _ready gives each of its materials its own copy
	for m: StandardMaterial3D in _visual.get("materials"):
		if not m.emission_enabled:
			# On from the start (black, energy 0) so the hit flash never switches shaders.
			m.emission_enabled = true
			m.emission = Color.BLACK
			m.emission_energy_multiplier = 0.0
			_stone.append(m)
		tint_material(m)
	for m: StandardMaterial3D in _visual.get("heat_materials"):
		_heat[m] = m.emission
	_start = _now()
	_visual.call("pose_seconds", -1.0, 0.0)


func label_height() -> float:
	return 4.2 if _visual else super.label_height()


func pose(attack_tick: float) -> void:
	if _visual == null:
		super.pose(attack_tick)
		return
	var now := _now()
	_track_movement(now)
	_visual.call("pose_seconds", slam_seconds(attack_tick), now - _start, _speed, _distance)
	# The fissures' heat is the visual's; the tint goes on top of it.
	for m: StandardMaterial3D in _heat:
		set_base_emission(m, _heat[m], m.emission_energy_multiplier)


func apply_tint(telegraph: float, flash: bool, dead: bool, alpha := 1.0) -> void:
	super.apply_tint(telegraph, flash, dead, alpha)
	if _visual and flash and not dead:
		for m in _stone:
			m.emission_energy_multiplier = FLASH_ENERGY


## Seconds into Astra's Slam clip (windup 0-1.2 s, strike to 1.35 s, recovery
## to 2.35 s) for `attack_tick`, by the fraction of each phase the kind's
## [attack] timings have reached; -1 when not swinging (it walks or idles).
func slam_seconds(attack_tick: float) -> float:
	if attack_tick < 0.0:
		return -1.0
	var strike := strike_fraction(attack_tick)
	if strike >= 0.0:
		return 1.2 + 0.15 * strike
	var recovery := recovery_fraction(attack_tick)
	if recovery >= 0.0:
		return 1.35 + recovery
	return 1.2 * windup_fraction(attack_tick)


## The drawn speed and walked distance (m) from where the model is drawn.
func _track_movement(now: float) -> void:
	var at := model.global_position
	if _last_position != Vector3.INF and now > _last_time:
		var dt := now - _last_time
		var step := Vector2(at.x - _last_position.x, at.z - _last_position.z).length()
		if step < TELEPORT:
			_distance += step
			_speed = lerpf(_speed, step / dt, 1.0 - exp(-dt / SPEED_SMOOTHING))
	_last_position = at
	_last_time = now


static func _now() -> float:
	return Time.get_ticks_usec() / 1000000.0
