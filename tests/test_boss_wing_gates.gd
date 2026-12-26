extends TestCase
## A boss only Wing abilities beat (BossWingGates; the Ashwing Matriarch): its
## four gates by hand-built params, then her real file, her trial map, and
## that every class can open every gate.

const Stage := BossWingGates.Stage

var def: BossWingGates.Def
var gates: BossWingGates


func before_each() -> void:
	def = BossWingGates.Def.new()
	def.wing_level = 3
	def.reach = 15.0
	def.lights = true
	def.open_ticks = 5
	def.gap_at = 0.5
	def.finish_at = 0.1
	def.roam_radius = 9.0
	def.abandon_range = 50.0
	def.abandon_ticks = 4
	def.statuses = {"aloft": "a", "ward": "w", "torn": "t", "finish": "f"}
	gates = BossWingGates.new()
	gates.reset(def)


func _land() -> void:
	assert_eq(gates.step(def, true, 1.0), PackedStringArray([BossWingGates.LANDED]))


func test_aloft_until_its_lights_burn() -> void:
	assert_eq(gates.stage, Stage.ALOFT)
	assert_true(gates.warded(def), "out of reach")
	assert_eq(gates.status(def), "a")
	assert_eq(gates.wing_used(def, 3, 1.0), BossWingGates.NOTHING, "not reachable by a Wing ability either")
	assert_eq(gates.step(def, false, 1.0), PackedStringArray())
	_land()
	assert_eq(gates.stage, Stage.GROUNDED)
	assert_eq(gates.step(def, false, 1.0), PackedStringArray(), "it stays down")
	def.lights = false
	gates.reset(def)
	assert_eq(gates.stage, Stage.GROUNDED, "without lights it starts on the ground")


func test_a_wing_ability_tears_the_ward_for_a_while() -> void:
	_land()
	assert_true(gates.warded(def))
	assert_eq(gates.status(def), "w")
	assert_eq(gates.wing_used(def, 3, 16.0), BossWingGates.NOTHING, "too far")
	assert_eq(gates.wing_used(def, 2, 5.0), BossWingGates.TOO_WEAK)
	assert_true(gates.warded(def))
	assert_eq(gates.wing_used(def, 3, 15.0), BossWingGates.TORN)
	assert_false(gates.warded(def))
	assert_eq(gates.status(def), "t")
	for i in 3:
		assert_eq(gates.step(def, true, 1.0), PackedStringArray())
	gates.wing_used(def, 4, 5.0)  # again while it's open: starts over
	for i in 4:
		assert_eq(gates.step(def, true, 1.0), PackedStringArray())
	assert_eq(gates.step(def, true, 1.0), PackedStringArray([BossWingGates.WARD_CLOSED]))
	assert_true(gates.warded(def))


func test_the_gap_once_and_warded_again() -> void:
	_land()
	gates.wing_used(def, 3, 5.0)
	assert_almost(gates.capped_damage(def, 900.0, 800.0, 1000.0), 300.0, 0.001, "no burst skips it")
	assert_eq(gates.step(def, true, 0.5), PackedStringArray([BossWingGates.GAP]))
	assert_true(gates.warded(def), "whole again on its perch")
	assert_eq(gates.step(def, true, 0.5), PackedStringArray(), "once")
	assert_almost(gates.capped_damage(def, 900.0, 500.0, 1000.0), 400.0, 0.001, "then down to the last gate")


func test_only_a_wing_ability_ends_it() -> void:
	_land()
	gates.gap_crossed = true
	gates.wing_used(def, 3, 5.0)
	assert_almost(gates.capped_damage(def, 50.0, 120.0, 1000.0), 20.0, 0.001)
	assert_almost(gates.capped_damage(def, 50.0, 100.0, 1000.0), 0.0, 0.001, "weapons can't kill it")
	assert_eq(gates.step(def, true, 0.1), PackedStringArray([BossWingGates.LAST_CORES]))
	assert_eq(gates.stage, Stage.FINISHING)
	assert_true(gates.warded(def))
	assert_eq(gates.status(def), "f")
	assert_eq(gates.wing_used(def, 1, 5.0), BossWingGates.TOO_WEAK)
	assert_eq(gates.wing_used(def, 3, 5.0), BossWingGates.FINISHED)


func test_gates_left_out() -> void:
	def.lights = false
	def.open_ticks = 0
	def.gap_at = 0.0
	def.finish_at = 0.0
	gates.reset(def)
	assert_false(gates.warded(def))
	assert_eq(gates.status(def), "")
	assert_eq(gates.wing_used(def, 3, 1.0), BossWingGates.NOTHING)
	assert_almost(gates.capped_damage(def, 50.0, 20.0, 1000.0), 50.0)
	assert_eq(gates.step(def, false, 0.01), PackedStringArray())


func test_abandoned_after_a_while_with_nobody() -> void:
	for i in 10:
		assert_false(gates.abandoned(def, false), "never while aloft")
	_land()
	for i in 3:
		assert_false(gates.abandoned(def, false))
	assert_false(gates.abandoned(def, true), "somebody came back")
	for i in 3:
		assert_false(gates.abandoned(def, false))
	assert_true(gates.abandoned(def, false))
	gates.reset(def)
	assert_eq(gates.stage, Stage.ALOFT)
	assert_false(gates.gap_crossed)


