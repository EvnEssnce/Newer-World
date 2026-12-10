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
## The upper body (this bone and everything under it: chest, head, arms) can
## play another clip over the legs' one (PlayerAnimation.upper: blocking or
## attacking while walking).
const UPPER_ROOT := "mixamorig_Spine1"

static var _library: AnimationLibrary
static var _scene: PackedScene

var skeleton: Skeleton3D
var _model: Node3D
var _player: AnimationPlayer
var _surfaces: Array[MeshInstance3D] = []
## The clip showing (the last pick's).
var clip := ""
var _last_usec := 0
var _right_hand := -1
var _left_hand := -1
## The upper-body clip: its name, seconds into it, whether it's seeked (a
## swing: its chest keeps the clip's own turn) and how much of it shows (0..1,
## eased in and out over the blend time).
var _upper_clip := ""
var _upper_time := 0.0
var _upper_seek := false
var _upper_weight := 0.0
## The upper-body clip being crossfaded out of (another clip replaced it while
## it showed): name, time (frozen), seeked, and the crossfade's progress (1 = done).
var _from_clip := ""
var _from_time := 0.0
var _from_seek := false
var _switch := 1.0
## [bone index, rotation track index] of each upper-body bone, per clip.
var _upper_tracks: Dictionary[String, Array] = {}
var _upper_bones: PackedInt32Array
## The upper body's root bone and its ancestors (the hips first).
var _upper_root := -1
var _upper_root_parents: PackedInt32Array
var _parent_tracks: Dictionary[String, PackedInt32Array] = {}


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
			var player := root.find_child("AnimationPlayer") as AnimationPlayer
			var anim := player.get_animation(MIXAMO_TAKE).duplicate() as Animation
			var looped := clip in PlayerAnimation.LOOPED
			anim.loop_mode = Animation.LOOP_LINEAR if looped else Animation.LOOP_NONE
			if not looped:
				_pin_hips(anim, clip in PlayerAnimation.HIPS_CAPPED)
			_library.add_animation(clip, anim)
			root.free()
	var timing := PlayerAnimation.tuned()
	for clip in PlayerAnimation.CLIPS:
		timing.lengths[clip] = _library.get_animation(clip).length
	return _library


## Keeps a one-shot clip's hips over where they start (height still moves):
## Mixamo's attacks step forward (2.6 m for the light one) and its death falls
## 1.2 m back, while the body has to stay on the player's capsule. `cap`: they
## never rise above where they start either (jumps: the sim lifts the body).
static func _pin_hips(anim: Animation, cap: bool) -> void:
	var track := anim.find_track(NodePath("Skeleton3D:" + HIPS), Animation.TYPE_POSITION_3D)
	if track < 0 or anim.track_get_key_count(track) == 0:
		return
	var start: Vector3 = anim.track_get_key_value(track, 0)
	for key in anim.track_get_key_count(track):
		var at: Vector3 = anim.track_get_key_value(track, key)
		anim.track_set_key_value(track, key,
				Vector3(start.x, minf(at.y, start.y) if cap else at.y, start.z))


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
	_upper_root = skeleton.find_bone(UPPER_ROOT)
	for bone in skeleton.get_bone_count():
		var at := bone
		while at >= 0 and at != _upper_root:
			at = skeleton.get_bone_parent(at)
		if at == _upper_root:
			_upper_bones.append(bone)
	var parent := skeleton.get_bone_parent(_upper_root)
	while parent >= 0:
		_upper_root_parents.insert(0, parent)
		parent = skeleton.get_bone_parent(parent)
	_player.play(PlayerAnimation.IDLE)
	_player.seek(0.0, true)
	clip = PlayerAnimation.IDLE


## Materials for the body (`body`) and its joints (`joints`): the player's
## colour, flashes and fade (Player._show).
func set_materials(body: Material, joints: Material) -> void:
	for mesh in _surfaces:
		mesh.material_override = joints if mesh.name.contains("Joints") else body


