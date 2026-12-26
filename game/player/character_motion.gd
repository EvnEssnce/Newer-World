extends RefCounted
## Presentation only, on the shared Fighter and male Ranger rig. All windows
## below use source frames at 30 Hz, independent of render or simulation rate.
var rig: Skeleton3D
var fix: RefCounted
var ranger_pose: RefCounted
var wing: MeshInstance3D
var variant_index: int  # 0 male Fighter, 1 female Fighter, 2 male Ranger
var prev := {}
var span: float
var stride_basis: Basis
var sword_equipped := false
var sword_grip := CharacterModel.grip(CharacterModel.Grip.HILT, true)
var shield_grip := CharacterModel.grip(CharacterModel.Grip.SHIELD, false)
var bow_grip: Transform3D
var tuck := 0.0
var _clip := ""
var _weapon := ""
var _allow_stride := false
var _firing := false
var _elapsed := 0.0
var _duration := 0.0
var _offsets := {}
var _from := {}
var _start_tuck := 0.0
var _last_arms := {}
const ARMS := [13, 14, 15, 16, 36, 37, 38, 39]


func _init(skeleton: Skeleton3D, driver: RefCounted, ranger: RefCounted, mesh: MeshInstance3D, index: int):
	rig = skeleton
	fix = driver
	ranger_pose = ranger
	wing = mesh
	variant_index = index


func restore() -> void:
	for bone in prev:
		rig.set_bone_pose(bone, prev[bone])
	prev.clear()


func capture_stride() -> void:
	stride_basis = (rig.get_bone_global_pose(12).basis * rig.get_bone_global_rest(12).basis.inverse()).orthonormalized()


func refresh() -> void:
	for h in 6:
		wing.set_blend_shape_value(2 + h, maxf(0.0, 1.0 - absf(tuck - h - 1.0)))


# Blend only our local corrections. The underlying animation and the Ranger
# pose driver already crossfade independently. Preserve the actual hand grip
# through hip lift, arm IK and crossfades, including interrupted rolls.
func apply(clip: String, t: float, length: float, w: float, delta: float, blend: float,
		weapon: String, allow_stride: bool) -> void:
	# A weapon or stance can change while the same locomotion clip keeps running.
	var firing: bool = ranger_pose != null and ranger_pose.firing
	var stance_changed := weapon != _weapon or allow_stride != _allow_stride or firing != _firing
	var same_clip := clip == _clip
	if not same_clip or stance_changed:
		var swap := same_clip and weapon != _weapon and not ranger_pose
		_weapon = weapon
		_allow_stride = allow_stride
		_firing = firing
		_duration = blend if _clip != "" else 0.0
		_elapsed = 0.0
		_clip = clip
		_from = _offsets
		if swap:
			# A running arm swings quickly even before the shield correction.
			# Rebase the last visible arm pose on this frame's moving clip.
			for bone in _last_arms:
				_from[bone] = rig.get_bone_pose(bone).affine_inverse() * _last_arms[bone]
		_start_tuck = tuck
	# The measured delta precedes a new stance. Begin on the last correction.
	if not (same_clip and stance_changed):
		_elapsed += delta
	if blend <= 0.0:
		_duration = 0.0
	span = maxf(length, 0.001)
	sword_equipped = weapon == "sword_shield" and allow_stride
	var held: Node3D = ranger_pose.carried_item if ranger_pose else null
	var hand := 16 if ranger_pose and ranger_pose.active == "longbow" else 39
	if held:
		bow_grip = rig.get_bone_global_pose(hand).affine_inverse() * held.transform
	var old_tuck := tuck
	refine(clip, t, w, 0 if held and hand == 16 else -1)
	if ranger_pose and allow_stride and held and not ranger_pose.special and clip in ["run", "run_back", "run_strafe_left", "run_strafe_right", "strafe_left", "strafe_right"]:
		follow(clip, t)
	var weight := smoothstep(0.0, _duration, _elapsed) if _elapsed < _duration else 1.0
	if weight < 1.0:
		for bone in _from:
			remember(bone)
		tuck = lerpf(_start_tuck, tuck, weight)
	else:
		_from = {}
	_offsets = {}
	for bone in prev:
		var base: Transform3D = prev[bone]
		var offset := base.affine_inverse() * rig.get_bone_pose(bone)
		if weight < 1.0:
			var start: Transform3D = _from.get(bone, Transform3D.IDENTITY)
			offset = start.interpolate_with(offset, weight)
			rig.set_bone_pose(bone, base * offset)
		_offsets[bone] = offset
	if held:
		held.transform = rig.get_bone_global_pose(hand) * bow_grip
	if not ranger_pose:
		for bone in ARMS:
			_last_arms[bone] = rig.get_bone_pose(bone)
	if old_tuck != tuck:
		refresh()


