class_name GatherNodeVisual
extends Node3D
## Client look of a gathering node, built in code (low poly): "ore" a grey rock
## with seams of rust ore-stone across it (metal flecks glinting in them),
## "wood" a pine, "fiber" a clump of wheat-like stalks with grain heads.
## Depleted: rubble, a stump, cut stubble. Visual only: ore and wood nodes collide as
## GatheringSystem's hex prisms (data/gathering.cfg collider_radius), fiber not.
## The pine stands out among the map's decor pines (MapDecor, dark green,
## can't be chopped) by its gold-tipped yellow-green canopy and the amber
## resin on its trunk; trees don't glow (Evan, 2026-12-21).
## The ore rock and its seams, the pine, the wheat clump and their depleted
## looks are MeshBuilder models (GatherNodeMeshes: stone, bark and leaves
## texture slots) drawn with ModelTextures' material on a client with a
## screen (the pine's and the wheat's sway), so they take the same textures as
## the rocks and trees around them; else a plain vertex-colour material. The
## ore's flecks glint with their own material.
## Higher tiers (data/gathering.cfg `tier`) keep the shapes in their own
## colours (TIER_PALETTES: tier 2 blue-leaning, for Coldmarch and Sunfall Vale
## alike, tier 3 Emberwaste's char and embers) and stand a little bigger (TIER_SCALES).
## With [astra_art] harvest on (a client with a screen): Astra's models of all
## nine nodes instead (assets/environment/harvest, Harvest v1: Windbent Pine,
## Frostbark Fir, Scorched Cedar, Rustvein, Gloomsteel, Cinderglass,
## Thistlebrush, Silkreed, Ashbloom), with a cut look when depleted, a lighter
## far model past 26 m (wood, ore) or 15 m (fiber; `update_distance`, called by
## GatheringSystem) and a turn seeded by where the node stands, not drawn past
## data/graphics.cfg [decor]'s view distances. Same colliders and gathering.

## Colours per tier and part (sRGB, as a StandardMaterial3D's albedo;
## GatherNodeMeshes turns them linear for its vertex colours; the glints'
## emission is its own entry). Tier 1 is the original look (its fiber straw
## and gold wheat, 2026-12-16; its ore seams rust). Tier 2 is a blue
## tint, not winter (Evan, 2026-12-15): blue-green needles and a steel-blue
## crown, blue resin, pale blue blooms; no snow white.
const TIER_PALETTES := {
	1: {
		"stone": Color(0.44, 0.42, 0.40), "glint": Color(0.85, 0.45, 0.2), "glint_glow": Color(1.0, 0.55, 0.25),
		"rubble": Color(0.36, 0.34, 0.33), "vein": Color(0.58, 0.36, 0.22),
		"bark": Color(0.42, 0.28, 0.16), "needles": Color(0.4, 0.52, 0.17), "crown": Color(0.78, 0.6, 0.2),
		"resin": Color(0.95, 0.6, 0.15),
		"cut": Color(0.78, 0.66, 0.45),
		"leaves": Color(0.58, 0.6, 0.36), "bloom": Color(0.9, 0.78, 0.46), "stem": Color(0.8, 0.74, 0.5),
		"dry": Color(0.72, 0.62, 0.4),
	},
	2: {
		"stone": Color(0.30, 0.32, 0.38), "glint": Color(0.55, 0.7, 0.95), "glint_glow": Color(0.6, 0.8, 1.0),
		"rubble": Color(0.26, 0.28, 0.32), "vein": Color(0.3, 0.4, 0.56),
		"bark": Color(0.33, 0.27, 0.25), "needles": Color(0.14, 0.33, 0.45), "crown": Color(0.28, 0.48, 0.8),
		"resin": Color(0.5, 0.78, 1.0),
		"cut": Color(0.74, 0.66, 0.54),
		"leaves": Color(0.3, 0.5, 0.52), "bloom": Color(0.5, 0.7, 0.98), "stem": Color(0.42, 0.56, 0.56),
		"dry": Color(0.46, 0.46, 0.42),
	},
	3: {
		"stone": Color(0.16, 0.14, 0.14), "glint": Color(0.9, 0.25, 0.1), "glint_glow": Color(1.0, 0.35, 0.1),
		"rubble": Color(0.2, 0.17, 0.16), "vein": Color(0.5, 0.12, 0.07),
		"bark": Color(0.18, 0.13, 0.11), "needles": Color(0.45, 0.25, 0.15), "crown": Color(0.9, 0.4, 0.15),
		"resin": Color(1.0, 0.4, 0.12),
		"cut": Color(0.35, 0.22, 0.15),
		"leaves": Color(0.4, 0.38, 0.36), "bloom": Color(1.0, 0.45, 0.2), "stem": Color(0.45, 0.4, 0.35),
		"dry": Color(0.3, 0.28, 0.26),
	},
}
## Model scale per tier (visual only: the collider is data/gathering.cfg's).
const TIER_SCALES := {1: 1.0, 2: 1.1, 3: 1.2}

