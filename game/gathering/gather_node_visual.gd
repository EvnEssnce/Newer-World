class_name GatherNodeVisual
extends Node3D
## Client look of a gathering node, built in code (low poly): "ore" a grey rock
## with glinting copper veins, "wood" a pine, "fiber" a thistle bush. Depleted:
## rubble, a stump, a dry tuft. Visual only: ore and wood nodes collide as
## GatheringSystem's hex prisms (data/gathering.cfg collider_radius), fiber not.
## The pine has to stand out among the map's decor pines (MapDecor, plain
## green cones you can't chop): a gold-tipped yellow-green canopy, glowing amber
## resin on the trunk and motes of light drifting up around it.
## Higher tiers (data/gathering.cfg `tier`) keep the shapes in their region's
## colours (TIER_PALETTES: tier 2 Coldmarch's frost blues, also in Sunfall
## Vale, tier 3 Emberwaste's char and embers) and stand a little bigger (TIER_SCALES).

## Colours per tier and part (albedo; the glints' emission is its own entry).
## Tier 1 is the original look.
const TIER_PALETTES := {
	1: {
		"stone": Color(0.44, 0.42, 0.40), "glint": Color(0.85, 0.45, 0.2), "glint_glow": Color(1.0, 0.55, 0.25),
		"rubble": Color(0.36, 0.34, 0.33),
		"bark": Color(0.42, 0.28, 0.16), "needles": Color(0.4, 0.52, 0.17), "crown": Color(0.78, 0.6, 0.2),
		"resin": Color(0.95, 0.6, 0.15), "resin_glow": Color(1.0, 0.62, 0.18),
		"mote": Color(1.0, 0.85, 0.45), "mote_glow": Color(1.0, 0.8, 0.35), "cut": Color(0.78, 0.66, 0.45),
		"leaves": Color(0.32, 0.5, 0.22), "bloom": Color(0.66, 0.42, 0.78), "stem": Color(0.5, 0.58, 0.3),
		"dry": Color(0.46, 0.38, 0.22),
	},
	2: {
		"stone": Color(0.30, 0.32, 0.38), "glint": Color(0.55, 0.7, 0.95), "glint_glow": Color(0.6, 0.8, 1.0),
		"rubble": Color(0.26, 0.28, 0.32),
		"bark": Color(0.32, 0.26, 0.22), "needles": Color(0.2, 0.36, 0.34), "crown": Color(0.82, 0.9, 0.95),
		"resin": Color(0.6, 0.85, 1.0), "resin_glow": Color(0.55, 0.85, 1.0),
		"mote": Color(0.85, 0.94, 1.0), "mote_glow": Color(0.7, 0.88, 1.0), "cut": Color(0.8, 0.74, 0.62),
		"leaves": Color(0.42, 0.55, 0.5), "bloom": Color(0.92, 0.94, 0.98), "stem": Color(0.68, 0.74, 0.64),
		"dry": Color(0.5, 0.5, 0.45),
	},
	3: {
		"stone": Color(0.16, 0.14, 0.14), "glint": Color(0.9, 0.25, 0.1), "glint_glow": Color(1.0, 0.35, 0.1),
		"rubble": Color(0.2, 0.17, 0.16),
		"bark": Color(0.18, 0.13, 0.11), "needles": Color(0.45, 0.25, 0.15), "crown": Color(0.9, 0.4, 0.15),
		"resin": Color(1.0, 0.4, 0.12), "resin_glow": Color(1.0, 0.42, 0.1),
		"mote": Color(1.0, 0.55, 0.25), "mote_glow": Color(1.0, 0.45, 0.15), "cut": Color(0.35, 0.22, 0.15),
		"leaves": Color(0.4, 0.38, 0.36), "bloom": Color(1.0, 0.45, 0.2), "stem": Color(0.45, 0.4, 0.35),
		"dry": Color(0.3, 0.28, 0.26),
	},
}
## Model scale per tier (visual only: the collider is data/gathering.cfg's).
const TIER_SCALES := {1: 1.0, 2: 1.1, 3: 1.2}

