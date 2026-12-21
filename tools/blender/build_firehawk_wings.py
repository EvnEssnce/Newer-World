# Builds the firehawk wings (G1w, first version) in Blender from code.
#
#   blender --factory-startup --background --python tools/blender/build_firehawk_wings.py -- [--out DIR] [--render]
#
# What it makes:
#   - FirehawkWingRig: its own armature, reusable on every firehawk. Bones:
#       wing_root                      the attach point on the upper back (deforms nothing)
#       wing_shoulder_L / _R           upper arm, rotates at the shoulder
#       wing_elbow_L / _R              forearm, rotates at the elbow
#       wing_wrist_L / _R              hand (primaries), rotates at the wrist
#     L/R are the character's left/right. Every bone's local Z is the wing's
#     normal (pointing back) at rest, so a local-Z turn raises/lowers a wing in
#     its plane and a local-X turn sweeps it back/forward.
#   - FirehawkWings: low-poly, flat-shaded feather mesh weighted to those bones
#     (4 materials: FirehawkDeep, FirehawkEmber, FirehawkGold, FirehawkDown).
#   - Actions: wings_spread (the rest pose), wings_folded, wings_flap_test.
#   - Mixamo's Y Bot (assets/characters/y_bot/y_bot.fbx) for scale; the rig is
#     bone-parented to mixamorig:Spine2 so it follows the body in Blender.
#
# Output (DIR, default build/firehawk_wings/):
#   firehawk_wings.glb    the rig + mesh + actions only (no Y Bot), in the Y Bot
#                         model's own space (metres, glTF +Z = the model's front,
#                         like Godot's import of y_bot.fbx). In Godot: instance it
#                         under CharacterModel.mount("mixamorig_Spine2") with
#                         rotation.y = PI, as CharacterModel does for the body.
#   firehawk_wings.blend  the whole scene, for Evan to look at and edit.
#   preview_*.png         with --render: workbench renders of each pose.
import bpy
import bmesh
import math
import os
import sys
from mathutils import Matrix, Vector

PROJECT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SPINE = "mixamorig:Spine2"

# Palette (sRGB hex; converted to linear for Blender).
COLORS = {
	"FirehawkDeep": "7a1a12",   # crimson: inner feathers
	"FirehawkEmber": "d9531e",  # ember orange: primaries, coverts
	"FirehawkGold": "f0b13a",   # gold: feather tips
	"FirehawkDown": "4e120d",   # dark red: the leading edge
}
MATERIAL_ORDER = ["FirehawkDeep", "FirehawkEmber", "FirehawkGold", "FirehawkDown"]

# Leading edge at rest, per bone: (out, back, up) in metres from its head.
ROOT_OUT = 0.07       # shoulder head this far out from the spine
ROOT_BACK = 0.03      # root this far behind the back's surface
ROOT_UP = 0.03        # root this far above Spine2's head
ARM = {
	"shoulder": (0.30, 0.08, 0.17),
	"elbow": (0.40, 0.10, 0.05),
	"wrist": (0.44, 0.08, -0.10),
}
FEATHER_THICKNESS = 0.01
ROW_GAP = 0.007       # metres between feather rows, toward the back

# Feather rows: bone, count, root span along the bone (0..1), angle span in the
# wing plane (degrees from "out", negative = down), lengths, width, materials
# (body, tip), row (0 = nearest the body).
ROWS = [
	("wrist", 6, (0.15, 1.0), (-78.0, -12.0), [0.42, 0.48, 0.54, 0.58, 0.60, 0.56], 0.11,
			("FirehawkEmber", "FirehawkGold"), 0),
	("elbow", 6, (0.05, 0.95), (-97.0, -82.0), [0.50, 0.50, 0.49, 0.48, 0.47, 0.46], 0.12,
			("FirehawkDeep", "FirehawkEmber"), 1),
	("shoulder", 3, (0.35, 0.95), (-102.0, -96.0), [0.30, 0.36, 0.42], 0.12,
			("FirehawkDeep", "FirehawkEmber"), 2),
	("elbow", 5, (0.0, 0.9), (-92.0, -80.0), [0.22] * 5, 0.10,
			("FirehawkEmber", "FirehawkGold"), 3),
	("wrist", 4, (0.0, 0.75), (-70.0, -25.0), [0.22, 0.22, 0.21, 0.20], 0.09,
			("FirehawkEmber", "FirehawkGold"), 3),
]