## Shows one frame of `pick`, crossfading `blend` seconds into a new clip, and
## easing an upper-body swing (pick.upper_seek) in or out over `upper_blend`.
## Nothing before the model is in the tree (ZoneSystem's prewarm draws an Ember
## Double before adding it).
func show_pick(pick: PlayerAnimation, blend: float, upper_blend := -1.0) -> void:
	if _player == null:
		return
	var now := Time.get_ticks_usec()
	var delta := 0.0 if _last_usec == 0 else minf((now - _last_usec) / 1000000.0, 0.1)
	_last_usec = now
	if pick.clip != clip or not _player.is_playing():
		_player.play(pick.clip, blend if pick.clip != clip else 0.0)
		clip = pick.clip
	if pick.seek:
		# Land exactly on pick.time after this frame's advance (which also
		# moves any crossfade on).
		_player.speed_scale = 1.0
		_player.seek(maxf(pick.time - delta, 0.0), false)
	else:
		_player.speed_scale = pick.speed
	_player.advance(delta)
	var swing := pick.upper_seek or (pick.upper == "" and _upper_seek)
	_show_upper(pick, delta, upper_blend if swing and upper_blend >= 0.0 else blend)


## Lays pick.upper over the upper body's bones (looped from where it was, or
## at pick.upper_time when that is >= 0: a swing, or a weapon's own guard held
## still), eased in and out over `blend` s ("" =
## none: eases out); a new clip crossfades from the one showing.
func _show_upper(pick: PlayerAnimation, delta: float, blend: float) -> void:
	var step := delta / maxf(blend, 0.001)
	var upper := pick.upper
	var showing := _upper_weight > 0.0 and _upper_clip != ""
	_upper_weight = move_toward(_upper_weight, 1.0 if upper != "" else 0.0, step)
	_switch = move_toward(_switch, 1.0, step)
	if upper != "":
		if upper != _upper_clip or pick.upper_seek != _upper_seek:
			if showing:
				_from_clip = _upper_clip
				_from_time = _upper_time
				_from_seek = _upper_seek
				_switch = 0.0
			else:
				_switch = 1.0
			_upper_clip = upper
			_upper_seek = pick.upper_seek
			_upper_time = 0.0
		elif pick.upper_time < 0.0:
			_upper_time += delta
		if pick.upper_time >= 0.0:
			_upper_time = pick.upper_time
	if _upper_weight <= 0.0 or _upper_clip == "":
		return
	var poses := _upper_pose(_upper_clip, _upper_time, _upper_seek)
	if _switch < 1.0:
		var from := _upper_pose(_from_clip, _from_time, _from_seek)
		for bone: int in poses:
			if from.has(bone):
				poses[bone] = (from[bone] as Quaternion).slerp(poses[bone], _switch)
	for bone: int in poses:
		skeleton.set_bone_pose_rotation(bone,
				skeleton.get_bone_pose_rotation(bone).slerp(poses[bone], _upper_weight))


## Each upper-body bone's local rotation in `clip_name` at `time` s (looped
## unless `anchored`). Anchored (a swing): the upper body's root turns so the
## chest faces the way it does in the whole-body clip, whatever the legs' hips
## are doing (Mixamo's swings turn the hips and the chest back against them).
func _upper_pose(clip_name: String, time: float, anchored: bool) -> Dictionary:
	var anim := library().get_animation(clip_name)
	if anchored:
		time = clampf(time, 0.0, anim.length)
	elif anim.length > 0.0:
		time = fposmod(time, anim.length)
	var poses := {}
	for pair: Array in _tracks_of(clip_name, anim):
		poses[pair[0]] = anim.rotation_track_interpolate(pair[1], time)
	if anchored and poses.has(_upper_root):
		var base := Quaternion.IDENTITY
		var in_clip := Quaternion.IDENTITY
		var parent_tracks := _parent_tracks_of(clip_name, anim)
		for i in _upper_root_parents.size():
			var bone := _upper_root_parents[i]
			base *= skeleton.get_bone_pose_rotation(bone)
			var track := parent_tracks[i]
			in_clip *= (anim.rotation_track_interpolate(track, time) if track >= 0
					else skeleton.get_bone_rest(bone).basis.get_rotation_quaternion())
		poses[_upper_root] = (base.inverse() * in_clip * poses[_upper_root]).normalized()
	return poses