func remember(i: int) -> void:
	if not prev.has(i):
		prev[i] = rig.get_bone_pose(i)


func turn(i: int, rot: Basis) -> void:
	remember(i)
	fix.orient(i, rot)


func arm(i: int, goal: Vector3, pole: Vector3) -> void:
	var a = rig.get_bone_global_pose(i)
	var b = rig.get_bone_global_pose(i+1)
	var hand = rig.get_bone_global_pose(i+2)
	var v = b.origin-a.origin
	var u = hand.origin-b.origin
	var d = goal-a.origin
	var dist = clampf(d.length(), .08, u.length()+v.length()-.002)
	var n = d.normalized()
	var mid = (v.length_squared()-u.length_squared()+dist*dist)/(2.*dist)
	var elbow = n*mid+pole.slide(n).normalized()*sqrt(maxf(0., v.length_squared()-mid*mid))
	turn(i, Basis(Quaternion(v.normalized(), elbow.normalized()))*a.basis)
	turn(i+1, Basis(Quaternion(u.normalized(), (dist*n-elbow).normalized()))*b.basis)


func window(x: float, a: float, b: float, d: float, e: float) -> float:
	return smoothstep(a, b, x)*(1.-smoothstep(d, e, x))


func carry(grip: Transform3D, i: int, target: Vector3, ori: Basis, pole: Vector3, mix: float) -> void:
	if mix<.00001:
		return
	var h = rig.get_bone_global_pose(i)
	var aim = ori*grip.basis.inverse()
	var wrist = target-aim*grip.origin
	var upper = rig.get_bone_global_pose(i-2)
	var lower = rig.get_bone_global_pose(i-1)
	var original = (lower.origin-upper.origin).slide((h.origin-upper.origin).normalized()).normalized()
	arm(i-2, h.origin.lerp(wrist, mix), original.lerp(pole, mix))
	turn(i, h.basis.orthonormalized().slerp(aim.orthonormalized(), mix))