# Poses: bone -> (back sweep, twist, down), degrees. Signs are worked out per
# bone (`_axis_signs`), so the same numbers fold both wings symmetrically:
# down > 0 lowers the bone in the wing's plane, back > 0 swings it backward,
# twist > 0 turns the trailing edge backward.
POSES = {
	"wings_spread": {},
	"wings_folded": {
		"shoulder": (18.0, 10.0, 62.0),
		"elbow": (-25.0, 0.0, -25.0),
		"wrist": (-10.0, 0.0, 30.0),
	},
}
FLAP_KEYS = [  # (frame, shoulder down, elbow down, wrist down)
	(1, 30.0, 5.0, 5.0),
	(7, -10.0, -10.0, 0.0),
	(13, -40.0, 5.0, -10.0),
	(19, -5.0, 10.0, 5.0),
	(25, 30.0, 5.0, 5.0),
]


def args() -> dict:
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	out = {"out": os.path.join(PROJECT, "build", "firehawk_wings"), "render": False,
			"ybot": os.path.join(PROJECT, "assets", "characters", "y_bot", "y_bot.fbx")}
	i = 0
	while i < len(argv):
		if argv[i] == "--out":
			out["out"] = os.path.abspath(argv[i + 1])
			i += 1
		elif argv[i] == "--ybot":
			out["ybot"] = os.path.abspath(argv[i + 1])
			i += 1
		elif argv[i] == "--render":
			out["render"] = True
		i += 1
	return out


def srgb(hex_color: str) -> tuple:
	def lin(c: float) -> float:
		return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
	return tuple(lin(int(hex_color[i:i + 2], 16) / 255.0) for i in (0, 2, 4)) + (1.0,)


def clear_scene() -> None:
	for obj in list(bpy.data.objects):
		bpy.data.objects.remove(obj, do_unlink=True)
	for coll in (bpy.data.meshes, bpy.data.armatures, bpy.data.materials, bpy.data.actions,
			bpy.data.cameras, bpy.data.lights):
		for block in list(coll):
			coll.remove(block)


def import_ybot(path: str):
	before = set(bpy.data.objects)
	try:
		bpy.ops.import_scene.fbx(filepath=path)
	except (AttributeError, RuntimeError, TypeError):
		bpy.ops.wm.fbx_import(filepath=path)
	new = [o for o in bpy.data.objects if o not in before]
	arm = next(o for o in new if o.type == "ARMATURE")
	arm.name = "YBot"
	# The FBX's own take would ride along in the wings' GLB: drop it (rest pose).
	if arm.animation_data:
		arm.animation_data.action = None
	for action in list(bpy.data.actions):
		bpy.data.actions.remove(action)
	for pb in arm.pose.bones:
		pb.matrix_basis = Matrix.Identity(4)
	return arm, [o for o in new if o.type == "MESH"]


def ybot_frame(arm, meshes) -> dict:
	"""Where the wings go: Spine2, the back's surface, and the body's axes."""
	mw = arm.matrix_world
	bones = arm.data.bones

	def at(name: str) -> Vector:
		return mw @ bones[name].head_local

	spine = at(SPINE)
	left = Vector((1.0, 0.0, 0.0))
	if (at("mixamorig:LeftArm") - spine).x < 0.0:
		left = -left
	forward = Vector((0.0, 1.0, 0.0))
	if (at("mixamorig:LeftToeBase") - at("mixamorig:LeftFoot")).y < 0.0:
		forward = -forward
	back = -forward
	depsgraph = bpy.context.evaluated_depsgraph_get()
	back_depth = 0.0
	for mesh_obj in meshes:
		evaluated = mesh_obj.evaluated_get(depsgraph)
		mesh = evaluated.to_mesh()
		for v in mesh.vertices:
			p = evaluated.matrix_world @ v.co
			if abs(p.x - spine.x) < 0.12 and abs(p.z - spine.z) < 0.08:
				back_depth = max(back_depth, (p - spine).dot(back))
		evaluated.to_mesh_clear()
	return {"spine": spine, "left": left, "back": back, "up": Vector((0, 0, 1)),
			"back_depth": back_depth}


