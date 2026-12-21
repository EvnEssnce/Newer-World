extends EnemyLook
## The Gloamwarden: a tall, thin keeper of Ashbane's winter in a long
## silver-blue robe, a crown of ice shards over its hood, holding a staff
## topped by a frost crystal that glows pale blue. Its swing raises the staff
## overhead and brings it down; the crystal flares through the windup.
## Cosmetic only (it hits and is hit with the same capsule as every kind).
## With [astra_art] gloamwarden on: Astra's Gloamwarden (assets/enemies/gloamwarden),
## which also raises its free hand for its ward and frost rings (zone_cast_seen).

const AstraCreature := preload("res://game/enemy/looks/astra_creature.gd")
const VISUAL := "res://assets/enemies/gloamwarden/gloamwarden_visual.tscn"
## How long Astra's model shows each cast (s): its ward ring and frost burst.
const WARD_SHOWN := 5.0
const FROST_SHOWN := 0.8

## Astra's model (graphics.cfg [astra_art]), or null for the code-built look.
var _astra: AstraCreature
## When its last ward and frost rings landed (Time ticks, s; -INF = none).
var _ward_at := -INF
var _frost_at := -INF

const ROBE_HEIGHT := 1.9
## Staff pitch (radians, about the shoulder; 0 = upright) at rest, raised back
## at the end of the windup, and down in front at the strike.
const STAFF_REST := 0.15
const STAFF_WOUND := -1.2
const STAFF_STRUCK := 1.35
const STAFF_LENGTH := 2.1
const CRYSTAL_SIZE := Vector3(0.16, 0.42, 0.16)
const GLOW_REST := 1.4
const GLOW_WOUND := 5.0

const ROBE_TRIM := Color(0.78, 0.82, 0.9)
const HOOD_COLOR := Color(0.16, 0.18, 0.26)
const STAFF_COLOR := Color(0.32, 0.3, 0.34)
const ICE_COLOR := Color(0.7, 0.88, 1.0)
const CRYSTAL_COLOR := Color(0.55, 0.8, 1.0)

var _staff: Node3D
var _crystal_material: StandardMaterial3D


func build() -> void:
	var astra := AstraCreature.new()
	if astra.attach(self, "gloamwarden", VISUAL):
		_astra = astra
		return
	club_pivot.visible = false
	# The capsule becomes a thin torso inside the robe; the robe shares its
	# material (and so its tint: telegraph, hit flash, dead grey).
	body.scale = Vector3(0.42, 0.48, 0.42)
	body.position = Vector3(0.0, 0.6, 0.0)
	var body_material: Material = body.material_override

	var robe_mesh := CylinderMesh.new()
	robe_mesh.top_radius = 0.2
	robe_mesh.bottom_radius = 0.55
	robe_mesh.height = ROBE_HEIGHT
	robe_mesh.radial_segments = 6
	robe_mesh.rings = 1
	var robe := MeshInstance3D.new()
	robe.mesh = robe_mesh
	robe.material_override = body_material
	# Hem on the ground (body_pivot sits at half the 2.2 m body height).
	robe.position = Vector3(0.0, -1.1 + ROBE_HEIGHT / 2.0, 0.0)
	body_pivot.add_child(robe)
	# A pale trim band at the hem and a sash.
	add_box(body_pivot, Vector3(1.0, 0.08, 1.0), Vector3(0.0, -1.0, 0.0), ROBE_TRIM)
	add_box(body_pivot, Vector3(0.46, 0.1, 0.46), Vector3(0.0, 0.25, 0.0), ROBE_TRIM)

	# Hood: a tall six-sided cone, and a crown of ice shards around it.
	var hood_mesh := CylinderMesh.new()
	hood_mesh.top_radius = 0.0
	hood_mesh.bottom_radius = 0.3
	hood_mesh.height = 0.8
	hood_mesh.radial_segments = 6
	hood_mesh.rings = 1
	hood_mesh.material = material(HOOD_COLOR)
	var hood := MeshInstance3D.new()
	hood.mesh = hood_mesh
	hood.position = Vector3(0.0, 1.05, 0.0)
	body_pivot.add_child(hood)
	for i in 5:
		var angle := -0.9 + 0.45 * i
		var shard_pos := Vector3(sin(angle) * 0.24, 1.12, -cos(angle) * 0.24)
		add_box(body_pivot, Vector3(0.06, 0.34 - absf(i - 2) * 0.06, 0.06), shard_pos, ICE_COLOR,
				Vector3(-0.35 * cos(angle), 0.0, 0.35 * sin(angle)))
	# Shoulder mantle.
	add_box(body_pivot, Vector3(0.66, 0.12, 0.4), Vector3(0.0, 0.62, 0.0), HOOD_COLOR)

	eyes.position = Vector3(0.0, 0.92, -0.24)
	eyes.scale = Vector3(0.4, 0.7, 0.7)

	# The staff, held in the right hand; the pivot is the shoulder.
	_staff = Node3D.new()
	_staff.position = Vector3(0.38, 0.5, -0.15)
	_staff.rotation.x = STAFF_REST
	body_pivot.add_child(_staff)
	add_box(_staff, Vector3(0.14, 0.5, 0.14), Vector3(0.0, -0.2, 0.0), HOOD_COLOR)  # sleeve
	add_box(_staff, Vector3(0.07, STAFF_LENGTH, 0.07), Vector3(0.0, STAFF_LENGTH * 0.5 - 0.9, -0.1),
			STAFF_COLOR)
	_crystal_material = material(CRYSTAL_COLOR, GLOW_REST)
	_crystal_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var crystal := MeshInstance3D.new()
	var crystal_mesh := PrismMesh.new()
	crystal_mesh.size = CRYSTAL_SIZE
	crystal_mesh.material = _crystal_material
	crystal.mesh = crystal_mesh
	crystal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	crystal.position = Vector3(0.0, STAFF_LENGTH - 0.9 + CRYSTAL_SIZE.y * 0.5, -0.1)
	_staff.add_child(crystal)
	var lower := MeshInstance3D.new()
	var lower_mesh := PrismMesh.new()
	lower_mesh.size = CRYSTAL_SIZE * Vector3(1.0, 0.5, 1.0)
	lower_mesh.material = _crystal_material
	lower.mesh = lower_mesh
	lower.rotation.z = PI
	lower.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lower.position = Vector3(0.0, STAFF_LENGTH - 0.9 - CRYSTAL_SIZE.y * 0.12, -0.1)
	_staff.add_child(lower)