## The rotation track (-1: none) of each of the upper body's root's ancestors
## in a clip.
func _parent_tracks_of(clip_name: String, anim: Animation) -> PackedInt32Array:
	if not _parent_tracks.has(clip_name):
		var tracks := PackedInt32Array()
		for bone in _upper_root_parents:
			tracks.append(anim.find_track(NodePath("Skeleton3D:" + skeleton.get_bone_name(bone)),
					Animation.TYPE_ROTATION_3D))
		_parent_tracks[clip_name] = tracks
	return _parent_tracks[clip_name]


func _tracks_of(clip_name: String, anim: Animation) -> Array:
	if not _upper_tracks.has(clip_name):
		var pairs := []
		for bone in _upper_bones:
			var track := anim.find_track(NodePath("Skeleton3D:" + skeleton.get_bone_name(bone)),
					Animation.TYPE_ROTATION_3D)
			if track >= 0:
				pairs.append([bone, track])
		_upper_tracks[clip_name] = pairs
	return _upper_tracks[clip_name]


## How a carried weapon sits in a hand: HILT a handle through the fist (swords,
## axes, spears, staves, knives), FIST worn over the knuckles (talons, the
## Firebolts' wraps, the gauntlet, the crossbow's stock), BOW a bow's limb
## through the fist, SHIELD on the back of the hand.
enum Grip { HILT, FIST, BOW, SHIELD }
## Where the grip is in the hand's frame (m, see hand_transform): the middle of
## the closed fist, the knuckles, and a shield's centre out from the back of
## the hand.
const GRIP_FIST := Vector3(0.0, 0.085, 0.03)
const GRIP_KNUCKLES := Vector3(0.0, 0.07, 0.0)
const GRIP_SHIELD := Vector3(0.0, 0.06, -0.08)


## A weapon pivot's transform in its hand's frame. Every code-built weapon's
## pivot is its grip, with the weapon along its -Z and its top (an axe's head,
## a shield's upper edge, a bow's upper limb) along +Y. Pure.
static func grip(kind: Grip, right: bool) -> Transform3D:
	var s := 1.0 if right else -1.0
	# The hand's axes: +Y along the fingers, +Z out of the palm, s * X toward
	# the thumb.
	var x := Vector3.RIGHT
	var y := Vector3.UP
	var z := Vector3.BACK
	match kind:
		Grip.HILT:  # out of the thumb side, its top toward the knuckles
			return Transform3D(Basis(s * z, y, -s * x), GRIP_FIST)
		Grip.FIST:  # out past the knuckles, its top on the back of the hand
			return Transform3D(Basis(-x, -z, -y), GRIP_KNUCKLES)
		Grip.BOW:  # the limb through the fist (top at the thumb), facing the knuckles' way
			return Transform3D(Basis(-s * z, s * x, -y), GRIP_FIST)
		_:  # SHIELD: its face out from the back of the hand, its top toward the thumb
			return Transform3D(Basis(s * y, s * x, -z), GRIP_SHIELD)


## How much the clip showing holds one long weapon in both hands (0..1: 1 for
## a PlayerAnimation.TWO_HANDED clip, or the upper body's overlay weight while
## it plays one).
func two_hand_weight() -> float:
	if clip in PlayerAnimation.TWO_HANDED:
		return 1.0
	return _upper_weight if _upper_clip in PlayerAnimation.TWO_HANDED else 0.0


## A right-hand grip turned so the weapon points at `left` (the left hand's
## position in the right hand's frame), its top kept as near the grip's as it
## can be. Pure.
static func two_hand_aim(right_grip: Transform3D, left: Vector3) -> Transform3D:
	var along := left - right_grip.origin
	if along.length() < 0.01:
		return right_grip
	var up := right_grip.basis.y
	if absf(along.normalized().dot(up)) > 0.99:
		up = right_grip.basis.z
	return Transform3D(Basis.looking_at(along, up), right_grip.origin)


## A hand bone's frame in the parent's space (m, unscaled): carried weapons
## follow it (Player._attach_to_body). Its +Y runs along the fingers, +Z out
## of the palm, and +X toward the thumb for the right hand (the little finger
## for the left).
func hand_transform(right: bool) -> Transform3D:
	var bone := _right_hand if right else _left_hand
	var t := transform * (_model.transform * skeleton.transform) * skeleton.get_bone_global_pose(bone)
	return Transform3D(t.basis.orthonormalized(), t.origin)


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
