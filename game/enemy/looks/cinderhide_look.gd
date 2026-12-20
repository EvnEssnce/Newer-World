extends "res://game/enemy/looks/crag_stone_look.gd"
## Old Cinderhide: the Cragmaw's look (its slam pose too), drawn bigger and
## scorched: every stone part darkened toward ash, glowing ember seams across
## its chest and back, and a clutch of stolen feathercores burning between its
## shoulder plates. Cosmetic only: hits use the normal capsule and its
## [attack] cone (data/enemy_cinderhide.cfg).

## How much bigger than a Cragmaw it's drawn.
const BOSS_SCALE := 1.4
## How far each stone colour is pulled toward ASH (0..1).
const SCORCH := 0.5
const ASH := Color(0.2, 0.17, 0.15)
const EMBER := Color(1.0, 0.42, 0.12)
const CORE := Color(1.0, 0.72, 0.3)


func build() -> void:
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
	return super.label_height() * BOSS_SCALE
