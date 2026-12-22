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
##
## Optionally (graphics.cfg enemy_merge) its parts are drawn as one mesh
## (MergedParts): far fewer draw calls with many creatures in view.

const SideFall := preload("res://game/enemy/looks/side_fall.gd")
const MergedParts := preload("res://game/enemy/looks/merged_parts.gd")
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
## The model swaps its own far meshes (a boss's update_distance(), e.g.
## Old Cinderhide, the Rime Warden) instead of enemy_lod.gd.
var _own_lod := false
## Draws the parts as one mesh, or null (each part draws itself).
var _merged: MergedParts

## The look that owns this (held weakly: it holds us, so a strong reference
## both ways would keep every creature ever spawned alive, model and all).
var _look_ref: WeakRef
var _look: EnemyLook:
	get:
		return _look_ref.get_ref() as EnemyLook if _look_ref != null else null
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
## When this body started dying (_now(), -1 = alive), and the limp parts:
## [node, its basis as it died, its "down" (toward its mesh's middle) in its
## own space, how limp it goes 0..1].
var _died := -1.0
var _is_settled := false
var _limbs: Array = []
## A four-legged body's death (tips_over()): used instead of the fall and the
## limp parts below. Null = an upright body.
var _side: SideFall

## Seconds the fall takes, then the bounce on landing (fraction of the turn,
## how fast it rings and how fast it dies away).
const FALL_TIME := 0.42
const BOUNCE := 0.07
const BOUNCE_RATE := 20.0
const BOUNCE_DAMP := 8.0
## When the limbs go slack (seconds after death: from, to) and how slack: the
## parts a few joints out (arms, legs, neck) turn this much of the way toward
## the ground; the body's own parts less.
const SLACK_FROM := 0.25
const SLACK_TO := 0.8
## Seconds after death when a body tipped on its side has stopped moving.
const SETTLED := 1.6
const LIMB_SLACK := 0.5
const TRUNK_SLACK := 0.12


## Puts the model `scene_path` on `look`'s body in place of its capsule, eyes
## and club, if this client draws `kit`. lod_species: "Cragmaw", "Emberhart",
## "Thornling", "Husk" or "Seer" for a far mesh ("" = none, or the model's own
## update_distance() when it has one). signed_speed: backing away is a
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
	_look_ref = weakref(look)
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
	elif lod_species == "" and AstraArt.wanted("enemy_lod") and visual.has_method("update_distance"):
		_own_lod = true
	# Not a model that swaps its own far meshes (the bosses): there's one of each.
	if AstraArt.wanted("enemy_merge") and not visual.has_method("update_distance"):
		var merged := MergedParts.new()
		if merged.bind(visual, lod):
			_merged = merged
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
	if _died >= 0.0:
		_revive()
	_track_movement(now)
	visual.position = Vector3(0.0, -Enemy.BODY_HEIGHT / 2.0, 0.0)  # a death moves it
	for m: StandardMaterial3D in _glow:
		m.emission_energy_multiplier = _glow[m][1]
	visual.call("pose_seconds", attack_seconds, now - _start, _speed, _distance)
	for m: StandardMaterial3D in _glow:
		_look.set_base_emission(m, _glow[m][0], m.emission_energy_multiplier)
	_update_lod()
	if _merged:
		_merged.sync()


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
	if _side:
		_tip_over()
	else:
		_collapse()
	_update_lod()
	if _merged:
		_merged.sync()


## Called after the kind's dead pose was set this frame (lying down): instead
## of snapping there, the body falls over in FALL_TIME with a small bounce,
## and its limbs go slack toward the ground (Evan's 2026-12-21 playtest: the
## dead looked rigid). Cosmetic; the parts are Astra's animated nodes.
func _collapse() -> void:
	var now := _now()
	if _died < 0.0:
		_died = now
		_limbs = _slack_parts()
	var t := now - _died
	var pivot := _look.body_pivot
	var lying_turn := pivot.rotation
	var lying_y := pivot.position.y
	var lying_visual := visual.position
	var fall := fall_curve(t)
	pivot.rotation = lying_turn * fall
	pivot.position.y = lerpf(Enemy.BODY_HEIGHT / 2.0, lying_y, clampf(fall, 0.0, 1.0))
	visual.position = Vector3(0.0, -Enemy.BODY_HEIGHT / 2.0, 0.0).lerp(lying_visual, clampf(fall, 0.0, 1.0))
	var slack := smoothstep(SLACK_FROM, SLACK_TO, t)
	for part: Array in _limbs:
		var node: Node3D = part[0]
		if not is_instance_valid(node):
			continue
		node.basis = part[1]
		if slack <= 0.0:
			continue
		var down: Vector3 = (node.global_basis * part[2]).normalized()
		var axis := down.cross(Vector3.DOWN)
		if axis.length_squared() < 0.000001:
			continue
		var angle: float = down.angle_to(Vector3.DOWN) * float(part[3]) * slack
		var parent_basis := (node.get_parent() as Node3D).global_basis
		var turned := Basis(axis.normalized(), angle) * node.global_basis
		node.basis = (parent_basis.inverse() * turned).orthonormalized().scaled(part[1].get_scale())


