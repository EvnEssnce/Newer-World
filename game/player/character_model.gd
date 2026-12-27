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

## The placeholder body, drawn when data/graphics.cfg [character] model is
## missing or doesn't load.
const MODEL_PATH := "res://assets/characters/y_bot/y_bot.fbx"
## show_look's sheen meaning "each surface's own metallic and roughness".
const NO_SHEEN := Vector2(-1.0, -1.0)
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
## Whether bodies keep the model's own materials (data/graphics.cfg [character]
## own_materials), read with the model in preload_assets.
static var _own_materials := false
## Class bodies (data/graphics.cfg [body_<class>_<sex>] model), by path, loaded
## once (preload_assets); null = it didn't load (that body draws the default).
static var _scenes: Dictionary[String, PackedScene] = {}
## Weapon models loaded with the bodies (held here, they stay cached).
static var _kept: Array[Resource] = []

## Which body this is: a key like "fighter_female" naming a data/graphics.cfg
## [body_<key>] section (an artist's model for that class and sex). "", a key
## with no section, a model that doesn't load, or [character] class_bodies
## false draw the default body ([character] model: the Y Bot). Set before the
## body enters the tree.
var body := ""
## Whether this body keeps its model's own materials (its section's
## own_materials; the default body's: [character] own_materials).
var _keeps_own := false
## A body with wings of its own (its section's wings): each mesh with a
## "Flight" blend shape (Astra's v3: the "Wings" mesh beside the body,
## Firehawk) and its Flight and Arc shape indices (show_wings).
var _wings: Array[MeshInstance3D] = []
var _wing_shapes: Array[Vector2i] = []
var _wing_progress := 0.0
## The section's wing_helper (Astra's fighter_wings.gd: collect, prepare,
## pose; null = the game's own posing) and pose_helper instance (Astra's
## fighter_pose.gd, one per body: restore before the clips pose the skeleton,
## finish after; null = none).
var _wing_helper: Script
var _pose_fix: RefCounted
var ranger_pose: RefCounted
var _motion: RefCounted
## Metres a roll keeps every body joint above the floor (limbs' thickness).
const ROLL_FLESH := 0.16
## Lifts the folded wings out of the floor in low poses (WingGround), or null.
var _wing_ground: WingGround
## Astra's wing effect helper (wing_fx.gd: its shader on the Wings surface)
## and the tier it shows (0 = off).
var _wing_fx_script: Script
var _wing_fx: RefCounted
var wing_tier := 0
## Astra's crest (`crest_helper`: a mesh on the head bone, the female's), or null.
var _crest: MeshInstance3D
## Helper scripts by path, loaded once.
static var _helpers: Dictionary[String, Script] = {}
## Whether the body stands on the floor this frame (Player sets it: on the
## floor and alive): with a pose_helper, a grounded clip's feet are turned and
## lifted so they don't sink below the floor (contact_clip).
var contact := true
## A body with a distance model (its section's lod1_model): each mesh it
## swaps, as [MeshInstance3D, near mesh, far mesh], and whether the far one shows.
var _lod_parts: Array = []
var _far := false
var _lod_distance := 0.0
var _lod_hysteresis := 0.0
## Distance models' meshes by path, then by mesh node name, loaded once.
static var _lod_meshes: Dictionary[String, Dictionary] = {}

var skeleton: Skeleton3D
var _model: Node3D
var _player: AnimationPlayer
var _surfaces: Array[MeshInstance3D] = []
## With the model's own materials (keeps_own_materials): this body's copy of
## each surface's material (its tints and fade are this body's alone) and that
## material's own albedo, metallic, roughness and transparency.
var _own: Array[BaseMaterial3D] = []
var _own_albedo: Array[Color] = []
var _own_sheen: Array[Vector2] = []
var _own_modes: Array[BaseMaterial3D.Transparency] = []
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
## The seeked upper clip's move span (s), for the hips' share of its turn.
var _upper_span := Vector2.ZERO
## The hips' share of that move's turn (PlayerAnimation.upper_follow).
var _upper_follow := 0.0
## Every bone below the upper body (hips, legs, the lowest spine bone) and
## [bone, rotation track] per clip: a diagonal's second legs clip.
var _lower_bones: PackedInt32Array
var _lower_tracks: Dictionary[String, Array] = {}
var _hips := -1
## The second legs clip showing and its weight (eased toward the pick's).
var _legs_clip := ""
var _legs_weight := 0.0
## The legs clip the last pick played (a diagonal trading its two clips).
var _last_main := ""
## Per clip: the hips' yaw (degrees, unwrapped: a whole turn reads 360) every
## HIP_TURN_STEP s from the clip's start.
static var _hip_turns: Dictionary[String, PackedFloat32Array] = {}
const HIP_TURN_STEP := 1.0 / 60.0
## The last frame's seeked swing on the whole body and on the upper body:
## clip ("" = none) and time (PlayerAnimation.restarted).
var _swing_clip := ""
var _swing_time := 0.0
var _upper_swing_clip := ""
var _upper_swing_time := 0.0
## A swing that started over on the same clip blends in from the pose shown
## just before it: those bones, their rotations and positions then, and the
## seconds since (-1: no blend running).
var _held_bones := PackedInt32Array()
var _held_rotations: Array[Quaternion] = []
var _held_positions := PackedVector3Array()
var _held_elapsed := -1.0
## Every bone (a whole-body restart), and the upper body's bones with the
## hips (a swing on the move: the hips follow its turn).
var _all_bones := PackedInt32Array()
var _upper_hold_bones := PackedInt32Array()
## The last show_pick frame's seconds (hold_handle eases by it).
var _delta := 0.0
## How much the left hand holds the right hand's weapon's handle (0..1,
## eased; hold_handle: the Juggernaut's two-handed weapons).
var _handle_weight := 0.0
## How much the hands take a carry pose over the clip's arms (0..1, eased),
## and how much of it is the guard's rather than the ready stance's.
var _carry_weight := 0.0
var _guard_weight := 0.0