## Astra's harvest models (a MeshInstance3D script: setup, set_available, update_distance).
const HARVEST_SCRIPT := "res://assets/environment/harvest/harvest.gd"
## The data/graphics.cfg [decor] key of how far each look is drawn.
const VIEW_KEYS := {"wood": "tree_view_distance", "ore": "rock_view_distance", "fiber": "fiber_view_distance"}

var _full: Node3D
var _empty: Node3D
var _glint: StandardMaterial3D
var _phase := 0.0
var _palette: Dictionary = TIER_PALETTES[1]
static var _plain: StandardMaterial3D
## The models built so far, by "<part>:<tier>" (palettes are constants, so
## every node of a tier shares them).
static var _models := {}
var _tier := 1
## The fiber clump's seeded variant (by the node's position).
var _variant := 0
## Astra's model (graphics.cfg [astra_art] harvest), or null for the code-built look.
var _astra: MeshInstance3D


## The palette for a tier (tier 1's for an unknown one).
static func palette_for(tier: int) -> Dictionary:
	return TIER_PALETTES.get(tier, TIER_PALETTES[1])


static func scale_for(tier: int) -> float:
	return float(TIER_SCALES.get(tier, 1.0))


func setup(visual: String, tier := 1) -> void:
	_palette = palette_for(tier)
	_tier = tier if TIER_PALETTES.has(tier) else 1
	scale = Vector3.ONE * scale_for(tier)
	_full = Node3D.new()
	_empty = Node3D.new()
	add_child(_full)
	add_child(_empty)
	_phase = randf() * TAU
	if is_inside_tree():
		var p := global_position
		_variant = posmod(int(floor(p.x * 3.1 + p.z * 7.7)), GatherNodeMeshes.FIBER_VARIANTS)
	if AstraArt.wanted("harvest") and _attach_astra(visual, tier):
		set_process(false)
		set_available(true)
		return
	match visual:
		"ore":
			_build_ore()
		"wood":
			_build_wood()
		_:
			_build_fiber()
	set_process(_glint != null)
	set_available(true)


func set_available(available: bool) -> void:
	_full.visible = available
	_empty.visible = not available
	if _astra:
		_astra.call("set_available", available)


## Near or far model for a camera at `eye` (Astra's models only).
func update_distance(eye: Vector3) -> void:
	if _astra:
		_astra.call("update_distance", eye.distance_to(global_position))


## The ore's flecks: a slow shimmer with a short bright glint every couple of seconds.
func _process(delta: float) -> void:
	if not _full.visible:
		return
	_phase += delta
	var glint := pow(maxf(0.0, sin(_phase * 1.7)), 12.0)
	_glint.emission_energy_multiplier = 0.6 + 0.3 * sin(_phase * 3.1) + 2.5 * glint


