extends TestCase
## Enemy zone casts (EnemyCasts): the Gloamwarden's campmate ward and frost
## ring. When each fires (in combat only, first_after then cooldown, target_near
## only within range, never while it can't act), the validation of a kind's
## casts, which side an enemy's zone reaches (ZoneSystem.reaches), and the real
## data's Gloamwarden. Hand-built casts except the last tests.

const TPS := 60


func _cast(zone: String, when: String, cooldown: int, first: int, reach := 0.0) -> EnemyCasts.Cast:
	var cast := EnemyCasts.Cast.new()
	cast.id = zone
	cast.zone = zone
	cast.when = when
	cast.cooldown_ticks = cooldown
	cast.first_ticks = first
	cast.reach = reach
	return cast


func _list(casts: Array) -> Array[EnemyCasts.Cast]:
	var result: Array[EnemyCasts.Cast] = []
	for c in casts:
		result.append(c)
	return result


func test_nothing_is_cast_out_of_combat() -> void:
	var casts := _list([_cast("ward", EnemyCasts.WHEN_IN_COMBAT, 10, 0)])
	var timers := EnemyCasts.new()
	for i in 100:
		assert_eq(timers.step(casts, false, true, 1.0).size(), 0, "idle: no casts")


func test_first_after_then_every_cooldown() -> void:
	var casts := _list([_cast("ward", EnemyCasts.WHEN_IN_COMBAT, 10, 3)])
	var timers := EnemyCasts.new()
	var fired: Array[int] = []
	for tick in 30:
		if timers.step(casts, true, true, INF).size() > 0:
			fired.append(tick)
	assert_eq(fired, [2, 12, 22] as Array[int], "first on the 3rd tick of the fight, then every 10")


func test_a_new_fight_starts_from_first_after_again() -> void:
	var casts := _list([_cast("ward", EnemyCasts.WHEN_IN_COMBAT, 100, 0)])
	var timers := EnemyCasts.new()
	assert_eq(timers.step(casts, true, true, INF), PackedStringArray(["ward"]), "at once")
	assert_eq(timers.step(casts, true, true, INF).size(), 0, "then on cooldown")
	timers.step(casts, false, true, INF)  # the fight ends (it went home)
	assert_eq(timers.step(casts, true, true, INF), PackedStringArray(["ward"]),
			"a new fight casts at once again")


func test_target_near_waits_for_the_target() -> void:
	var casts := _list([_cast("frost", EnemyCasts.WHEN_TARGET_NEAR, 20, 0, 3.5)])
	var timers := EnemyCasts.new()
	for i in 5:
		assert_eq(timers.step(casts, true, true, 6.0).size(), 0, "target 6 m away: no frost")
	assert_eq(timers.step(casts, true, true, INF).size(), 0, "no target: no frost")
	assert_eq(timers.step(casts, true, true, 3.0), PackedStringArray(["frost"]), "within 3.5 m")
	assert_eq(timers.step(casts, true, true, 3.0).size(), 0, "then its cooldown")
	assert_eq(timers.ticks_left(0), 19)


func test_no_casts_while_it_cant_act_but_the_timers_run() -> void:
	var casts := _list([_cast("ward", EnemyCasts.WHEN_IN_COMBAT, 10, 5)])
	var timers := EnemyCasts.new()
	for i in 8:
		assert_eq(timers.step(casts, true, false, INF).size(), 0, "staggered: nothing")
	assert_eq(timers.step(casts, true, true, INF), PackedStringArray(["ward"]),
			"ready as soon as it can act")


func test_two_casts_keep_their_own_timers() -> void:
	var casts := _list([_cast("ward", EnemyCasts.WHEN_IN_COMBAT, 10, 0),
			_cast("frost", EnemyCasts.WHEN_TARGET_NEAR, 4, 0, 3.0)])
	var timers := EnemyCasts.new()
	assert_eq(timers.step(casts, true, true, 2.0), PackedStringArray(["ward", "frost"]),
			"both ready: both, in file order")
	var wards := 0
	var frosts := 0
	for i in 20:
		var out := timers.step(casts, true, true, 2.0)
		wards += out.count("ward")
		frosts += out.count("frost")
	assert_eq(wards, 2, "ward every 10 ticks")
	assert_eq(frosts, 5, "frost every 4 ticks")