## Loads the model and builds the clip library (once; a client does it as its
## World starts, before any player spawns).
static func preload_assets() -> void:
	if _scene == null:
		var path = Tuning.get_value("graphics", "character", "model")
		var own = Tuning.get_value("graphics", "character", "own_materials")
		if path is String and ResourceLoader.exists(path):
			_scene = load(path) as PackedScene
		if _scene == null:
			if path != null and path != MODEL_PATH:
				push_error("CharacterModel: can't load %s; drawing the Y Bot" % path)
			_scene = load(MODEL_PATH) as PackedScene
		_own_materials = own == true
		for section in Tuning.get_sections("graphics"):
			if section.begins_with("body_") and body_section(section.trim_prefix("body_")) == section:
				_body_scene(section)
		for key in ["sword_model", "shield_model"]:  # Player._swap_weapon_model's
			var weapon := str(Tuning.get_optional("graphics", "character", key, ""))
			if ResourceLoader.exists(weapon):
				_kept.append(load(weapon))
	library()


## The data/graphics.cfg section of body `key` ("body_" + key), or "" for the
## default body (no key, no such section, or [character] class_bodies off).
static func body_section(key: String) -> String:
	if key.is_empty() or Tuning.get_optional("graphics", "character", "class_bodies", false) != true:
		return ""
	var section := "body_" + key
	return section if Tuning.has_value("graphics", section, "model") else ""


## The model of a body section, loaded once; null if it doesn't load.
static func _body_scene(section: String) -> PackedScene:
	var path := str(Tuning.get_value("graphics", section, "model"))
	if not _scenes.has(path):
		var scene: PackedScene = load(path) as PackedScene if ResourceLoader.exists(path) else null
		if scene == null:
			push_error("CharacterModel: can't load %s ([%s]); drawing the default body" % [path, section])
		_scenes[path] = scene
	return _scenes[path]


## Whether bodies are drawn with the model's own materials (an artist's
## model, data/graphics.cfg [character] own_materials) instead of the code's
## flat colours (the Y Bot's own are Mixamo's plain grey and dark joints).
static func keeps_own_materials() -> bool:
	return _own_materials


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
			if not looped or clip in PlayerAnimation.HIPS_CENTRED:
				_pin_hips(anim, clip in PlayerAnimation.HIPS_CAPPED,
						clip in PlayerAnimation.HIPS_CENTRED)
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
## `centred`: over the clip's origin instead of where they start (clips played
## one after another that start in different places: the recall's kneel).
static func _pin_hips(anim: Animation, cap: bool, centred := false) -> void:
	var track := anim.find_track(NodePath("Skeleton3D:" + HIPS), Animation.TYPE_POSITION_3D)
	if track < 0 or anim.track_get_key_count(track) == 0:
		return
	var start: Vector3 = anim.track_get_key_value(track, 0)
	if centred:
		start = Vector3(0.0, start.y, 0.0)
	for key in anim.track_get_key_count(track):
		var at: Vector3 = anim.track_get_key_value(track, key)
		anim.track_set_key_value(track, key,
				Vector3(start.x, minf(at.y, start.y) if cap else at.y, start.z))


func _ready() -> void:
	preload_assets()
	var section := body_section(body)
	var scene: PackedScene = _body_scene(section) if not section.is_empty() else null
	if scene == null:
		section = ""
		scene = _scene
	_keeps_own = _own_materials if section.is_empty() \
			else Tuning.get_optional("graphics", section, "own_materials", true) == true
	_model = scene.instantiate() as Node3D
	_model.rotation.y = PI  # Mixamo characters face +Z; the game's front is -Z
	if not section.is_empty():
		# Drawing only: lifts or sinks the body to its feet (the clips' hips are
		# placed for the Y Bot's legs).
		_model.position.y = float(Tuning.get_optional("graphics", section, "y_offset", 0.0))
	add_child(_model)
	skeleton = _model.find_child("Skeleton3D") as Skeleton3D
	# Every mesh of the model, wherever its importer put it (an FBX puts them
	# under the skeleton, a .glb may nest them).
	for child in _model.find_children("*", "MeshInstance3D", true, false):
		_surfaces.append(child as MeshInstance3D)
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
		else:
			_lower_bones.append(bone)
	_hips = skeleton.find_bone(HIPS)
	for bone in skeleton.get_bone_count():
		_all_bones.append(bone)
	_upper_hold_bones = _upper_bones.duplicate()
	if _hips >= 0:
		_upper_hold_bones.append(_hips)
	var parent := skeleton.get_bone_parent(_upper_root)
	while parent >= 0:
		_upper_root_parents.insert(0, parent)
		parent = skeleton.get_bone_parent(parent)
	_player.play(PlayerAnimation.IDLE)
	_player.seek(0.0, true)
	clip = PlayerAnimation.IDLE
	if not section.is_empty() and Tuning.get_optional("graphics", section, "wings", false) == true:
		_wing_helper = _helper(section, "wing_helper")
		_wing_fx_script = _helper(section, "wing_fx")
		_collect_wings()
		var margin := float(Tuning.get_optional("graphics", section, "wing_floor_margin", -1.0))
		if margin >= 0.0 and not _wings.is_empty():
			_wing_ground = WingGround.create(skeleton, _wings[0], margin)
	if not section.is_empty():
		_collect_lod(section)
		var pose_helper := _helper(section, "pose_helper")
		if pose_helper != null:
			_pose_fix = pose_helper.new(skeleton,
					Tuning.get_optional("graphics", section, "female", false) == true)
		var ranger := _helper(section, "ranger_pose")
		if ranger != null:
			ranger_pose = ranger.new(skeleton, Tuning.get_optional("graphics", section, "female", false))
		var index := ["fighter_male", "fighter_female", "ranger_male"].find(body)
		if index >= 0 and _pose_fix and _wing_ground and _wings[0].find_blend_shape_by_name("Tuck6") == 7:
			_motion = preload("character_motion.gd").new(skeleton, _pose_fix, ranger_pose, _wings[0], index)
		var crest_helper := _helper(section, "crest_helper")
		if crest_helper != null:
			var holder: Node3D = crest_helper.attach(skeleton)
			_crest = holder.get_child(0) as MeshInstance3D


## The script at the section's `key` (a path; "" = none), loaded once.
static func _helper(section: String, key: String) -> Script:
	var path := str(Tuning.get_optional("graphics", section, key, ""))
	if path.is_empty():
		return null
	if not _helpers.has(path):
		var script: Script = load(path) as Script if ResourceLoader.exists(path) else null
		if script == null:
			push_error("CharacterModel: can't load %s ([%s] %s)" % [path, section, key])
		_helpers[path] = script
	return _helpers[path]


