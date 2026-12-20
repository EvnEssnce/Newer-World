extends "res://game/enemy/looks/crag_stone_look.gd"
## The Rime Warden: the Cragmaw's look (its slam pose too), drawn bigger still
## and frozen through: every stone part pulled toward a pale blue-grey, a
## crown and shoulder ridge of ice spikes, frost crusts down its back, and the
## stolen feathercore it burns cold glowing ice-blue in its chest. Cosmetic
## only: hits use the normal capsule and its [attack] cone
## (data/enemy_rime_warden.cfg). Its shield (a warder alive) is the Rime
## Shield status's ring, drawn by Enemy (StatusMarker).

## How much bigger than a Cragmaw it's drawn.
const BOSS_SCALE := 1.55
## How far each stone colour is pulled toward RIME (0..1).
const FROST := 0.6
const RIME := Color(0.62, 0.7, 0.8)
const ICE := Color(0.78, 0.9, 1.0)
const CORE := Color(0.55, 0.85, 1.0)


func build() -> void:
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
	return super.label_height() * BOSS_SCALE
