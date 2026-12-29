extends RefCounted
## Local equipment is private. Other clients and unfilled slots use iron.
const ROOT = "res://assets/characters/fighter_weapons/"
const TIERS = ["iron", "gloomsteel", "cinderglass"]
const ITEMS = ["broadsword", "shield", "spear", "hatchets", "hatchets"]
## Keeps every weapon scene loaded once used, so a Fighter coming into view or a
## tier equipped again never reads the files mid-play.
static var _scenes := {}
var _pivots: Array
var _ids := {}
var axe_tier := "iron"


func _init(pivots: Array):
	_pivots = pivots
	equip([])


static func scene(tier: String, part: String) -> PackedScene:
	var path := ROOT + tier + "_" + part + ".glb"
	if not _scenes.has(path):
		_scenes[path] = load(path) as PackedScene
	return _scenes[path]


## Every tier, while the world loads (CharacterModel.preload_assets).
static func preload_all() -> void:
	for tier in TIERS:
		for part in ITEMS:
			scene(tier, part)


func equip(ids: Array) -> void:
	for index in ITEMS.size():
		var part: String = ITEMS[index]
		var source := "broadsword" if part == "shield" else part
		var tier := "iron"
		for candidate in TIERS:
			if candidate + "_" + source in ids:
				tier = candidate
				break
		if _ids.get(index) == tier:
			continue
		var asset := scene(tier, part)
		if not asset:
			continue
		var pivot: Node3D = _pivots[index]
		for child in pivot.get_children():
			child.free()
		pivot.add_child(asset.instantiate())
		_ids[index] = tier
		if part == "hatchets":
			axe_tier = tier


## A split vane and gold spine keep the javelin readable in profile.
static func quill() -> Mesh:
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var gold = Color("ffe6a1")
	var blue = Color("4dd7fc")
	for signum in [-1., 1.]:
		for i in 9:
			var t = i / 9.
			var width = signum * (.20 * sin(PI * pow((i + .55) / 10., .76)) + .012)
			var y = -.84 + t * 1.31
			var p = Vector3(0, 0, y)
			var edge = Vector3(width, .026, y + .32)
			var tip = Vector3(width * .93, .026, y + .43)
			var root = Vector3(0, 0, y + .18)
			for v in [p, edge, tip, p, tip, root]:
				st.set_color(blue if v.x != 0 else Color("dcffff"))
				st.add_vertex(v)
		for v in [Vector3(0, 0, -.96), Vector3(.029 * signum, -.01, -.40), Vector3(0, 0, .86)]:
			st.set_color(gold)
			st.add_vertex(v)
	var result = st.commit()
	var mat = StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	result.surface_set_material(0, mat)
	return result