def build_rig(frame: dict):
	data = bpy.data.armatures.new("FirehawkWingRig")
	rig = bpy.data.objects.new("FirehawkWingRig", data)
	bpy.context.scene.collection.objects.link(rig)
	rig.show_in_front = True
	data.display_type = "STICK"
	bpy.context.view_layer.objects.active = rig
	bpy.ops.object.mode_set(mode="EDIT")
	back, up = frame["back"], frame["up"]
	root_at = frame["spine"] + back * (frame["back_depth"] + ROOT_BACK) + up * ROOT_UP
	root = data.edit_bones.new("wing_root")
	root.head = root_at
	root.tail = root_at + up * 0.1
	root.align_roll(back)
	chains = {}
	for side, out in (("L", frame["left"]), ("R", -frame["left"])):
		parent = root
		head = root_at + out * ROOT_OUT
		chain = []
		for part in ("shoulder", "elbow", "wrist"):
			o, b, u = ARM[part]
			bone = data.edit_bones.new("wing_%s_%s" % (part, side))
			bone.head = head
			bone.tail = head + out * o + back * b + up * u
			bone.parent = parent
			bone.use_connect = part != "shoulder"
			bone.align_roll(back)
			chain.append((part, bone.head.copy(), bone.tail.copy()))
			parent = bone
			head = bone.tail.copy()
		chains[side] = (out, chain)
	bpy.ops.object.mode_set(mode="OBJECT")
	return rig, chains


def build_mesh(rig, chains, frame: dict):
	mesh = bpy.data.meshes.new("FirehawkWings")
	obj = bpy.data.objects.new("FirehawkWings", mesh)
	bpy.context.scene.collection.objects.link(obj)
	for name in MATERIAL_ORDER:
		mat = bpy.data.materials.new(name)
		color = srgb(COLORS[name])
		mat.diffuse_color = color
		try:
			mat.use_nodes = True
		except AttributeError:
			pass
		if mat.node_tree:
			bsdf = mat.node_tree.nodes.get("Principled BSDF")
			if bsdf:
				bsdf.inputs["Base Color"].default_value = color
				bsdf.inputs["Roughness"].default_value = 0.85
		mesh.materials.append(mat)
	groups = {}
	for bone in rig.data.bones:
		groups[bone.name] = obj.vertex_groups.new(name=bone.name).index
	bm = bmesh.new()
	deform = bm.verts.layers.deform.verify()
	back, up = frame["back"], frame["up"]

	def solid(outline, normal, material, weights) -> None:
		"""A flat polygon given thickness along `normal`, flat shaded."""
		half = normal * (FEATHER_THICKNESS * 0.5)
		front = [bm.verts.new(p - half) for p in outline]
		rear = [bm.verts.new(p + half) for p in outline]
		for v in front + rear:
			for group, w in weights.items():
				v[deform][groups[group]] = w
		faces = [bm.faces.new(front), bm.faces.new(list(reversed(rear)))]
		n = len(outline)
		for i in range(n):
			j = (i + 1) % n
			faces.append(bm.faces.new((front[j], front[i], rear[i], rear[j])))
		for f in faces:
			f.material_index = MATERIAL_ORDER.index(material)
			f.smooth = False

	def feather(root, direction, length, width, row, materials, weights) -> None:
		across = direction.cross(back).normalized()
		base = root + back * (ROW_GAP * row)
		body_shape = [(0.0, -0.35), (0.30, -0.5), (0.70, -0.42), (0.70, 0.38), (0.30, 0.45), (0.0, 0.3)]
		tip_shape = [(0.70, -0.42), (1.0, 0.05), (0.70, 0.38)]

		def pts(shape):
			return [base + direction * (u * length) + across * (v * width) for u, v in shape]

		solid(pts(body_shape), back, materials[0], weights)
		solid(pts(tip_shape), back, materials[1], weights)

	for side, (out, chain) in chains.items():
		segments = {part: (h, t) for part, h, t in chain}
		for bone_part, count, (t0, t1), (a0, a1), lengths, width, materials, row in ROWS:
			head, tail = segments[bone_part]
			for i in range(count):
				f = i / max(count - 1, 1)
				root = head.lerp(tail, t0 + (t1 - t0) * f)
				angle = math.radians(a0 + (a1 - a0) * f)
				direction = (out * math.cos(angle) + up * math.sin(angle)).normalized()
				feather(root, direction, lengths[i], width, row, materials,
						{"wing_%s_%s" % (bone_part, side): 1.0})
		# The leading edge: a tapered four-sided tube along the three bones.
		rings = []
		for k, (part, head, tail) in enumerate(chain):
			bone = "wing_%s_%s" % (part, side)
			if k == 0:
				rings.append((head, 0.035, {bone: 1.0}))
			rings.append((head.lerp(tail, 0.5), 0.032 - 0.008 * k, {bone: 1.0}))
			if k < 2:
				nxt = "wing_%s_%s" % (chain[k + 1][0], side)
				rings.append((tail, 0.028 - 0.008 * k, {bone: 0.5, nxt: 0.5}))
			else:
				rings.append((tail, 0.006, {bone: 1.0}))
		ring_verts = []
		for k, (center, radius, weights) in enumerate(rings):
			ahead = rings[min(k + 1, len(rings) - 1)][0] - rings[max(k - 1, 0)][0]
			ahead.normalize()
			side_a = ahead.cross(back).normalized()
			corners = [center + side_a * radius, center + back * radius,
					center - side_a * radius, center - back * radius]
			verts = [bm.verts.new(c) for c in corners]
			for v in verts:
				for group, w in weights.items():
					v[deform][groups[group]] = w
			ring_verts.append(verts)
		down = MATERIAL_ORDER.index("FirehawkDown")
		for a, b in zip(ring_verts, ring_verts[1:]):
			for i in range(4):
				j = (i + 1) % 4
				face = bm.faces.new((a[i], a[j], b[j], b[i]))
				face.material_index = down
				face.smooth = False
		for cap in (ring_verts[0], list(reversed(ring_verts[-1]))):
			face = bm.faces.new(cap)
			face.material_index = down
			face.smooth = False
	bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
	bm.to_mesh(mesh)
	bm.free()
	obj.parent = rig
	modifier = obj.modifiers.new("Armature", "ARMATURE")
	modifier.object = rig
	return obj