## Astra's model for `visual` and `tier` in place of the code-built one (it
## sizes itself by tier, so this node stays unscaled); false if it can't load.
func _attach_astra(visual: String, tier: int) -> bool:
	var script := load(HARVEST_SCRIPT) as GDScript
	if script == null:
		return false
	var model := script.new() as MeshInstance3D
	model.call("setup", visual, tier)
	if model.mesh == null:
		push_error("GatherNodeVisual: can't load Astra's %s %d" % [visual, tier])
		model.free()
		return false
	scale = Vector3.ONE
	if is_inside_tree():
		var p := global_position
		model.rotation.y = fposmod(p.x * 12.9898 + p.z * 78.233, TAU)
	model.visibility_range_end = float(Tuning.get_value("graphics", "decor", VIEW_KEYS.get(visual, "fiber_view_distance")))
	model.visibility_range_end_margin = float(Tuning.get_value("graphics", "decor", "fade_margin"))
	if model.visibility_range_end > 0.0 and model.visibility_range_end_margin > 0.0:
		model.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	add_child(model)
	_astra = model
	return true


func _build_ore() -> void:
	_full.add_child(_mesh(_model("ore"), _model_material(false), Vector3.ZERO))
	# The seams are the same textured stone as the rock, tinted; only the
	# small metal flecks in them glint.
	_full.add_child(_mesh(_model("veins"), _model_material(false), Vector3.ZERO))
	_glint = _material(_palette["glint"])
	_glint.emission_enabled = true
	_glint.emission = _palette["glint_glow"]
	_glint.metallic = 0.8
	_glint.roughness = 0.3
	_full.add_child(_mesh(_model("flecks"), _glint, Vector3.ZERO))
	_empty.add_child(_mesh(_model("rubble"), _model_material(false), Vector3.ZERO))


func _build_wood() -> void:
	# Warmer and lighter than the decor pines' dark greens, with a gold crown
	# (tier 1); the same bark and leaves textures as the forest.
	_full.add_child(_mesh(_model("pine"), _model_material(true), Vector3.ZERO))
	# Resin running down the trunk: glossy, but it doesn't glow.
	var resin := _material(_palette["resin"])
	resin.roughness = 0.25
	_full.add_child(_mesh(_model("resin"), resin, Vector3.ZERO))
	_empty.add_child(_mesh(_model("stump"), _model_material(false), Vector3.ZERO))


## A GatherNodeMeshes model for this node's tier, built once per tier.
func _model(part: String) -> ArrayMesh:
	var key := "%s:%d" % [part, _tier]
	if part == "fiber":
		key += ":%d" % _variant
	if not _models.has(key):
		match part:
			"ore": _models[key] = GatherNodeMeshes.ore(_palette)
			"veins": _models[key] = GatherNodeMeshes.veins(_palette)
			"flecks": _models[key] = GatherNodeMeshes.flecks()
			"fiber": _models[key] = GatherNodeMeshes.fiber(_palette, _variant)
			"stubble": _models[key] = GatherNodeMeshes.stubble(_palette)
			"rubble": _models[key] = GatherNodeMeshes.rubble(_palette)
			"pine": _models[key] = GatherNodeMeshes.pine(_palette)
			"resin": _models[key] = GatherNodeMeshes.resin()
			_: _models[key] = GatherNodeMeshes.stump(_palette)
	return _models[key]


## The models' material: ModelTextures' on a client with a screen (`sways`:
## the trees'), else one plain vertex-colour material.
static func _model_material(sways: bool) -> Material:
	if ModelTextures.wanted():
		return ModelTextures.material(sways)
	if _plain == null:
		_plain = StandardMaterial3D.new()
		_plain.vertex_color_use_as_albedo = true
		_plain.roughness = 1.0
	return _plain


func _build_fiber() -> void:
	# Swaying like the trees (the stalks' faces bend as if taller: MeshBuilder.stalk).
	_full.add_child(_mesh(_model("fiber"), _model_material(true), Vector3.ZERO))
	_empty.add_child(_mesh(_model("stubble"), _model_material(false), Vector3.ZERO))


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