func test_it_waits_while_nobody_is_in_reach() -> void:
	var home := Vector3(0, 3, -36)
	assert_true(BossWingGates.reaches(def, home, Vector3(0, 3, -26), 4.0))
	assert_true(BossWingGates.reaches(def, home, Vector3(0, 9, -30), 4.0), "gliding in")
	assert_false(BossWingGates.reaches(def, home, Vector3(0, 6, -12), 4.0), "across the gap")
	assert_false(BossWingGates.reaches(def, home, Vector3(0, 0, -26), 4.0), "down in it")


func test_flights() -> void:
	var from := Vector3(0, 6, 0)
	var to := Vector3(0, 3, -40)
	assert_almost(BossWingGates.flight_point(from, to, 0.0).distance_to(from), 0.0)
	assert_almost(BossWingGates.flight_point(from, to, 1.0).distance_to(to), 0.0)
	assert_true(BossWingGates.flight_point(from, to, 0.5).y > 6.0, "over the gap")
	var home := Vector3(5, 6, 5)
	for ticks in [0, 100, 399]:
		var at := BossWingGates.aloft_point(def, home, ticks, 60.0)
		assert_almost(at.y, home.y + def.aloft_height)
		assert_almost(Vector2(at.x - home.x, at.z - home.z).length(), def.aloft_radius)


func test_problems() -> void:
	var known := func(id: String) -> bool: return id != "gone"
	assert_eq(BossWingGates.problems(null, known, 20.0).size(), 0)
	assert_eq(BossWingGates.problems(def, known, 20.0).size(), 0)
	def.statuses["torn"] = "gone"
	def.roam_radius = 25.0
	def.finish_at = 0.6
	assert_eq(BossWingGates.problems(def, known, 20.0).size(), 3)


# --- Real data ---

func test_the_matriarch() -> void:
	var params := EnemyParams.for_kind("ashwing_matriarch")
	assert_eq(params.validate(ItemDatabase.current()).size(), 0)
	assert_true(params.wing_gates != null)
	assert_eq(params.wing_gates.wing_level, 3, "Kindled wings")
	for event in [BossWingGates.LANDED, BossWingGates.TORN, BossWingGates.WARD_CLOSED, BossWingGates.GAP,
			BossWingGates.LAST_CORES, BossWingGates.TOO_WEAK]:
		assert_false(params.wing_gates.texts[event].is_empty(), "players are told: %s" % event)


## Any class can open every gate: its starting Wing slots hold one it can
## pay for with the Ember it has at rest.
func test_every_class_has_a_wing_ability_at_rest() -> void:
	var params := PlayerParams.current()
	for class_id in ["fighter", "juggernaut", "assassin", "ranger", "mage", "paladin"]:
		var build := CharacterBuild.create_default(ClassDef.for_id(class_id))
		var state := PlayerState.new()
		build.apply_to_state(state, params)
		state.ember = params.ember_resting
		var affordable := 0
		for slot in PlayerState.WING_SLOTS:
			var index := state.wing_slot_ability(slot)
			if index >= 0 and state.can_afford(state.wings(params).ability(index)):
				affordable += 1
		assert_true(affordable > 0, class_id)


# --- The trial map, flown with the real numbers ---

## Runs off `from` toward -Z holding jump (jumping at the edge). The z it
## first stands on something past the edge, and that height.
func _cross(from: Vector3, edge: float, level: int) -> Vector2:
	var body: CharacterBody3D = (load("res://game/player/player.tscn") as PackedScene).instantiate()
	body.set_script(null)
	(Engine.get_main_loop() as SceneTree).root.add_child(body)
	body.global_position = from
	var params := PlayerParams.from_tuning()
	var state := PlayerState.new()
	state.stamina = params.max_stamina
	state.wing_level = level
	state.on_floor = true
	var result := Vector2(INF, INF)
	for i in 600:
		var at_edge := body.global_position.z < edge + 0.3
		PlayerMovement.step(body, state, Vector2(0, -1), PlayerState.BUTTON_JUMP if at_edge else 0,
				0.0, params, 1.0 / 60.0)
		if state.on_floor and body.global_position.z < edge - 1.0:
			result = Vector2(body.global_position.z, body.global_position.y)
			break
	body.free()
	return result


func test_the_gaps_need_a_glide() -> void:
	var map := GameMap.instantiate_map("wing_trial")
	(Engine.get_main_loop() as SceneTree).root.add_child(map)
	# [start, its edge, height of the ledge across]
	for gap: Array in [[Vector3(0, 14.05, 54), 50.0, 11.0], [Vector3(0, 11.05, 34), 30.0, 6.0],
			[Vector3(3, 6.05, -8), -12.0, 3.0]]:
		var glided := _cross(gap[0], gap[1], 3)
		assert_almost(glided.y, gap[2], 0.1, "glided onto the next ledge (z %.1f)" % glided.x)
		var jumped := _cross(gap[0], gap[1], 2)
		assert_almost(jumped.y, 0.0, 0.1, "a jump falls short (z %.1f)" % jumped.x)
	map.free()


func test_the_trial_map_fits_her() -> void:
	var map := GameMap.instantiate_map("wing_trial")
	var def_here := EnemyParams.for_kind("ashwing_matriarch").wing_gates
	var boss := map.markers("EnemySpawns")[0]
	assert_eq(boss.get_meta("kind"), "ashwing_matriarch")
	var lights := 0
	for marker in map.markers("WingLights"):
		lights += 1 if marker.get_meta("camp") == boss.get_meta("camp") else 0
	assert_eq(lights, 3)
	var perch := map.markers("BossPerches")[0]
	assert_eq(perch.get_meta("camp"), boss.get_meta("camp"))
	assert_true(def_here.roam_radius < 11.0, "her far ledge is 22 m across")
	map.free()