def _axis_signs(pose_bone, back: Vector) -> tuple:
	"""Signs for (local X, local Y, local Z) so that + means back sweep, trailing
	edge back, and down, whichever side the bone is on."""
	m = pose_bone.bone.matrix_local.to_3x3()
	x, y, z = m.col[0], m.col[1], m.col[2]
	step = math.radians(10.0)
	sz = 1.0 if (Matrix.Rotation(step, 3, z) @ y).z < y.z else -1.0
	sx = 1.0 if (Matrix.Rotation(step, 3, x) @ y).dot(back) > y.dot(back) else -1.0
	trailing = Matrix.Rotation(sz * math.radians(90.0), 3, z) @ y
	sy = 1.0 if (Matrix.Rotation(step, 3, y) @ trailing).dot(back) > trailing.dot(back) else -1.0
	return sx, sy, sz


def apply_pose(rig, pose: dict, back: Vector) -> None:
	from mathutils import Euler
	for pb in rig.pose.bones:
		pb.rotation_mode = "QUATERNION"
		pb.rotation_quaternion = (1.0, 0.0, 0.0, 0.0)
		pb.location = (0.0, 0.0, 0.0)
		parts = pb.name.split("_")
		if len(parts) != 3 or parts[1] not in pose:
			continue
		sweep, twist, down = pose[parts[1]]
		sx, sy, sz = _axis_signs(pb, back)
		pb.rotation_quaternion = Euler((math.radians(sx * sweep), math.radians(sy * twist),
				math.radians(sz * down)), "XYZ").to_quaternion()
	bpy.context.view_layer.update()


def key_pose(rig, frame_number: int) -> None:
	for pb in rig.pose.bones:
		pb.keyframe_insert("rotation_quaternion", frame=frame_number)


