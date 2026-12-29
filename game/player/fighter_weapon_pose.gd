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
var _last_action := ""
var _shaft_slide := 0.0
var _last_shaft := Basis.IDENTITY
var _from_grip := Transform3D.IDENTITY
var _blend_grip := false
var _dive_pose := Vector2.ZERO
var _dive_return := 0.0
var _wrists := {}
var _hand_positions := {}


## A correction is a rotation in the tangent plane. Opposing offsets taper
## to zero instead of reversing the aim as the two vectors cancel.
static func _steer(axis: Vector3, offset: Vector3, limit := .6) -> Vector3:
	var turn := axis.cross(offset)
	var magnitude := turn.length()
	if magnitude < .00001:
		return axis
	return axis.rotated(turn / magnitude, minf(magnitude, limit))


## Keep the whole body continuous if a dive is interrupted mid-flight.
func dive_transform(diving: bool, lift: float, pitch: float, delta: float) -> Vector2:
	var target := Vector2(lift, pitch)
	if diving:
		_dive_pose = target
		_dive_return = 0.
	elif _last_action == "diving_strike":
		_dive_return = timing.blend
	if _dive_return > 0.:
		var weight := smoothstep(0., timing.blend, _dive_return)
		_dive_return = maxf(0., _dive_return - delta)
		return target.lerp(_dive_pose, weight)
	return target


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
		_last_action = ""
		return
	if attack and action == "":
		action = "heavy"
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
	var same_family := _stance == model
	var same_spear := family == 1 and _stance.begins_with("spear")
	var interrupted := action != _last_action and (_last_action == "diving_strike"
			or (same_spear and _last_action in ["light", "perforate", "lunge", "skewer"]))
	_last_action = action
	if stance != _stance or interrupted:
		_blend_grip = same_spear
		_from_grip = grip_right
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
	var blending_spear := _blend_grip and not _from.is_empty()
	if blending_spear:
		var weight := smoothstep(0., _duration, _elapsed)
		grip_right = _from_grip.interpolate_with(grip_right, weight)
	# Clamp the reach into a tuck or out of a cancelled thrust. Work in
	# skeleton space so moving the player never drags the hands behind.
	var frame := world.basis.orthonormalized()
	for hand in [16, 39]:
		var wrist := rig.get_bone_global_pose(hand)
		var basis := (frame * wrist.basis).orthonormalized()
		if blend > 0. and _hand_positions.has(hand):
			if (same_family and action == "roll") or blending_spear:
				var previous: Vector3 = _hand_positions[hand]
				var target := previous.move_toward(wrist.origin, 9. * delta)
				if not target.is_equal_approx(wrist.origin):
					var elbow := rig.get_bone_global_pose(hand - 1).origin
					var shoulder := rig.get_bone_global_pose(hand - 2).origin
					b._motion.arm(hand - 2, target, elbow - shoulder)
					b._motion.turn(hand, wrist.basis)
			if same_family and family != 1:
				var speed := 23. if family == 2 or hand == 16 else 33.
				if action == "roll":
					speed = 22.
				elif (hand == 39 and action in ["light", "heavy", "whirlwind_edge",
						"opening_strike", "frenzy", "crashing_leap"]):
					# Ease into the cut without a catch-up snap after a roll.
					# The spinning cut has a shorter forward arc at the hit.
					var peak := 64. if action in ["whirlwind_edge", "opening_strike"] else 45.
					speed = minf(peak, speed * maxf(1., tick - 2.))
				basis = _limit_turn(_wrists[hand], basis, speed * delta)
				b._motion.turn(hand, frame.inverse() * basis)
		_wrists[hand] = basis
		_hand_positions[hand] = rig.get_bone_global_pose(hand).origin
	if family == 1:
		_finish_spear(b, world, delta, same_spear and blend > 0.)
	for bone in [14, 15, 16, 37, 38, 39]:
		_previous[bone] = rig.get_bone_pose(bone)


static func _limit_turn(start: Basis, target: Basis, angle: float) -> Basis:
	var arc := start.get_rotation_quaternion().angle_to(target.get_rotation_quaternion())
	return start.slerp(target, angle / arc) if arc > angle else target


