extends TestCase
## EnemyBrain's flee (the Emberhart): runs from the nearest threat, cornered by
## a near threat, its flee radius or getting stuck, then fights; calms down
## past calm_range. Fixed params, not data/enemy_hart.cfg. Camp at the origin.

const DELTA := 1.0 / 60.0
const HOME := Vector3.ZERO

var params: EnemyParams
var brain: EnemyBrain
var rng: RandomNumberGenerator


func before_each() -> void:
	params = EnemyParams.new()
	params.move_speed = 5.0
	params.wander_speed = 1.0
	params.return_speed = 4.0
	params.turn_speed = TAU * 30.0
	params.stagger_multiplier = 1.0
	params.aggro_range = 10.0
	params.leash_range = 40.0
	params.attack_range = 2.0
	params.attack_cooldown_ticks = 30
	params.wander_radius = 4.0
	params.threat_per_damage = 1.0
	params.threat_proximity = 10.0
	params.threat_switch_ratio = 1.1
	params.threat_decay_factor = 1.0
	params.flee_range = 10.0
	params.flee_speed = 7.0
	params.flee_radius = 25.0
	params.corner_range = 2.5
	params.corner_ticks = 30
	params.corner_progress = 1.0
	params.calm_range = 20.0
	var attack := AttackParams.new()
	attack.windup_ticks = 6
	attack.active_ticks = 2
	attack.recovery_ticks = 4
	params.attack = attack
	brain = EnemyBrain.new()
	rng = RandomNumberGenerator.new()
	rng.seed = 1


func _step(pos: Vector3, targets: Dictionary) -> Vector2:
	return brain.step(pos, HOME, targets, params, DELTA, rng)


func test_runs_away_from_a_player_who_comes_near() -> void:
	var velocity := _step(HOME, {1: Vector3(6, 0, 0)})
	assert_eq(brain.mode, EnemyBrain.Mode.FLEE)
	assert_true(velocity.is_equal_approx(Vector2(-7, 0)), "straight away at flee_speed: %s" % velocity)
	assert_true(brain.take_pulled(), "its herd is alerted")
	assert_eq(brain.flees, 1)


func test_runs_from_the_nearest_threat() -> void:
	_step(HOME, {1: Vector3(8, 0, 0), 2: Vector3(0, 0, 6)})
	var velocity := _step(HOME, {1: Vector3(8, 0, 0), 2: Vector3(0, 0, 6)})
	assert_true(velocity.is_equal_approx(Vector2(0, -7)), "away from the nearer one: %s" % velocity)


func test_a_kind_without_flee_range_chases() -> void:
	params.flee_range = 0.0
	_step(HOME, {1: Vector3(6, 0, 0)})
	assert_eq(brain.mode, EnemyBrain.Mode.CHASE)


func test_cornered_when_the_threat_catches_up_then_kicks() -> void:
	var pos := Vector3(2, 0, 0)
	_step(pos, {1: Vector3(8, 0, 0)})
	assert_eq(brain.mode, EnemyBrain.Mode.FLEE)
	_step(pos, {1: Vector3(4, 0, 0)})  # 2 m away: within corner_range
	assert_true(brain.cornered)
	assert_eq(brain.corners, 1)
	assert_eq(brain.mode, EnemyBrain.Mode.ATTACK, "in attack range: it swings at once")
	assert_eq(brain.target_id, 1)


func test_cornered_at_its_flee_radius() -> void:
	_step(Vector3(-20, 0, 0), {1: Vector3(-12, 0, 0)})
	assert_eq(brain.mode, EnemyBrain.Mode.FLEE)
	var velocity := _step(Vector3(-25, 0, 0), {1: Vector3(-17, 0, 0)})
	assert_true(brain.cornered, "won't run past flee_radius")
	assert_eq(brain.mode, EnemyBrain.Mode.CHASE)
	assert_true(velocity.x > 0.0, "charges back at the player: %s" % velocity)


func test_cornered_when_it_makes_no_progress() -> void:
	var pos := Vector3(-5, 0, 0)
	var targets := {1: Vector3(3, 0, 0)}
	_step(pos, targets)
	for i in params.corner_ticks - 2:
		_step(pos + Vector3(-0.01 * i, 0, 0), targets)
		assert_false(brain.cornered, "not yet at tick %d" % i)
	_step(pos + Vector3(-0.5, 0, 0), targets)
	assert_true(brain.cornered, "less than corner_progress over corner_ticks")


func test_keeps_fleeing_while_it_gains_ground() -> void:
	var pos := Vector3(-3, 0, 0)
	var targets := {1: Vector3(5, 0, 0)}
	for i in params.corner_ticks * 3:
		var velocity := _step(pos, targets)
		pos += Vector3(velocity.x, 0, velocity.y) * DELTA
		targets[1] += Vector3(-4.0 * DELTA, 0, 0)  # a slower player following
	assert_eq(brain.mode, EnemyBrain.Mode.FLEE)
	assert_false(brain.cornered)


func test_calms_down_past_calm_range_and_walks_home() -> void:
	_step(Vector3(-5, 0, 0), {1: Vector3(3, 0, 0)})
	_step(Vector3(-10, 0, 0), {1: Vector3(15, 0, 0)})  # 25 m away
	assert_eq(brain.mode, EnemyBrain.Mode.RETURN)
	assert_eq(brain.target_id, 0)
	assert_false(brain.threat.has(1), "forgot them")


func test_a_hit_from_afar_makes_it_flee_from_the_shooter() -> void:
	brain.add_threat(1, 50.0, params)
	var velocity := _step(HOME, {1: Vector3(0, 0, 15)})
	assert_eq(brain.mode, EnemyBrain.Mode.FLEE)
	assert_true(velocity.y < 0.0, "away from the shooter: %s" % velocity)


func test_a_stagger_does_not_end_the_flight() -> void:
	_step(HOME, {1: Vector3(6, 0, 0)})
	brain.stagger(2)
	_step(HOME, {1: Vector3(6, 0, 0)})
	_step(HOME, {1: Vector3(6, 0, 0)})
	_step(HOME, {1: Vector3(6, 0, 0)})
	assert_eq(brain.mode, EnemyBrain.Mode.FLEE, "back to running after the stagger")


func test_home_again_it_flees_anew() -> void:
	brain.cornered = true
	brain.mode = EnemyBrain.Mode.RETURN
	_step(HOME, {})
	assert_eq(brain.mode, EnemyBrain.Mode.IDLE)
	assert_false(brain.cornered, "cornered ends at home")
	_step(HOME, {1: Vector3(6, 0, 0)})
	assert_eq(brain.mode, EnemyBrain.Mode.FLEE)


func test_is_cornered_rule() -> void:
	assert_false(EnemyBrain.is_cornered(5.0, 10.0, false, params))
	assert_true(EnemyBrain.is_cornered(2.5, 10.0, false, params))
	assert_true(EnemyBrain.is_cornered(5.0, 25.0, false, params))
	assert_true(EnemyBrain.is_cornered(5.0, 10.0, true, params))


func test_flee_params_validate() -> void:
	params.max_health = 100.0
	params.return_speed = 4.0
	assert_eq(params.validate(ItemDatabase.new()), PackedStringArray())
	params.flee_radius = 50.0
	params.calm_range = 5.0
	params.flee_speed = 0.0
	assert_eq(params.validate(ItemDatabase.new()).size(), 3)
