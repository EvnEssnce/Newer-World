extends RefCounted
## Fighter v1.4. Solve after CharacterMotion, before Player samples the hands.
## Skeleton space faces +Z. All grip and clearance offsets are in metres.
## The two Fighter skins use the same Mixamo indices as CharacterMotion.
const MODELS = ["sword_shield", "spear", "dual_axes"]
var rig: Skeleton3D
var timing: PlayerAnimation.Timing
var phase := 0.0
var poke := -1.0
var grip_right := Transform3D.IDENTITY
var _guard_time := 0.0
var _previous := {}
var _from := {}
var _stance := ""
var _elapsed := 0.0
var _duration := 0.0


func _init(skeleton: Skeleton3D):
	rig = skeleton
	timing = PlayerAnimation.tuned()


## Negative X pitch tips the head toward gameplay forward (-Z). Subtract
## the clip lean during the dive and unwind it at the end of recovery.
func dive_pitch(ability: AbilityParams, tick: float, progress: float) -> float:
	var t = PlayerAnimation.dash_phase(ability, tick)
	var tilt = smoothstep(.14, .48, t) * (1. - smoothstep(.70, 1., t))
	var axis = (
		rig.basis * (rig.get_bone_global_pose(33).origin - rig.get_bone_global_pose(1).origin)
	)
	var lean = atan2(axis.z, axis.y)
	return (
		(lean - deg_to_rad(129.)) * tilt
		+ lean * smoothstep(.88, 1., t) * smoothstep(.6, .86, progress)
	)


static func progress(attack: AttackParams, tick: float) -> float:
	return clampf(tick / maxf(1., attack.total_ticks() - 2.), 0., 1.) if attack else 0.


func apply(
	b: CharacterModel,
	model: String,
	action: String,
	attack: AttackParams,
	tick: float,
	roll: float,
	elapsed_poke: float,
	world: Transform3D,
	vertical_speed: float,
	blend: float
):
	var family = MODELS.find(model)
	var delta = b._delta
	phase = progress(attack, tick)
	poke = elapsed_poke
	if family < 0 or action == "skip":
		_previous.clear()
		_from.clear()
		_guard_time = 0.
		_stance = ""
		return
	var guarding = family == 1 and action == "guard"
	_guard_time = _guard_time + delta if guarding else 0.
	if guarding:
		phase = clampf(_guard_time, 0., 1.)
		if PlayerAnimation.poke_time(poke, timing) >= 0.:
			action = "line_poke"
	elif roll >= 0.:
		phase = roll
		action = "roll"
	# Rebase on the last displayed arms when changing weapons or leaving
	# guard. CharacterMotion.restore removes these adjustments before sampling.
	var stance = model + ("_guard" if guarding else "")
	if stance != _stance:
		_from = _previous.duplicate()
		_elapsed = 0.
		_duration = blend
		_stance = stance
	else:
		_elapsed += delta
	grip_right = _solve(b, world, family, action, attack, tick, vertical_speed)
	if _elapsed >= _duration or blend <= 0.:
		_from.clear()
	for bone in [14, 15, 16, 37, 38, 39]:
		if _from.has(bone):
			b._motion.remember(bone)
			var start: Transform3D = _from[bone]
			rig.set_bone_pose(
				bone,
				start.interpolate_with(rig.get_bone_pose(bone), smoothstep(0., _duration, _elapsed))
			)
		_previous[bone] = rig.get_bone_pose(bone)