## Whether a clip stands on its feet (the pose_helper may lift them to the
## floor): not a roll, jump, vault, dive, leap, death, kneel or crouched gather.
static func contact_clip(clip_name: String) -> bool:
	return clip_name not in [PlayerAnimation.ROLL, PlayerAnimation.JUMP,
			PlayerAnimation.JUMP_RUNNING, PlayerAnimation.DEATH, PlayerAnimation.VAULT,
			PlayerAnimation.DIVE_STRIKE, PlayerAnimation.LEAP, PlayerAnimation.KNEEL_DOWN,
			PlayerAnimation.KNEEL_UP, PlayerAnimation.RECALL_DOWN, PlayerAnimation.RECALL_LOOP,
			PlayerAnimation.RECALL_UP, PlayerAnimation.GATHER_PICK]


func _collect_wings() -> void:
	if _wing_helper != null:
		# Finds "Wings", turns its vertex tint on, widens its cull margin.
		_wings.assign(_wing_helper.collect(skeleton))
	else:
		for wing: MeshInstance3D in _surfaces:
			if wing.mesh != null and wing.find_blend_shape_by_name("Flight") >= 0:
				wing.extra_cull_margin = 2.5  # spread, they reach past the folded bounds
				_wings.append(wing)
	for wing in _wings:
		_wing_shapes.append(Vector2i(wing.find_blend_shape_by_name("Flight"),
				wing.find_blend_shape_by_name("Arc")))
	show_wings(0.0, true)


## The section's lod1_model (the same skeleton, mesh names, material order
## and blend shapes, fewer triangles): each of this body's meshes that has a
## namesake there can swap to it past lod_distance (update_lod).
func _collect_lod(section: String) -> void:
	var path := str(Tuning.get_optional("graphics", section, "lod1_model", ""))
	if path.is_empty():
		return
	if not _lod_meshes.has(path):
		var by_name: Dictionary = {}
		var scene: PackedScene = load(path) as PackedScene if ResourceLoader.exists(path) else null
		if scene == null:
			push_error("CharacterModel: can't load %s ([%s] lod1_model)" % [path, section])
		else:
			var far_root := scene.instantiate()
			for far: MeshInstance3D in far_root.find_children("*", "MeshInstance3D", true, false):
				if _wing_helper != null and far.mesh != null \
						and far.find_blend_shape_by_name("Flight") >= 0:
					_wing_helper.prepare(far.mesh)  # its vertex tint, as the near one's
				by_name[far.name] = far.mesh
			far_root.free()
		_lod_meshes[path] = by_name
	var meshes: Dictionary = _lod_meshes[path]
	for near: MeshInstance3D in _surfaces:
		var far: Mesh = meshes.get(near.name)
		if far != null and near.mesh != null \
				and far.get_surface_count() == near.mesh.get_surface_count():
			_lod_parts.append([near, near.mesh, far])
	_lod_distance = float(Tuning.get_optional("graphics", section, "lod_distance", 15.0))
	_lod_hysteresis = float(Tuning.get_optional("graphics", section, "lod_hysteresis", 1.5))


## Whether the body has a distance model, and whether it's showing.
func has_lod() -> bool:
	return not _lod_parts.is_empty()


func shows_far_model() -> bool:
	return _far


## Shows the distance model past lod_distance + lod_hysteresis from `eye`
## and the near one again inside lod_distance - lod_hysteresis (so a body
## standing at the line doesn't flicker). Keeps this body's materials and
## wing pose across the swap.
func update_lod(eye: Vector3) -> void:
	if _lod_parts.is_empty():
		return
	var distance := (global_position if is_inside_tree() else position).distance_to(eye)
	var far := _far
	if not _far and distance > _lod_distance + _lod_hysteresis:
		far = true
	elif _far and distance < _lod_distance - _lod_hysteresis:
		far = false
	if far == _far:
		return
	_far = far
	for part: Array in _lod_parts:
		var mesh: MeshInstance3D = part[0]
		var overrides: Array[Material] = []
		for surface in mesh.get_surface_override_material_count():
			overrides.append(mesh.get_surface_override_material(surface))
		mesh.mesh = part[2] if far else part[1]
		for surface in mini(overrides.size(), mesh.get_surface_override_material_count()):
			mesh.set_surface_override_material(surface, overrides[surface])
	if _wing_fx != null and not _wing_fx.refresh(_far):
		_put_away_wing_fx()
	show_wings(_wing_progress, true)
	if _motion:
		_motion.refresh()


## Whether this body has wings of its own (Player hides the code-built ones).
func has_wings() -> bool:
	return not _wings.is_empty()


## Astra's wing effect at `rank` (1 cinder, 2 gloaming, 3 kindled; 4 and 5
## are her concepts with no item yet; 0 = off), on this body's own wings,
## drawing only. False (and the plain feathers) when the body has no wings or
## effect, or the effect can't go on (a global material override: the Ember
## Double's glow). Call after set_materials.
func set_wing_tier(rank: int) -> bool:
	wing_tier = clampi(rank, 0, 5)
	if wing_tier == 0 or _wing_fx_script == null or _wings.is_empty():
		_put_away_wing_fx()
		return false
	if _wing_fx == null:
		var fx: RefCounted = _wing_fx_script.new()
		if not fx.attach(_wings[0], wing_tier, _far):
			return false
		_wing_fx = fx
	_wing_fx.set_tier(wing_tier)
	_wing_fx.set_progress(_wing_progress)
	return true


## The tier of the Wing Enhancement `item_id` in Astra's effect (0 = none).
func show_wing_enhancement(item_id: String) -> bool:
	if _wing_fx_script == null:
		return false
	var tiers: Dictionary = _wing_fx_script.get_script_constant_map().get("ITEM_TIERS", {})
	return set_wing_tier(int(tiers.get(item_id, 0)))


## The wing effect off for now (the feathers' own material back).
func _put_away_wing_fx() -> void:
	if _wing_fx != null:
		_wing_fx.detach()
		_wing_fx = null