## Motes drifting up around a choppable pine: how many, the ring they rise in
## (m from the trunk), how high they go (m) and how long one rise takes (s).
const MOTE_COUNT := 7
const MOTE_RING := Vector2(0.55, 1.05)
const MOTE_HEIGHT := Vector2(0.3, 3.2)
const MOTE_RISE_TIME := 3.2

var _full: Node3D
var _empty: Node3D
var _glint: StandardMaterial3D
var _phase := 0.0
var _motes: Array[MeshInstance3D] = []
var _palette: Dictionary = TIER_PALETTES[1]


## The palette for a tier (tier 1's for an unknown one).
static func palette_for(tier: int) -> Dictionary:
	return TIER_PALETTES.get(tier, TIER_PALETTES[1])


static func scale_for(tier: int) -> float:
	return float(TIER_SCALES.get(tier, 1.0))


func setup(visual: String, tier := 1) -> void:
	_palette = palette_for(tier)
	scale = Vector3.ONE * scale_for(tier)
	_full = Node3D.new()
	_empty = Node3D.new()
	add_child(_full)
	add_child(_empty)
	_phase = randf() * TAU
	match visual:
		"ore":
			_build_ore()
		"wood":
			_build_wood()
		_:
			_build_fiber()
	set_available(true)


func set_available(available: bool) -> void:
	_full.visible = available
	_empty.visible = not available


func _process(delta: float) -> void:
	if _glint == null or not _full.visible:
		return
	_phase += delta
	# A slow shimmer with a short bright glint every couple of seconds.
	var glint := pow(maxf(0.0, sin(_phase * 1.7)), 12.0)
	_glint.emission_energy_multiplier = 0.6 + 0.3 * sin(_phase * 3.1) + 2.5 * glint
	_move_motes()


## Each mote rises on its own slow spiral, fading in at the bottom and out at the top.
func _move_motes() -> void:
	for i in _motes.size():
		var t := fposmod(_phase / MOTE_RISE_TIME + float(i) / _motes.size(), 1.0)
		var angle := _phase * 0.6 + i * 2.4
		var ring := lerpf(MOTE_RING.x, MOTE_RING.y, 0.5 + 0.5 * sin(i * 1.9))
		var mote := _motes[i]
		mote.position = Vector3(cos(angle) * ring, lerpf(MOTE_HEIGHT.x, MOTE_HEIGHT.y, t), sin(angle) * ring)
		mote.scale = Vector3.ONE * maxf(0.01, sin(t * PI))


func _build_ore() -> void:
	var stone := _material(_palette["stone"])
	var rock := _mesh(_sphere(0.75, 1.0, 6, 3), stone, Vector3(0.0, 0.32, 0.0))
	rock.scale = Vector3(1.25, 0.85, 1.0)
	rock.rotation.y = 0.4
	_full.add_child(rock)
	var side := _mesh(_sphere(0.45, 0.7, 5, 3), stone, Vector3(0.75, 0.18, 0.35))
	side.rotation = Vector3(0.3, 1.1, 0.2)
	_full.add_child(side)
	_glint = _material(_palette["glint"])
	_glint.emission_enabled = true
	_glint.emission = _palette["glint_glow"]
	_glint.metallic = 0.8
	_glint.roughness = 0.3
	for i in 5:
		var angle := i * TAU / 5.0 + 0.3
		var vein_box := BoxMesh.new()
		vein_box.size = Vector3(0.09, 0.42, 0.07)
		var vein := _mesh(vein_box, _glint, Vector3(cos(angle) * 0.78, 0.38 + 0.12 * (i % 2), sin(angle) * 0.66))
		vein.rotation = Vector3(0.0, -angle, 0.5 + 0.35 * (i % 3))
		_full.add_child(vein)
	var rubble := _material(_palette["rubble"])
	for i in 4:
		var angle := i * TAU / 4.0
		var chunk := _mesh(_sphere(0.28, 0.32, 5, 2), rubble,
				Vector3(cos(angle) * 0.45, 0.1, sin(angle) * 0.4))
		chunk.rotation.y = angle
		_empty.add_child(chunk)