func base_color() -> Color:
	return Color(0.46, 0.52, 0.64)


func label_height() -> float:
	return 2.9


func pose(attack_tick: float) -> void:
	if _astra:
		var now := Time.get_ticks_msec() / 1000.0
		var ward := now - _ward_at
		var frost := now - _frost_at
		_astra.visual.call("set_zone_times", ward if ward < WARD_SHOWN else -1.0,
				frost if frost < FROST_SHOWN else -1.0)
		_astra.pose(AstraCreature.phase_seconds(self, attack_tick, 0.7, 0.15, 0.6))
		return
	var pitch := STAFF_REST
	var glow := GLOW_REST
	var strike := strike_fraction(attack_tick)
	var recovery := recovery_fraction(attack_tick)
	if strike >= 0.0:
		pitch = lerpf(STAFF_WOUND, STAFF_STRUCK, strike)
		glow = GLOW_WOUND
	elif recovery >= 0.0:
		pitch = lerpf(STAFF_STRUCK, STAFF_REST, recovery)
		glow = lerpf(GLOW_WOUND, GLOW_REST, recovery)
	elif attack_tick >= 0.0:
		var wound := windup_fraction(attack_tick)
		pitch = lerpf(STAFF_REST, STAFF_WOUND, wound)
		glow = lerpf(GLOW_REST, GLOW_WOUND, wound * wound)
	else:
		# Idle: the crystal pulses slowly.
		glow *= 1.0 + 0.2 * sin(Time.get_ticks_msec() / 1000.0 * 2.0)
	_staff.rotation.x = -pitch
	set_base_emission(_crystal_material, CRYSTAL_COLOR, glow)


func zone_cast_seen(zone_kind: String, age: float, _at := Vector3.ZERO) -> void:
	var at := Time.get_ticks_msec() / 1000.0 - age
	if zone_kind == "warden_ward":
		_ward_at = at
	elif zone_kind == "warden_frost":
		_frost_at = at


func apply_tint(telegraph: float, flash: bool, dead: bool, alpha := 1.0) -> void:
	super.apply_tint(telegraph, flash, dead, alpha)
	if _astra:
		_astra.after_tint(flash, dead)


func dead_pose() -> void:
	super.dead_pose()
	if _astra:
		_astra.dead()
