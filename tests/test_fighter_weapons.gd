extends TestCase

const Arsenal = preload("res://game/player/fighter_arsenal.gd")
const Pose = preload("res://game/player/fighter_weapon_pose.gd")


func test_equipment_replaces_each_pivot_and_resets_to_iron() -> void:
	var pivots := []
	for part in Arsenal.ITEMS:
		var pivot := Node3D.new()
		pivot.add_child(MeshInstance3D.new())
		pivots.append(pivot)
	var player := Player.new()
	player._character = CharacterModel.new()
	player._arsenal = Arsenal.new(pivots)
	var worn := Equipment.new()
	for tier in ["gloomsteel", "cinderglass", "iron"]:
		var sword := Item.new()
		sword.item_id = tier + "_broadsword"
		var spear := Item.new()
		spear.item_id = tier + "_spear"
		worn.equip("weapon_1", sword)
		worn.equip("weapon_2", spear)
		player.show_weapon_equipment(worn)
		for i in 3:
			assert_eq(pivots[i].get_child_count(), 1)
			assert_eq(pivots[i].get_child(0).scene_file_path,
					Arsenal.ROOT + tier + "_" + Arsenal.ITEMS[i] + ".glb")
		var axes := Item.new()
		axes.item_id = tier + "_hatchets"
		worn.equip("weapon_2", axes)
		player.show_weapon_equipment(worn)
		assert_eq(player.axe_tier(), tier)
		assert_eq(pivots[2].get_child(0).scene_file_path, Arsenal.ROOT + "iron_spear.glb")
		for i in [3, 4]:
			assert_eq(pivots[i].get_child(0).scene_file_path, Arsenal.ROOT + tier + "_hatchets.glb")
		var previous: Node = pivots[3].get_child(0)
		player.show_weapon_equipment(worn)
		assert_true(previous == pivots[3].get_child(0))
	player._character.free()
	player.free()
	for pivot in pivots:
		pivot.free()


func test_fighter_projectiles_keep_equipped_axe_and_feather_visible() -> void:
	for kind in ["javelin", "boomerang_axe"]:
		var params := ProjectileParams.new()
		params.id = kind
		params.length = 1.5
		params.glow = 1.0
		var visual := ProjectileVisual.new()
		visual.setup(params, "cinderglass")
		visual.show_at(Vector3.ZERO, Vector3.RIGHT)
		assert_true(visual._halo == null)
		if kind == "javelin":
			assert_true(visual._body.mesh.get_surface_count() > 0)
			assert_almost((-visual.basis.z).dot(Vector3.RIGHT), 1.0, 0.001)
		else:
			assert_eq(visual._body.get_child(0).scene_file_path, Arsenal.ROOT + "cinderglass_hatchets.glb")
		visual._make_invisible()
		assert_almost(visual._body.transparency, 1.0, 0.001)
		visual.free()


func test_fighter_spear_support_and_five_thrusts() -> void:
	var attack := AbilityParams.new()
	attack.windup_ticks = 9
	attack.active_ticks = 4
	attack.recovery_ticks = 21
	attack.windows = 5
	attack.window_interval_ticks = 8
	for key in ["fighter_male", "fighter_female"]:
		var body := CharacterModel.new()
		body.body = key
		(Engine.get_main_loop() as SceneTree).root.add_child(body)
		var rig := body.skeleton
		var pose := Pose.new(rig)
		var pick := PlayerAnimation.new()
		pick.clip = PlayerAnimation.IDLE
		pick.seek = true
		var reach := 0.0
		for action in ["lunge", "skewer", "perforate"]:
			for tick in ([24] if action != "perforate" else range(9, 42, 4)):
				body.show_pick(pick, 0.0, -1.0, "spear")
				pose.apply(body, "spear", action, attack, tick, -1., -1., Transform3D.IDENTITY, 0., 0.)
				var shaft := rig.get_bone_global_pose(39) * pose.grip_right
				var palm := rig.get_bone_global_pose(16) * CharacterModel.grip(CharacterModel.Grip.HILT, false)
				var offset := palm.origin - shaft.origin
				assert_true(offset.slide(shaft.basis.z.normalized()).length() < 0.01, action)
				if action == "perforate":
					if (tick - 9) % 8 == 0:
						reach = shaft.origin.z
					else:
						assert_true(shaft.origin.z < reach - 0.12, "draw back between hits")
		body.free()