## Shield clearance, separated hatchet arcs, spear support and floor clearance.
func _adjust(b, world, f, id, grip, shield, off):
	var s = rig
	var motion = b._motion
	var chest = s.get_bone_global_pose(12)
	var body = (chest.basis * s.get_bone_global_rest(12).basis.inverse()).orthonormalized()
	var side = body.x
	var front = body.z
	var up = body.y
	var vertical = world.basis.inverse() * Vector3.UP
	var left = s.get_bone_global_pose(16) * off
	var right = s.get_bone_global_pose(39) * grip
	var rapid = id in ["light", "rising_cut", "whirlwind_edge"]
	var sweep_weight = motion.window(phase, 0., .16, .87, 1.) if rapid and f == 0 else 0.
	var dive = motion.window(phase, 0., .15, .82, 1.) if f == 1 and id == "diving_strike" else 0.
	var roll = motion.window(phase, 0., .13, .7, 1.) if f == 2 and id == "roll" else 0.
	var spread = clampf((.38 - (left.origin - right.origin).dot(side)) * .52, 0., .23)
	for j in 1 if f == 1 else 2:
		var bone = 39 if j == 0 else 16
		var signum = -1. if j == 0 else 1.
		var out = side * signum
		var handle = grip if j == 0 else (shield if f == 0 else off)
		var original = handle.origin
		var pose = s.get_bone_global_pose(bone) * handle
		pose.basis = pose.basis.orthonormalized()
		var pos = pose.origin
		var axis = -pose.basis.z
		var local = pos - chest.origin
		var rear = clampf(.22 - local.dot(front), 0., .37)
		var goal = pos
		var facing = pose.basis
		var shoulder = s.get_bone_global_pose(bone - 2).origin
		var reach = (s.get_bone_global_pose(bone).origin - shoulder).normalized()
		var pole = (
			(s.get_bone_global_pose(bone - 1).origin - shoulder).slide(reach).normalized()
			+ (out - up * .72) * .26
		)
		if f == 0 and j == 1:
			var tuck = 1. - smoothstep(.14, .45, local.dot(front))
			goal += front * rear * 1.28 + out * clampf(.34 - local.dot(out), 0., .24)
			var cover = body * Basis(Vector3.UP, .62) * Basis(Vector3.RIGHT, -.18)
			facing = facing.slerp(cover, .64 * tuck)
			goal = goal.lerp(chest.origin + front * .31 + side * .61 - up * .08, sweep_weight * .80)
			facing = facing.slerp(cover, sweep_weight * .84)
		else:
			var push = clampf(.22 - local.dot(out), 0., .2)
			if f == 2:
				goal += out * maxf(spread, push * .67) + front * rear * 1.06
				axis = (
					(
						axis
						+ out * (.13 + spread * 1.4)
						+ front * maxf(0., -.32 - axis.dot(front)) * .75
					)
					. normalized()
				)
			elif f == 0:
				goal += front * rear * .64 + out * push * .68
				axis = (
					(axis + front * maxf(0., .12 - axis.dot(front)) * .84 + out * .10).normalized()
				)
			else:
				goal += out * (.05 + push * .43) + front * rear * .7
				var sweep = 1. - smoothstep(.2, .67, absf(axis.dot(front)))
				goal += front * .12 * sweep
				var away = axis.dot(out)
				axis = (
					(
						axis
						+ out * .18 * maxf(0., -away)
						+ front * .22 * sweep
						- side * .14 * maxf(0., axis.dot(front))
					)
					. normalized()
				)
			if f == 0:
				var plate = s.get_bone_global_pose(16) * shield
				var near_plate = goal + axis * clampf((plate.origin - goal).dot(axis), 0., 1.03)
				var sep = clampf(.49 - near_plate.distance_to(plate.origin), 0., .29)
				goal += out * sep * .6
				axis = (axis + out * sep * 1.22).normalized()
			if f == 1:
				goal += out * .18 * maxf(0., -axis.dot(up))
				goal += front * .12 + out * .055
			if f == 1 and id == "vault":
				var plant = smoothstep(.70, .98, -axis.dot(vertical))
				axis = (axis + Vector3.RIGHT * .35 * plant).normalized()
				goal += Vector3.LEFT * .08 * plant
			if dive > 0.:
				var plunge = motion.window(phase, .18, .42, .63, .82)
				goal = goal.lerp(
					chest.origin + out * .52 + front * .42 + up * (.09 - .28 * plunge), dive
				)
				axis = (
					axis
					. lerp(
						(
							(front * .8 - out * .49 - up * .38 - vertical * (.33 + plunge * .52))
							. normalized()
						),
						dive
					)
					. normalized()
				)
				var land = motion.window(phase, .11, .25, .80, .97)
				var toward = world.basis.inverse() * Vector3.BACK
				var launch = s.get_bone_global_pose(37).origin
				var drop = motion.window(phase, .11, .26, .42, .58)
				goal = goal.lerp(
					(
						launch
						+ toward * (.49 - .15 * drop)
						+ Vector3.LEFT * .27
						- vertical * (.19 + .14 * drop)
					),
					land
				)
				axis = (
					axis
					. lerp(
						(toward + Vector3.LEFT * .12 - vertical * (.15 + .64 * drop)).normalized(),
						land
					)
					. normalized()
				)
			if f == 2 and id == "diving_strike":
				var fold = motion.window(phase, .03, .16, .32, .49)
				goal = goal.lerp(chest.origin + out * .4 + front * .42 + up * .14, fold)
				axis = (
					axis.lerp((front * .55 + out * .26 + up * .81).normalized(), fold).normalized()
				)
			if roll > 0.:
				goal = goal.lerp(chest.origin + out * .38 + front * .32 - up * .16, roll * .76)
				axis = (
					axis
					. lerp((out * .76 + front * .44 - up * .6).normalized(), roll * .87)
					. normalized()
				)
			if sweep_weight > 0.:
				goal += front * .16 * sweep_weight
				axis = (axis + out * .27 * sweep_weight).normalized()
			var head = s.get_bone_global_pose(33).origin + up * .11 + front * .04
			var near = (
				goal
				+ (
					axis
					* clampf(
						(head - goal).dot(axis), -.16 if f != 1 else -.68, [1.04, 2.04, .53][f]
					)
				)
			)
			var clearance = (near - head).length()
			var radius = .24 if f != 2 else .32
			var deflect = maxf(0., radius - clearance)
			goal += (near - head).normalized() * deflect * .8 + out * deflect * .35
			var height = (world * goal).y
			if f == 1:
				var lift = maxf(0., .33 - height)
				goal += vertical * lift
				height += lift
			var length = [1.05, 2.06, .54][f]
			var margin = [.075, .08, .2][f]
			var dy = axis.dot(vertical)
			var safe = clampf((margin - height) / length, -1., .85)
			if f == 1 and dy < -.15:
				var shift = clampf(length - (height - margin) / (-dy), 0., 1.14)
				handle = CharacterModel.slide_along(handle, shift)
				grip = handle
				safe = clampf((margin - height) / (length - shift), -1., .85)
			if dy < safe:
				var lateral = axis.slide(vertical)
				if lateral.length() < .01:
					lateral = Vector3.BACK.slide(vertical)
				axis = lateral.normalized() * sqrt(1. - safe * safe) + vertical * safe
			facing = CharacterModel.point_toward(pose, axis, 1.).basis
			if dive > 0.:
				facing = (
					facing * Basis(Vector3.BACK, 1.86 * motion.window(phase, .0, .13, .48, .61))
				)
		var hand_goal = goal + facing * (handle.origin - original)
		motion.carry(handle, bone, hand_goal, facing, pole, 1.)
		if f == 0 and j == 1:
			var frame = world * s.get_bone_global_pose(bone) * handle
			var edge = (
				.24 * absf(frame.basis.x.y)
				+ .42 * absf(frame.basis.y.y)
				+ .14 * absf(frame.basis.z.y)
			)
			if frame.origin.y < edge:
				motion.carry(
					handle, bone, goal + vertical * (edge - frame.origin.y + .03), facing, pole, 1.
				)
		else:
			if f == 1:
				var long_reach = (
					smoothstep(.35, .82, axis.dot(front))
					* (1. - smoothstep(.25, .72, absf(axis.dot(vertical))))
				)
				grip = CharacterModel.slide_along(
					grip,
					(
						-.34 * lerpf(long_reach, 1., dive)
						+ .24 * dive
						- .24 * motion.window(phase, .01, .15, .48, .61)
					)
				)
				handle = grip
			var after = s.get_bone_global_pose(bone) * handle
			var h = (world * after.origin).y
			var rise = (world.basis * after.basis.z).y
			if f == 1:
				var error = maxf(2.055 * rise, .70 * -rise) + .025 - h
				if error > 0. and absf(rise) > .24:
					grip = CharacterModel.slide_along(grip, error / rise)
			elif f == 2:
				var limit = (
					h - maxf(.54 * rise, -.18 * rise) - .17 * absf((world.basis * after.basis.y).y)
				)
				if limit < .01:
					motion.carry(
						handle,
						bone,
						after.origin + vertical * (.015 - limit),
						after.basis,
						pole,
						1.
					)
	if f == 1:
		var weight = b.two_hand_weight()
		var shaft = s.get_bone_global_pose(39) * grip
		var palm = s.get_bone_global_pose(16) * off
		var along = clampf((palm.origin - shaft.origin).dot(-shaft.basis.z), -.41, 1.51)
		var support = shaft.origin - shaft.basis.z * along
		var reach = 1. - smoothstep(.20, .52, palm.origin.distance_to(support))
		motion.carry(off, 16, support, palm.basis, side - up, weight * reach)
	return grip


