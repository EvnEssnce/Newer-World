extends TestCase
## A boss's swing can't be cut short (EnemyParams.uninterruptible), its health
## grows with the group fighting it (group_health), and Old Cinderhide's
## eruptions under everyone (EnemyCasts.AT_EVERYONE). Enemy nodes outside the
## tree with hand-built params, except the last tests (the real data).


func _enemy(uninterruptible: bool, group_health := 0.0) -> Enemy:
	var p := EnemyParams.new()
	p.max_health = 1000.0
	p.stagger_multiplier = 1.0
	p.uninterruptible = uninterruptible
	p.group_health = group_health
	p.attack = AttackParams.new()
	p.attack.windup_ticks = 60
	p.attack.active_ticks = 6
	p.attack.recovery_ticks = 60
	var enemy := Enemy.new()
	enemy.params = p
	enemy.heal_full()
	return enemy


func _swing(enemy: Enemy, tick: int) -> void:
	enemy.brain.mode = EnemyBrain.Mode.ATTACK
	enemy.brain.attack_tick = tick
	enemy.brain.target_id = 2


func _stun() -> int:
	var defs := StatusDefs.current()
	for i in 200:
		var def := defs.get_def(i)
		if def and def.stuns:
			return i
	return -1


func test_nothing_cancels_a_protected_swing() -> void:
	var boss := _enemy(true)
	for tick: int in [0, 30, 62, 100]:
		_swing(boss, tick)
		boss.take_hit(50.0, 24, 2)
		assert_false(boss.start_force(Vector2(3.0, 0.0), 20, 0.0, 1.0 / 60.0), "not pushed")
		assert_false(boss.apply_status(_stun(), 1, -1, 2), "not stunned")
		assert_false(boss.stagger(30), "not staggered")
		assert_eq(boss.brain.mode, EnemyBrain.Mode.ATTACK)
		assert_eq(boss.brain.attack_tick, tick, "the swing goes on")
	assert_almost(boss.health, 800.0, 0.01, "the damage still lands")
	boss.free()


func test_between_swings_it_staggers_as_usual() -> void:
	var boss := _enemy(true)
	boss.brain.mode = EnemyBrain.Mode.CHASE
	boss.take_hit(50.0, 24, 2)
	assert_eq(boss.brain.mode, EnemyBrain.Mode.STAGGERED)
	boss.free()


func test_ordinary_enemies_are_still_interrupted() -> void:
	var husk := _enemy(false)
	_swing(husk, 30)
	husk.take_hit(50.0, 24, 2)
	assert_eq(husk.brain.mode, EnemyBrain.Mode.STAGGERED)
	assert_eq(husk.brain.attack_tick, -1)
	husk.free()


func test_health_grows_with_the_group_and_goes_back() -> void:
	var boss := _enemy(true, 0.5)
	boss.take_hit(500.0, 0, 2)
	assert_almost(boss.max_health, 1000.0, 0.01, "alone: its own health")
	assert_almost(boss.health, 500.0, 0.01)
	boss.take_hit(0.0, 0, 3)
	assert_almost(boss.max_health, 1000.0, 0.01, "no damage: not in the fight yet")
	boss.take_hit(75.0, 0, 3)
	assert_almost(boss.max_health, 1500.0, 0.01, "two fighters")
	assert_almost(boss.health, 675.0, 0.01, "still half, less this hit")
	boss.take_hit(75.0, 0, 3)
	assert_almost(boss.max_health, 1500.0, 0.01, "each counts once")
	assert_eq(boss.damaged_by.size(), 2)
	boss.damaged_by.clear()
	boss.heal_full()
	assert_almost(boss.health, 1000.0, 0.01, "a fresh fight")
	assert_almost(boss.max_health, 1000.0, 0.01)
	boss.free()


func test_clients_get_the_grown_max_only_when_it_grew() -> void:
	var p := EnemyParams.new()
	p.max_health = 1000.0
	p.group_health = 0.9
	assert_almost(p.max_health_for(1), 1000.0)
	assert_almost(p.max_health_for(4), 3700.0, 0.01)
	assert_almost(p.max_health_for(0), 1000.0)


func test_players_standing_together_share_one_circle() -> void:
	var spots := PackedVector3Array([Vector3.ZERO, Vector3(1.0, 5.0, 1.0), Vector3(4.0, 0.0, 0.0)])
	assert_eq(EnemyCasts.apart(spots, 2.8),
			PackedVector3Array([Vector3.ZERO, Vector3(4.0, 0.0, 0.0)]))
	assert_eq(EnemyCasts.apart(PackedVector3Array(), 2.8).size(), 0)


func test_warning_circles_lie_along_a_slope() -> void:
	var hill := func(x: float, z: float) -> float: return 0.3 * x - 0.2 * z + 5.0
	var at := Vector3(2.0, hill.call(2.0, -1.0), -1.0)
	var pose := ZoneSystem.lying_on(hill, at, 4.8)
	assert_true(pose.basis.is_equal_approx(pose.basis.orthonormalized()), "only turned")
	assert_true(pose.basis.determinant() > 0.0)
	for i in 8:
		var p := pose * (Vector3(cos(i * 0.8), 0.0, sin(i * 0.8)) * 4.8)
		assert_almost(p.y, hill.call(p.x, p.z), 0.01, "on the ground all round")
	var bumpy := func(x: float, _z: float) -> float: return 0.4 if x > 3.0 else 0.0
	pose = ZoneSystem.lying_on(bumpy, Vector3.ZERO, 4.0)
	assert_true(pose.origin.y > 0.0, "raised over a bump")
	pose = ZoneSystem.lying_on(hill, at + Vector3.UP * 2.0, 4.8)
	assert_eq(pose, Transform3D(Basis.IDENTITY, at + Vector3.UP * 2.0), "level up on a crate")


func test_the_real_bosses() -> void:
	for kind: String in ["cinderhide", "rime_warden", "ashwing_matriarch"]:
		assert_true(EnemyParams.from_tuning("enemy_" + kind).uninterruptible, kind)
	for kind: String in ["husk", "crag", "thorn", "seer"]:
		assert_false(EnemyParams.from_tuning("enemy_" + kind).uninterruptible, kind)
	var boss := EnemyParams.from_tuning("enemy_cinderhide")
	assert_eq(boss.validate(ItemDatabase.current()).size(), 0)
	assert_true(boss.group_health > 0.0, "a group doesn't melt it")
	assert_eq(EnemyCasts.placement(boss.casts, "cinder_eruption"), EnemyCasts.AT_EVERYONE)
	assert_eq(EnemyCasts.placement(boss.casts, "cinder_stomp"), EnemyCasts.AT_SELF)
	assert_true(ZoneParams.get_kind("cinder_stomp").radius > boss.casts[1].reach,
			"the ring covers the range that sets it off")
