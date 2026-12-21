extends "res://game/enemy/looks/crag_stone_look.gd"
## Old Cinderhide: the Cragmaw's look (its slam pose too), drawn bigger and
## scorched: every stone part darkened toward ash, glowing ember seams across
## its chest and back, and a clutch of stolen feathercores burning between its
## shoulder plates. Cosmetic only: hits use the normal capsule and its
## [attack] cone (data/enemy_cinderhide.cfg).
## With [astra_art] cinderhide on: Astra's Old Cinderhide (assets/enemies/
## cinderhide: the stone golem with the living pine and sandstone strata, its
## own slam floor cracks and sparks, and its own far meshes past 33 m). At
## half health (when its Thornlings pour out) ember trails arc from its
## mantle to the nearest three Thornlings (data [phase_1]), seen on the client.

const AstraCreature := preload("res://game/enemy/looks/astra_creature.gd")
const VISUAL := "res://assets/enemies/cinderhide/cinderhide_visual.tscn"
## Astra's model, or null for the code-built look.
var _astra: AstraCreature
## When the half-health phase was seen (seconds), -INF = not this fight, and
## whether its health was above half last frame.
var _phase_at := -INF
var _above_half := true
## How long the ember trails play (s) and how near its adds must be (m).
const PHASE_SHOWN := 1.9
const ADDS_REACH := 8.0

## How much bigger than a Cragmaw it's drawn.
const BOSS_SCALE := 1.4
## How far each stone colour is pulled toward ASH (0..1).
const SCORCH := 0.5
const ASH := Color(0.2, 0.17, 0.15)
const EMBER := Color(1.0, 0.42, 0.12)
const CORE := Color(1.0, 0.72, 0.3)


func build() -> void:
	var astra := AstraCreature.new()
	if astra.attach(self, "cinderhide", VISUAL):
		_astra = astra
		return
	# The capsule's material (already base_color()) and the eyes' were
	# registered before build: only the Cragmaw's own parts get scorched.
	var before := _tinted.size()
	super.build()
	model.scale = Vector3.ONE * SCALE * BOSS_SCALE
	for i in range(before, _tinted.size()):
		_tinted[i].albedo = _tinted[i].albedo.lerp(ASH, SCORCH)
	# Ember seams: thin glowing cracks over the chest and down the back.
	for seam: Array in [
			[Vector3(0.5, 0.05, 0.04), Vector3(-0.12, 0.45, -0.5), Vector3(0.0, 0.0, 0.5)],
			[Vector3(0.42, 0.05, 0.04), Vector3(0.15, 0.1, -0.5), Vector3(0.0, 0.0, -0.4)],
			[Vector3(0.05, 0.6, 0.04), Vector3(0.05, 0.4, 0.6), Vector3(0.0, 0.0, 0.2)],
			[Vector3(0.48, 0.05, 0.04), Vector3(-0.05, -0.05, 0.62), Vector3(0.0, 0.0, 0.3)]]:
		var part := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = seam[0]
		mesh.material = material(EMBER, 2.5)
		part.mesh = mesh
		part.position = seam[1]
		part.rotation = seam[2]
		body_pivot.add_child(part)
	# The stolen feathercores: small bright shards between the shoulder plates.
	for i in 5:
		var shard := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.09, 0.32, 0.09)
		mesh.material = material(CORE, 3.0)
		shard.mesh = mesh
		shard.position = Vector3(-0.3 + 0.15 * i, 1.0 + 0.05 * (i % 2), 0.3)
		shard.rotation = Vector3(-0.4, 0.0, -0.5 + 0.25 * i)
		body_pivot.add_child(shard)


func base_color() -> Color:
	return STONE.lerp(ASH, SCORCH)


func label_height() -> float:
	return ASTRA_LABEL if _astra else super.label_height() * BOSS_SCALE


## Nameplate height over Astra's model (about 4.8 m tall, pine included).
const ASTRA_LABEL := 5.2


func pose(attack_tick: float) -> void:
	if _astra == null:
		super.pose(attack_tick)
		return
	var now := Time.get_ticks_msec() / 1000.0
	var t := _phase_time(now)
	_astra.visual.call("set_phase_time", t, _add_points() if t >= 0.0 else [])
	_astra.pose(AstraCreature.phase_seconds(self, attack_tick, 1.3, 0.15, 1.0))


func apply_tint(telegraph: float, flash: bool, dead: bool, alpha := 1.0) -> void:
	super.apply_tint(telegraph, flash, dead, alpha)
	if _astra:
		_astra.after_tint(flash, dead)


func dead_pose() -> void:
	super.dead_pose()
	if _astra:
		_astra.visual.call("set_phase_time", -1.0)
		_astra.dead()


## Seconds since its health first fell to half this fight (-1 outside the
## trails); a fight is over when it is back near full health.
func _phase_time(now: float) -> float:
	var enemy := model.get_parent() as Enemy
	if enemy == null or params == null or params.max_health <= 0.0:
		return -1.0
	var fraction := enemy.health / params.max_health
	if fraction > 0.9:
		_phase_at = -INF
	if _above_half and fraction <= 0.5 and fraction > 0.0 and _phase_at == -INF:
		_phase_at = now
	_above_half = fraction > 0.5
	var t := now - _phase_at
	return t if t < PHASE_SHOWN else -1.0


## Where the trails land, in the model's own space: the three nearest living
## Thornlings, or [] (Astra's 5 m circle) until three are there.
func _add_points() -> Array:
	var enemy := model.get_parent() as Enemy
	if enemy == null or enemy.get_parent() == null:
		return []
	var near: Array = []
	for node in enemy.get_parent().get_children():
		var other := node as Enemy
		if other == null or other.dead or other.kind != "thorn":
			continue
		var d := other.global_position.distance_to(enemy.global_position)
		if d < ADDS_REACH:
			near.append([d, other.global_position])
	if near.size() < 3:
		return []
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var points: Array = []
	for i in 3:
		points.append(_astra.visual.to_local(near[i][1]))
	return points