## Two-hand brace. Fit the rear grip, reach for the shaft, then aim it through the actual support palm.
func _brace(b, id, grip, off, at, a):
	var s = rig
	var m = b._motion
	var chest = s.get_bone_global_pose(12).origin
	var d = phase
	var hold = id in ["guard", "line_poke"]
	var burst = id == "perforate"
	var strength = m.window(d, 0., .14, .82, 1.)
	if hold:
		strength = 1. if id == "line_poke" else smoothstep(0., .25, d)
	var power = m.window(d, .16, .41, .58, .84)
	if burst:
		var beat = (at - a.windup_ticks) / a.window_interval_ticks
		var nearest = clampf(roundf(beat), 0., a.windows - 1.)
		power = 1. - smoothstep(.04, .5, absf(beat - nearest))
		strength = m.window(d, 0., .10, .8, 1.)
	if hold:
		power = (
			m.window(
				poke,
				0.,
				timing.poke_times.x,
				timing.poke_times.x + timing.poke_times.y,
				timing.poke_times.x + timing.poke_times.y + timing.poke_times.z
			)
			if poke >= 0
			else 0.
		)
	var center = Vector3(0, chest.y, 0)
	var aim = Vector3(.46, .21, .9).normalized() if hold else Vector3(.36, .015, 1).normalized()
	var rear = center + Vector3(-.29, -.23, .27)
	var travel = .29 if burst else (.28 if hold else .37)
	rear += Vector3(.11, .11, travel) * power
	if not hold:
		rear.y += .07
	if burst:
		var pivot = s.get_bone_global_pose(37).origin
		rear = pivot + Vector3(.06 + .09 * power, -.14 + .035 * power, .19 + .32 * power)
		aim = Vector3(.16, 0., 1.).normalized()
	var lead = rear + aim * (.41 - .12 * power)
	var upper = s.get_bone_global_pose(14).origin
	var front_dir = lead - upper
	lead = upper + front_dir.limit_length(.535)
	aim = (lead - rear).normalized()
	var shaft = Basis.looking_at(aim, Vector3.UP) * Basis(Vector3.BACK, .20)
	m.carry(grip, 39, rear, shaft, Vector3(-1, -.85, -.42), strength)
	var g = s.get_bone_global_pose(39) * grip
	var direction = -g.basis.z.normalized()
	var t = clampf((lead - g.origin).dot(direction), .22, .52)
	var target = g.origin + direction * t
	var over = Basis.looking_at(direction, Vector3.UP) * Basis(Vector3.BACK, -.64)
	m.carry(off, 16, target, over, Vector3(.9, -1, -.3), strength)
	var p = s.get_bone_global_pose(16) * off
	if strength > .0:
		var desired = (p.origin - g.origin).normalized()
		var point = CharacterModel.point_toward(g.orthonormalized(), desired, strength)
		m.carry(grip, 39, g.origin, point.basis, Vector3(-1, -.85, -.42), strength)