## Slide along the shaft, never across it. While the hand catches up,
## tilt the spear at the wrist to keep both ends above the floor.
func _finish_spear(b: CharacterModel, world: Transform3D, delta: float, continuous: bool):
	var fist := CharacterModel.grip(CharacterModel.Grip.HILT, true).origin
	var slide := (grip_right.origin - fist).dot(grip_right.basis.z)
	_shaft_slide = move_toward(_shaft_slide, slide, 4.2 * delta) if continuous else slide
	grip_right.origin = fist + grip_right.basis.z * _shaft_slide
	var hand := rig.get_bone_global_pose(39)
	var frame := world.basis.orthonormalized()
	var shaft := (frame * hand.basis * grip_right.basis).orthonormalized()
	if continuous:
		shaft = _limit_turn(_last_shaft, shaft, 20. * delta)
	# Rotating the wrist moves the fist too. Check floor height again
	# after the first correction, using the actual offset from the wrist.
	for pass_index in 2:
		var palm := world * hand.origin + shaft * (grip_right.basis.inverse() * fist)
		var height := maxf(.01, palm.y - .06)
		var axis := -shaft.z
		var y := clampf(axis.y, -height / maxf(.1, 2.055 - _shaft_slide),
				height / maxf(.1, .70 + _shaft_slide))
		if y == axis.y:
			break
		var flat := axis.slide(Vector3.UP)
		if flat.length_squared() < .0001:
			flat = Vector3.BACK
		var safe := flat.normalized() * sqrt(1. - y * y) + Vector3.UP * y
		shaft = Basis(Quaternion(axis, safe)) * shaft
	_last_shaft = shaft
	b._motion.turn(39, frame.inverse() * shaft * grip_right.basis.inverse())
	if _last_action == "perforate":
		# Keep the support palm on the displayed shaft when a running
		# stride turns the shoulders faster than the spear can turn.
		var held := rig.get_bone_global_pose(39) * grip_right
		var off := CharacterModel.grip(CharacterModel.Grip.HILT, false)
		var palm := rig.get_bone_global_pose(16) * off
		var target := held.origin + (palm.origin - held.origin).project(held.basis.z)
		var weight: float = b._motion.window(phase, 0., .10, .8, 1.)
		b._motion.carry(off, 16, target, palm.basis, Vector3(.9, -1, -.3), weight)
		_hand_positions[16] = rig.get_bone_global_pose(16).origin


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
			if id in ["heavy", "shield_wall", "pyre_heart", "stagger"]:
				var brace = motion.window(phase, 0., .11, .88, 1.) if id != "stagger" else 1.
				goal = goal.lerp(chest.origin + front * .32 + side * .64 - up * .08, brace)
			var cover = body * Basis(Vector3.UP, .62) * Basis(Vector3.RIGHT, -.18)
			# Ease away from the ambiguous half-turn before choosing a side.
			var alignment = absf(facing.get_rotation_quaternion().dot(cover.get_rotation_quaternion()))
			var tuck_mix = .64 * tuck * smoothstep(0., .55, alignment)
			facing = facing.slerp(cover, lerpf(tuck_mix, 1., sweep_weight))
			goal = goal.lerp(chest.origin + front * .31 + side * .61 - up * .08, sweep_weight * .80)
		else:
			var push = clampf(.22 - local.dot(out), 0., .2)
			if f == 2:
				goal += out * maxf(spread, push * .67) + front * rear * 1.06
				axis = _steer(axis, out * (.13 + spread * 1.4)
						+ front * maxf(0., -.32 - axis.dot(front)) * .75)
				if id == "guard" and j == 0:
					# A nearly reversed blade has no reliable steering axis.
					# Carry it upright and ahead of the shoulder instead.
					axis = (front * .52 + up * .81 + out * .19).normalized()
			elif f == 0:
				goal += front * rear * .64 + out * push * .68
				axis = _steer(axis, front * maxf(0., .12 - axis.dot(front)) * .84 + out * .10)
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
			if f == 0 and id in ["shield_wall", "pyre_heart"]:
				# The shared heavy clip sweeps through the raised shield.
				# Keep the sword in a high outside guard during the cast.
				var brace = motion.window(phase, 0., .14, .80, 1.)
				goal = goal.lerp(chest.origin + out * .48 + front * .39 - up * .13, brace)
				axis = axis.slerp((up + out * .32 + front * .38).normalized(), brace)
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
				# Keep both blades outside the shoulder line as the chest
				# turns upside down. Local X stays lateral through the roll.
				var lateral_out = Vector3.RIGHT * signum
				goal = goal.lerp(shoulder + lateral_out * .21 + front * .34 - up * .14, roll)
				var tuck = (lateral_out + front * .35).normalized()
				var turn = axis.cross(tuck)
				if turn.length() > .001:
					axis = axis.rotated(turn.normalized(), axis.angle_to(tuck) * roll)
			if sweep_weight > 0.:
				goal += front * .26 * sweep_weight
				axis = _steer(axis, (front * .95 + up * .46) * sweep_weight, .88)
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
			facing = Basis(Quaternion(-pose.basis.z, axis)) * pose.basis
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
	var light = id == "light"
	var strength = m.window(d, 0., .14, .82, 1.)
	if hold:
		strength = 1. if id == "line_poke" else smoothstep(0., .25, d)
	var power = m.window(d, .16, .41, .58, .84)
	if light:
		var hit = a.windup_ticks
		var end = hit + a.active_ticks
		power = m.window(at, hit - 1., hit + a.active_ticks * .75, end, a.total_ticks() - 5.)
		strength = m.window(d, 0., .17, .77, 1.)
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
	if light:
		# Aim in the player frame. Shorten the support reach along the
		# shaft as the shoulders move, without steering toward the palm.
		aim = Vector3(.04, .38 * (1. - power), 1.).normalized()
		rear = center + Vector3(-.025, -.20 + power * .07, .12 + power * .26)
	var lead = rear + aim * (.41 - .12 * power)
	var upper = s.get_bone_global_pose(14).origin
	if light:
		var lateral = (rear - upper).slide(aim)
		var reach = sqrt(maxf(0., .54 * .54 - lateral.length_squared()))
		var along = (upper - rear).dot(aim) + reach
		lead = rear + aim * clampf(along, .12, .39)
	else:
		lead = upper + (lead - upper).limit_length(.535)
		aim = (lead - rear).normalized()
	var shaft = Basis.looking_at(aim, Vector3.UP) * Basis(Vector3.BACK, .20)
	m.carry(grip, 39, rear, shaft, Vector3(-1, -.85, -.42), strength)
	var g = s.get_bone_global_pose(39) * grip
	var direction = -g.basis.z.normalized()
	var t = clampf((lead - g.origin).dot(direction), .12 if light else .22, .52)
	var target = g.origin + direction * t
	var over = Basis.looking_at(direction, Vector3.UP) * Basis(Vector3.BACK, -.64)
	m.carry(off, 16, target, over, Vector3(.9, -1, -.3), strength)
	var p = s.get_bone_global_pose(16) * off
	if strength > .0 and not light:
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
	if f == 1 and id == "roll":
		# Carry the shaft crosswise in front of the chest through the tuck,
		# instead of chasing the floor with the tip as the body turns over.
		var chest = s.get_bone_global_pose(12)
		var body = (chest.basis * s.get_bone_global_rest(12).basis.inverse()).orthonormalized()
		var mix = b._motion.window(phase, 0., .26, .74, 1.)
		var aim = body.x
		var across = Basis.looking_at(aim, body.y)
		var rear = chest.origin + body * Vector3(-.30, -.09, .34)
		grip = CharacterModel.grip(CharacterModel.Grip.HILT, true)
		b._motion.carry(grip, 39, rear, across, -body.x - body.y, mix)
		b._motion.carry(off, 16, rear + aim * .60, across * Basis(Vector3.BACK, -1.2), body.x - body.y, mix)
	elif f == 1 and id in ["guard", "light", "lunge", "skewer", "line_poke", "perforate"]:
		grip = CharacterModel.grip(CharacterModel.Grip.HILT, true)
		_brace(b, id, grip, off, at, a)
		if id == "light":
			var extension = smoothstep(a.windup_ticks, a.windup_ticks + a.active_ticks * .75, at)
			grip = CharacterModel.slide_along(grip, -(.50 + .10 * extension)
					* b._motion.window(phase, 0., .17, .82, 1.))
		elif id == "perforate":
			grip = CharacterModel.slide_along(
				grip, -.41 * b._motion.window(phase, .0, .14, .87, 1.)
			)
	else:
		grip = _adjust(b, world, f, id, grip, shield, off)
	return grip
