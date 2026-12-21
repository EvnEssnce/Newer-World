extends "res://game/enemy/looks/crag_stone_look.gd"
## The Rime Warden: the Cragmaw's look (its slam pose too), drawn bigger still
## and frozen through: every stone part pulled toward a pale blue-grey, a
## crown and shoulder ridge of ice spikes, frost crusts down its back, and the
## stolen feathercore it burns cold glowing ice-blue in its chest. Cosmetic
## only: hits use the normal capsule and its [attack] cone
## (data/enemy_rime_warden.cfg). Its shield (a warder alive) is the Rime
## Shield status's ring, drawn by Enemy (StatusMarker).
## With [astra_art] rime_warden on: Astra's Rime Warden (assets/enemies/
## rime_warden: the hooded, crystal-crowned staff bearer, conjuring two frost
## fists for its slam with a ground cone, its own far meshes past 28 m). On the
## client it also shows its casts (zone_cast_seen: the shard falling into the
## frost ring, the nova's charge) and, while the Rime Shield status is on, a
## dome and a beam to the nearest living Gloamwarden.

const AstraCreature := preload("res://game/enemy/looks/astra_creature.gd")
const VISUAL := "res://assets/enemies/rime_warden/rime_visual.tscn"
## Nameplate height over Astra's model (about 4.8 m tall, crown included).
const ASTRA_LABEL := 5.3
## How long each cast shows (s, the zones' durations) and where a Gloamwarden's
## glowing core sits above its feet (m).
const RING_SHOWN := 1.9
const NOVA_SHOWN := 1.6
const WARDER_CORE := 1.4
const WARDER_REACH := 40.0
var _astra: AstraCreature
var _ring_at := -INF
var _ring_point := Vector3.ZERO
var _nova_at := -INF
var _shield_index := -2

## How much bigger than a Cragmaw it's drawn.
const BOSS_SCALE := 1.55
## How far each stone colour is pulled toward RIME (0..1).
const FROST := 0.6
const RIME := Color(0.62, 0.7, 0.8)
const ICE := Color(0.78, 0.9, 1.0)
const CORE := Color(0.55, 0.85, 1.0)


func build() -> void:
	var astra := AstraCreature.new()
	if astra.attach(self, "rime_warden", VISUAL):
		_astra = astra
		return
	# The capsule's material (already base_color()) and the eyes' were
	# registered before build: only the Cragmaw's own parts get frosted.
	var before := _tinted.size()
	super.build()
	model.scale = Vector3.ONE * SCALE * BOSS_SCALE
	for i in range(before, _tinted.size()):
		_tinted[i].albedo = _tinted[i].albedo.lerp(RIME, FROST)
	# Ice spikes along the shoulders and over the head, leaning outward.
	for i in 7:
		var side := -1.0 + i / 3.0
		var height := 0.42 - absf(side) * 0.12
		add_box(body_pivot, Vector3(0.1, height, 0.1),
				Vector3(side * 0.72, 1.02 + (0.18 - absf(side) * 0.1), 0.12), ICE,
				Vector3(0.25, 0.0, -side * 0.55))
	# Frost crusts down its back.
	for crust: Array in [
			[Vector3(0.5, 0.14, 0.12), Vector3(0.0, 0.55, 0.55)],
			[Vector3(0.38, 0.12, 0.12), Vector3(0.1, 0.2, 0.6)],
			[Vector3(0.3, 0.1, 0.1), Vector3(-0.12, -0.15, 0.58)]]:
		add_box(body_pivot, crust[0], crust[1], ICE, Vector3(0.2, 0.0, 0.0))
	# The cold feathercore in its chest: a bright shard in a frame of ice.
	var core := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.16, 0.36, 0.12)
	mesh.material = material(CORE, 3.0)
	core.mesh = mesh
	core.position = Vector3(0.0, 0.45, -0.52)
	core.rotation = Vector3(0.0, 0.0, 0.3)
	body_pivot.add_child(core)
	add_box(body_pivot, Vector3(0.34, 0.08, 0.08), Vector3(0.0, 0.66, -0.5), ICE)
	add_box(body_pivot, Vector3(0.34, 0.08, 0.08), Vector3(0.0, 0.24, -0.5), ICE)


func base_color() -> Color:
	return STONE.lerp(RIME, FROST)


func label_height() -> float:
	return ASTRA_LABEL if _astra else super.label_height() * BOSS_SCALE


func pose(attack_tick: float) -> void:
	if _astra == null:
		super.pose(attack_tick)
		return
	var now := Time.get_ticks_msec() / 1000.0
	var ring := now - _ring_at
	var nova := now - _nova_at
	var v := _astra.visual
	v.call("set_zone_times", ring if ring < RING_SHOWN else -1.0,
			nova if nova < NOVA_SHOWN else -1.0, _ring_point)
	var warder = _warder()
	v.call("set_shield", warder != null, warder if warder != null else v.global_position)
	_astra.pose(AstraCreature.phase_seconds(self, attack_tick, 1.4, 0.15, 1.0))


func zone_cast_seen(zone_kind: String, age: float, at := Vector3.ZERO) -> void:
	var when := Time.get_ticks_msec() / 1000.0 - age
	if zone_kind == "rime_ring":
		_ring_at = when
		_ring_point = at
	elif zone_kind == "rime_nova":
		_nova_at = when


func apply_tint(telegraph: float, flash: bool, dead: bool, alpha := 1.0) -> void:
	super.apply_tint(telegraph, flash, dead, alpha)
	if _astra:
		_astra.after_tint(flash, dead)


func dead_pose() -> void:
	super.dead_pose()
	if _astra:
		_astra.visual.call("set_zone_times", -1.0, -1.0, _astra.visual.global_position)
		_astra.visual.call("set_shield", false, _astra.visual.global_position)
		_astra.dead()


## While the snapshot shows the Rime Shield status on it: the core of the
## nearest living Gloamwarden (the beam's end); else null.
func _warder():
	var enemy := model.get_parent() as Enemy
	if enemy == null or enemy.get_parent() == null:
		return null
	if _shield_index == -2:
		_shield_index = enemy.status_defs.index_of(
				params.shield.status if params and params.shield else "rime_shield")
	if _shield_index < 0 or not enemy.drawn_statuses.has(_shield_index):
		return null
	var best := WARDER_REACH
	var found = null
	for node in enemy.get_parent().get_children():
		var other := node as Enemy
		if other == null or other.dead or other.kind != "warden":
			continue
		var d := other.global_position.distance_to(enemy.global_position)
		if d < best:
			best = d
			found = other.global_position + Vector3.UP * WARDER_CORE
	return found