## The body's own wings, 0 = folded (always showing) to 1 = spread: Astra's
## driver (fighter_wings.gd): Flight follows the eased progress and Arc
## bulges at halfway. Run it backwards to fold them.
func show_wings(progress: float, force := false) -> void:
	if not force and progress == _wing_progress:
		return  # unchanged: skip the sets
	_wing_progress = progress
	if _wing_helper != null:
		_wing_helper.pose(_wings, clampf(progress, 0.0, 1.0))
		if _wing_fx != null:
			_wing_fx.set_progress(progress)
		return
	var t := smoothstep(0.0, 1.0, clampf(progress, 0.0, 1.0))
	for i in _wings.size():
		var shapes := _wing_shapes[i]
		if shapes.x >= 0:
			_wings[i].set_blend_shape_value(shapes.x, t)
		if shapes.y >= 0:
			_wings[i].set_blend_shape_value(shapes.y, 4.0 * t * (1.0 - t))


## Materials for the body (`body`) and its joints (`joints`): the player's
## colour, flashes and fade (Player._show). With the model's own materials
## (keeps_own_materials) and `own` true, these are ignored: the body keeps its
## textures, in copies of its own materials that show_look tints and fades.
## `own` false always paints `body`/`joints` (the Ember Double's glow).
func set_materials(body: Material, joints: Material, own := true) -> void:
	if own and _keeps_own:
		_copy_own_materials()
		return
	for mesh in _surfaces:
		mesh.material_override = joints if mesh.name.contains("Joints") else body
	if _crest != null:
		_crest.material_override = body


## Whether this body shows the model's own materials (set_materials).
func shows_own_materials() -> bool:
	return not _own.is_empty()


## This body's copies of the model's materials (FadePrewarm keeps their
## shaders in both fade modes).
func own_materials() -> Array[BaseMaterial3D]:
	return _own


## With the model's own materials: each surface's own colour multiplied by
## `tint` (white = as made; its alpha below 1 fades the body, turning opaque
## surfaces to alpha blending), and `sheen` (metallic, roughness) in place of
## each surface's own (NO_SHEEN = its own: hyper armor's shine passes one).
## Nothing with the code's flat materials (Player._show sets those).
func show_look(tint: Color, sheen := NO_SHEEN, flash := 0.0) -> void:
	if ranger_pose != null:
		ranger_pose.set_alpha(tint.a)
	# The wing effect's shader takes the same fade (dithered) and tint, and
	# `flash` (1 = a hit) blends it toward the flash colour.
	if _wing_fx != null:
		_wing_fx.set_visuals(tint.a, Color(tint.r, tint.g, tint.b), flash)
	for i in _own.size():
		var m := _own[i]
		m.albedo_color = tinted(_own_albedo[i], tint)
		var mode := EnemyLook.faded_transparency(_own_modes[i], tint.a)
		if m.transparency != mode:  # a set queues a shader update, even the same
			m.transparency = mode
		var own_sheen := _own_sheen[i]
		m.metallic = sheen.x if sheen.x >= 0.0 else own_sheen.x
		m.roughness = sheen.y if sheen.y >= 0.0 else own_sheen.y


## A surface's own colour `own` under `tint`: each channel, alpha included,
## multiplied (white leaves it as made). Pure.
static func tinted(own: Color, tint: Color) -> Color:
	return Color(own.r * tint.r, own.g * tint.g, own.b * tint.b, own.a * tint.a)


## Gives each surface its own copy of the model's material (the imported ones
## are shared by every body), once. A surface whose material isn't a
## StandardMaterial3D/ORMMaterial3D (a custom shader) keeps it, untinted.
func _copy_own_materials() -> void:
	if not _own.is_empty():
		return
	for mesh in _surfaces:
		mesh.material_override = null
		for surface in mesh.get_surface_override_material_count():
			var made := mesh.get_active_material(surface) as BaseMaterial3D
			if made == null:
				continue
			var copy := made.duplicate() as BaseMaterial3D
			mesh.set_surface_override_material(surface, copy)
			_own.append(copy)
			_own_albedo.append(made.albedo_color)
			_own_sheen.append(Vector2(made.metallic, made.roughness))
			_own_modes.append(made.transparency)
	if _crest != null:
		# The crest's own material (vertex colours), tinted and faded with the body.
		var made := _crest.material_override as BaseMaterial3D
		var copy := made.duplicate() as BaseMaterial3D
		_crest.material_override = copy
		_own.append(copy)
		_own_albedo.append(made.albedo_color)
		_own_sheen.append(Vector2(made.metallic, made.roughness))
		_own_modes.append(made.transparency)