def build_actions(rig, back: Vector) -> list:
	if rig.animation_data is None:
		rig.animation_data_create()
	actions = []
	for name, pose in POSES.items():
		action = bpy.data.actions.new(name)
		action.use_fake_user = True
		rig.animation_data.action = action
		apply_pose(rig, pose, back)
		key_pose(rig, 1)
		actions.append(action)
	action = bpy.data.actions.new("wings_flap_test")
	action.use_fake_user = True
	rig.animation_data.action = action
	for frame_number, shoulder, elbow, wrist in FLAP_KEYS:
		apply_pose(rig, {"shoulder": (0.0, 0.0, shoulder), "elbow": (0.0, 0.0, elbow),
				"wrist": (0.0, 0.0, wrist)}, back)
		key_pose(rig, frame_number)
	actions.append(action)
	rig.animation_data.action = None
	apply_pose(rig, {}, back)
	return actions


def export_glb(rig, wings, path: str) -> None:
	bpy.ops.object.select_all(action="DESELECT")
	rig.select_set(True)
	wings.select_set(True)
	bpy.context.view_layer.objects.active = rig
	options = dict(filepath=path, export_format="GLB", use_selection=True,
			export_animations=True, export_animation_mode="ACTIONS", export_skins=True,
			export_apply=False, export_yup=True, export_materials="EXPORT")
	try:
		bpy.ops.export_scene.gltf(**options)
	except TypeError:
		bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True)


def attach_to_spine(rig, ybot) -> None:
	keep = rig.matrix_world.copy()
	rig.parent = ybot
	rig.parent_type = "BONE"
	rig.parent_bone = SPINE
	bpy.context.view_layer.update()
	rig.matrix_world = keep


def render_previews(rig, frame: dict, out_dir: str) -> None:
	scene = bpy.context.scene
	scene.render.engine = "BLENDER_WORKBENCH"
	scene.display.shading.light = "STUDIO"
	scene.display.shading.color_type = "MATERIAL"
	scene.render.resolution_x = 900
	scene.render.resolution_y = 900
	cam_data = bpy.data.cameras.new("PreviewCamera")
	cam_data.lens = 50.0
	cam = bpy.data.objects.new("PreviewCamera", cam_data)
	scene.collection.objects.link(cam)
	scene.camera = cam
	target = frame["spine"] + Vector((0, 0, -0.1))
	views = {
		"back": frame["back"] * 4.2,
		"three_quarter": (frame["back"] * 3.0 + frame["left"] * 2.4 + Vector((0, 0, 0.6))),
		"side": frame["left"] * 4.2,
		"front": -frame["back"] * 4.2,
	}
	for pose_name, pose in POSES.items():
		apply_pose(rig, pose, frame["back"])
		for view_name, offset in views.items():
			cam.location = target + offset
			cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
			scene.render.filepath = os.path.join(out_dir, "preview_%s_%s.png" % (pose_name, view_name))
			bpy.ops.render.render(write_still=True)
	apply_pose(rig, {}, frame["back"])
	bpy.data.objects.remove(cam, do_unlink=True)


def main() -> None:
	opts = args()
	os.makedirs(opts["out"], exist_ok=True)
	# Godot must not import the review files until Evan approves them.
	open(os.path.join(opts["out"], ".gdignore"), "a").close()
	clear_scene()
	ybot, ybot_meshes = import_ybot(opts["ybot"])
	frame = ybot_frame(ybot, ybot_meshes)
	rig, chains = build_rig(frame)
	wings = build_mesh(rig, chains, frame)
	actions = build_actions(rig, frame["back"])
	glb = os.path.join(opts["out"], "firehawk_wings.glb")
	export_glb(rig, wings, glb)
	if opts["render"]:
		render_previews(rig, frame, opts["out"])
	attach_to_spine(rig, ybot)
	bpy.ops.wm.save_as_mainfile(filepath=os.path.join(opts["out"], "firehawk_wings.blend"))
	print("[wings] spine2=%s back_depth=%.3f bones=%d verts=%d faces=%d actions=%s glb=%s" % (
			tuple(round(c, 3) for c in frame["spine"]), frame["back_depth"], len(rig.data.bones),
			len(wings.data.vertices), len(wings.data.polygons), [a.name for a in actions], glb))


main()
