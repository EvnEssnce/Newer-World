class_name AstraArt
## Astra's models (GPT-6.3 Astra, the developer's art tool) that replace
## code-built visuals on a client with a screen: Ashvale Hold's palisade,
## gates, stalls and braziers (Palisade, MapProp), the trees and rocks
## (MapDecor, WildsMeshes) and the Cragmaw (crag_look.gd). Drawing only:
## colliders, positions and everything the server decides are the code's, so
## every machine still builds the same collision. data/graphics.cfg [astra_art]
## switches each kit; the server, the editor and headless clients (tests, bots)
## always keep the code-built look.

const HOLD := "res://assets/environment/ashvale_hold/"

static var _meshes := {}


## True if this machine draws `kit` (a key in [astra_art]: "hold", "cragmaw", "husk"...) with Astra's
## models: a client with a screen, outside the editor, with the kit switched on.
static func wanted(kit: String) -> bool:
	if Engine.is_editor_hint() or DisplayServer.get_name() == "headless":
		return false
	return bool(Tuning.get_optional("graphics", "astra_art", kit, false))


## A number from [astra_art] (`fallback` when it's missing).
static func value(key: String, fallback: float) -> float:
	return float(Tuning.get_optional("graphics", "astra_art", key, fallback))


## The mesh of a one-mesh model file (`path` under res://), loaded once and
## shared; null if it can't be loaded (logged).
static func mesh(path: String) -> Mesh:
	if _meshes.has(path):
		return _meshes[path]
	var found: Mesh = null
	var scene := load(path) as PackedScene
	if scene:
		var root := scene.instantiate()
		var part := root as MeshInstance3D
		if part == null:
			var parts := root.find_children("*", "MeshInstance3D", true, false)
			part = parts[0] as MeshInstance3D if not parts.is_empty() else null
		if part:
			found = part.mesh
		root.free()
	if found == null:
		push_error("AstraArt: no mesh in %s" % path)
	_meshes[path] = found
	return found


## One of Ashvale Hold's models by name (Gate, Palisade, MarketGreen,
## MarketBlue, Brazier).
static func hold_mesh(model_name: String) -> Mesh:
	return mesh(HOLD + model_name + ".glb")