## Shows one frame of `pick`, crossfading `blend` seconds into a new clip, and
## easing an upper-body swing (pick.upper_seek) in or out over `upper_blend`.
## Nothing before the model is in the tree (ZoneSystem's prewarm draws an Ember
## Double before adding it).
func show_pick(pick: PlayerAnimation, blend: float, upper_blend := -1.0, weapon := "") -> void:
	if _player == null:
		return
	if _motion and clip == PlayerAnimation.ROLL:
		_motion.restore()
	if _wing_ground != null:
		_wing_ground.restore()  # after the pose fix, so put back first
	if _motion and clip != PlayerAnimation.ROLL:
		_motion.restore()
	if _pose_fix != null:
		_pose_fix.restore()  # last frame's fix off before anything reads or poses
	if ranger_pose != null:
		ranger_pose.restore()
	if not _lod_parts.is_empty() and is_inside_tree():
		var camera := get_viewport().get_camera_3d()
		if camera:
			update_lod(camera.global_position)
	var now := Time.get_ticks_usec()
	var delta := 0.0 if _last_usec == 0 else minf((now - _last_usec) / 1000000.0, 0.1)
	_last_usec = now
	_delta = delta
	var timing := PlayerAnimation.tuned()
	_hold_on_restart(pick, timing)
	if pick.clip != clip or not _player.is_playing():
		var from_time := _player.current_animation_position if _player.is_playing() else 0.0
		var from_length := _player.current_animation_length if _player.is_playing() else 0.0
		var in_step := (not pick.seek and PlayerAnimation.is_stride(clip, timing)
				and PlayerAnimation.is_stride(pick.clip, timing))
		# A diagonal's two clips trading places (past 45 degrees) show the
		# same pose either way: no crossfade, or it would dip into one of them.
		var swapped := pick.clip == _legs_clip and pick.legs_blend == clip
		_player.play(pick.clip, blend if pick.clip != clip and not swapped else 0.0)
		if in_step:
			# The new legs clip starts at the same point of the stride.
			_player.seek(PlayerAnimation.in_step(clip, from_time, from_length, pick.clip,
					_player.current_animation_length, timing), false)
		clip = pick.clip
	if pick.seek:
		# Land exactly on pick.time after this frame's advance (which also
		# moves any crossfade on).
		_player.speed_scale = 1.0
		_player.seek(maxf(pick.time - delta, 0.0), false)
	else:
		_player.speed_scale = pick.speed
	_player.advance(delta)
	_show_legs_blend(pick, delta, blend, timing)
	var swing := pick.upper_seek or (pick.upper == "" and _upper_seek)
	if pick.upper_ease >= 0.0:
		upper_blend = pick.upper_ease
	_show_upper(pick, delta, upper_blend if swing and upper_blend >= 0.0 else blend)
	straighten_spear_guard(timing)
	_blend_from_held(delta, timing.restart_blend)
	if _motion and ranger_pose:
		_motion.capture_stride()
	if ranger_pose != null:
		ranger_pose.apply_pose(pick, timing, contact, _player.current_animation_position, delta, blend)
	if _pose_fix != null:
		# After the final pose: wing roots follow the back, feet meet the floor
		# (the skeleton's y 0, the body's feet).
		# The heavy swing's wind-up: the sword hand turns the blade clear of
		# the folded wings (v4's fourth argument), by the clip's own time.
		var windup := 0.0
		if ranger_pose == null and clip == PlayerAnimation.HEAVY \
				and _pose_fix.has_method("heavy_weight"):
			windup = _pose_fix.heavy_weight(_player.current_animation_position)
		_pose_fix.finish(_wing_progress, contact and contact_clip(pick.clip) and pick.pitch == 0.0,
				0.0, windup)
	if _motion:
		if clip == PlayerAnimation.ROLL:
			var before := skeleton.get_bone_global_pose(1).origin
			_wing_ground.lift_body(0.0, ROLL_FLESH)
			if ranger_pose and ranger_pose.carried_item:
				ranger_pose.carried_item.position += skeleton.get_bone_global_pose(1).origin - before
		_motion.apply(clip, _player.current_animation_position, _player.current_animation_length,
				_wing_progress, delta, blend, weapon, pick.upper == "" and not pick.gathering)
		# WingGround samples the unbent mesh. Only use it outside the authored roll.
		if clip not in [PlayerAnimation.ROLL, PlayerAnimation.DEATH]:
			_wing_ground.apply(0.0)
	elif _wing_ground != null and pick.clip != PlayerAnimation.DEATH:
		# A roll's tuck lifts clear of the floor (the skeleton's y 0), and
		# folded wings fold up the back instead of into it (the Recall kneel,
		# rolls, gathering).
		if pick.clip == PlayerAnimation.ROLL:
			_wing_ground.lift_body(0.0, ROLL_FLESH)
		_wing_ground.apply(0.0)


## A swing that starts over on the clip just shown (PlayerAnimation.
## restarted: the whole body's, else the upper body's) keeps the pose shown
## last frame (still on the skeleton) to blend from.
func _hold_on_restart(pick: PlayerAnimation, timing: PlayerAnimation.Timing) -> void:
	var main := pick.clip if pick.seek and pick.swing else ""
	var upper := pick.upper if pick.upper_seek else ""
	var bones := PackedInt32Array()
	if PlayerAnimation.restarted(_swing_clip, _swing_time, main, pick.time,
			timing.restart_min_jump):
		bones = _all_bones
	elif PlayerAnimation.restarted(_upper_swing_clip, _upper_swing_time, upper,
			pick.upper_time, timing.restart_min_jump):
		bones = _upper_hold_bones
	_swing_clip = main
	_swing_time = pick.time
	_upper_swing_clip = upper
	_upper_swing_time = pick.upper_time
	if bones.is_empty() or timing.restart_blend <= 0.0:
		return
	_held_bones = bones
	_held_rotations.resize(bones.size())
	_held_positions.resize(bones.size())
	for i in bones.size():
		_held_rotations[i] = skeleton.get_bone_pose_rotation(bones[i])
		_held_positions[i] = skeleton.get_bone_pose_position(bones[i])
	_held_elapsed = 0.0


## Blends the held bones from their held pose into this frame's over `blend`
## s (PlayerAnimation.restart_weight), after everything else has posed them.
func _blend_from_held(delta: float, blend: float) -> void:
	if _held_elapsed < 0.0:
		return
	_held_elapsed += delta
	var weight := PlayerAnimation.restart_weight(_held_elapsed, blend)
	if weight >= 1.0:
		_held_elapsed = -1.0
		return
	for i in _held_bones.size():
		var bone := _held_bones[i]
		skeleton.set_bone_pose_rotation(bone,
				_held_rotations[i].slerp(skeleton.get_bone_pose_rotation(bone), weight))
		skeleton.set_bone_pose_position(bone,
				_held_positions[i].lerp(skeleton.get_bone_pose_position(bone), weight))


## Blends pick.legs_blend over the legs (hips, legs, lowest spine bone) by
## pick.legs_weight, at the same point of the stride as the clip playing (a
## diagonal: ahead and sideways). A new second clip starts from weight 0; the
## weight eases over `blend` s.
func _show_legs_blend(pick: PlayerAnimation, delta: float, blend: float,
		timing: PlayerAnimation.Timing) -> void:
	var target := pick.legs_weight if pick.legs_blend != "" else 0.0
	if pick.legs_blend != "" and pick.legs_blend != _legs_clip:
		# Another clip (or the two traded places, already shown as one pose).
		_legs_weight = target if pick.legs_blend == _last_main else 0.0
		_legs_clip = pick.legs_blend
	_legs_weight = move_toward(_legs_weight, target, delta / maxf(blend, 0.001) * 0.5)
	_last_main = pick.clip
	if _legs_weight <= 0.0 or _legs_clip == "" or pick.seek:
		return
	var anim := library().get_animation(_legs_clip)
	var time := PlayerAnimation.in_step(clip, _player.current_animation_position,
			_player.current_animation_length, _legs_clip, anim.length, timing)
	if not _lower_tracks.has(_legs_clip):
		_lower_tracks[_legs_clip] = _bone_tracks(anim, _lower_bones)
	for pair: Array in _lower_tracks[_legs_clip]:
		var bone: int = pair[0]
		skeleton.set_bone_pose_rotation(bone, skeleton.get_bone_pose_rotation(bone).slerp(
				anim.rotation_track_interpolate(pair[1], time), _legs_weight))
	var hips_track := anim.find_track(NodePath("Skeleton3D:" + HIPS), Animation.TYPE_POSITION_3D)
	if hips_track >= 0:
		skeleton.set_bone_pose_position(_hips, skeleton.get_bone_pose_position(_hips).lerp(
				anim.position_track_interpolate(hips_track, time), _legs_weight))