func test_problems() -> void:
	var good := _list([_cast("warden_ward", EnemyCasts.WHEN_IN_COMBAT, 10, 0),
			_cast("warden_frost", EnemyCasts.WHEN_TARGET_NEAR, 10, 0, 3.5)])
	assert_eq(EnemyCasts.problems(good).size(), 0, "the real zones, valid")
	var bad := _list([_cast("no_such_zone", EnemyCasts.WHEN_IN_COMBAT, 10, 0),
			_cast("warden_frost", "sometimes", 10, 0),
			_cast("warden_frost", EnemyCasts.WHEN_TARGET_NEAR, 10, 0, 0.0)])
	assert_eq(EnemyCasts.problems(bad).size(), 3, "unknown zone, bad when, no range")


func test_which_side_an_enemys_zone_reaches() -> void:
	# An enemy's "ally" zone: other enemies, never players.
	assert_true(ZoneSystem.reaches("ally", -3, -5, false), "ward on a campmate")
	assert_true(ZoneSystem.reaches("ally", -3, -3, false), "and on itself")
	assert_false(ZoneSystem.reaches("ally", -3, 7, false), "never on a player")
	# Its "hostile" zone: players, never enemies.
	assert_true(ZoneSystem.reaches("hostile", -3, 7, false), "frost on a player")
	assert_false(ZoneSystem.reaches("hostile", -3, -5, false), "never on a campmate")
	# A player's zones as before.
	assert_true(ZoneSystem.reaches("hostile", 2, -5, false), "a player's trap on an enemy")
	assert_false(ZoneSystem.reaches("ally", 2, -5, false), "a player's heal never on an enemy")
	assert_true(ZoneSystem.reaches("ally", 2, 4, true), "a player's heal on a party member")
	assert_false(ZoneSystem.reaches("ally", 2, 4, false), "not on a stranger")
	assert_true(ZoneSystem.reaches("hostile", 2, 4, false), "a hostile zone on a stranger")
	assert_false(ZoneSystem.reaches("hostile", 2, 4, true), "never on a party member")
	assert_true(ZoneSystem.reaches("both", -3, 7, false), "both: everyone")


func test_the_real_gloamwarden() -> void:
	var params := EnemyParams.from_tuning("enemy_warden")
	assert_eq(params.validate(ItemDatabase.current()).size(), 0, "enemy_warden.cfg is valid")
	assert_eq(params.casts.size(), 2, "the ward and the frost ring")
	var ward := params.casts[0]
	var frost := params.casts[1]
	assert_eq(ward.zone, "warden_ward")
	assert_eq(frost.zone, "warden_frost")
	assert_eq(frost.when, EnemyCasts.WHEN_TARGET_NEAR)
	assert_true(params.keep_distance > params.attack_range, "it backs off between swings")
	assert_eq(params.attack.projectile, "", "no ranged attack")
	var husk := EnemyParams.from_tuning("enemy_husk").scaled_to(params.gear_score)
	assert_true(params.max_health < husk.max_health * 0.5,
			"low health: half a Husk's or less at the same gear score")
	var ward_zone := ZoneParams.get_kind("warden_ward")
	assert_eq(ward_zone.affects, "ally", "the ward reaches its campmates")
	var frost_zone := ZoneParams.get_kind("warden_frost")
	assert_eq(frost_zone.affects, "hostile", "the frost reaches players")
	assert_true(frost_zone.radius >= frost.reach, "the ring covers the range that sets it off")
	var defs := StatusDefs.current()
	var gloamward := defs.get_def(defs.index_of("gloamward"))
	assert_true(gloamward != null and gloamward.category == StatusDef.CATEGORY_BUFF, "a buff")
	var chilled := defs.get_def(defs.index_of("chilled"))
	assert_true(chilled != null and chilled.category == StatusDef.CATEGORY_DEBUFF, "a debuff")