func refine(clip: String, t: float, w: float, gear: int) -> void:
	var x = t*30.
	var roll = clip == "roll"
	var fold = 1.-smoothstep(0., 1., w)
	var root_tuck = window(x, 10., 24., 43., 57.) if roll else 0.
	tuck = 6.*window(x, 9., 29., 44., 59.) if roll else 0.
	var shield = variant_index != 2
	var incline = window(x, 27., 34., 40., 48.) if roll else 0.
	if incline>0.:
		remember(1)
		var h = rig.get_bone_global_pose(1)
		var padding = [.277, .297, .245][variant_index]+[.049, .064, .026][variant_index]*smoothstep(34., 39., x)
		var delta = Vector3.UP*(padding*incline+(.038*window(x, 23., 27., 29., 32.) if shield else 0.))
		h.origin += delta
		rig.set_bone_global_pose(1, h)

	var chest = rig.get_bone_global_pose(12)
	var C = (chest.basis*rig.get_bone_global_rest(12).basis.inverse()).orthonormalized()
	var U = Vector3.UP
	var X = Vector3.RIGHT
	var F = Vector3.BACK
	for b in fix.roots:
		if not shield and not roll and clip not in ["run", "run_back", "run_strafe_left", "run_strafe_right", "strafe_left", "strafe_right", "walk"]:
			continue
		remember(b)
		var tr = rig.get_bone_global_pose(b)
		var rest = rig.get_bone_global_rest(b)
		var axis = (tr.basis*rest.basis.inverse()).orthonormalized()
		var pitch = clampf(C.y.z, 0., 1.)
		if shield:
			var gather = (1.-smoothstep(0., .48, absf(C.y.x))*.30) if clip in ["idle", "run", "walk"] else 0.
			var transverse = clip in ["run_back", "run_strafe_left"]
			tr.origin += (C.z*(.025 if transverse else .074+.048*gather)+C.y*.024*gather)*fold
			tr.basis = Basis(axis.x, -(.018 if transverse else .065+.17*pitch+.05*gather)*fold*(1.-root_tuck))*tr.basis
		elif not roll:
			var gait = stride_basis
			var strength = .48 if clip == "walk" else 1.
			# Transfer the source stride to the mantle in the solved chest frame.
			var sway = clampf(gait.x.z, -.45, .45)
			var bob = clampf(gait.y.z-.65, -.24, .24)
			var stride = t/span*TAU
			var pulse = sin(2.*stride-.75)
			var side = 1. if b == fix.roots[0] else -1.
			var trailing = .24 if clip in ["run", "run_back"] else .105
			var clearance = window(x, 11., 15., 18., 21.) if clip == "run" else 0.
			var pass_leg = .221*window(x, 2., 6., 11., 16.) if clip == "run_strafe_right" else 0.
			if clip == "strafe_left":
				pass_leg = .144*window(x, 7., 11., 18., 23.)
			var trail = Basis(U, -sway*.68)*Basis(X, trailing+bob*.52+.075*pulse+.119*clearance)*Basis(F, gait.x.y*.65+.046*sin(stride-.4)+side*(.083+.05*pulse+.056*clearance))
			tr.basis = Basis(X, pass_leg*fold)*C*Basis.IDENTITY.slerp(trail, strength*fold)*C.inverse()*tr.basis
		if root_tuck>0.:
			var anchor = chest.origin+C*(rest.origin-rig.get_bone_global_rest(12).origin+Vector3(0., 0., -.014))
			tr.origin = tr.origin.lerp(anchor, root_tuck)
			var R = C*Basis(X, -.22)*rest.basis
			tr.basis = tr.basis.orthonormalized().slerp(R.orthonormalized(), root_tuck)
			var pitch_tuck = -.21*window(x, 31., 36., 39., 42.)+.14*window(x, 39., 43., 45., 53.)
			var bank = (.17 if variant_index == 2 else .055)*window(x, 34., 38., 43., 50.)
			tr.basis = tr.basis*rest.basis.inverse()*Basis(X, pitch_tuck)*Basis(F, bank)*rest.basis
		rig.set_bone_global_pose(b, tr)
	if shield and not sword_equipped:
		return
	if roll:
		var p = window(x, 10., 21., 48., 56.)
		var l = rig.get_bone_global_pose(14).origin
		var right = rig.get_bone_global_pose(37).origin
		var b = Vector3(minf(right.x-.20, chest.origin.x-.36), maxf(.35, right.y-.14), right.z+.23)
		var guard = window(x, 21., 29., 48., 56.)
		var clear_knee = window(x, 24., 29., 32., 35.)
		var brace = l+C.z*(.36+.065*clear_knee)+C.x*(.104+.165*guard)+C.y*(.29*guard-.07+.05*clear_knee)
		var plate = C*Basis(U, .48+.32*guard)*Basis(X, -.82*clear_knee)
		var edge = .32*abs(plate.x.y)+.40*abs(plate.y.y)+maxf(.0, .132*plate.z.y)
		brace.y = maxf(brace.y, edge+.047)
		if shield:
			carry(shield_grip, 16, brace, plate, C.x-C.y, p)
			carry(sword_grip, 39, b, Basis(X, -.19*sin((x-26.)*.19))*Basis(-X, U, -F), -X-U*.4, window(x, 2., 10., 56., 68.))
		elif gear == 0:
			var axis = -X
			var bow = Basis(U, .24*sin((x-28.)*.17))*Basis(F, .16*cos((x-36.)*.21))*Basis(-U, axis, -F)
			var hold = l+C.z*.39+C.x*.075+C.y*.113*guard
			hold.y = maxf(.26, hold.y)
			carry(bow_grip, 16, hold, bow, C.x-C.y, p)
	elif shield and clip == "run":
		var h = rig.get_bone_global_pose(16)*shield_grip
		var effort = .62+.38*cos(TAU*(t/.7-.125))
		carry(shield_grip, 16, h.origin+C.z*.19+C.x*.08, h.basis, C.x-C.y, effort)
	elif shield and clip in ["attack_heavy", "attack_light"]:
		var heavy = clip == "attack_heavy"
		var alpha = window(x, 3., 11., 50., 62.) if heavy else window(x, 8., 15., 22., 30.)
		var goal = rig.get_bone_global_pose(14).origin+C*(X*.24+F*.28-U*.19)
		goal.y = maxf(.54, goal.y)
		carry(shield_grip, 16, goal, C*Basis(-F, U, X)*Basis(U, -.42), C*(X-U), alpha)
		if not heavy:
			var p = window(x, 10., 14., 25., 31.)
			var h = rig.get_bone_global_pose(39)*sword_grip
			var axis = (-h.basis.z+(-C.x*.97+C.z*.54)*smoothstep(17., 21., x)+C.x*.38*window(x, 10., 14., 15., 17.)).normalized()
			var ori = Basis(Quaternion(-h.basis.z.normalized(), axis))*h.basis
			carry(sword_grip, 39, h.origin+C.z*.26-C.x*.18, ori, -C.x-C.y, p)
		else:
			var h = rig.get_bone_global_pose(39)*sword_grip
			var wind = window(x, 10., 15., 16., 21.)
			carry(sword_grip, 39, h.origin+U*.125-C.x*.09*wind, h.basis, -C.x-C.y, wind+window(x, 38., 43., 49., 54.))
	elif not shield and gear == 0 and clip == "stagger":
		var obj = bow_grip
		carry(obj, 16, (rig.get_bone_global_pose(16)*obj).origin+U*.12, (rig.get_bone_global_pose(16)*obj).basis, X-U, window(x, 6., 13., 19., 26.))


