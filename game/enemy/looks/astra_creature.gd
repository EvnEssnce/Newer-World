extends RefCounted
## One of Astra's animated creature models (assets/enemies/<kind>/) standing in
## for an EnemyLook's code-built parts, on a client with a screen and the kit
## switched on in data/graphics.cfg [astra_art]. Drawing only: hits, movement
## and timing stay the server's (the normal capsule and the [attack] box), and
## the look still gets the telegraph red, hit flash, view fade and dead grey.
##
## Each model's wrapper script (<kind>_visual.gd, Astra's) poses it from
## pose_seconds(attack_time, idle_clock, speed, distance_m): attack_time is
## seconds into its own attack animation (-1 when not attacking), which
## phase_seconds() maps from the kind's [attack] phases. Speed and walked
## distance come from where the model is drawn, never from the server's state.
##
## Optionally (graphics.cfg enemy_lod) the model swaps to Astra's lighter far
## meshes (assets/enemies/lod/enemy_lod.gd) past a camera distance per kind;
## the materials, pose and effects stay the same.

const LOD_SCRIPT := "res://assets/enemies/lod/enemy_lod.gd"
## Glow while a hit flash shows, for parts that aren't emissive on their own.
const FLASH_ENERGY := 0.8
## Seconds over which the drawn speed follows the movement (smooths snapshots).
const SPEED_SMOOTHING := 0.15
## Meters in one frame past which the move is a teleport (not walked: no stride).
const TELEPORT := 2.0

var visual: Node3D
## Astra's far-mesh controller (enemy_lod.gd), or null.
var lod: RefCounted

var _look: EnemyLook
var _signed := false
## Materials the model doesn't make glow: they glow white in a hit flash.
var _plain: Array[StandardMaterial3D] = []
## Glowing materials -> [their own colour, their own energy]. The wrapper may
## animate the energy (heat, eyes); the tint goes on top of it.
var _glow: Dictionary = {}
var _last_position := Vector3.INF
var _last_time := 0.0
var _start := 0.0
var _distance := 0.0
var _speed := 0.0


## Puts the model `scene_path` on `look`'s body in place of its capsule, eyes
## and club, if this client draws `kit`. lod_species: "Cragmaw", "Emberhart"
## or "Thornling" for a far mesh ("" = none). signed_speed: backing away is a
## negative speed (the kinds that retreat facing their target). False (and
## nothing changes) when the kit is off or the model can't be loaded.
func attach(look: EnemyLook, kit: String, scene_path: String, lod_species := "",
		signed_speed := false) -> bool:
	if not AstraArt.wanted(kit) or not ResourceLoader.exists(scene_path):
		return false
	var scene := load(scene_path) as PackedScene
	visual = scene.instantiate() as Node3D if scene else null
	if visual == null:
		push_error("AstraCreature: can't load %s" % scene_path)
		return false
	_look = look
	_signed = signed_speed
	look.body.visible = false
	look.eyes.visible = false
	look.club_pivot.visible = false
	visual.position.y = -Enemy.BODY_HEIGHT / 2.0  # feet on the ground
	look.body_pivot.add_child(visual)  # its _ready gives each of its materials its own copy
	for m: StandardMaterial3D in visual.get("materials"):
		if m.emission_enabled:
			_glow[m] = [m.emission, m.emission_energy_multiplier]
		else:
			# On from the start (black, energy 0) so the hit flash never switches shaders.
			m.emission_enabled = true
			m.emission = Color.BLACK
			m.emission_energy_multiplier = 0.0
			_plain.append(m)
		look.tint_material(m)
	_start = _now()
	visual.call("pose_seconds", -1.0, 0.0)
	if lod_species != "" and AstraArt.wanted("enemy_lod"):
		_bind_lod(lod_species)
	return true


## Seconds into the model's attack animation for `attack_tick`, by the fraction
## of each [attack] phase reached: its windup runs 0..windup s, its strike the
## next `active` s, its recovery the `recovery` s after. -1 when not attacking.
static func phase_seconds(look: EnemyLook, attack_tick: float, windup: float,
		active: float, recovery: float) -> float:
	if attack_tick < 0.0:
		return -1.0
	var strike := look.strike_fraction(attack_tick)
	if strike >= 0.0:
		return windup + active * strike
	var recovered := look.recovery_fraction(attack_tick)
	if recovered >= 0.0:
		return windup + active + recovery * recovered
	return windup * look.windup_fraction(attack_tick)


## Poses the model at `attack_seconds` (phase_seconds()) for this frame.
func pose(attack_seconds: float) -> void:
	var now := _now()
	_track_movement(now)
	visual.position = Vector3(0.0, -Enemy.BODY_HEIGHT / 2.0, 0.0)  # lie_on_side() moves it
	for m: StandardMaterial3D in _glow:
		m.emission_energy_multiplier = _glow[m][1]
	visual.call("pose_seconds", attack_seconds, now - _start, _speed, _distance)
	for m: StandardMaterial3D in _glow:
		_look.set_base_emission(m, _glow[m][0], m.emission_energy_multiplier)
	_update_lod()


## After EnemyLook.apply_tint: the hit flash also lights the parts that don't glow.
func after_tint(flash: bool, dead: bool) -> void:
	if flash and not dead:
		for m in _plain:
			m.emission_energy_multiplier = FLASH_ENERGY


## While dead (pose() isn't called): the Seer's orb lamp goes out; the far
## mesh still follows the camera.
func dead() -> void:
	var lamp = visual.get("lamp")
	if lamp is Light3D:
		(lamp as Light3D).visible = false
	_update_lod()


## A four-legged body's death: rolled onto its side around its chest
## (`chest` m above its feet), which comes to rest `height` m above the ground
## where it died.
func lie_on_side(chest: float, height: float) -> void:
	visual.position = Vector3(0.0, -chest, 0.0)
	_look.body_pivot.rotation = Vector3(0.0, 0.0, PI / 2.0)
	_look.body_pivot.position.y = height


func _bind_lod(species: String) -> void:
	var script := load(LOD_SCRIPT) as GDScript
	if script == null:
		return
	lod = script.new()
	if not lod.call("bind", visual, species):
		push_warning("AstraCreature: %s far meshes don't match the model; keeping it close" % species)
		lod = null


func _update_lod() -> void:
	if lod == null or not visual.is_inside_tree():
		return
	var camera := visual.get_viewport().get_camera_3d()
	if camera:
		lod.call("update_distance", camera.global_position.distance_to(visual.global_position))


## The drawn speed (m/s; negative backing away when signed) and walked distance
## (m) from where the model is drawn.
func _track_movement(now: float) -> void:
	var at := _look.model.global_position
	if _last_position != Vector3.INF and now > _last_time:
		var dt := now - _last_time
		var move := Vector3(at.x - _last_position.x, 0.0, at.z - _last_position.z)
		var step := move.length()
		if step < TELEPORT:
			_distance += step
			var rate := step / dt
			if _signed and move.dot(-_look.model.global_basis.z) < 0.0:
				rate = -rate
			_speed = lerpf(_speed, rate, 1.0 - exp(-dt / SPEED_SMOOTHING))
	_last_position = at
	_last_time = now


static func _now() -> float:
	return Time.get_ticks_usec() / 1000000.0