func test_dive_leads_with_head_then_returns_upright() -> void:
	var ability := AbilityParams.new()
	ability.dash_start_tick = 3
	ability.dash_end_tick = 33
	for key in ["fighter_male", "fighter_female"]:
		var body := CharacterModel.new()
		body.body = key
		(Engine.get_main_loop() as SceneTree).root.add_child(body)
		var rig := body.skeleton
		var pose := Pose.new(rig)
		var axis := rig.get_bone_global_pose(33).origin - rig.get_bone_global_pose(1).origin
		axis = body._model.basis * rig.basis * axis.normalized()
		var diving := Basis(Vector3.RIGHT, pose.dive_pitch(ability, 21., .36)) * axis
		assert_true(diving.y < -0.5 and diving.z < -0.6, key)
		assert_true((Basis(Vector3.RIGHT, pose.dive_pitch(ability, 59., 1.)) * axis).y > .98)
		# Cancelling in mid-air must preserve lift as well as pitch.
		var snapshot := pose.dive_transform(true, 2.4, -1.9, 1. / 60.)
		pose._last_action = "diving_strike"
		assert_eq(pose.dive_transform(false, 0., 0., 1. / 60.), snapshot)
		pose._last_action = ""
		var last := snapshot
		for frame in 12:
			var next := pose.dive_transform(false, 0., 0., 1. / 60.)
			assert_true(next.x <= last.x and next.y >= last.y)
			last = next
		assert_eq(last, Vector2.ZERO)
		body.free()


func test_preload_keeps_all_twelve_weapon_scenes() -> void:
	Arsenal.preload_all()
	for tier in Arsenal.TIERS:
		for part in Arsenal.ITEMS:
			var path: String = Arsenal.ROOT + tier + "_" + part + ".glb"
			assert_true(Arsenal._scenes.has(path))
			assert_true(Arsenal.scene(tier, part) is PackedScene)
			assert_true(Arsenal.scene(tier, part) == Arsenal._scenes[path])


func test_opposing_aim_and_shield_half_turn() -> void:
	for distance in [.99, 1., 1.01]:
		var aim := Pose._steer(Vector3.FORWARD, Vector3.BACK * distance + Vector3.RIGHT * .01)
		assert_true(aim.dot(Vector3.FORWARD) > .99)
	var facing := Basis.IDENTITY
	for angle in [179., 180., 181.]:
		var next := Pose._limit_turn(facing, Basis(Vector3.UP, deg_to_rad(angle)), .38)
		assert_true(next.get_rotation_quaternion().angle_to(facing.get_rotation_quaternion()) < .39)
		facing = next


func test_spear_guard_roll_and_interrupted_thrusts() -> void:
	var params := PlayerParams.current()
	var weapon: WeaponParams = params.weapons["spear"]
	for key in ["fighter_male", "fighter_female"]:
		var body := CharacterModel.new()
		body.body = key
		(Engine.get_main_loop() as SceneTree).root.add_child(body)
		var rig := body.skeleton
		var pose := Pose.new(rig)
		var pick := PlayerAnimation.new()
		pick.seek = true
		var last := Transform3D.IDENTITY
		var last_slide := 0.
		var frame := 0
		for action in ["run", "guard", "run", "guard", "light", "roll", "heavy",
				"perforate", "run", "lunge", "run", "skewer", "run", "diving_strike", "run"]:
			var attack: AttackParams
			if action == "light":
				attack = weapon.light_attack
			elif action == "heavy":
				attack = weapon.heavy_attack
			else:
				for ability in weapon.abilities + params.wings["fighter"].abilities:
					if ability.id == action:
						attack = ability
			var frames := 30 if action == "roll" else 20
			if action == "heavy":
				frames = attack.total_ticks()
			for i in frames:
				var rolling: bool = action == "roll"
				var phase := float(i) / (frames - 1)
				pick.clip = PlayerAnimation.ROLL if rolling else PlayerAnimation.RUN
				pick.time = phase * pose.timing.length(pick.clip)
				body._last_usec = Time.get_ticks_usec() - 16667
				body.show_pick(pick, .12, .15, "spear")
				body._delta = 1. / 60.
				var world := body._model.transform * rig.transform
				pose.apply(body, "spear", action, attack, i, phase if rolling else -1.,
						-1., world, 0., .12)
				var shaft := (rig.get_bone_global_pose(39) * pose.grip_right).orthonormalized()
				var slide := pose.grip_right.origin.distance_to(CharacterModel.GRIP_FIST)
				if frame > 0:
					var turn := shaft.basis.get_rotation_quaternion().angle_to(last.basis.get_rotation_quaternion())
					assert_true(turn < deg_to_rad(40.), "%s %s tick %d" % [key, action, i])
					assert_true(absf(slide - last_slide) < .08, action)
				last = shaft
				last_slide = slide
				frame += 1
		body.free()