func _build_wood() -> void:
	var bark := _material(_palette["bark"])
	# Warmer and lighter than the decor pines' dark greens, with a gold crown.
	var needles := _material(_palette["needles"])
	var crown := _material(_palette["crown"])
	_full.add_child(_mesh(_cylinder(0.17, 0.26, 2.4, 6), bark, Vector3(0.0, 1.2, 0.0)))
	_full.add_child(_mesh(_cylinder(0.0, 1.15, 1.7, 7), needles, Vector3(0.0, 2.3, 0.0)))
	var top := _mesh(_cylinder(0.0, 0.8, 1.4, 7), crown, Vector3(0.0, 3.15, 0.0))
	top.rotation.y = 0.45
	_full.add_child(top)
	# Resin running down the trunk: it shimmers like the ore's veins.
	_glint = _material(_palette["resin"])
	_glint.emission_enabled = true
	_glint.emission = _palette["resin_glow"]
	_glint.roughness = 0.25
	for i in 3:
		var angle := i * TAU / 3.0 + 0.5
		var streak_box := BoxMesh.new()
		streak_box.size = Vector3(0.09, 0.55 + 0.15 * i, 0.06)
		var streak := _mesh(streak_box, _glint, Vector3(cos(angle) * 0.24, 0.75 + 0.3 * i, sin(angle) * 0.24))
		streak.rotation.y = -angle
		_full.add_child(streak)
	var mote_material := StandardMaterial3D.new()
	mote_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mote_material.albedo_color = _palette["mote"]
	mote_material.emission_enabled = true
	mote_material.emission = _palette["mote_glow"]
	mote_material.emission_energy_multiplier = 2.0
	var mote_mesh := _sphere(0.08, 0.16, 4, 2)
	for i in MOTE_COUNT:
		var mote := _mesh(mote_mesh, mote_material, Vector3.ZERO)
		mote.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_full.add_child(mote)
		_motes.append(mote)
	_move_motes()
	_empty.add_child(_mesh(_cylinder(0.24, 0.29, 0.45, 6), bark, Vector3(0.0, 0.22, 0.0)))
	_empty.add_child(_mesh(_cylinder(0.22, 0.22, 0.02, 6), _material(_palette["cut"]),
			Vector3(0.0, 0.455, 0.0)))


func _build_fiber() -> void:
	var leaves := _material(_palette["leaves"])
	var bloom := _material(_palette["bloom"])
	var stem := _material(_palette["stem"])
	for i in 5:
		var angle := i * TAU / 5.0
		var offset := Vector3(cos(angle), 0.0, sin(angle)) * (0.32 if i > 0 else 0.0)
		var lump := _mesh(_sphere(0.34, 0.5, 6, 3), leaves, offset + Vector3(0.0, 0.25, 0.0))
		lump.rotation.y = angle
		_full.add_child(lump)
		var tuft := _mesh(_cylinder(0.02, 0.03, 0.45, 4), stem, offset * 0.8 + Vector3(0.0, 0.6, 0.0))
		tuft.rotation = Vector3(0.25 * cos(angle), 0.0, 0.25 * sin(angle))
		_full.add_child(tuft)
		_full.add_child(_mesh(_sphere(0.09, 0.14, 5, 2), bloom, offset * 0.85 + Vector3(0.0, 0.85, 0.0)))
	_empty.add_child(_mesh(_sphere(0.3, 0.22, 5, 2), _material(_palette["dry"]),
			Vector3(0.0, 0.08, 0.0)))


func _mesh(mesh: Mesh, material: Material, at: Vector3) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = at
	return node


func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.9
	return material


func _sphere(radius: float, height: float, segments: int, rings: int) -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = height
	mesh.radial_segments = segments
	mesh.rings = rings
	return mesh


func _cylinder(top: float, bottom: float, height: float, segments: int) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = segments
	mesh.rings = 1
	return mesh
