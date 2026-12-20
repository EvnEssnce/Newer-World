extends TestCase
## "Defend a spot" events (DefendEvent): the clock (waves due, won, failed by
## leaving after the grace or by falling), the tracker text, the wave enemies'
## ids (and that they never read as boss adds), the definition's problems, a
## defend objective in QuestRules (wanted spots, on_defended) and the real
## [defend_harvest_rite].

const TPS := 10.0


func _def() -> DefendEvent.Def:
	var d := DefendEvent.Def.new()
	d.id = "rite"
	d.at = "dial"
	d.duration_ticks = 100
	d.radius = 12.0
	d.leave_grace_ticks = 5
	d.spawn_distance = 16.0
	for at in [0, 40, 80]:
		var wave := DefendEvent.Wave.new()
		wave.at_ticks = at
		wave.kind = "seer"
		wave.count = 2
		wave.gear_score = 250
		d.waves.append(wave)
	return d


func test_waves_come_on_time_and_it_is_won_when_the_time_runs_out() -> void:
	var event := DefendEvent.new(_def())
	var due: Array[int] = []
	for tick in 100:
		for wave in event.step(1, 0):
			due.append(wave)
			assert_eq(event.elapsed - 1, [0, 40, 80][wave], "wave %d on its tick" % wave)
		if tick < 99:
			assert_eq(event.result, DefendEvent.RUNNING, "tick %d" % tick)
	assert_eq(due, [0, 1, 2])
	assert_eq(event.result, DefendEvent.WON)
	assert_eq(event.step(1, 0).size(), 0, "nothing after it's over")
	assert_eq(event.result, DefendEvent.WON)


func test_leaving_fails_after_the_grace_and_coming_back_resets_it() -> void:
	var event := DefendEvent.new(_def())
	event.step(1, 0)
	for i in 5:
		event.step(0, 0)
	assert_eq(event.result, DefendEvent.RUNNING, "5 ticks out: still inside the grace")
	assert_eq(event.grace_left(TPS), 0, "the grace is used up")
	event.step(1, 0)
	assert_eq(event.grace_left(TPS), -1, "back inside")
	for i in 5:
		event.step(0, 0)
	assert_eq(event.result, DefendEvent.RUNNING, "the grace started over")
	event.step(0, 0)
	assert_eq(event.result, DefendEvent.FAILED_LEFT)


func test_falling_inside_fails_at_once_unless_another_defender_stands() -> void:
	var event := DefendEvent.new(_def())
	event.step(1, 0)
	event.step(1, 1)
	assert_eq(event.result, DefendEvent.RUNNING, "a party member still holds it")
	event.step(0, 1)
	assert_eq(event.result, DefendEvent.FAILED_FELL)


func test_no_waves_while_away_and_the_clock_waits() -> void:
	var event := DefendEvent.new(_def())
	event.step(0, 0)
	assert_eq(event.elapsed, 1, "the clock runs during the grace")
	assert_eq(event.next_wave, 1, "the first wave still came")


func test_seconds_left_and_the_tracker_text() -> void:
	var event := DefendEvent.new(_def())
	assert_eq(event.seconds_left(TPS), 10)
	event.step(1, 0)
	assert_eq(event.seconds_left(TPS), 10, "9.9 s rounds up")
	assert_eq(DefendEvent.status_text(42, -1), "42 s to hold")
	assert_eq(DefendEvent.status_text(42, 3), "return within 3 s!")


func test_enemy_ids_name_the_spot_and_wave_and_are_no_boss_adds() -> void:
	var id := DefendEvent.enemy_id(7, 2, 1)
	assert_true(DefendEvent.is_event_id(id))
	assert_eq(DefendEvent.spot_of(id), 7)
	assert_eq(DefendEvent.wave_of(id), 2)
	assert_false(BossPhases.is_add_id(id), "not read as a boss add")
	assert_true(id < BossPhases.add_id(-500, 9, 99), "below every boss add id")
	assert_false(DefendEvent.is_event_id(BossPhases.add_id(-3, 1, 2)))
	assert_false(DefendEvent.is_event_id(-5))
	assert_eq(DefendEvent.spot_of(-5), -1)
	assert_ne_ids()


func assert_ne_ids() -> void:
	var seen := {}
	for spot in 3:
		for wave in DefendEvent.MAX_WAVES:
			for slot in 5:
				var id := DefendEvent.enemy_id(spot, wave, slot)
				assert_false(seen.has(id), "ids are unique")
				seen[id] = true


