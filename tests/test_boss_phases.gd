extends TestCase
## Boss phases (BossPhases): which phase fires at what health (each once, in
## order, several on one big hit), re-arming, the validation of a kind's
## phases, the adds' ids (boss and phase read back on every machine) and their
## spots around the boss. Hand-built phases, then the real Old Cinderhide.


func _phase(at_health: float, kind := "thorn", count := 2) -> BossPhases.Phase:
	var phase := BossPhases.Phase.new()
	phase.id = str(at_health)
	phase.at_health = at_health
	phase.add_kind = kind
	phase.add_count = count
	return phase


func _list(phases: Array) -> Array[BossPhases.Phase]:
	var result: Array[BossPhases.Phase] = []
	for p in phases:
		result.append(p)
	return result


func test_a_phase_fires_once_at_its_health() -> void:
	var phases := _list([_phase(0.5)])
	var state := BossPhases.new()
	assert_eq(state.step(phases, 1.0).size(), 0, "full health")
	assert_eq(state.step(phases, 0.51).size(), 0, "just above")
	assert_eq(state.step(phases, 0.5), PackedInt32Array([0]), "at half: fires")
	assert_true(state.has_fired(0))
	assert_eq(state.step(phases, 0.3).size(), 0, "only once")
	assert_eq(state.step(phases, 0.6).size(), 0, "healing up doesn't re-arm it")
	assert_eq(state.step(phases, 0.4).size(), 0)


func test_one_big_hit_fires_every_phase_it_crosses_in_order() -> void:
	var phases := _list([_phase(0.75), _phase(0.5), _phase(0.25)])
	var state := BossPhases.new()
	assert_eq(state.step(phases, 0.45), PackedInt32Array([0, 1]))
	assert_eq(state.step(phases, 0.2), PackedInt32Array([2]))


func test_reset_re_arms_every_phase() -> void:
	var phases := _list([_phase(0.5), _phase(0.25)])
	var state := BossPhases.new()
	state.step(phases, 0.1)
	state.reset()
	assert_false(state.has_fired(0))
	assert_eq(state.step(phases, 0.4), PackedInt32Array([0]), "fires again after a reset")


func test_problems() -> void:
	var known := func(kind: String) -> bool: return kind == "thorn"
	assert_eq(BossPhases.problems(_list([_phase(0.5)]), known).size(), 0)
	assert_eq(BossPhases.problems(_list([_phase(0.0)]), known).size(), 1, "at_health 0")
	assert_eq(BossPhases.problems(_list([_phase(1.0)]), known).size(), 1, "at_health 1")
	assert_eq(BossPhases.problems(_list([_phase(0.5, "dragon")]), known).size(), 1, "unknown kind")
	assert_eq(BossPhases.problems(_list([_phase(0.5, "", 2)]), known).size(), 1, "count without a kind")
	assert_eq(BossPhases.problems(_list([_phase(0.5, "thorn", 100)]), known).size(), 1, "too many adds")
	assert_eq(BossPhases.problems(_list([_phase(0.5, "", 0)]), known).size(), 0, "a phase with no adds")
	var many: Array[BossPhases.Phase] = []
	for i in BossPhases.MAX_PHASES + 1:
		many.append(_phase(0.5))
	assert_true(BossPhases.problems(many, known).size() > 0, "too many phases")


func test_add_ids_read_back_their_boss_and_phase() -> void:
	for boss in [-1, -2, -63, -500]:
		for phase in [0, 3, 9]:
			for slot in [0, 2, 99]:
				var id := BossPhases.add_id(boss, phase, slot)
				assert_true(BossPhases.is_add_id(id), str(id))
				assert_eq(BossPhases.boss_of(id), boss, str(id))
				assert_eq(BossPhases.phase_of(id), phase, str(id))
	var ids := {}
	for slot in 3:
		ids[BossPhases.add_id(-63, 0, slot)] = true
	assert_eq(ids.size(), 3, "every add its own id")
	assert_false(BossPhases.is_add_id(-63), "a marker id")
	assert_eq(BossPhases.boss_of(-5), 0)
	assert_eq(BossPhases.phase_of(-5), -1)
	assert_false(BossPhases.is_add_id(7), "a peer id")


func test_adds_stand_evenly_on_the_circle() -> void:
	var offsets := BossPhases.add_offsets(3, 5.0)
	assert_eq(offsets.size(), 3)
	for o in offsets:
		assert_almost(o.length(), 5.0)
	assert_almost(offsets[0].distance_to(offsets[1]), offsets[1].distance_to(offsets[2]))
	assert_eq(BossPhases.add_offsets(0, 5.0).size(), 0)


func test_old_cinderhide_calls_thornlings_at_half_health() -> void:
	var params := EnemyParams.from_tuning("enemy_cinderhide")
	assert_eq(params.validate(ItemDatabase.from_tuning()), PackedStringArray())
	assert_eq(params.phases.size(), 1)
	var phase := params.phases[0]
	assert_eq(phase.add_kind, "thorn")
	assert_true(phase.add_count >= 2 and phase.add_count <= 3, "2-3 Thornlings")
	assert_almost(phase.at_health, 0.5)
	assert_false(phase.add_rewards, "adds give nothing")
	assert_true(params.attack.breaks_block, "its slam breaks guards")
	assert_eq(EnemyParams.from_tuning("enemy_crag").phases.size(), 0, "ordinary kinds have none")
