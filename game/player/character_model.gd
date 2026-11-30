class_name CharacterModel
extends Node3D
## A player's rigged body (client, drawing only): Mixamo's Y Bot
## (assets/characters/y_bot, a placeholder until there's original art) playing
## the shared Mixamo clips (assets/animations/mixamo) that PlayerAnimation
## picks. Its origin is at the feet and its front is -Z, like the player.
##
## Every clip comes from Mixamo's rig (`mixamorig_*` bones, tracks on
## "Skeleton3D:<bone>"), so any character rigged by Mixamo's auto-rigger plays
## the same library. A model with another rig would need Godot's BoneMap /
## SkeletonProfileHumanoid retarget on import (not set up yet).

const MODEL_PATH := "res://assets/characters/y_bot/y_bot.fbx"
const CLIP_DIR := "res://assets/animations/mixamo/"
## The animation in each Mixamo FBX.
const MIXAMO_TAKE := "mixamo_com"
const RIGHT_HAND := "mixamorig_RightHand"
const LEFT_HAND := "mixamorig_LeftHand"
const UPPER_SPINE := "mixamorig_Spine2"
const HIPS := "mixamorig_Hips"

static var _library: AnimationLibrary
static var _scene: PackedScene

var skeleton: Skeleton3D
var _model: Node3D
var _player: AnimationPlayer
var _surfaces: Array[MeshInstance3D] = []
var _clip := ""
var _last_usec := 0
var _right_hand := -1
var _left_hand := -1


## Loads the model and builds the clip library (once; a client does it as its
## World starts, before any player spawns).
static func preload_assets() -> void:
	if _scene == null:
		_scene = load(MODEL_PATH) as PackedScene
	library()


## Every clip in one library, built once from the FBX files; also fills
## PlayerAnimation's clip lengths.
static func library() -> AnimationLibrary:
	if _library == null:
		_library = AnimationLibrary.new()
		for clip in PlayerAnimation.CLIPS:
			var root := (load(CLIP_DIR + clip + ".fbx") as PackedScene).instantiate()
			var source := root.find_child("AnimationPlayer") as AnimationPlayer
			var anim := source.get_animation(MIXAMO_TAKE).duplicate() as Animation
			var looped := clip in PlayerAnimation.LOOPED
			anim.loop_mode = Animation.LOOP_LINEAR if looped else Animation.LOOP_NONE
			if not looped:
				_pin_hips(anim)
			_library.add_animation(clip, anim)
			root.free()
	var timing := PlayerAnimation.tuned()
	for clip in PlayerAnimation.CLIPS:
		timing.lengths[clip] = _library.get_animation(clip).length
	return _library


## Keeps a one-shot clip's hips over where they start (height still moves):
## Mixamo's attacks step forward (2.6 m for the light one) and its death falls
## 1.2 m back, while the body has to stay on the player's capsule.
static func _pin_hips(anim: Animation) -> void:
	var track := anim.find_track(NodePath("Skeleton3D:" + HIPS), Animation.TYPE_POSITION_3D)
	if track < 0 or anim.track_get_key_count(track) == 0:
		return
	var start: Vector3 = anim.track_get_key_value(track, 0)
	for key in anim.track_get_key_count(track):
		var at: Vector3 = anim.track_get_key_value(track, key)
		anim.track_set_key_value(track, key, Vector3(start.x, at.y, start.z))


func _ready() -> void:
	preload_assets()
	_model = _scene.instantiate() as Node3D
	_model.rotation.y = PI  # Mixamo characters face +Z; the game's front is -Z
	add_child(_model)
	skeleton = _model.find_child("Skeleton3D") as Skeleton3D
	for child in skeleton.get_children():
		if child is MeshInstance3D:
			_surfaces.append(child)
	_player = _model.find_child("AnimationPlayer") as AnimationPlayer
	for library_name in _player.get_animation_library_list():
		_player.remove_animation_library(library_name)
	_player.add_animation_library("", library())
	# Driven by show_pick, once per drawn frame.
	_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_right_hand = skeleton.find_bone(RIGHT_HAND)
	_left_hand = skeleton.find_bone(LEFT_HAND)
	_player.play(PlayerAnimation.IDLE)
	_player.seek(0.0, true)
	_clip = PlayerAnimation.IDLE


## Materials for the body (`body`) and its joints (`joints`): the player's
## colour, flashes and fade (Player._show).
func set_materials(body: Material, joints: Material) -> void:
	for mesh in _surfaces:
		mesh.material_override = joints if mesh.name.contains("Joints") else body


## Shows one frame of `pick`, crossfading `blend` seconds into a new clip.
func show_pick(pick: PlayerAnimation, blend: float) -> void:
	var now := Time.get_ticks_usec()
	var delta := 0.0 if _last_usec == 0 else minf((now - _last_usec) / 1000000.0, 0.1)
	_last_usec = now
	if pick.clip != _clip or not _player.is_playing():
		_player.play(pick.clip, blend if pick.clip != _clip else 0.0)
		_clip = pick.clip
	if pick.seek:
		# Land exactly on pick.time after this frame's advance (which also
		# moves any crossfade on).
		_player.speed_scale = 1.0
		_player.seek(maxf(pick.time - delta, 0.0), false)
	else:
		_player.speed_scale = pick.speed
	_player.advance(delta)


## Where a hand is in the parent's space (m): carried weapons follow it.
func hand_position(right: bool) -> Vector3:
	if right:
		return transform * _bone_position(_right_hand)
	return transform * _bone_position(_left_hand)


## A node that follows `bone` and whose space is this node's while the bone is
## at rest: something placed under it as if on the unanimated body moves and
## turns with that bone (the wings on the upper back).
func mount(bone: String) -> Node3D:
	var attachment := BoneAttachment3D.new()
	attachment.bone_name = bone
	skeleton.add_child(attachment)
	var frame := Node3D.new()
	var skeleton_from_here := (_model.transform * skeleton.transform).affine_inverse()
	frame.transform = (skeleton.get_bone_global_rest(skeleton.find_bone(bone)).affine_inverse()
			* skeleton_from_here)
	attachment.add_child(frame)
	return frame


func _bone_position(bone: int) -> Vector3:
	return (_model.transform * skeleton.transform) * skeleton.get_bone_global_pose(bone).origin