func _solve(b: CharacterModel, world: Transform3D, f, id, a, at, vy):
	var s = rig
	var r = s.get_bone_global_pose(39)
	var l = s.get_bone_global_pose(16)
	var grip = CharacterModel.grip(CharacterModel.Grip.HILT, true)
	var off = CharacterModel.grip(CharacterModel.Grip.HILT, false)
	var shield = CharacterModel.grip(CharacterModel.Grip.SHIELD, false)
	if f == 1:
		var both = b.two_hand_weight()
		var aimed = CharacterModel.two_hand_aim(grip, r.affine_inverse() * l.origin)
		grip.basis = grip.basis.slerp(aimed.basis, both)
		grip = CharacterModel.slide_along(
			grip, timing.spear_guard_slide * b.clip_weight([PlayerAnimation.BLOCK_SPEAR])
		)
	if f != 2:
		var local = r.basis.inverse()
		grip = CharacterModel.point_toward(
			grip, local * Vector3.BACK, b.clip_weight(PlayerAnimation.LEVEL_THRUSTS)
		)
		if f == 1:
			var pitch = deg_to_rad(timing.throw_spear_pitch)
			grip = CharacterModel.point_toward(
				grip,
				local * Vector3(0, sin(pitch), cos(pitch)),
				b.clip_weight([PlayerAnimation.THROW])
			)
			grip = CharacterModel.point_toward(
				grip, local * Vector3.DOWN, Player._vault_plant(a, id, at, vy)
			)
	if f == 1 and id in ["guard", "lunge", "skewer", "line_poke", "perforate"]:
		grip = CharacterModel.grip(CharacterModel.Grip.HILT, true)
		_brace(b, id, grip, off, at, a)
		if id == "perforate":
			grip = CharacterModel.slide_along(
				grip, -.27 * b._motion.window(phase, .0, .10, .88, 1.)
			)
	else:
		grip = _adjust(b, world, f, id, grip, shield, off)
	return grip