func test_spawn_offsets_are_at_the_distance() -> void:
	var offsets := DefendEvent.spawn_offsets(3, 16.0, 0.4)
	assert_eq(offsets.size(), 3)
	for offset in offsets:
		assert_almost(offset.length(), 16.0, 0.001)
	assert_true(offsets[0].distance_to(offsets[1]) > 1.0, "spread out")


func test_problems() -> void:
	assert_eq(DefendEvent.problems(_def()).size(), 0)
	var bad := _def()
	bad.at = ""
	bad.radius = 0.0
	bad.waves[1].at_ticks = 200
	bad.waves[2].count = 0
	var known := func(kind: String) -> bool: return kind == "husk"
	var problems := DefendEvent.problems(bad, known)
	# no at, radius, wave 2 past the end, waves out of order, wave 3's count, 3 unknown kinds
	assert_eq(problems.size(), 8, str(problems))


func test_def_at_finds_the_spot() -> void:
	var d := _def()
	assert_eq(DefendEvent.def_at({"rite": d}, "dial"), d)
	assert_eq(DefendEvent.def_at({"rite": d}, "other"), null)


# --- In quests ---

func _defs() -> QuestDefs:
	var defs := QuestDefs.new()
	defs.defends["rite"] = _def()
	var quest := defs.add_quest("q", "The Rite")
	var lay := QuestDefs.Step.new()
	var objective := QuestDefs.Objective.new()
	objective.kind = QuestDefs.INTERACT
	objective.target = "dial"
	objective.item = "flame"
	lay.objectives.append(objective)
	quest.steps.append(lay)
	var hold := QuestDefs.Step.new()
	var defend := QuestDefs.Objective.new()
	defend.kind = QuestDefs.DEFEND
	defend.target = "rite"
	hold.objectives.append(defend)
	quest.steps.append(hold)
	defs.finish(quest)
	return defs


func _held(items: Dictionary) -> Callable:
	return func(item_id: String) -> int: return int(items.get(item_id, 0))


func test_a_defend_objective_in_a_quest() -> void:
	var defs := _defs()
	assert_eq(defs.validate().size(), 0, str(defs.validate()))
	var rules := QuestRules.new(defs)
	assert_eq(rules.accept("q", 1), "")
	var sources := {"brazier": "flame"}
	assert_eq(rules.wanted_interactables(sources, _held({})), PackedStringArray(["dial", "brazier"]),
			"lay at the dial; light the flame at the brazier while none is held")
	assert_eq(rules.wanted_interactables(sources, _held({"flame": 1})), PackedStringArray(["dial"]),
			"holding the flame: the brazier has nothing for you")
	assert_eq(rules.on_defended("rite").size(), 0, "not the current step yet")
	var take := {}
	assert_true(rules.on_interact("dial", _held({"flame": 1}), take)[0].step_done)
	assert_eq(rules.wanted_interactables(sources, _held({})), PackedStringArray(["dial"]),
			"the defend spot; the brazier isn't wanted any more")
	assert_eq(rules.wanted_interactables(sources, _held({}), PackedStringArray(["dial"])).size(), 0,
			"not while the event runs there")
	assert_eq(rules.on_defended("other").size(), 0)
	assert_true(rules.on_defended("rite")[0].quest_ready)


func test_a_defend_objective_needs_a_known_event() -> void:
	var defs := _defs()
	defs.defends.clear()
	assert_eq(defs.validate().size(), 1, str(defs.validate()))


func test_the_real_harvest_rite() -> void:
	var defs := QuestDefs.from_tuning()
	var rite: DefendEvent.Def = defs.defends.get("harvest_rite")
	assert_true(rite != null, "quests.cfg has [defend_harvest_rite]")
	if rite == null:
		return
	var known := func(kind: String) -> bool: return EnemyParams.for_kind(kind) != null
	assert_eq(DefendEvent.problems(rite, known).size(), 0, str(DefendEvent.problems(rite, known)))
	assert_eq(rite.at, "sundial_foot")
	assert_almost(rite.duration_ticks / float(Engine.physics_ticks_per_second), 60.0, 0.01)
	var total := 0
	for wave in rite.waves:
		assert_eq(wave.kind, "seer", "a Cinder Seer pack")
		assert_eq(wave.gear_score, 250)
		total += wave.count
	assert_true(total >= 3, "a pack, not one")
	assert_false(rite.rewards, "no loot or XP from the waves")
	assert_true(rite.spawn_distance > rite.radius, "they come from outside the circle")