## [bone, rotation track] for each of `bones` that `anim` moves.
func _bone_tracks(anim: Animation, bones: PackedInt32Array) -> Array:
	var pairs := []
	for bone in bones:
		var track := anim.find_track(NodePath("Skeleton3D:" + skeleton.get_bone_name(bone)),
				Animation.TYPE_ROTATION_3D)
		if track >= 0:
			pairs.append([bone, track])
	return pairs


## Turns the hips by hips_follow of the seeked upper move's own hips turn
## since its start (the legs turn with them; the anchored chest still faces
## as in the clip). A move that ends a whole turn round (the light's
## pirouette) counts only its swing either side of that turn, spread evenly
## over the move, so the hips end back over the legs.
func _follow_swing(follow: float) -> void:
	if follow <= 0.0 or _hips < 0:
		return
	var turn := swing_turn(_hip_turn_curve(_upper_clip), _upper_span, _upper_time)
	skeleton.set_bone_pose_rotation(_hips,
			Quaternion(Vector3.UP, deg_to_rad(turn * follow * _upper_weight))
			* skeleton.get_bone_pose_rotation(_hips))


## Degrees a move has turned the hips at `time` since span.x (`curve`: the
## hips' unwrapped yaw every HIP_TURN_STEP s), less its whole turns (rounded
## from the turn at span.y) spread evenly over the span. Pure.
static func swing_turn(curve: PackedFloat32Array, span: Vector2, time: float) -> float:
	if curve.is_empty() or span.y <= span.x:
		return 0.0
	var start := _curve_at(curve, span.x)
	var whole := roundf((_curve_at(curve, span.y) - start) / 360.0) * 360.0
	var progress := clampf((time - span.x) / (span.y - span.x), 0.0, 1.0)
	return _curve_at(curve, clampf(time, span.x, span.y)) - start - whole * progress


static func _curve_at(curve: PackedFloat32Array, time: float) -> float:
	if curve.size() == 1:
		return curve[0]
	var at := clampf(time / HIP_TURN_STEP, 0.0, curve.size() - 1.0)
	var i := mini(floori(at), curve.size() - 2)
	return lerpf(curve[i], curve[i + 1], at - i)


## The hips' unwrapped yaw (degrees about +Y, the skeleton's up) through a
## clip, every HIP_TURN_STEP s (cached).
static func _hip_turn_curve(clip_name: String) -> PackedFloat32Array:
	if not _hip_turns.has(clip_name):
		var curve := PackedFloat32Array()
		var anim := library().get_animation(clip_name)
		var track := anim.find_track(NodePath("Skeleton3D:" + HIPS), Animation.TYPE_ROTATION_3D)
		if track >= 0:
			var previous := 0.0
			var total := 0.0
			for i in floori(anim.length / HIP_TURN_STEP) + 2:
				var z := Basis(anim.rotation_track_interpolate(track,
						minf(i * HIP_TURN_STEP, anim.length))).z
				var yaw := rad_to_deg(atan2(z.x, z.z))
				total += 0.0 if i == 0 else wrapf(yaw - previous, -180.0, 180.0)
				if i == 0:
					total = yaw
				previous = yaw
				curve.append(total)
		_hip_turns[clip_name] = curve
	return _hip_turns[clip_name]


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
		if pick.upper_seek:
			_upper_span = pick.upper_span
			_upper_follow = pick.upper_follow
	if _upper_weight <= 0.0 or _upper_clip == "":
		return
	if _upper_seek:
		_follow_swing(_upper_follow)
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
		_upper_tracks[clip_name] = _bone_tracks(anim, _upper_bones)
	return _upper_tracks[clip_name]


## The spear guard's code correction ([block_spear], by how much the arms
## show the block_spear clip, standing or on the upper body): the clip leans
## back and turns side-on with the shaft slanted, so the chest is turned
## upright and square to the facing (chest_lean forward), then each arm
## reaches (two-bone IK, elbows out and down) for its place on a level shaft
## across the body (hands_apart, hands_height, hands_ahead). Player.
## _hold_weapons then points the spear from the right hand through the left.
func straighten_spear_guard(t: PlayerAnimation.Timing) -> void:
	var weight := clip_weight([PlayerAnimation.BLOCK_SPEAR])
	if weight <= 0.0 or skeleton == null:
		return
	var to_skeleton := (_model.transform * skeleton.transform).affine_inverse()
	var lean := deg_to_rad(t.spear_guard_lean)
	var up := to_skeleton.basis * Vector3(0.0, cos(lean), -sin(lean))
	var forward := to_skeleton.basis * Vector3(0.0, -sin(lean), -cos(lean))
	var chest := skeleton.find_bone(UPPER_SPINE)
	var rest := skeleton.get_bone_global_rest(chest).basis.orthonormalized().inverse()
	var turn := upright_turn(skeleton.get_bone_global_pose(chest).basis.orthonormalized(),
			rest * Vector3.UP, rest * Vector3.BACK, up, forward)
	_turn_bone(_upper_root, turn, weight)
	var hands := t.spear_guard_hands
	for right: bool in [true, false]:
		var side := 1.0 if right else -1.0
		var prefix := "mixamorig_Right" if right else "mixamorig_Left"
		var arm := skeleton.find_bone(prefix + "Arm")
		var fore := skeleton.find_bone(prefix + "ForeArm")
		var hand := skeleton.find_bone(prefix + "Hand")
		var target := to_skeleton * Vector3(side * hands.x * 0.5, hands.y, -hands.z)
		var pole := to_skeleton.basis * Vector3(side, -1.0, 0.5)
		var shoulder := skeleton.get_bone_global_pose(arm).origin
		var elbow := skeleton.get_bone_global_pose(fore).origin
		var wrist := skeleton.get_bone_global_pose(hand).origin
		var bent := two_bone_elbow(shoulder, target, shoulder.distance_to(elbow),
				elbow.distance_to(wrist), pole)
		_turn_bone(arm, Basis(Quaternion((elbow - shoulder).normalized(),
				(bent - shoulder).normalized())), weight)
		elbow = skeleton.get_bone_global_pose(fore).origin
		wrist = skeleton.get_bone_global_pose(hand).origin
		_turn_bone(fore, Basis(Quaternion((wrist - elbow).normalized(),
				(target - elbow).normalized())), weight)


