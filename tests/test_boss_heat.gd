extends TestCase
## A boss's heat (BossHeat; Old Cinderhide): when it burns, how it grows with
## the fight and with more fighters, and the section's checks; and an
## attack's guard_damage (the share of a hit that goes through a raised guard).
## Hand-built params, then the real Old Cinderhide.


func _def() -> BossHeat.Def:
	var def := BossHeat.Def.new()
	def.damage = 20.0
	def.interval_ticks = 10
	def.growth_per_second = 0.05
	def.radius = 30.0
	def.growth_per_player = 0.15
	return def


func test_burns_once_per_interval_while_fighting() -> void:
	var heat := BossHeat.new()
	var burns := 0
	for i in 35:
		if heat.step(_def(), true):
			burns += 1
	assert_eq(burns, 3)


func test_leaving_the_fight_restarts_it() -> void:
	var heat := BossHeat.new()
	for i in 9:
		heat.step(_def(), true)
	heat.warned[1] = true
	assert_false(heat.step(_def(), false), "never burns out of a fight")
	assert_eq(heat.ticks, 0)
	assert_true(heat.warned.is_empty(), "the next fight warns again")
	assert_false(heat.step(_def(), true), "a whole interval to wait again")


func test_grows_with_the_fight() -> void:
	assert_almost(_def().damage_at(0.0, 1), 20.0)
	assert_almost(_def().damage_at(20.0, 1), 40.0)


func test_each_fighter_makes_it_stronger() -> void:
	assert_almost(_def().damage_at(0.0, 2), 23.0)
	assert_almost(_def().damage_at(0.0, 4), 29.0)
	assert_almost(_def().damage_at(20.0, 2), 46.0, 0.001, "on top of the fight's own growth")
	assert_almost(_def().damage_at(0.0, 0), 20.0, 0.001, "never less than a lone player's")


func test_problems() -> void:
	assert_eq(BossHeat.problems(null).size(), 0, "no [heat] is fine")
	assert_eq(BossHeat.problems(_def()).size(), 0)
	var def := _def()
	def.radius = 0.0
	def.growth_per_player = -1.0
	assert_eq(BossHeat.problems(def).size(), 2)


func test_guard_damage_never_lowers_what_the_guard_lets_through() -> void:
	var attack := AttackParams.new()
	assert_almost(attack.through_guard(0.0), 0.0, 0.001, "default: a guard stops it all")
	assert_almost(attack.through_guard(0.2), 0.2)
	attack.guard_damage = 0.5
	assert_almost(attack.through_guard(0.0), 0.5)
	assert_almost(attack.through_guard(0.7), 0.7)


func test_old_cinderhide_has_both() -> void:
	var params := EnemyParams.from_tuning("enemy_cinderhide")
	assert_true(params.heat != null, "it burns")
	assert_true(params.heat.radius > params.leash_range, "no safe spot to shoot it from")
	assert_true(params.attack.guard_damage > 0.0, "its slam hurts through a guard")
	assert_true(params.attack.force.height > 0.0, "and launches")
	assert_true(params.scaled_by(300, 0.0, 0.0, 0.0).attack.guard_damage > 0.0, "kept when scaled")
	assert_true(EnemyParams.from_tuning("enemy_crag").heat == null, "ordinary kinds don't burn")
	assert_almost(EnemyParams.from_tuning("enemy_crag").attack.guard_damage, 0.0)