func follow(clip: String, t: float) -> void:
	var phase = t*TAU/span
	var lateral = "strafe" in clip
	var side = -1. if "right" in clip else 1.
	var slow = clip.begins_with("strafe")
	var gain = (.57 if slow else 1.)*(.33 if ranger_pose.firing else 1.)
	var cross = sin(phase-.32)*side
	var foot = sin(phase*2.-.48)
	var lean = (.128 if clip == "run" else (-.058 if clip == "run_back" else .046))+.038*foot
	var yaw = .169*cross+.076*stride_basis.x.z
	var bank = (.113*side if lateral else 0.)+.064*cos(phase-.21)*side
	var R = Basis(Vector3.UP, yaw*gain)*Basis(Vector3.BACK, bank*gain)*Basis(Vector3.RIGHT, lean*gain)


	var held = []
	for b in fix.roots:held.append(rig.get_bone_global_pose(b))
	for i in [10, 11, 12]:
		turn(i, Basis.IDENTITY.slerp(R, .333333)*rig.get_bone_global_pose(i).basis)
	# Counter-rotate the neck to stabilize the gaze.
	turn(32, R.inverse().slerp(Basis.IDENTITY, .18)*rig.get_bone_global_pose(32).basis)
	# Let the shoulders carry the weapon, keeping the grip and string hand together.

	if not ranger_pose.firing and ranger_pose.active == "longbow":
		# Drop into a travelling guard. Rotate both grips together and let elbows absorb the stride.
		var left = rig.get_bone_global_pose(16)

		var swing = sin(phase+.46)
		var cant = -.21+.095*swing
		var rot = Basis(Vector3.UP, -.088*cross)*Basis(Vector3.BACK, cant)*Basis(Vector3.RIGHT, .04+.06*cos(phase*2.))
		var offset = Vector3(.068+.048*swing, -.094+.047*sin(phase*2.-1.), -.095+.054*cross)*gain
		if lateral:
			offset.z += .068*gain
		var motion = Transform3D(rot, left.origin+offset-rot*left.origin)
		# Limit the shared offset if either hand would exceed arm length.
		var ratio = 1.
		for j in [14, 37]:
			var anchor = rig.get_bone_global_pose(j).origin
			var point = rig.get_bone_global_pose(j+2).origin
			var reach = rig.get_bone_pose_position(j+1).length()+rig.get_bone_pose_position(j+2).length()-.003
			var d = point-anchor
			var step = motion*point-point
			if (d+step).length()>reach and step.length_squared()>.000001:
				var dot = d.dot(step)
				ratio = minf(ratio, clampf((-dot+sqrt(maxf(0., dot*dot-step.length_squared()*(d.length_squared()-reach*reach))))/step.length_squared(), 0., 1.))
		var tilt = Basis.IDENTITY.slerp(rot, ratio)
		motion = Transform3D(tilt, left.origin+offset*ratio-tilt*left.origin)
		for j in [14, 37]:
			var wrist = rig.get_bone_global_pose(j+2)
			var pole = Vector3(.72 if j == 14 else -1., -1.+.15*cross, -.68)
			arm(j, motion*wrist.origin, pole)
			turn(j+2, tilt*wrist.basis)


	for i in 2:
		var b = fix.roots[i]
		remember(b)
		rig.set_bone_global_pose(b, held[i])