## 0 standing .. 1 lying: speeds up like a fall, lands at FALL_TIME, then
## rings a little past and back. Pure.
static func fall_curve(t: float) -> float:
	if t <= 0.0:
		return 0.0
	if t < FALL_TIME:
		var x := t / FALL_TIME
		return x * x
	var after := t - FALL_TIME
	return 1.0 + BOUNCE * sin(after * BOUNCE_RATE) * exp(-after * BOUNCE_DAMP)


## The model's parts that hang off another part (Astra's animated nodes two
## or more levels under its root): each with its pose now, the way to its
## mesh's middle, and how slack it goes (more for limbs further out).
func _slack_parts() -> Array:
	var out: Array = []
	var seed := float(_look.model.get_instance_id() % 997) / 997.0
	for node: Node3D in visual.find_children("*", "Node3D", true, false):
		var depth := 0
		var up := node.get_parent()
		while up != null and up != visual:
			depth += 1
			up = up.get_parent()
		if depth < 2 or node is Light3D:
			continue
		var middle := _middle(node)
		if middle.length() < 0.05:
			continue
		var slack := TRUNK_SLACK if depth == 2 else LIMB_SLACK
		slack *= 0.8 + 0.4 * fposmod(seed + float(out.size()) * 0.37, 1.0)
		out.append([node, node.basis, middle.normalized(), slack])
	return out


## The middle of a part's own mesh and everything under it, in its space.
static func _middle(node: Node3D) -> Vector3:
	var box := AABB()
	var first := true
	var meshes: Array = node.find_children("*", "MeshInstance3D", true, false)
	if node is MeshInstance3D:
		meshes.append(node)
	for mesh: MeshInstance3D in meshes:
		if mesh.mesh == null:
			continue
		var local := node.global_transform.affine_inverse() * mesh.global_transform * mesh.get_aabb()
		box = local if first else box.merge(local)
		first = false
	return box.get_center() if not first else Vector3.ZERO


## Alive again (a respawn): the limbs back as they were; pose() takes over.
func _revive() -> void:
	for part: Array in _limbs:
		if is_instance_valid(part[0]):
			(part[0] as Node3D).basis = part[1]
	_limbs.clear()
	if _side:
		_side.end()
		visual.basis = Basis.IDENTITY
	_is_settled = false
	_died = -1.0


## This body has four legs: it dies by tipping over onto its side (SideFall,
## which explains the part names). `chest`: its chest's height (m) standing;
## `sink`: how far (m) its thorns or fur sink into the ground.
func tips_over(chest: float, sink: float, leg_parts: Array[String], neck: String, skull := "") -> void:
	_side = SideFall.new(visual, chest, sink, leg_parts, neck, skull)


func _tip_over() -> void:
	var now := _now()
	if _died < 0.0:
		_died = now
		_side.begin()
	var t := now - _died
	if t > SETTLED and _is_settled:
		return
	_is_settled = t > SETTLED
	# The pivot stays put, as when standing; the model moves under it.
	var place := _side.apply(fall_curve(t), smoothstep(SLACK_FROM, SLACK_TO, t))
	visual.transform = Transform3D(Basis.IDENTITY, Vector3(0.0, -Enemy.BODY_HEIGHT / 2.0, 0.0)) * place


func _bind_lod(species: String) -> void:
	var script := load(LOD_SCRIPT) as GDScript
	if script == null:
		return
	lod = script.new()
	if not lod.call("bind", visual, species):
		push_warning("AstraCreature: %s far meshes don't match the model; keeping it close" % species)
		lod = null


func _update_lod() -> void:
	if (lod == null and not _own_lod) or not visual.is_inside_tree():
		return
	var camera := visual.get_viewport().get_camera_3d()
	if camera:
		(lod if lod else visual).call("update_distance",
				camera.global_position.distance_to(visual.global_position))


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
	return clock_override if clock_override >= 0.0 else Time.get_ticks_usec() / 1000000.0


## Seconds to read instead of the real clock (tests and renders; -1 = real).
static var clock_override := -1.0