## Measure a point on the actual weapon in the player frame. A smooth
## wrist that trails the strike until recovery must still fail this test.
func test_weapon_reach_during_hit_windows() -> void:
	for key in ["fighter_male", "fighter_female"]:
		var actor: Player = load("res://game/player/player.tscn").instantiate()
		actor.process_mode = Node.PROCESS_MODE_DISABLED
		actor.body = key
		(Engine.get_main_loop() as SceneTree).root.add_child(actor)
		# The offline player normally skips client presentation.
		actor._character = CharacterModel.new()
		actor._character.body = key
		actor._character.position.y = -Player.BODY_HEIGHT / 2.
		actor._roll_pivot.add_child(actor._character)
		actor.build_weapon_models()
		actor._attach_to_body()
		actor.state.on_floor = true
		actor.state.wing_set = "fighter"
		for running in [false, true]:
			_check_swing(actor, "broadsword", "light", running, 1.05, 1.35)
			_check_swing(actor, "broadsword", "whirlwind_edge", running, 1.05, 1.30)
			_check_swing(actor, "broadsword", "opening_strike", running, 1.05, 1.05)
			_check_swing(actor, "dual_axes", "frenzy", running, .54, .95)
			_check_swing(actor, "dual_axes", "crashing_leap", running, .54, .91)
			_check_swing(actor, "dual_axes", "light", running, .54, .98)
			_check_swing(actor, "dual_axes", "heavy", running, .54, .50)
			_check_swing(actor, "spear", "light", running, 2.055, 2.65)
		# Hold guard through a full stride. A reversed right hatchet
		# used to swing back through the wing for most of this cycle.
		actor.state.weapons = PackedStringArray(["dual_axes"])
		actor.state.attack_type = PlayerState.ATTACK_NONE
		actor.state.blocking = true
		for i in 66:
			actor._character._last_usec = Time.get_ticks_usec() - 16667
			actor._animate_body(actor.state, null, -1., -1., Vector2(0., actor.params.move_speed), 0.)
			var axe := actor._right_hand.global_transform * actor._fighter_pose.grip_right
			if i >= 12:
				assert_true((axe * (Vector3.FORWARD * .54)).z < -.5, key)
		actor.free()


func _check_swing(actor: Player, weapon: String, action: String, running: bool,
		length: float, minimum: float) -> void:
	var state := actor.state
	state.weapons = PackedStringArray([weapon])
	var spec: WeaponParams = actor.params.weapons[weapon]
	var attack := spec.light_attack
	var kind := PlayerState.ATTACK_LIGHT
	if action == "heavy":
		kind = PlayerState.ATTACK_HEAVY
		attack = spec.heavy_attack
	elif action != "light":
		kind = PlayerState.ATTACK_ABILITY
		for ability in spec.abilities:
			if ability.id == action:
				attack = ability
				state.ability = spec.abilities.find(ability)
				break
		assert_true(attack != spec.light_attack, "Missing ability " + action)
	var velocity := Vector2(0., actor.params.move_speed) if running else Vector2.ZERO
	var peak := -INF
	var start := 0.
	var last := Quaternion.IDENTITY
	var arc := 0.
	var label := "%s %s %s running=%s" % [actor.body, weapon, action, running]
	for tick in range(-34, attack.total_ticks()):
		state.attack_type = kind if tick >= 0 else PlayerState.ATTACK_NONE
		state.attack_tick = tick
		var roll := -1.
		if action == "heavy" and tick < 0:
			roll = (tick + 34.) / 33.
		actor._character._last_usec = Time.get_ticks_usec() - 16667
		actor._animate_body(state, attack if tick >= 0 else null, tick, roll, velocity, 0.)
		var grip := actor._fighter_pose.grip_right
		var held := (actor._right_hand.global_transform * grip).orthonormalized()
		var rotation := held.basis.get_rotation_quaternion()
		if action == "heavy" and tick >= 0:
			assert_true(rotation.angle_to(last) < deg_to_rad(55.), label)
		# Count the return between chops, but exclude windup and recovery.
		if action == "frenzy" and tick >= attack.windup_ticks and tick < attack.recovery_start_tick():
			arc += (last * Vector3.FORWARD).angle_to(rotation * Vector3.FORWARD)
		last = rotation
		if attack.window_at(tick) < 0:
			continue
		var tip := held * (Vector3.FORWARD * length)
		peak = maxf(peak, -tip.z)
		if weapon == "spear":
			if tick == attack.windup_ticks:
				start = -tip.z
			assert_true(absf(atan2(held.basis.z.x, held.basis.z.z)) < deg_to_rad(10.), label)
	if action == "frenzy":
		assert_true(rad_to_deg(arc) >= 700., "%s swung %.1f degrees" % [label, rad_to_deg(arc)])
	assert_true(peak >= minimum, "%s reached %.2f m" % [label, peak])
	if weapon == "spear":
		assert_true(peak - start > .34, label)