## Puts the left hand on the handle of the weapon the right hand holds (the
## Juggernaut's two-handed weapons), after show_pick posed the body: `on`
## eases it there over t.two_hand_blend s (off: back to the clip's own arm).
## The weapon sits in the right hand at `right_grip` (its frame in the hand's,
## pointing along its -Z, CharacterModel.grip); the left fist goes `apart` m
## down the handle from the right (toward the butt, handle_point), its thumb
## toward the head like the right's, the arm bent by two-bone IK with the
## elbow out and down from the chest. `carry` (PlayerAnimation.two_hand_carry:
## "ready" or "guard", "" in a swing) first moves the right fist and the
## handle to that carry pose before the left fist follows (the clips' arms
## hang or raise a shield there, one-handed). A point out of reach is reached
## for; Player._hold_weapons then turns the weapon so its handle runs from
## the left fist through the right.
func hold_handle(on: bool, carry: String, right_grip: Transform3D, apart: float,
		t: PlayerAnimation.Timing) -> void:
	var step := _delta / maxf(t.two_hand_blend, 0.001)
	_handle_weight = move_toward(_handle_weight, 1.0 if on else 0.0, step)
	_carry_weight = move_toward(_carry_weight, 1.0 if carry != "" else 0.0, step)
	_guard_weight = move_toward(_guard_weight, 1.0 if carry == "guard" else 0.0, step)
	if _handle_weight <= 0.0 or skeleton == null:
		return
	var weight := smoothstep(0.0, 1.0, _handle_weight)
	var from_skeleton := _model.transform * skeleton.transform
	var right := _frame_of(from_skeleton, _right_hand)
	var held := handle_point(right, right_grip, apart)
	var carried := smoothstep(0.0, 1.0, _carry_weight) * weight
	if carried > 0.0:
		# From the upper chest, in the body's facing (model space: x right,
		# y up, z ahead), whichever way the clip turns or leans the chest.
		var chest := _frame_of(from_skeleton, skeleton.find_bone(UPPER_SPINE))
		var axes := Basis(Vector3.RIGHT, Vector3.UP, Vector3.FORWARD)
		var guard := smoothstep(0.0, 1.0, _guard_weight)
		var at: Vector3 = chest.origin + axes * t.two_hand_ready_hand.lerp(t.two_hand_guard_hand, guard)
		var head: Vector3 = (axes * t.two_hand_ready_head.lerp(t.two_hand_guard_head, guard)).normalized()
		var edge: Vector3 = axes * t.two_hand_ready_edge.lerp(t.two_hand_guard_edge, guard)
		var grip_at: Vector3 = held[0] + (held[1] as Vector3) * apart
		_fist_on_handle(true, grip_at.lerp(at, carried), (held[1] as Vector3).slerp(head, carried),
				right_grip, 1.0, from_skeleton, edge, carried)
		right = _frame_of(from_skeleton, _right_hand)
		held = handle_point(right, right_grip, apart)
	_fist_on_handle(false, held[0], held[1], right_grip, weight, from_skeleton)


## Moves a hand (two-bone IK on its arm, the elbow out to its side and down
## from the chest) so its fist's grip point is at `point` (model space) with
## its thumb toward `head` (the weapon's head), by `weight`.
func _fist_on_handle(right: bool, point: Vector3, head: Vector3, right_grip: Transform3D,
		weight: float, from_skeleton: Transform3D, edge := Vector3.ZERO,
		edge_weight := 0.0) -> void:
	var to_skeleton := from_skeleton.affine_inverse()
	var bone := _right_hand if right else _left_hand
	var hand := _frame_of(from_skeleton, bone)
	# The thumb: the right hand's +X, the left's -X.
	var thumb := hand.basis * (Vector3.RIGHT if right else Vector3.LEFT)
	var fist := Basis(Quaternion(thumb.normalized(), head.normalized())) * hand.basis
	if right and edge_weight > 0.0:
		# Turned about the handle so the fingers (the weapon's top: an axe's
		# blade, a halberd's) face `edge`.
		fist = fist.slerp(fist_facing(head, edge, fist), edge_weight)
	var grip_point := right_grip.origin if right else GRIP_FIST
	var target := to_skeleton * (point - fist * grip_point)
	# The elbow out to the chest's own side, down and back.
	var pole := to_skeleton.basis * (_chest_axes(from_skeleton)
			* Vector3(1.0 if right else -1.0, -1.0, -0.5))
	var prefix := "mixamorig_Right" if right else "mixamorig_Left"
	var arm := skeleton.find_bone(prefix + "Arm")
	var fore := skeleton.find_bone(prefix + "ForeArm")
	var shoulder := skeleton.get_bone_global_pose(arm).origin
	var elbow := skeleton.get_bone_global_pose(fore).origin
	var wrist := skeleton.get_bone_global_pose(bone).origin
	var bent := two_bone_elbow(shoulder, target, shoulder.distance_to(elbow),
			elbow.distance_to(wrist), pole)
	_turn_bone(arm, Basis(Quaternion((elbow - shoulder).normalized(),
			(bent - shoulder).normalized())), weight)
	elbow = skeleton.get_bone_global_pose(fore).origin
	wrist = skeleton.get_bone_global_pose(bone).origin
	_turn_bone(fore, Basis(Quaternion((wrist - elbow).normalized(),
			(target - elbow).normalized())), weight)
	# The fist turned round the handle (in skeleton space).
	var now := skeleton.get_bone_global_pose(bone).basis.orthonormalized()
	_turn_bone(bone, to_skeleton.basis.orthonormalized() * fist * now.inverse(), weight)


