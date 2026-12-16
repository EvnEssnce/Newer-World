class_name FadePrewarm
extends Node3D
## Client, drawing only (World/FadePrewarm): keeps the shaders a view fade
## switches bodies to alive for the whole run, and compiles them while the
## world loads, so an enemy or player fading in or out (ViewFade) never stalls
## a frame.
##
## A fade turns each opaque part's material to alpha blending and back
## (EnemyLook.apply_tint, Player._show). Godot builds a StandardMaterial3D's
## shader per feature set (transparency is one) when it's first needed and
## frees it as soon as no material uses it, so every fade that was the only
## faded thing on screen built and compiled its shaders again: the 30-40 fps
## hitch at the view edge. keep() holds a copy of each material in every mode
## a fade gives it (its own, alpha), so those shaders are built once and stay;
## this node draws each copy once, too small to see or fully transparent, in
## front of the camera so the GPU compiles them up front, and builds one
## hidden enemy of every kind at load so each kind's materials are kept before
## its first fade. Nothing here touches the sim, snapshots or the server.

## Frames the copies are drawn for before they're taken down.
const DRAW_FRAMES := 3
## Edge of the box each copy is drawn on (m): far smaller than a pixel at
## DISTANCE, so an opaque one shows nothing, yet it's drawn.
const SPECK := 0.0001
## How far in front of the camera they're drawn (m).
const DISTANCE := 3.0

## Keys kept so far (keep()), the copies, and the copies not drawn yet.
static var _kept_keys := {}
static var _kept: Array[BaseMaterial3D] = []
static var _pending: Array[BaseMaterial3D] = []

var _holder: Node3D
var _frames_left := 0
var _kinds_built := false


## Keeps the shaders of `materials` in every mode a view fade gives them
## (fade_modes), once per `key` (an enemy kind, "player"): a copy of each in
## each mode, its shader built now (get_rid) and held for the run, and queued
## to be drawn once. False if the key was kept already.
static func keep(key: String, materials: Array) -> bool:
	if _kept_keys.has(key):
		return false
	_kept_keys[key] = true
	for m: BaseMaterial3D in materials:
		if m == null:
			continue
		for mode: BaseMaterial3D.Transparency in fade_modes(m.transparency):
			var copy := m.duplicate() as BaseMaterial3D
			copy.transparency = mode
			if mode != BaseMaterial3D.TRANSPARENCY_DISABLED:
				copy.albedo_color.a = 0.0  # drawn invisible
			copy.get_rid()  # builds its shader now: an unused copy wouldn't
			_kept.append(copy)
			_pending.append(copy)
	return true


## The transparency modes a part with its own mode `own` is drawn with: its
## own, and alpha blending while faded (EnemyLook.faded_transparency). Pure.
static func fade_modes(own: BaseMaterial3D.Transparency) -> Array[BaseMaterial3D.Transparency]:
	var modes: Array[BaseMaterial3D.Transparency] = [own]
	var faded := EnemyLook.faded_transparency(own, 0.0)
	if faded != own:
		modes.append(faded)
	return modes


## Whether `key` has been kept (keep()).
static func is_kept(key: String) -> bool:
	return _kept_keys.has(key)


## The copies keep() holds for the run.
static func kept_count() -> int:
	return _kept.size()


## The copies not drawn yet.
static func pending_count() -> int:
	return _pending.size()


func _process(_delta: float) -> void:
	if _frames_left > 0:
		_frames_left -= 1
		if _frames_left == 0:
			_holder.queue_free()
			_holder = null
		return
	if DisplayServer.get_name() == "headless":
		_pending.clear()  # nothing is drawn: the copies still hold the shaders
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	if not _kinds_built:
		_kinds_built = true
		_build_kinds()
	if _pending.is_empty():
		return
	_holder = Node3D.new()
	_holder.name = "Drawn"
	_holder.position = Vector3(0.0, 0.0, -DISTANCE)
	camera.add_child(_holder)
	var box := BoxMesh.new()
	box.size = Vector3.ONE * SPECK
	for copy in _pending:
		var speck := MeshInstance3D.new()
		speck.mesh = box
		speck.material_override = copy
		_holder.add_child(speck)
	if LaunchArgs.has_flag("verbose"):
		print("[client] fade prewarm: drew %d copies (%d kept)" % [_pending.size(), _kept.size()])
	_pending.clear()
	_frames_left = DRAW_FRAMES


## One hidden enemy of every kind in the data (enemy_<kind>.cfg): its _ready
## builds the look and keeps its materials (Enemy, keep()); then it goes.
func _build_kinds() -> void:
	var scene: PackedScene = load("res://game/enemy/enemy.tscn")
	for file: String in Tuning.files_with_prefix("enemy_"):
		var enemy: Enemy = scene.instantiate()
		enemy.kind = file.trim_prefix("enemy_")
		enemy.name = "Kind_" + enemy.kind
		enemy.visible = false
		add_child(enemy)
		enemy.queue_free()