## A right fist's frame (x the thumb, y the fingers, z out of the palm) with
## its thumb along `head` and its fingers as near `edge` as they can be
## (`fallback`'s when `edge` runs along the handle). Pure.
static func fist_facing(head: Vector3, edge: Vector3, fallback: Basis) -> Basis:
	var x := head.normalized()
	var y := edge - x * edge.dot(x)
	if y.length() < 0.001:
		return fallback
	y = y.normalized()
	return Basis(x, y, x.cross(y))


## How much the left hand is on the handle (0..1, hold_handle): the weapon
## turns to run between the hands by as much.
func handle_weight() -> float:
	return smoothstep(0.0, 1.0, _handle_weight)


## The upper chest's own frame in model space, as it turns with the body: x
## to its right, y up, z ahead (at rest: the model's right, up and front, -Z).
func _chest_axes(from_skeleton: Transform3D) -> Basis:
	var bone := skeleton.find_bone(UPPER_SPINE)
	var now := _frame_of(from_skeleton, bone).basis
	var rest := (from_skeleton.basis * skeleton.get_bone_global_rest(bone).basis).orthonormalized()
	return now * rest.inverse() * Basis(Vector3.RIGHT, Vector3.UP, Vector3.FORWARD)


## A bone's frame in model space (m): `from_skeleton` (the model's and the
## skeleton's transforms) times its global pose, the basis orthonormalized.
func _frame_of(from_skeleton: Transform3D, bone: int) -> Transform3D:
	var t := from_skeleton * skeleton.get_bone_global_pose(bone)
	return Transform3D(t.basis.orthonormalized(), t.origin)


## Where the left fist goes on a two-handed weapon's handle: [the point,
## the unit direction toward the head], in the space of `right_hand` (the
## right hand's frame there): `apart` m from the weapon's grip in the right
## hand (`right_grip`, in the hand's frame) toward its butt (the weapon's +Z).
## Pure.
static func handle_point(right_hand: Transform3D, right_grip: Transform3D, apart: float) -> Array:
	var grip_at := right_hand * right_grip.origin
	var head := (right_hand.basis * -right_grip.basis.z).normalized()
	return [grip_at - head * apart, head]


## Turns a bone (and everything under it) by `turn`, a rotation in skeleton
## space about the bone's own origin, by `weight` (0..1).
func _turn_bone(bone: int, turn: Basis, weight: float) -> void:
	var by := Quaternion.IDENTITY.slerp(turn.get_rotation_quaternion(), clampf(weight, 0.0, 1.0))
	var parent := skeleton.get_bone_parent(bone)
	var parent_basis := (skeleton.get_bone_global_pose(parent).basis.orthonormalized()
			if parent >= 0 else Basis.IDENTITY)
	var global := skeleton.get_bone_global_pose(bone).basis.orthonormalized()
	skeleton.set_bone_pose_rotation(bone,
			(parent_basis.inverse() * Basis(by) * global).get_rotation_quaternion())


## The rotation (same space as `current`) that turns a bone with basis
## `current` so its `up_local` axis points along `up` and its `forward_local`
## axis as near `forward` as it can (perpendicular to up). Pure.
static func upright_turn(current: Basis, up_local: Vector3, forward_local: Vector3,
		up: Vector3, forward: Vector3) -> Basis:
	var from := _frame(current * up_local, current * forward_local)
	var to := _frame(up, forward)
	return to * from.inverse()


## An orthonormal basis with y along `up` and z as near `forward` as it can be.
static func _frame(up: Vector3, forward: Vector3) -> Basis:
	var y := up.normalized()
	var z := forward - y * forward.dot(y)
	if z.length() < 0.0001:
		z = y.cross(Vector3.RIGHT) if absf(y.x) < 0.9 else y.cross(Vector3.UP)
	z = z.normalized()
	return Basis(y.cross(z), y, z)


## Where an elbow goes (two-bone IK) for a hand to reach `target` from a
## `shoulder`, with upper and fore arm lengths `upper` and `fore`: in the
## plane through the shoulder, the target and the `pole` direction, bent
## toward the pole. A target out of reach is reached for in a straight line.
## Pure.
static func two_bone_elbow(shoulder: Vector3, target: Vector3, upper: float, fore: float,
		pole: Vector3) -> Vector3:
	var to_target := target - shoulder
	var reach := clampf(to_target.length(), absf(upper - fore) + 0.0001, upper + fore - 0.0001)
	var along := to_target.normalized() if to_target.length() > 0.0001 else Vector3.DOWN
	var side := pole - along * pole.dot(along)
	if side.length() < 0.0001:
		side = along.cross(Vector3.RIGHT) if absf(along.x) < 0.9 else along.cross(Vector3.UP)
	side = side.normalized()
	var cos_a := clampf((upper * upper + reach * reach - fore * fore) / (2.0 * upper * reach),
			-1.0, 1.0)
	return shoulder + along * upper * cos_a + side * upper * sqrt(1.0 - cos_a * cos_a)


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
	return clip_weight(PlayerAnimation.TWO_HANDED)


## How much the arms show one of `clips` (0..1): the whole body's clip where
## no overlay covers it, plus the upper body's overlay (and the overlay it is
## crossfading out of) by their weights.
func clip_weight(clips: Array[String]) -> float:
	var weight := 0.0
	if clip in clips:
		weight = 1.0 - _upper_weight if _upper_clip != "" else 1.0
	if _upper_clip in clips:
		weight += _upper_weight * _switch
	if _switch < 1.0 and _from_clip in clips:
		weight += _upper_weight * (1.0 - _switch)
	return clampf(weight, 0.0, 1.0)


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


## A held weapon turned (by `weight`, 0..1) so it points along `direction`
## (in its hand's frame) from where it is held, its top kept as near as it can
## be: a stab's blade leading the thrust, a thrown spear's point, Vault's
## plant. Pure.
static func point_toward(held: Transform3D, direction: Vector3, weight: float) -> Transform3D:
	if weight <= 0.0 or direction.length() < 0.001:
		return held
	var pointed := two_hand_aim(held, held.origin + direction.normalized())
	return Transform3D(held.basis.slerp(pointed.basis, clampf(weight, 0.0, 1.0)), held.origin)


## A held weapon (pointing along its -Z) slid `metres` along its length toward
## its butt (+Z): the hand then holds it that much nearer its point. Pure.
static func slide_along(held: Transform3D, metres: float) -> Transform3D:
	return Transform3D(held.basis, held.origin + held.basis.z.normalized() * metres)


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
